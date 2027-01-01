# Collared — developer notes

Working notes for developing the addon (and for AI assistants picking the
project up). PROJECT.md covers design intent; this covers mechanics and tooling.

## Two dialects, one codebase
- `Collared.toc` — vanilla 1.12 (Turtle WoW, Octowow, WoF-classic forks).
- `Collared_Mainline.toc` — modern client (World of Warcraft Forever / retail-era API).
- `Compat112.lua` adapts the modern-style frame API down to 1.12 (frame adaptation,
  backdrop emulation from textures, `tinsert`/`strsplit` globals, script wrapping).
  `CompatModern.lua` is the mirror for the mainline build.
- Any change must load under **both** TOCs. The test rig enforces this.

## Event dispatch convention (important, easy to trip over)
Compat112's `Wrap` makes OnEvent handlers read the 1.12 dispatch **globals**:
`this`, `event`, `arg1`..`arg9` — not the arguments the script was "called" with.
Anything that fires events (the mock, TestMode) must set those globals around the
dispatch, or handlers silently receive nils.

## Core data model
- Bond records live in `CollaredCharDB` (per character, SavedVariables `Collared`)
  and `CollaredDB` (global). `ns.db` is built on ADDON_LOADED — note the addon
  name check is `name ~= "Collared"` (capital C).
- A bond has ONE `partner` field plus `role` ("master"/"slave") saying which side
  the local character is on. `Bonds:Master(bond)` / `Bonds:Slave(bond)` are
  role-relative: `role == "master" and ns:Me() or bond.partner`.
- Master-set customization: the master's words (`wtnames`, `spnames`, `runames`),
  numbers (`wtcfg`, `spcfg`, `rucfg`), `wtFrozen` and the master's
  default emotes (`emotes`) live on the bond, travel in
  the SET (`Bonds.SHARED`) and win on the slave's side. GameKit.lua holds what the
  games share; every word in a game's `NAMES` / `NAME_ROWS` shows up as a token, in
  Options > Words and in the Tokens window by itself.
- `bond.emoteEdits` is the one thing both partners write: per emote, the higher `n`
  wins and a tie goes to the master. `EM` carries changes; `SY` carries a checksum
  (`em`), and a mismatch swaps what each side is missing. Read an emote with
  `Emotes:Setting(id, bond)`.
- `ns:On/Listen/Fire/Every/After` is the internal event bus; `ns.Net` is the
  wire layer (op codes dispatched through `Net:On`).
- Collared only talks to the player's party or raid: `Net:Group` for everyone in it,
  `Net:Whisper` for one of them (dropped, both ways, for anyone else; `Net:InGroup`).
  Someone leaving the group leaves `Net.dir` too and fires `PLAYER_LEFT`. Up to 0.6.7
  there was also a hidden chat channel, `CollaredNet`; Net.lua leaves it at login.

- Orders.lua: walk/run (`bond.pace`, a standing order in the SET) and dismissing buffs.
  On Forever `ToggleRun` is protected, so an Obey item with `binding = "TOGGLERUN"`
  overrides Obey's key with the game's own binding, and an item with `macro` runs
  `/cancelaura`. On 1.12 the slave presses the game's own key. Walk or run can't be asked for on either client: see `ns.SeenPace`.

- 1.12 protects the movement functions too (`Jump`, `ToggleRun`, `MoveForwardStart`...):
  calling one from an addon, or just replacing the global, breaks the key and shows
  "Collared has been blocked from an action only available to the Blizzard UI".
  `ns.HookGlobal` refuses them. ClassicAPI adds `IsFalling`, so a client with it takes
  the Forever path for jumps; test without it as well.

- Mutual.lua: two people who wear each other's collars. It's two ordinary bonds, one each
  way; nothing on them says so, `Mutual:Pair(bond)` finds the other half. The main window
  shows a pair once, on its own tab. The words are each player's own (`Mutual:Names()`
  takes no bond and nothing is sent). An offer with `re` is put on without asking, but only
  while the bond it names has `askBack` set. The wearer can open Bond settings too: the
  changes go to the master as `BE`, who applies them like their own (`SET`) and answers `BK`.

