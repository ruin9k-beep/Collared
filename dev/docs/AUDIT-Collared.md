# Collared — Dual-Client Code Audit (Forever 16001 / Lua 5.1  vs  1.12 / Lua 5.0)

Date: 2026-12-18. Method: static analysis of Collared/Collared, cross-checked against
the documented Forever removed-globals list (68 entries, wowaddons.gg, source 2026-12-18)
and 1.12/Turtle API knowledge. Severity is per-client impact.

## F1 — HIGH (breaks on 1.12): two-argument tonumber() does not exist in Lua 5.0

**Status: FIXED (2026-12-18).** Faithful shim landed in Compat112.lua:49-79 —
sign/whitespace/base-2..36/digit-check exactly as 5.1; verified against real
Lua 5.1 semantics (tonumber("7C")=nil, tonumber("7C","16")=124, tonumber("39",10)=39).

Lua 5.0's tonumber() takes ONE argument and silently ignores a second. The base
argument was added in 5.1. Three shared/compat sites use it:

  Net.lua:54        Unescape:      tonumber(h, 16)  inside string.char(...)
  BondSettings.lua:55             tonumber(hex2, 16) for R/G/B color parse
  Compat112.lua:474 Decode (hidden channel): tonumber(h, 16)

On 1.12: tonumber("7C") -> nil -> string.char(nil) -> error inside the gsub
callback. Effect on Turtle/Octowow:
  * Any message containing %XX escapes fails to decode (item links contain "|",
    which Escape() turns into %7C — so collar/item transfers and anything with
    pipes or control chars are silently dropped at receive).
  * Bond settings color picker errors out.
  * Hidden-channel tilde-decode corrupts or errors on escaped bytes.
On Forever (5.1) all three are fine — which is why it "works" there.

FIX (recommended — one faithful shim in Compat112.lua fixes all three sites and
any future ones; only deviates when a second arg is passed):

    local _tonumber = tonumber
    tonumber = function(v, base)
        if base then
            if type(v) ~= "string" then return _tonumber(v) end
            v = string.lower(v)
            local digits, n, any = "0123456789abcdef", 0, false
            for i = 1, string.len(v) do
                local p = string.find(digits, string.sub(v, i, i), 1, true)
                if not p or p - 1 >= base then return nil end
                n = n * base + (p - 1); any = true
            end
            return any and n or nil
        end
        return _tonumber(v)
    end

Alternative: fix the three call sites with a local hex-digit helper instead of
patching the global. Either is correct; the shim is less churn.

## F2 — HIGH on 1.12 (verify in-game, fix is harmless either way): OnUpdate elapsed

**Status: FIXED (2026-12-18).** Wrap in Compat112.lua now has an OnUpdate
branch: `return function() return fn(this, elapsed or arg1) end` — safe under
either calling convention.

Compat112 Wrap (Compat112.lua:55-65) adapts handler signatures. It has branches
for OnEvent/OnTextChanged but NOT OnUpdate, so OnUpdate falls through to the
generic fallback: fn(this, arg1, arg2, ...). On 1.12 the OnUpdate delta lives in
the global `elapsed` (FrameXML relies on it unconditionally); whether the C side
also populates the global `arg1` for OnUpdate is inconsistent across sources.
If arg1 is not set, every affected handler gets nil and errors every frame:

  Core.lua:88        t.left - elapsed   -> ALL ns:Every tickers die on 1.12
                      (beacons, queue retry-drain Net.lua:230, partial sweep
                      Net.lua:233) and every ns:After() timer (Core.lua:17-23)
  HUD.lua:117-121    flash fade: 0 - el -> HUD:Flash broken
  Portraits.lua:62   settle: p.settle - el
  SpankWindow.lua:57 refresh: acc + el

FIX — add to Wrap, before the generic fallback (safe under BOTH conventions,
since the global elapsed is definitely set on 1.12):

    if script == "OnUpdate" then
        return function() return fn(this, elapsed or arg1) end
    end

## F3 — MEDIUM (functional gap on 1.12): PLAYER_STARTED_MOVING does not exist there

**Status: FIXED (applied earlier; verified in Scripts.lua:114-123).** The event
stays registered (harmless where present) and an `ns:Every(0.25, ...)` position
poller fires `Scripts:Run("MOVE")` when the player's position changes.