- Popups.lua: messages in the master's own words (`PUP`, answered with `PUR`). Tokens and
  words are filled in on the master's side and the timings travel with each message, so
  nothing is on the bond. PopupWindow.lua is the window; `/cpop` and `/cnote` are for macros.

## Headless test rig (dev/test/)
Run (from repo root, needs lupa — `pip install lupa` or keep wheels in libs/):

    python dev/test/run.py 112        # vanilla dialect
    python dev/test/run.py mainline   # modern dialect
    python dev/test/pair.py 112        # two clients that hear each other (mutual bonds); also mainline
    python dev/test/trp3.py            # Forever with TRP3's own profile, inventory and aura code (dev/refs)

What it does:
1. `dev/test/wowmock.lua` — a mocked WoW API: stateful `CreateFrame` (Show/Hide/
   IsShown, RegisterEvent + dispatch, SetText/GetText, textures, font strings,
   real Get/SetWidth/Height, GetStringWidth), chat capture, SendChatMessage /
   C_ChatInfo recorders, virtual clock (`MOCK.clock`, `MOCK.Advance`), event
   injection (`MOCK.Fire(event, ...)` — also sets `this`/`event`/`arg1..9`),
   fake units, 1.12 globals (`getglobal`, `tinsert`, `StaticPopupDialogs`,
   `UISpecialFrames`, `Minimap`, `time()`...).
2. Loads every TOC file in order per dialect; any load error fails the run.
3. Runs `dev/test/collared_tests.lua` — regressions for the bugs that actually
   happened in game: boot/db build, slash command, token substitution, bond
   word overrides, master rate clamping + freeze, taking back an offer, Obey on 1.12,
   emote anti-spam, Master/Slave role resolution, Net unknown-op safety.

### Mock rules (follow these when extending)
- `FrameMT.__index` fabricates a no-op recorder **only for PascalCase keys**.
  Lowercase/underscore/`__` fields resolve to nil — the addon stores its own
  state on frames (`f.count`, `self.__edges`, `f.__collared`) and branches on
  those being nil (`self.count or 0`). A fabricated function there breaks the
  addon's logic in confusing ways. This has bitten us twice.
- Methods defined before `local function NewFrame` must call it via
  `MOCK.NewFrame` (upvalue-not-yet-local trap).
- Tests report via `MOCK.Report(name, ok, msg)`; the driver prints PASS/FAIL
  and any addon chat emitted during the run.

## Releases (WowUp)
WowUp installs straight from this repo's GitHub releases. To cut one:

1. Bump the version in `Collared.toc`, `Collared_Mainline.toc` and the fallback
   in `Core.lua` (`ns.VERSION`), and merge to `main`.
2. Actions > release > Run workflow. It runs the tests, builds the zip, tags
   `vX.Y.Z` and publishes. Pushing a `vX.Y.Z` tag does the same.

A version with a dash (`0.7.0-beta1`) is published as a pre-release.
`python dev/tools/makezip.py` builds the same files locally, in `dev/dist/`.

What WowUp needs, so don't change these casually:
- The zip holds a single top-level `Collared/` folder, without `dev/`.
- WowUp uses the zip's file name as the version, so it must change every release.
- `release.json` marks the zip for WoW Forever (needs WowUp 2.26 or later).
- WowUp has no 1.12 client type. A 1.12 `WoW.exe` added by hand counts as Retail,
  which has no entry in `release.json`, so WowUp falls back to a zip whose name
  has no client suffix (`-forever`, `-classic`...). Keep the name plain.

## OctoWoW Launcher
The launcher clones this repo into `Interface/AddOns/Collared` and follows `main`,
so a merge to `main` reaches those players at once, release or not. It needs:
- The repo root to be the addon folder. It names the folder after the last part of
  the URL and calls the addon invalid unless `<that name>.toc` is at the root.
- No rewritten history on `main` (it pulls).

## Environment
- Lua tooling in this repo targets Lua 5.1 (lupa) for the rig; the addon itself
  targets the client's Lua (5.1-era vanilla, 5.x modern).
- `luacheck.py` (if present alongside the rig) does syntax-only parses.