Wowpedia: the event was added in patch 6.0.2 (WoD). It is absent from 1.12, so
the Scripts.lua "starts moving" collar trigger never fires on Turtle/Octowow.
Registering an unknown event is harmless (it simply never fires), but the script
condition is silently dead on the vanilla side.

FIX options:
  * A gated poller: ns:Every(0.5, ...) comparing ns.MyPosition() delta while the
    player is mounted/alive, firing the same script event.
  * MOVE_MAP_CHANGE exists on 1.12 but only fires at zone boundaries — too coarse.
Recommend the poller, active only while a script actually listens for the trigger.

## F4 — LOW/MEDIUM (robustness): Serialize.deserialize has no recursion depth cap

**Status: FIXED (2026-12-18).** Serialize.lua `de(s, pos, depth)` now counts
nesting and errors past 64 levels; both recursive call sites (key and value)
carry depth; `ns.Deserialize`'s existing pcall makes an over-deep payload
return nil. No behavior change for legitimate messages.

Serialize.lua de() guards 5000 keys per table but not nesting depth. A hostile or
buggy sender can send a long run of "{" and force deep recursion. Lua stack
overflow raises a catchable Lua error, and Deserialize wraps de in pcall, so the
practical outcome is "returns nil" — survivable. Cheap insurance anyway:

    local function de(s, pos, depth)
        depth = depth or 0
        ...  -- inside the "{" branch: if depth > 64 then error("too deep") end
             -- pass depth + 1 into the recursive k/v calls

## F5 — VERIFY on Forever: LOGOUT_CANCEL (Bonds.lua)

Exists and fires on 1.12. On the retail 12.x engine there are reports that no
logout-cancel event fires at all (players use PLAYER_CAMPING workarounds). If
Forever never fires it, Bonds' logout-cancel detection is silently inert there —
impact is minor because presence already has beacon/timeout logic, but worth a
10-second in-game check (/dump or a debug print on the handler).

## F6 — CLOSED (verified in-game on Forever, 2026-12-18): Gag.lua replaces C_ChatInfo.SendChatMessage instead of hooking it

Gag.lua:14-19 swaps in its wrapper (required, since it rewrites text before
send). It works, but a wrapper sitting in front of a C_ namespace function can
taint macro/protected execution paths that route through chat. Test after
installing: run a /say inside a macro and confirm secure action buttons still
work afterwards. Same pattern applies to the 1.12 global SendChatMessage
replacement (line 17-19), which is normal practice on 1.12.

RESULT: user tested on WoW Forever — a /say inside a macro was correctly
replaced by the muffled text and no taint/block errors were thrown. Closed.

## Second round (2026-12-18) — 1.12 API gaps in shared code: R1-R4, ALL FIXED

A global-identifier sweep (every function name in every shared file, checked
against the 1.12 API archive) found four more unguarded sites. Doc numbering
R# avoids clashing with F6 above.

* R1 — Strip.lua:361 used `select(3, FindInBags(nil, id))`; `select` is
  5.1+. Replaced with `local _, _, found = FindInBags(nil, id)`. Caution:
  the RHS must be a LONE call — `local _,_,found = id and FindInBags(...)`
  would only receive the first return value, since Lua adjusts multiple
  returns only for a single function-call expression.
* R2 — Scripts.lua:131 called `UnitIsDeadOrGhost` (2.0+) unguarded. Now
  `UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")`; on 1.12 PLAYER_ALIVE
  itself means alive. (Control.lua:27 and Net.lua:249 were already guarded.)
* R3 — Portraits.lua:30 called `UnitIsVisible`/`UnitIsConnected` (both 2.0+)
  unguarded, and :58 called `SetDesaturated` (absent in 1.12 — 0 hits in the
  vanilla API archive), which would error during portrait creation itself.
  Now: missing UnitIsVisible/UnitIsConnected => treat as visible (SetUnit on
  an unloaded model is harmless); SetDesaturated call is guarded, so 1.12
  silhouettes just aren't grayed.
* R4 — Scripts.lua:135 divided by `UnitHealthMax("player")` (ambiguous on
  1.12). Now guarded, with a PlayerFrameHealthBar:GetMaxValue() fallback;
  LOW_HEALTH simply won't fire on 1.12 if neither source answers.

Also verified this round: `GetCursorPosition` exists on 1.12 (Minimap drag
fine); `UnitOnTaxi` uses in Control.lua are guarded; remaining `select(` hits
are only in CompatModern.lua (Forever-only, Lua 5.1) and a comment.

* R5 — HIGH (breaks the whole 1.12 UI): no backdrop support on 1.12.
  `UI:Backdrop` (UI.lua:19-26) bails when a frame lacks `SetBackdrop` (2.0+),
  so every panel/button drew nothing; worse, MainWindow.lua:88/97, InspectWindow.lua:157/161
  and BondSettings.lua:207 call `SetBackdropColor`/`SetBackdropBorderColor`
  directly and would error on every row refresh. FIXED in Compat112.lua
  (after `AdaptRegion(f)`): frames gain emulated `SetBackdrop` (stores the
  table), `SetBackdropColor` (maps to vanilla `SetBackground`), and
  `SetBackdropBorderColor` (four thin WHITE8X8 textures on the BORDER layer,
  each pinned by two same-corner anchors plus one anchor at the edge
  thickness, so they follow resizes). All `SetBackdrop*` call sites go through
  `ns.CreateFrame`/`UI:Button`, so the per-frame shim covers every one;
  HUD.lua's `obey` backdrop (already guarded by `if obey.SetBackdrop`) now
  lights up too. Untested in-game — verify panel fills and gold borders on
  Turtle; if edges look off, the fill (the part that matters) cannot fail.

* R6 — Obey.lua's secure keybind path (RegisterForClicks, SetAttribute,
  PreClick, SecureActionButtonTemplate, InCombatLockdown) is fully covered by
  pre-existing Compat112 shims (Compat112.lua:246-287, 349) — verified, no fix
  needed. One gap fixed: `GetCVarBool` (Obey.lua:30) exists on neither 1.12 nor
  Compat112, so the keybind always acted on key-up. Compat112 now defines it
  (`GetCVar(cvar) == "1"`) when missing; if Turtle lacks the
  ActionButtonUseKeyDown CVar the behavior simply stays key-up, as before.

Also verified: no shared file calls `GetItemInfo`/`GetSpellInfo` (whose field
orders differ between clients); the only item-info API is the guarded
`GetItemIcon` (InspectWindow.lua:19), which exists on 1.12.

Also verified this round (line-by-line, UI/MainWindow/BondSettings/InspectWindow):
`unpack` (UI.lua:24,25,182; SpankWindow.lua:86,90) is fine — the global exists
in both Lua 5.0 and 5.1; `Settings.lua` doesn't exist (it's Options.lua);
Slider/CheckButton/RadioButton/EditBox APIs used (SetOrientation, SetObeyStepOnDrag,
SetTextInsets, SetNumeric, SetAutoFocus, UICheckButtonTemplate, UIRadioButtonTemplate,
ChatFontNormal, UISpecialFrames, tinsert) all exist on 1.12; `f:GetScript("OnMouseWheel")(f, delta)`
(UI.lua:359) is safe through the compat wrapper.

## Verified sound (no action needed)

* TOC integrity: both TOCs list the same 29 files after the first entry; first
  entries correctly swapped (Compat112.lua vs CompatModern.lua); each Compat
  file is excluded from the other's TOC; SavedVariablesPerCharacter matches
  (CollaredCharDB); no referenced file missing.
* Removed globals: no shared file calls any of Forever's 68 removed globals
  unguarded. InspectWindow.lua:19's GetItemIcon is guarded (`if GetItemIcon
  then`) and ns.ItemIcon runs first. DEFAULT_CHAT_FRAME, tinsert and
  UISpecialFrames are NOT on the removed list (docs checked 2026-12-18), so
  their use is fine on both clients.
* Net reassembly (Net.lua:206-236): piece count capped at 200, per-part
  de-duplication, sender-scoped partial keys, 60s stale sweep — sane against
  junk/flood from unknown senders.
* Serialize wire format: only s/i/n/T/F/{/Z types serialize (functions and
  userdata become "Z"); lengths checked; pcall-wrapped; no execution vector.
* Escape/Pieces (Net.lua:47-134): % | and control chars escaped before chunking,
  and %XX escapes are explicitly handed across piece boundaries so a split never
  corrupts an escape. Correct.
* Rate limiting: 8-prefix pool with allowance/regain/reserve and a 400-item
  queue cap with drop counter — sensible for the 10/sec addon-channel limit.
* All other registered events (CHAT_MSG_ADDON, CHAT_MSG_CHANNEL*, CHANNEL_UI_
  UPDATE, CHAT_MSG_SYSTEM, TRADE_SHOW/CLOSED, UNIT_HEALTH, ZONE_CHANGED_NEW_AREA,
  PLAYER_ALIVE/DEAD/UNGGHOST, PLAYER_REGEN_DISABLED/ENABLED, PLAYER_UPDATE_RESTING,
  ADDON_LOADED, PLAYER_LOGIN, PLAYER_ENTERING_WORLD) exist on both 1.12 and Forever.

## Coverage

Fully audited: TOCs, Core.lua, Net.lua (send/receive/reassembly/escape/queue),
Serialize.lua, Compat112 Wrap/Adapt/Decode, Gag.lua install path, Scripts.lua
hook sites, InspectWindow.lua head, OnUpdate sites in HUD/Portraits/SpankWindow,
BondSettings color parse. Second round: global-identifier sweep across all
31 Lua files (no further unguarded 2.0+ API found beyond R1-R4).
Still pending: F5 in-game check on Forever. (Later rounds have covered the
body list below — see round entries.) (F3 and F4 confirmed applied; F6 verified in-game 2026-12-18.)

Third round (2026-12-18) — body pass, Collar.lua: CLEAN.
All 411 lines read. Findings:
* TRP3 inventory string-key convention is used consistently everywhere
  (Walk path building, SlotAt re-indexing, FreeCharacterSlot's SLOT_ORDER,
  Equip's fallback move), so no numeric/string key mismatch exists.
* CQ/CD collar-item transfer is safe: the CD handler validates
  bond.item.class and msg.data before Learn, and Learn runs TRP3's
  computeSecurity/registerSender under pcall — hostile item data is handled
  the way TRP3 trades handle it.
* Tooltip hooking has three mutually exclusive branches, each guarded
  (modern TooltipDataProcessor / 1.12 SetUnit wrapper with pcall / generic
  HookScript fallback). On 1.12 the wrapper fires after the original SetUnit
  and OnUnitTooltip tolerates a nil unit via GetUnit.
* Cosmetic only: FindSlot (Collar.lua:120) calls getInventory() unpcalled
  while Where (:102) pcalls it; both call sites are behind Available(), so
  this is a style note, not a bug. No change made.
* All cross-file calls (ns:After, ns:Every, Bonds:ReportWorn,
  Net:KeyForUnit, Emotes.MARKER) verified to exist.

Third round (2026-12-18) — body pass, Leash.lua: CLEAN.
All 286 lines read. Findings:
* Obey:Cancel call sites (Leash.lua:188 4-arg, :220 3-arg) both match the
  signature Cancel(bondID, kind, why, reason) at Obey.lua:121 — the 3rd arg is
  the why-filter, not a message. Correct.
* PastLength's `d and d > len or false` is safe: 0 is truthy in Lua, and
  taut==true implies d~=nil, so math.floor(d) at :208 can't fail.
* PartnerState's stale-position rule (no beacon fallback for a leashed
  partner whose P messages went quiet) matches the documented design
  ("silence means offline", line 42).
* Position beaming at :157 only fires on state change or when leashed —
  intended traffic shaping, not a bug.

Third round (2026-12-18) — guild-roster check CLEARED:
Bonds.lua:243 `SameName((GetGuildRosterInfo(i)), key)` — the parentheses
clamp the call to its first return value, which is the character-name string
on BOTH the 1.12 API and the retail API (retail returns name, rank, rankIdx,
level, class, area, note, ...). No table is passed to SameName, and
ShortKey/Ambiguate normalizes the name afterwards. No change needed;
guild-matching is not broken on Forever.
Not line-by-line (candidate for a follow-up pass): full bodies of Bonds.lua,
Control.lua, Collar.lua, Obey.lua, Leash.lua, Tokens.lua, Emotes.lua, Strip.lua,
Settings.lua, UI.lua, OfferWindows.lua, GroupRosterEvents.lua, TestMode.lua,
Minimap.lua, ControlBar.lua, remainder of HUD.lua.

Fourth round (2026-12-18) — body pass, Control.lua (466 lines): CLEAN.
- EMOTE queue (QueueEmote/NextEmote): rate-limited (EMOTE_GAP=3s), capped
  (EMOTE_WAITING=3), stale jobs dropped via still(), reentrancy-safe via
  emoteTimer guard. No findings.
- CMD/FE op sanitization: emote tokens validated ^[%u_]+$ on BOTH master
  and slave side; follow flag only arms Obey, never executes directly.
- TRP3 send path (GiveTRP3/TI/TIA): collar-tagged items excluded from
  transfer; identity check (container.content[slotID] == slot) before
  removal, so items are never deleted if the slot moved meanwhile; partial
  counts handled (count decrement); builtin classes skipped via TRP3_DB.inner.
- Receive path (TI handler): it.id type-checked string + classExists, vars
  type-checked table, madeBy type-checked string, addItem under pcall —
  hostile item data can't error the client.
- Trade path (TK/FillTrade): item id re-verified at fill time (nowID ==
  it.id), gold clamped to GetMoney(), trade partner GUID-matched,
  TRADE_CLOSED cancels the Obey push.
- Load-order risk checked: ns.BagItem/ns.BagSlots captured at file load
  (lines 188-189) are defined in Compat112/CompatModern, which load FIRST
  (TOC position 1) vs Control.lua (position 11) in both TOCs — capture is
  safe, no nil-binding possible.
- Note only, no change: FreeTradeSlot scans slots 1..MAX_TRADE_ITEMS-1,
  leaving the last trade slot unused; existing intentional design, safe.
Remaining bodies to audit: Strip.lua, Obey.lua, and HUD/UI layer.

Fifth round (2026-12-18) — body pass, Strip.lua (530 lines): CLEAN after one fix.
- Strip/dress/pants flows: bag-space counted before planning (Plan reserves a
  spot per piece, "no bag space" otherwise); gear state re-verified after the
  1s delay rather than trusted (Worn(p.slot) checks); stuck pieces re-queued to
  the Obey press with viaObey so they can't loop; db.stripped cleared only for
  slots that actually came dressed; link+id double-check before re-dressing
  (FindInBags), so a moved/sold item reports "not in their bags any more".
- Hostile master input on the slave side: DR slot/item validated against the
  slave's OWN Fits() (master can't force arbitrary slot/item pairs), 2h weapon
  vs off-hand guarded with bag-space check, all msg fields tonumber'd.
- Hostile slave input on the master side: SGR/DRR done/left filtered by
  BY_SLOT lookup and type checks — robust as written.
- Protected API use (PickupInventoryItem/EquipCursorItem/ClearCursor) wrapped
  in pcall with CursorHasItem bail-out; all inside OutfitChanged-safe paths
  (CantChange gates combat/dead/taxi).
- FOUND + FIXED: inspect 'gear' data was stored from remote messages with only
  a top-level type check (Control.lua IR handler, Strip.lua DRR handler), then
  dereferenced element-wise at Strip.lua:527 (seen.gear[i].s). A partner
  sending gear = {1,2,3} would error that handler (contained by Net.lua:195's
  per-handler pcall, but the bond's log/wardrobe/Changed for that message
  would silently stop). Fix: new Control.CleanGear(gear) keeps only
  { s = number, id } entries; both ingress points now sanitize through it.
- Load order safe: Control.lua (TOC pos 11) loads before Strip.lua (pos 12),
  so CleanGear exists when Strip's handlers run (runtime call anyway).
Remaining bodies: Obey.lua, then HUD/UI layer.

Sixth round (2026-12-18) — body pass, Obey.lua (214 lines): CLEAN, notes only.
- Secure-button design is sound: one macro attribute (type/macrotext) updated
  only out of combat (pendingAttr + PLAYER_REGEN_ENABLED retry + 2s sweep),
  PreClick/PostClick both gated by Wanted() so AnyUp+AnyDown registration
  can't double-fire against the ActionButtonUseKeyDown setting.
- Consumed-press flag prevents a non-follow job's press from also running the
  follow macro path; non-follow run() executes under pcall; queue front
  removed before running so a re-entrant Push can't double-run.
- Expiry/pause sweep drops stale entries and reports command items to the
  master as "not done" via CR — master is never left waiting on a dead job.
- ArmFollow replaces older follows (no stacking), checks Leash:Paused first,
  120s expiry; IdleMaster prefers leashed then nearest — Clipped/Distance/
  Paused/Active all verified to exist.
- SetBindingClick verified defined in BOTH Compat112 and CompatModern;
  SetKey guards combat, clears the old binding, saves the set.
- NOTE (no change, edge case): if combat begins while a follow is armed and a
  non-follow job is pushed to the front, the next press runs the job AND the
  follow macro can still fire, because SetAttribute is blocked in combat.
  Firing /follow alongside the job is harmless (follow works in combat) and
  the follow stays queued behind for the post-combat press; altering the
  secure-attribute path for this is riskier than the quirk itself.
Remaining: HUD/UI layer.

Seventh round (2026-12-18) — window pass: MainWindow (clean), OfferWindows
(one fix: popup now closes/advances when an offer lapses or is withdrawn;
duplicate master portrait in the "also being offered" row fixed; self-offer
refused), SpankWindow (205→102 lines, CLEAN — SetColorTexture shimmed by
Compat112, SetClipsChildren guarded, all Spank/Strip/Tokens/Bonds APIs
verified), InspectWindow (see fix below).

- FOUND + FIXED: the IR handler stored a partner's bags and trp3 reports
  raw, while the fifth-round policy (CleanGear) says partner input is not
  trusted. InspectWindow concatenates it.b/it.s into mark keys, does slot
  math in DoTake, and feeds it.id to GetItemInfo — a malformed partner
  report (table or string fields) would error Refresh/DoTake. New
  Control.CleanBags / Control.CleanTRP3 keep only well-formed entries
  (numeric b/s/id, string k/n/i/ic, capped at 500 rows) and the IR handler
  now sanitizes all three lists. Slave-side TK/TI handlers were already
  validating (tonumber/type checks) — no change needed there.
- Verified clean in InspectWindow: UI:Window/Section/Edit/List APIs and
  signatures; SetItems; f.title; UI.ICON 1.12 word fallbacks; SetShown on
  fontstrings (AdaptRegion shim); OnMouseWheel grid clamp; DoTake clears
  marks and handles Take's (false, why); marked-state resets on bond switch
  and on Open for a new bond; INSPECT_RESULT fired on both the success and
  refusal paths.
Remaining: DressWindow.

Eighth round (2026-12-18) — window pass, DressWindow.lua: CLEAN after one fix.
- FOUND + FIXED: SetWardrobe (Strip.lua) only type-checked the top-level 'w',
  so a partner's wardrobe list was stored raw and fed to GetItemInfo and echoed
  back over the wire. New Strip.CleanWardrobe applies the fifth-round policy:
  numeric id required; b/s/st tonumber'd; q numeric default 1; n/ic strings
  only; f rebuilt as numeric slot ids 0..24, max 4; items capped at 500 and
  the stripped list at 100. Both ingress paths (WR direct and DRR) route
  through SetWardrobe -> CleanWardrobe.
- Guard added: PutOn returns on an empty (sanitized) fits list instead of
  popping an empty UI:Menu.
- Verified clean: MasterActions.Try returns ok, why (Open's fallback fires
  only on refusal); item shapes match the slave's MyWardrobe(); d.why refusal
  path; QUALITY[it.q or 1] and ItemIcon fallbacks; slave-side DR re-validates
  f == slot against the slave's OWN Fits() before equipping.

Ninth round (2026-12-18) — body pass, Bonds.lua (585 lines), Tokens.lua
(153 lines) and the Net.lua beacon ingress: FOUND + FIXED, partner-supplied
settings were not trusted (same policy as CleanGear/CleanBags/CleanTRP3).
- FOUND + FIXED: an offer ("OF") or settings ("SET") message carries all 13
  SHARED fields with only a top-level table check; Apply copied them raw into
  the bond, and consumers assume NewSettings shapes (Scripts ipairs
  bond.scripts, Control ipairs bond.commands, Titles indexes bond.titles,
  Tokens:Render concatenates bond.tag and pronoun forms). A partner sending
  scripts = "x" or titles = 5 errors those paths (contained by Net's
  per-handler pcall, but the bond would silently misbehave). Fix:
  Bonds.CleanSettings keeps only well-formed values per field (mode/wornRule
  restricted to known ids, color hex-checked, scripts/commands capped at 50
  with type-checked entries, leash/gag item shapes rebuilt); Apply sanitizes
  on the way in, so both OF->AcceptOffer and SET are covered. Bad fields stay
  unset so Apply leaves the bond's current value in place.
- FOUND + FIXED: pronoun tables from partners (OF, OA, PR, beacon "B") were
  stored with only a top-level table check; a non-string form would break
  Tokens:Render's gsub. New Tokens.Clean(pr) keeps only the eight FORMS keys
  with string values (nil if none). Applied at all four ingress points and at
  the Net "B" handler where e.pr is stored.
- FIXED (minor): offer "others" list kept raw (OfferWindows ipairs it) —
  CleanOthers keeps well-formed name strings, capped at 40; SY msg.worn is
  now coerced to boolean; the DB_READY migration guards b.scripts with a
  type check; Net "B" handler keeps e.cb as a list of name strings only.
- Verified clean otherwise: offer flow (OFFER_REACH lapse, OFFER_OPEN timeout,
  OD reasons, block/autoDeclineStrangers with TestMode fake bypass); OnPartner
  role+partner matching; Update/rev resync via SY (rev compare, SET resend);
  UNK/REL cleanup both sides; BYE/HI/LOGOUT_CANCEL/CancelLogout/LOGIN
  announce paths (F5 area — CancelLogout hook is the 1.12 path); Allow()
  token bucket (2/s, burst 2, per bond+way); CompareVersions digit parse;
  PEER_VERSION warn-once; Log cap via options.logCap; TitleLine/Title
  fallbacks; InGroup/InFriendsOrGuild all API-guarded (IsGUIDInGroup,
  IsGuildMember, guild roster first-return clamped with parens).
- Tokens.lua full body: CLEAN with the Clean fix. Render leaves unknown
  tokens as written; Capitalize only touches %l after sentence punctuation;
  Name caches 30s, rpNames option honored, TRP3 lookups under pcall with
  id != rp and no-dash checks; Mark/Names round-trip "@[Key]".

## Round: UI.lua (widget layer) + Options.lua — full body pass

### UI.lua (448 lines) — CLEAN, no fixes needed
Local-only widget factory; no SavedVariables, no network data. Checked:
- Backdrop: guards f.SetBackdrop/BackdropTemplateMixin; unpack is a 1.12 global.
- Movable: persists to options.windows[key] (guaranteed {} by CHAR_DEFAULTS +
  the Defaults deep-merge, Core.lua); GetPoint() form is the same on 1.12.
- Button: Disable/Enable wrappers call inherited metatable methods with an
  explicit self — correct on 1.12.
- Menu/List/Slider/Radios/Edit/Check: row reuse, scroll clamps everywhere,
  pcall around initial Refresh/SetValue, the drawing flag stops scrollbar
  feedback loops, and the 1.12 slider quirk (no userInAction argument) is
  handled with the __user drag flag.
- No-op notes (no internal caller can trigger): Radios with an empty options
  list would fail at buttons[1]; Radios' OnClick assumes a set function. All
  call sites pass non-empty lists and a set.
- UI.ICON substitutes short words for |T|t textures on 1.12 (correct: that
  syntax is 2.0+).

### Options.lua (217 lines) — CLEAN, no fixes needed
Pure options UI over ns.db.options/pronouns/titles; every field read has a
"~= false"-style default or is guaranteed by CHAR_DEFAULTS (old profiles are
deep-merged at ADDON_LOADED). The emote list guards
o.emotes[ev.id] = o.emotes[ev.id] or {} before writing, reset clears only
.text, and the pronoun radios seed custom forms from the current preset
before switching to it.

### Remaining for a full body pass
HUD.lua, ControlBar.lua, Emotes.lua, Spank.lua, TestMode.lua,
MasterActions.lua, Portraits.lua (post-F8 remainder), CompatModern.lua.

## Round: HUD, ControlBar, Emotes, Spank, TestMode, MasterActions, Portraits, CompatModern

Every remaining file, read in full. This completes a full body pass over
all 30 files in Collared\.

### HUD.lua - clean
Pure display: the obey button, banner, edge flash, leash lines, gag badge,
sting meter. All inputs are local DB state or already-sanitized bonds; the
gag channel data it reads (b.gag.channels) is covered by Bonds' CleanSettings.
Frames are guarded by Place/IsShown. No fixes.

### ControlBar.lua - clean
Builds the master's bar from local state only; Selected() re-checks
role/status every call and falls back to the first slave. Every action goes
through MasterActions. No fixes.

### Emotes.lua - 1 fix
- Emotes:Show: `if not msg.line` -> `if type(msg.line) ~= "string"`. A
  non-string line (e.g. a table) made string.gsub error; Net:Dispatch's
  pcall contained it, but the message was dropped with no explanation.
  Now it is skipped cleanly. The rest was already sound: the seen-id dedupe
  (5-minute sweep), the "|" -> "||" escape before Tokens:Names, /ce
  rate-limit + 255-char cap + CRLF strip, distance/range gate in
  ShouldShow. msg.m/msg.s are only compared for equality (safe on any type).

### Spank.lua - clean
- SP (slave side): msg.p validated against Spank.BY_ID before use.
- SPR (master side): sting/over coerced with tonumber and clamped to CAP,
  count coerced, r and line string-typed, tok only used through the ANIM
  allow-list in Portraits:Play. Negative or nan-ish sting values only ever
  reach Word()/Color(), which tonumber-guard and clamp. No fixes.

### MasterActions.lua - clean
Thin wrappers over Leash/Gag/Strip/Control/Spank windows; no network data
parsed here; all failure reasons printed, never assumed.

### Portraits.lua - clean
Update/Play/SetKey are all nil-guarded; Play uppercases and looks the token
up in a fixed ANIM table, so arbitrary tokens from SPR can't reach
SetAnimation. SetDesaturated/SetPortraitZoom feature-guarded for 1.12.

### TestMode.lua - 1 hardening fix
- MistressHears (SGR branch): `ns.Strip.BY_SLOT[tonumber(s)][3]` indexed
  without a nil check. Data is own-client responses, so unreachable in
  practice, but now guarded: unknown slots fall back to tostring(s).
Otherwise sound: all fake messages are constructed locally, fake bonds are
flagged test/FAKE and removed by ClearBonds on DB_READY and on toggle-off,
and MistressSets feeds the real SET channel, so test traffic exercises the
CleanSettings path too.

### CompatModern.lua - clean
Pure API shims; every game call is nil-guarded or pcall'd (MapSize, Emote,
AddonSend). No network data passes through.

### Status: full body audit complete - all 30 files read and accounted for.


## Audit 2026-12-19 (headless harness, second pass)

Added test/audit_tests.lua (wire-format + hostile-input probes) and made
run.py pick up any *_tests.lua in test/. Both dialects green after fixes.

FIXED: Serialize integer path used string.format("%%d"), which casts through
a 32-bit C int - any integer between 2^31 and 1e15 came back corrupted
(999999999999999 -> -2147483648). Changed to "%%.0f" (exact to 2^53, far
past the 1e15 guard). Regression probe: test "integer boundary probe".

OBSERVED, NOT FIXED (by decision):
- Float path uses "%%.6g": values with more than 6 significant digits lose
  precision on the wire (1234567.891 -> 1234570). Harmless for the current
  domain (rates, weights, ids are small); if coordinates or timestamps ever
  go on the wire at full precision, widen to "%%.17g".
- Serialize float path also accepts exponents ("n1e+05;") - tonumber
  handles them, just noting the wire is not human-readable for big floats.

CONFIRMED CONTAINMENT: ns.Deserialize pcalls internally and returns nil on
any malformed/hostile input (depth bombs, truncated strings, bad type tags)
- no crash path from wire data. Net:Receive garbage likewise contained.

Static sweeps (this pass): no remaining "%%d" formatting, no discarded
Try() returns, no raw error() in public ns functions, no unchecked
tonumber arithmetic. TOC/file reconciliation clean (compat files excluded
from each other's TOC by design).


## Orphan/duplicate review 2026-12-19

Method: mechanical reference count of every function definition, md5 of
normalized function bodies, and >=5-line duplicate block detection.

REMOVED: ns.pack from Compat112.lua - identity shim with zero callers in
either dialect (no CompatModern counterpart, nothing calls it). Both
suites green after removal.

KEPT (false positives worth remembering):
- Collared_OnAddonCompartmentClick in Core.lua has no Lua callers but is
  looked up BY NAME by the client for the addon compartment button. Global
  entry points are invisible to reference counting.

DUPLICATES FOUND, NOT ACTED ON:
- SpankWindow.lua shares 64 lines (46%% similarity) with HoldingWindow.lua:
  the meter-bar render + OnUpdate accumulator + Open-guard pattern. A shared
  MeterBar helper would remove ~50 lines; deferred as optional refactor.
- DressWindow/InspectWindow repeat a 3-line item tooltip block. Trivial.
- No identical function bodies anywhere; no orphaned methods (all 18 scan
  candidates had exactly one live self: caller).
