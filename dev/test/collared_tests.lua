-- collared_tests.lua - regression tests run inside the mocked WoW API.
-- Each test asserts on Collared's real logic; failures print and are counted.

local ns = Collared
local function T(name, fn)
    local ok, err = pcall(fn)
    MOCK.Report(name, ok, err)
end
local function assert_eq(a, b, what)
    if a ~= b then error((what or "value") .. ": expected [" .. tostring(b) .. "] got [" .. tostring(a) .. "]", 2) end
end
local function assert_true(v, what) if not v then error(what or "expected truthy", 2) end end

-- A bond in test shape: master owns it, both sides named, custom words set.
local function makeBond(id, role)
    local bond = {
        id = id, role = role, status = "active", version = 1,
        master = "Testmaster", slave = "Testslave",
        partner = (role == "master") and "Testslave" or "Testmaster",
        titles = { master = "Master", slave = "Slave" },
        tag = "ring", partnerAddr = "Testslave-Testrealm",
        wtnames = { weight = "totem", tiredness = "strain" },
        wtcfg = ns.Weights.CleanCfg({ sizes = { light = { rate = 9 } }, fadeRate = 12 }),
        wtFrozen = false,
    }
    ns.db.bonds[id] = bond
    return bond
end

---------------------------------------------------------------------------
T("namespace and version", function()
    assert_true(ns, "Collared global")
    assert_true(ns.VERSION and ns.VERSION ~= "", "VERSION")
    assert_eq(ns.PROTOCOL, 1, "PROTOCOL")
end)

T("boot: ADDON_LOADED builds the db", function()
    MOCK.Fire("ADDON_LOADED", "Collared")
    assert_true(ns.db, "ns.db")
    assert_true(type(ns.db.bonds) == "table", "bonds table")
    assert_true(type(ns.db.options) == "table", "options table")
    MOCK.Fire("PLAYER_LOGIN")
end)

T("slash command opens Collared without error", function()
    assert_true(SlashCmdList.COLLARED, "SlashCmdList.COLLARED registered")
    SlashCmdList.COLLARED("")
end)

T("Tokens:Render substitutes names, titles and tag", function()
    local line = ns.Tokens:Render("{master} made {slave} wear the {tag}.", {
        master = "Testmaster", slave = "Testslave",
        partner = (role == "master") and "Testslave" or "Testmaster", tag = "ring",
    })
    assert_true(line:find("Testmaster", 1, true), "master name in line")
    assert_true(line:find("Testslave", 1, true), "slave name in line")
    assert_true(line:find("ring", 1, true), "tag in line")
end)

T("Weights:Names: bond words override defaults", function()
    local bond = makeBond("t-terms", "master")
    local n = ns.Weights:Names(bond)
    assert_eq(n.weight, "totem", "weight")
    assert_eq(n.tiredness, "strain", "tiredness")
    assert_eq(n.hold, ns.Weights.NAMES.hold, "unset word falls back")
    assert_eq(n.lightFlavor, "a light totem", "words inside words")
    -- and with no bond, pure defaults:
    assert_eq(ns.Weights:Names(nil).weight, "weight", "default weight")
end)

T("Weights: master-set rates win and clamp", function()
    local bond = makeBond("t-rates", "master")
    assert_eq(ns.Weights:Cfg(bond).sizes.light.rate, 9, "light rate")
    assert_eq(ns.Weights:Cfg(bond).fadeRate, 12, "fade rate")
    bond.wtcfg = { sizes = { light = { rate = 500 } }, fadeRate = -5 }
    local lim = ns.Weights.LIMITS
    assert_eq(ns.Weights:Cfg(bond).sizes.light.rate, lim.rate[2], "clamped high")
    assert_eq(ns.Weights:Cfg(bond).fadeRate, lim.fadeRate[1], "clamped low")
end)

T("Weights: frozen tiredness stands still, and thaws from where it stood", function()
    local bond = makeBond("t-frozen", "master")
    local W = ns.Weights
    MOCK.Now(100)
    local s = { tired = 60, at = 100 }
    assert_true(not W:Frozen(bond), "unfrozen")
    MOCK.Now(100 + W:Cfg(bond).fadeAfter + 1)
    assert_eq(W:Now(s, bond), 48, "fades")
    bond.wtFrozen = true
    assert_true(W:Frozen(bond), "frozen")
    assert_eq(W:Now(s, bond), 48, "freezing keeps what had faded")
    MOCK.Now(500)
    assert_eq(W:Now(s, bond), 48, "stands still")
    bond.wtFrozen = false
    assert_eq(W:Now(s, bond), 48, "unfreezing doesn't fade the frozen time")
    MOCK.Now(500 + W:Cfg(bond).fadeAfter + 1)
    assert_eq(W:Now(s, bond), 36, "fades again")
end)

T("Bonds: an open offer is listed, and can be taken back", function()
    local bond = makeBond("t-offer", "master")
    bond.status = "offered"
    local function listed()
        for _, b in ipairs(ns.Bonds:Offers()) do if b.id == "t-offer" then return true end end
        return false
    end
    assert_true(listed(), "offer listed")
    ns.Bonds:CancelOffer(bond)
    assert_true(not listed(), "offer gone")
    assert_eq(ns.db.bonds["t-offer"], nil, "bond gone")
end)

T("Obey on 1.12 doesn't read ActionButtonUseKeyDown", function()
    if not ns.IS112 then return end
    local real, ran = GetCVar, false
    GetCVar = function(name) error("Couldn't find CVar named '" .. tostring(name) .. "'") end
    local queue = ns.Obey.queue
    ns.Obey.queue = { { kind = "trade", bond = makeBond("t-obey", "slave"), at = GetTime(), label = "t",
        run = function() ran = true end } }
    this, arg1 = ns.Obey.button, "LeftButton"
    local ok, err = pcall(ns.Obey.button._scripts.OnClick)   -- (the client's own handler: PreClick, OnClick, PostClick)
    GetCVar, ns.Obey.queue = real, queue
    assert_true(ok, err)
    assert_true(ran, "the press ran what was waiting")
end)

T("emote line carries the bond's custom words", function()
    local bond = makeBond("t-emote", "master")
    MOCK.Now(1000)  -- clear the 0.8s anti-spam window
    MOCK.ClearSent()
    local line = ns.Emotes:SendText(bond, "{master} makes {slave} hold the {weight}.")
    assert_true(line, "a line was produced")
    assert_true(line:find("totem", 1, true), "custom word 'totem' in line, got: " .. tostring(line))
    assert_true(not line:find("weight", 1, true), "default word gone")
end)

T("emote anti-spam: same bond+id twice in 0.8s sends once", function()
    local bond = makeBond("t-spam", "master")
    MOCK.Now(2000)
    MOCK.ClearSent()
    local a = ns.Emotes:SendText(bond, "{master} holds {slave}'s {weight}.", nil, "spamtest")
    local b = ns.Emotes:SendText(bond, "{master} holds {slave}'s {weight}.", nil, "spamtest")
    assert_true(a, "first send")
    assert_eq(b, false, "second send suppressed")
end)

T("/ce fills in tokens", function()
    local bonds, pick, units, spread = ns.db.bonds, ns.db.options.controlBarSlave, MOCK.units.target, ns.Emotes.Spread
    local line
    ns.Emotes.Spread = function(_, msg) line = msg.line end
    local now = 5000
    local function ce(text) now = now + 5; MOCK.Now(now); line = nil; SlashCmdList.COLLAREDEMOTE(text); return line end
    local ok, err = pcall(function()
        ns.db.bonds = {}
        MOCK.units.target = nil
        assert_eq(ce("sighs... and waits."), "@[Tester] sighs... and waits.", "no tokens: as typed")
        assert_eq(ce("looks for {slave}, {nosuch}."), "@[Tester] looks for @[someone], {nosuch}.", "no bond")
        local m = makeBond("t-ce-m", "slave")
        assert_eq(ce("kneels at {Master}'s feet, {slavetitle}."), "@[Tester] kneels at @[Testmaster]'s feet, Slave.", "my master")
        makeBond("t-ce-s", "master")
        assert_eq(ce("hands {slave} the {weight}."), "@[Tester] hands @[Testslave] the totem.", "control bar's slave first")
        MOCK.units.target = { name = "Testmaster", guid = "g-ce-m" }
        assert_eq(ce("kneels to {master}."), "@[Tester] kneels to @[Testmaster].", "targeted partner wins")
        MOCK.units.target = { name = "Stranger", guid = "g-ce-x" }
        assert_eq(ce("shows {slave} to {other}."), "@[Tester] shows @[Testslave] to @[Stranger].", "other is my target")
    end)
    ns.db.bonds, ns.db.options.controlBarSlave, MOCK.units.target, ns.Emotes.Spread = bonds, pick, units, spread
    assert_true(ok, err)
end)

T("Bonds:Master/Slave resolve from the bond regardless of role", function()
    local asMaster = makeBond("t-rolem", "master")
    local asSlave  = makeBond("t-roles", "slave")
    -- role decides whose side of the bond this character is on; the other
    -- side is always bond.partner.
    assert_eq(ns.Bonds:Master(asMaster), "Tester", "master is me when I wear the master role")
    assert_eq(ns.Bonds:Slave(asMaster), "Testslave", "partner is the slave")
    assert_eq(ns.Bonds:Master(asSlave), "Testmaster", "partner is the master")
    assert_eq(ns.Bonds:Slave(asSlave), "Tester", "slave is me when I wear the collar")
end)

T("Net dispatch: an unknown op does not explode", function()
    local ok = pcall(function() ns.Net:Dispatch("NOSUCHOP|1|2|3", "Somebody", "w") end)
    assert_true(ok, "Dispatch survived unknown op")
end)

---------------------------------------------------------------------------
-- Party and raid only
---------------------------------------------------------------------------
-- Runs fn with these players as my party, then puts everything back.
local function withParty(names, fn)
    local units, dir, bonds, inGroup, members = MOCK.units, ns.Net.dir, ns.db.bonds, IsInGroup, GetNumPartyMembers
    local function set(list)
        MOCK.units = { player = units.player }
        for i, n in ipairs(list) do MOCK.units["party" .. i] = { name = n, guid = "g-" .. n } end
        IsInGroup = function() return list[1] ~= nil end
        GetNumPartyMembers = function() return #list end
    end
    ns.Net.dir, ns.db.bonds = {}, {}
    set(names)
    local ok, err = pcall(fn, set)
    MOCK.units, ns.Net.dir, ns.db.bonds, IsInGroup, GetNumPartyMembers = units, dir, bonds, inGroup, members
    assert_true(ok, err)
end
-- What went out through ns.AddonSend while fn ran.
local function sentBy(fn)
    local out, real = {}, ns.AddonSend
    ns.AddonSend = function(_, text, chatType, target) table.insert(out, { text = text, type = chatType, target = target }) return true end
    MOCK.Now(MOCK.clock + 100)
    local ok, err = pcall(fn)
    ns.AddonSend = real
    assert_true(ok, err)
    return out
end
local function hear(sender, chatType, msg)
    ns.Net:Receive("Collared", "!" .. ns.Net.Escape(ns.Serialize(msg)), chatType, sender)
end

T("group only: sends to the party, and to nobody when alone", function()
    withParty({ "Friend" }, function(set)
        local out = sentBy(function() ns.Net:Beacon(); ns.Net:Whisper("Friend", { op = "X" }); ns.Net:Whisper("Outsider", { op = "X" }) end)
        assert_true(#out >= 2, "messages")   -- (1.12 sends the beacon in two pieces)
        assert_eq(out[1].type, "PARTY", "beacon")
        assert_eq(out[#out].target, "Friend", "whisper")
        for _, m in ipairs(out) do assert_true(m.target ~= "Outsider", "nothing to an outsider") end
        set({})
        out = sentBy(function() ns.Net:Beacon(); ns.Net:Whisper("Friend", { op = "X" }); ns.Emotes:Custom("waves.") end)
        assert_eq(#out, 0, "messages when alone")
    end)
end)

T("group only: hears the group, not outsiders or the old channel", function()
    withParty({ "Friend" }, function()
        hear("Friend", "PARTY", { op = "B", guid = "g-Friend" })
        hear("Outsider", "WHISPER", { op = "B", guid = "g-Outsider" })
        hear("Outsider", "CHANNEL", { op = "B", guid = "g-Outsider" })
        assert_true(ns.Net:Online("Friend"), "Friend is online")
        assert_eq(ns.Net:Seen("Outsider"), nil, "Outsider")
        assert_eq(ns.Net:Others()[1].key, "Friend", "offer list")
        -- (the arrival is what's checked: the modern mock runs the offer's timeout at once)
        local got = {}
        ns:Listen("OFFER_RECEIVED", function(id) if id then got[id] = true end end)
        hear("Outsider", "WHISPER", { op = "OF", id = "t-out", s = {} })
        hear("Friend", "WHISPER", { op = "OF", id = "t-in", s = {} })
        assert_eq(got["t-out"], nil, "outsider's offer")
        assert_true(got["t-in"], "friend's offer")
        ns.Bonds.pending["t-in"] = nil
    end)
end)

T("group only: leaving the group ends offers and keeps the bond", function()
    withParty({ "Testslave" }, function(set)
        hear("Testslave", "PARTY", { op = "B", guid = "g-Testslave" })
        local bond = makeBond("t-grp", "master")
        local offer = makeBond("t-grp-offer", "master")
        offer.status = "offered"
        bond.synced = GetTime()
        assert_true(ns.Control:Command(bond, "Kneel"), "command in the group")
        set({})
        MOCK.Fire(ns.GroupRosterEvents()[1])
        MOCK.Now(MOCK.clock + 5)
        MOCK.Advance(0.01)
        assert_eq(ns.Net:Seen("Testslave"), nil, "forgotten")
        assert_eq(ns.db.bonds["t-grp-offer"], nil, "open offer")
        assert_true(ns.db.bonds["t-grp"], "bond kept")
        assert_eq(bond.synced, nil, "compared again on return")
        local ok, why = ns.Control:Command(bond, "Kneel")
        assert_eq(ok, false, "command out of the group")
        assert_eq(why, "they're not in your party or raid", "why")
        assert_eq(ns.Leash:PauseReason(bond), "not in your group", "leash")
        set({ "Testslave" })
        MOCK.Now(MOCK.clock + 200)
        local out = sentBy(function() hear("Testslave", "PARTY", { op = "B", guid = "g-Testslave" }) end)
        assert_true(out[1] and out[1].text:find("SY", 1, true), "checks in on return")
    end)
end)

T("group only: emote range counts when positions are known", function()
    withParty({ "Friend", "Testmaster" }, function()
        local real = ns.Net.MyPosition
        ns.Net.MyPosition = function() return "z1", 0, 0 end
        local E = ns.Emotes
        local near, far = { map = "z1", x = 10, y = 0, r = 60 }, { map = "z1", x = 500, y = 0, r = 60 }
        local a, b, c, d = E:ShouldShow(near, "Friend"), E:ShouldShow(far, "Friend"), E:ShouldShow({}, "Friend"), E:ShouldShow({ map = "z2" }, "Friend")
        makeBond("t-rng", "slave")
        local e = E:ShouldShow(far, "Testmaster")
        ns.Net.MyPosition = real
        assert_eq(a, true, "near"); assert_eq(b, false, "far"); assert_eq(c, true, "unknown"); assert_eq(d, false, "other zone")
        assert_eq(e, true, "a partner, far")
    end)
end)

T("the old CollaredNet channel is left at login", function()
    local left
    GetChannelName = function(n) return n == "CollaredNet" and not left and 5 or 0 end
    LeaveChannelByName = function(n) left = n end
    ns:Fire("LOGIN")
    MOCK.Now(MOCK.clock + 20)
    MOCK.Advance(0.01)
    GetChannelName, LeaveChannelByName = nil, nil
    assert_eq(left, "CollaredNet", "left")
end)

---------------------------------------------------------------------------
-- Walk / run and buff orders
---------------------------------------------------------------------------
-- What the slave's side sent back while fn ran, by op.
local function replies(fn)
    local out, real = {}, ns.Bonds.Send
    ns.Bonds.Send = function(_, _, msg) out[msg.op] = msg end
    local ok, err = pcall(fn, out)
    ns.Bonds.Send = real
    assert_true(ok, err)
end
local function tick(n)
    for _ = 1, n or 1 do MOCK.Now(MOCK.clock + 0.25); ns.Orders:CheckPace() end
end

T("orders: the master's order reaches the bond, and clean settings keep it", function()
    withParty({ "Testslave" }, function()
        hear("Testslave", "PARTY", { op = "B", guid = "g-Testslave" })
        local bond = makeBond("t-pace-m", "master")
        MOCK.Now(MOCK.clock + 10)
        assert_true(ns.Orders:Pace(bond, "walk"), "ordered")
        local first = bond.pace.at
        assert_true(ns.Orders:Pace(bond, "run"), "ordered again")
        assert_eq(bond.pace.mode, "run", "mode")
        assert_true(bond.pace.at > first, "a new order, even in the same second")
        local clean = ns.Bonds.CleanSettings({ pace = bond.pace, orcfg = { grace = 9999 } })
        assert_eq(clean.pace.mode, "run", "kept"); assert_eq(clean.orcfg.grace, 600, "grace")
        assert_eq(ns.Bonds.CleanSettings({ pace = { mode = "crawl", at = 1 } }).pace, nil, "unknown pace")
        MOCK.Now(MOCK.clock + 10)
        ns.MasterActions.CommandMenu(UIParent, bond)
        ns.MasterActions.BuffMenu(UIParent, bond)
        hear("Testslave", "WHISPER", { op = "BL", id = bond.id, b = { "Thorns" } })
        assert_eq(CollaredMenu and CollaredMenu.items[2].label or ns.Orders.buffs[bond.id][1], "Thorns", "buff list")
    end)
end)

T("orders: walk is obeyed, held, and freed", function()
    withParty({ "Testmaster" }, function()
        local bond = makeBond("t-pace", "slave")
        local realKey = GetBindingKey
        GetBindingKey = function(c) return c == "TOGGLERUN" and "NUMPADDIVIDE" or "F" end
        MOCK.speed = 0
        bond.pace = { mode = "walk", at = 5 }
        replies(function(out)
            tick()
            assert_true(out.PCR and out.PCR.wait, "waiting")
            assert_true(not MOCK.walking, "nothing forced")
            if ns.IS112 then
                -- no SuperWoW: the slave says it's done with Obey
                assert_eq(ns.Obey:Key(), "F", "Obey's key is its own"); assert_eq(MOCK.override.F, nil, "not rebound")
                assert_eq(ns.Orders:PaceKey(), "NUMPADDIVIDE", "the game's key")
                assert_true(string.find(ns.Obey:ClickTop().label, "NUMPADDIVIDE", 1, true), "key shown")
                tick(40); assert_true(not out.PCR.broke, "can't tell")
                ns.Obey:ClickTop().run(); table.remove(ns.Obey.queue, 1)
            else
                assert_eq(MOCK.override.F, "TOGGLERUN", "Obey's key switches pace")
                assert_eq(ns.Obey:ClickTop(), nil, "a click skips it")
                assert_eq(ns.Obey:Key(), "F", "key shown")
                MOCK.speed = 7
                tick(19); assert_true(not out.PCR.broke, "within grace")
                tick(3); assert_true(out.PCR.broke, "told after grace")
                MOCK.speed = 0
                ToggleRun()
            end
            tick()
            assert_true(out.PCR and out.PCR.ok, "obeyed")
            assert_eq(MOCK.override.F, nil, "key given back")
            assert_eq(ns.Obey:Top(), nil, "nothing waiting")
            -- they change it back
            if not ns.IS112 then ToggleRun(); tick(); assert_true(ns.Obey:Top(), "asked again") end
            -- a fight: left alone
            local real = UnitAffectingCombat
            UnitAffectingCombat = function() return true end
            tick(2)
            assert_true(not MOCK.walking and not ns.Obey:Top(), "combat")
            UnitAffectingCombat = real
            bond.pace = { mode = "free", at = 6 }
            tick(2)
            assert_true(not MOCK.walking and not ns.Obey:Top(), "free")
            bond.orcfg = { hold = false, grace = 5 }
            bond.pace, bond.paceDone = { mode = "walk", at = 7 }, 7
            tick(2)
            assert_true(not MOCK.walking and not ns.Obey:Top(), "done once obeyed")
        end)
        GetBindingKey = realKey
    end)
end)

T("orders: 1.12 with SuperWoW sees the order kept and broken", function()
    if not ns.IS112 then return end
    withParty({ "Testmaster" }, function()
        local bond = makeBond("t-pace2", "slave")
        local real, sw, x = UnitPosition, ns.EXT.superwow, 0
        ns.EXT.superwow = true
        UnitPosition = function() return x, 0, 0 end
        local function at(speed, n) for _ = 1, n do x = x + speed * 0.25; tick() end end
        replies(function(out)
            at(7, 4)
            bond.pace = { mode = "walk", at = 5 }
            at(7, 1)
            assert_true(out.PCR and out.PCR.wait, "waiting"); assert_eq(ns.Obey:ClickTop(), nil, "a click can't do it")
            at(2.5, 8)
            assert_true(out.PCR.ok, "obeyed"); assert_eq(ns.Obey:Top(), nil, "nothing waiting")
            at(7, 30)
            assert_true(out.PCR.broke, "told"); assert_true(ns.Obey:Top(), "asked again")
        end)
        UnitPosition, ns.EXT.superwow = real, sw
        bond.pace = { mode = "free", at = 6 }
        tick(2)
    end)
end)

T("1.12: the game's own movement functions are never replaced", function()
    if not ns.IS112 then return end
    assert_eq(Jump, MOCK.Jump, "Jump"); assert_eq(ToggleRun, MOCK.ToggleRun, "ToggleRun")
    ns.HookGlobal("Jump", function() end)
    assert_eq(Jump, MOCK.Jump, "Jump, asked for")
end)

T("1.12: SuperWoW's height shows a jump, not a slope or a ledge", function()
    if not ns.IS112 then return end
    local real, sw, z = UnitPosition, ns.EXT.superwow, 0
    ns.EXT.superwow = true
    UnitPosition = function() return 0, 0, z end
    local function count(height, seconds)
        for _ = 1, 10 do MOCK.Now(MOCK.clock + 0.1); z = height(0); ns.SawJump() end   -- standing still first
        local n, t0 = 0, MOCK.clock
        for i = 0, seconds * 10 do
            MOCK.Now(t0 + i / 10); z = height(i / 10)
            if ns.SawJump() then n = n + 1 end
        end
        return n
    end
    local function hop(t) t = math.mod and math.mod(t, 1.5) or t % 1.5; return math.max(0, 7.96 * t - 9.65 * t * t) end
    assert_eq(count(hop, 4.4), 3, "three jumps")
    assert_eq(count(function(t) return 3 * t end, 3), 0, "uphill")
    assert_eq(count(function(t) return 9 - 9.65 * t * t end, 2), 0, "off a ledge")
    assert_eq(count(function(t) return math.sin(t * 2) end, 6), 0, "bumps")
    UnitPosition, ns.EXT.superwow = real, sw
end)

T("orders: pace is read from the speed", function()
    if ns.IS112 then
        local real, sw, x = UnitPosition, ns.EXT.superwow, 0
        ns.EXT.superwow = true
        UnitPosition = function() return x, 0 end
        local function at(speed, n) local r; for _ = 1, n do MOCK.Now(MOCK.clock + 0.25); x = x + speed * 0.25; r = ns.SeenPace() end return r end
        assert_eq(at(2.5, 6), "walk", "walking"); assert_eq(at(7, 4), "run", "running")
        assert_eq(at(4.5, 4), "run", "backwards"); assert_eq(at(0, 6), nil, "still")
        UnitPosition, ns.EXT.superwow = real, sw
    else
        MOCK.speed = 2.5; assert_eq(ns.SeenPace(), "walk", "walking")
        MOCK.speed = 4.5; assert_eq(ns.SeenPace(), "run", "backwards")
        MOCK.speed = 0; assert_eq(ns.SeenPace(), nil, "still")
    end
end)

T("orders: dismissing one buff, all, and one that won't go", function()
    withParty({ "Testmaster" }, function()
        local bond = makeBond("t-buff", "slave")
        local function order(name, out)
            MOCK.Now(MOCK.clock + 5)
            out.BR = nil
            ns.Net:Dispatch(ns.Serialize({ op = "BX", id = bond.id, n = name, v = 1 }), "Testmaster", "WHISPER")
            MOCK.Now(MOCK.clock + 2); MOCK.Advance(0.01)
            return out.BR
        end
        replies(function(out)
            MOCK.buffs, MOCK.sticky = { "Thorns", "Arcane Intellect", "Blessing" }, {}
            local r = order("Arcane Intellect", out)
            assert_eq(table.concat(r.done, ","), "Arcane Intellect", "one"); assert_eq(#MOCK.buffs, 2, "others stay")
            MOCK.sticky.Blessing = true
            r = order(nil, out)
            assert_eq(table.concat(r.done, ","), "Thorns", "all"); assert_eq(r.left[1].n, "Blessing", "stayed")
            local top = ns.Obey:Top()
            if ns.IS112 then assert_eq(top, nil, "nothing for Obey")
            else
                assert_eq(ns.Obey.button:GetAttribute("macrotext"), "/cancelaura Blessing", "macro")
                local b = ns.Obey.button
                b._scripts.PreClick(b, "LeftButton", false)
                assert_eq(b:GetAttribute("type"), "macro", "the press runs it")
                b._scripts.PostClick(b, "LeftButton", false)
                assert_eq(ns.Obey:Top(), nil, "used up")
            end
            local real = UnitAffectingCombat
            UnitAffectingCombat = function() return true end
            assert_eq(order(nil, out), nil, "not in combat")
            UnitAffectingCombat = real
            assert_eq(out.NO.why, "in combat", "why")
            MOCK.buffs, MOCK.sticky = {}, {}
        end)
    end)
end)

T("orders: their words are tokens, and none hides another game's", function()
    local bond = makeBond("t-words", "slave")
    bond.ornames = { walk = "Stroll" }
    bond.pace = { mode = "walk", at = 1 }
    assert_eq(ns.Orders:Say(bond, "pacebanner"), "Testmaster orders you to stroll", "banner")
    for k in pairs(ns.Orders.TOKEN) do
        for _, g in ipairs({ ns.Weights, ns.Spank, ns.Rules }) do assert_true(not g.TOKEN[k], "clash: " .. k) end
    end
    local listed = {}
    for _, row in ipairs(ns.Orders.NAME_ROWS) do for j = 2, 6 do if row[j] then listed[row[j]] = true end end end
    for k in pairs(ns.Orders.NAMES) do assert_true(listed[k], "not in Options > Words: " .. k) end
end)

-- A frame by name, and the open menu's lines.
local function named(n) for _, f in ipairs(MOCK.frames) do if f._name == n then return f end end end
local function menuLines()
    local t = {}
    for _, i in ipairs(named("CollaredMenu").items) do t[#t + 1] = i.label end
    return table.concat(t, "/")
end
local function shows(text)
    for _, f in ipairs(MOCK.frames) do
        if f._kind == "FontString" and type(f._text) == "string" and f._text:find(text, 1, true) then return true end
    end
    return false
end
-- (the mock's C_Timer runs at once: these tests use Collared's own timers)
local realTimer = ns.USE_C_TIMER
ns.USE_C_TIMER = false
local function run(seconds) for _ = 1, seconds * 4 do MOCK.Advance(0.25) end end

T("orders: a one-time order says so, and is over once obeyed", function()
    withParty({ "Testmaster" }, function()
        local bond = makeBond("t-once", "slave")
        bond.orcfg = { hold = false, grace = 5 }
        bond.pace = { mode = "walk", at = 5 }
        assert_eq(ns.Orders:InForce(bond), "walk", "in force")
        assert_true(ns.Orders:PaceNote(bond, "walk"):find("afterwards", 1, true), "note")
        bond.paceDone = 5
        assert_eq(ns.Orders:InForce(bond), nil, "over")
        bond.orcfg.hold = true
        assert_true(ns.Orders:PaceNote(bond, "walk"):find("until", 1, true), "standing note")
        ns.db.bonds["t-once"] = nil
    end)
end)

T("orders: the master sees a pace order broken and kept, and favor follows", function()
    withParty({ "Testslave" }, function()
        hear("Testslave", "PARTY", { op = "B", guid = "g-Testslave" })
        local bond = makeBond("t-state", "master")
        bond.log = {}
        bond.rules = ns.Rules:New(); bond.rules.on = true; bond.favor = 0
        run(3)
        assert_true(ns.Orders:Pace(bond, "walk"), "ordered")
        assert_eq(ns.Orders:PaceState(bond), "wait", "waiting")
        local cfg = ns.Rules:Cfg(bond)
        hear("Testslave", "WHISPER", { op = "PCR", id = bond.id, mode = "walk", ok = true })
        assert_eq(ns.Orders:PaceState(bond), "ok", "obeyed"); assert_eq(bond.favor, cfg.obey, "earned")
        hear("Testslave", "WHISPER", { op = "PCR", id = bond.id, mode = "walk", broke = true })
        assert_eq(ns.Orders:PaceState(bond), "broke", "broken"); assert_eq(bond.favor, cfg.obey - cfg.pace, "lost")
        ns.MainWindow:Select(bond.id)
        assert_true(shows("Walk - not obeying"), "main window")
        hear("Testslave", "WHISPER", { op = "PCR", id = bond.id, mode = "walk", back = true })
        assert_eq(ns.Orders:PaceState(bond), "ok", "again"); assert_eq(bond.favor, cfg.obey - cfg.pace, "not earned twice")
        -- buffs earn once nothing waits
        bond.favor = 0
        hear("Testslave", "WHISPER", { op = "BR", id = bond.id, done = { "A" }, left = { { n = "B", why = ns.Orders.WAITING } }, b = { "B" } })
        assert_eq(bond.favor, 0, "still waiting")
        hear("Testslave", "WHISPER", { op = "BR", id = bond.id, done = { "B" }, left = {}, b = {} })
        assert_eq(bond.favor, cfg.obey, "buffs earned")
        -- the Buffs menu
        run(3)
        ns.MasterActions.BuffMenu(UIParent, bond)
        assert_true(menuLines():find("Asking", 1, true) and not menuLines():find("Dismiss", 1, true), "asking")
        hear("Testslave", "WHISPER", { op = "BL", id = bond.id, b = {} })
        assert_true(menuLines():find("no buffs", 1, true), "none")
        run(3); ns.MasterActions.BuffMenu(UIParent, bond)
        hear("Testslave", "WHISPER", { op = "NO", id = bond.id, what = "buffs", why = "in combat" })
        assert_true(menuLines():find("in combat", 1, true), "refused")
        run(3); ns.MasterActions.BuffMenu(UIParent, bond); run(8)
        assert_true(menuLines():find("answer", 1, true), "no answer")
        ns.db.bonds["t-state"] = nil
    end)
end)

T("control bar: two rows, more when the screen is narrow", function()
    makeBond("t-bar", "master")
    ns.ControlBar:Refresh()
    local bar = named("CollaredControlBar")
    assert_eq(bar:GetHeight(), 64, "two rows")
    assert_true(bar:GetWidth() < 700, "narrow: " .. bar:GetWidth())
    -- the name button fills the first row out to the width of the second
    local first, second = 22, 22
    for _, k in ipairs({ "who", "tug", "leash", "command", "message", "settings", "main" }) do first = first + bar.buttons[k]:GetWidth() + 4 end
    for _, k in ipairs({ "emote", "gag", "strip", "buffs", "spank", "weights", "rules", "inspect", "take" }) do second = second + bar.buttons[k]:GetWidth() + 4 end
    assert_eq(first, second, "rows line up")
    assert_eq(bar:GetWidth(), second, "bar fits the rows")
    UIParent:SetWidth(500); ns.ControlBar:Refresh(); UIParent:SetWidth(0)
    assert_true(bar:GetHeight() > 64 and bar:GetWidth() <= 500, "wrapped")
    ns.ControlBar:Refresh()
    assert_eq(bar:GetHeight(), 64, "back to two rows")
    ns.db.bonds["t-bar"] = nil
end)

T("orders: slave side of a broken order, clicks and buffs left waiting", function()
    withParty({ "Testmaster" }, function()
        hear("Testmaster", "PARTY", { op = "B", guid = "g-Testmaster" })
        for id in pairs(ns.db.bonds) do ns.db.bonds[id] = nil end
        local bond = makeBond("t-slave", "slave")
        bond.log = {}
        local realKey, realEmote, said = GetBindingKey, ns.Emotes.Send, {}
        GetBindingKey = function(c) return c == "TOGGLERUN" and "NUMPADDIVIDE" or "F" end
        ns.Emotes.Send = function(_, _, id, x) said[id] = x or {} end
        MOCK.walking = false; MOCK.speed = 0
        if not ns.IS112 then
            replies(function(out)
                bond.pace = { mode = "walk", at = 50 }
                run(3)
                assert_eq(ns.Obey:Top() and ns.Obey:Top().kind, "pace", "waiting")
                assert_eq(ns.Obey.button:GetAttribute("type"), nil, "a click doesn't follow")
                MOCK.speed = 7; run(7)
                assert_true(out.PCR.broke, "broken"); assert_eq(ns.Orders:PaceState(bond), "broke", "state")
                assert_true(ns.HUD.paceBadge:IsShown(), "badge")
                MOCK.speed = 2.5; run(1)
                assert_true(out.PCR.ok, "obeyed")
                MOCK.speed = 7; run(7); assert_true(out.PCR.broke, "broken again")
                MOCK.speed = 2.5; run(1); assert_true(out.PCR.back and not out.PCR.ok, "back")
                bond.pace = nil; MOCK.speed = 0; run(3)
            end)
        end
        replies(function(out)
            MOCK.buffs, MOCK.sticky = { "A", "B", "C", "D", "Sticky" }, { Sticky = true }
            local function order() ns.Net:Dispatch(ns.Serialize({ op = "BX", id = bond.id, v = 1 }), "Testmaster", "WHISPER"); run(2) end
            order()
            assert_eq(said.buffdrop.buff, "several enchantments", "not every one")
            if ns.IS112 then return end
            order()
            local n = 0
            for _, q in ipairs(ns.Obey.queue) do if q.kind == "buffs" then n = n + 1 end end
            assert_eq(n, 1, "one waits, not two")
            assert_eq(ns.Obey.button:GetAttribute("macrotext"), "/cancelaura Sticky", "asked once")
            out.BR = nil; run(125)
            assert_eq(ns.Obey:Top(), nil, "expired")
            assert_eq(out.BR.left[1].why, "Obey wasn't pressed in time", "the master is told")
        end)
        GetBindingKey, ns.Emotes.Send = realKey, realEmote
        MOCK.buffs, MOCK.sticky = {}, {}
        ns.db.bonds["t-slave"] = nil
    end)
end)

ns.USE_C_TIMER = realTimer

T("orders: windows and test mode", function()
    local printed = #MOCK.chat
    ns.Options:Toggle(); ns.TokensWindow:Toggle()
    ns.TestMode:Toggle()
    local pet = ns.db.bonds.testpet
    MOCK.Now(MOCK.clock + 10)
    assert_true(ns.Orders:Pace(pet, "walk"), "pace")
    MOCK.Now(MOCK.clock + 10); assert_true(ns.Orders:Dismiss(pet), "dismiss")
    for _ = 1, 4 do MOCK.Now(MOCK.clock + 1); MOCK.Advance(0.01) end
    assert_eq(#ns.Orders.buffs.testpet, 0, "pet's buffs gone")
    ns.MainWindow:Select("testpet"); ns.MainWindow:Select("testmistress")
    ns.TestMode:Toggle()
    for i = printed + 1, #MOCK.chat do assert_true(not MOCK.chat[i]:find("error in", 1, true), MOCK.chat[i]) end
end)

T("mutual: their words are tokens, and none hides another game's", function()
    local M = ns.Mutual
    local listed = {}
    for _, row in ipairs(M.NAME_ROWS) do for j = 2, 6 do if row[j] then listed[row[j]] = true end end end
    for k in pairs(M.NAMES) do
        assert_true(listed[k], "not in Options > Words: " .. k)
        for _, g in ipairs({ ns.Weights, ns.Spank, ns.Rules, ns.Orders }) do assert_true(not g.TOKEN[k], "clash: " .. k) end
    end
    ns.db.options.mutual.names.mutual = "switch bond"
    assert_eq(M:Text("mutualstart", "Testslave"), "You and Testslave now have a switch bond.", "my word")
    assert_eq(ns.Tokens:Render("{mutual}", ns.Tokens:Context(nil)), "switch bond", "token")
    ns.db.options.mutual.names.mutual = nil
    assert_true(not M:Text("mutualask", "Testslave"):find("{", 1, true), "every token filled in")
    assert_eq(ns.Tokens:Render("{otherhis} {otheris}", { otherPr = ns.Tokens.PRESETS.she }), "her is", "other's pronouns")
end)

T("messages: words are tokens, saved ones, refusals and the window", function()
    local P = ns.Popups
    for k in pairs(P.TOKEN) do
        for _, g in ipairs({ ns.Weights, ns.Spank, ns.Rules, ns.Orders, ns.Mutual }) do assert_true(not g.TOKEN[k], "clash: " .. k) end
    end
    local listed = {}
    for _, row in ipairs(P.NAME_ROWS) do listed[row[2]] = true end
    for k in pairs(P.NAMES) do assert_true(listed[k], "not in Options > Words: " .. k) end
    assert_eq(P.CleanCfg({ show = 0, wait = 9999 }).show, 1, "show"); assert_eq(P.CleanCfg({ wait = 9999 }).wait, 600, "wait")
    assert_true(P:Save("Heel", "Come to heel.", false), "saved"); assert_true(P:Save("heel", "Heel, {slave}.", false), "saved over")
    assert_eq(#P:Saved(), 1, "one"); assert_true(not P:Save("", " ", true), "empty")
    withParty({ "Testslave" }, function()
        hear("Testslave", "PARTY", { op = "B", guid = "g-Testslave" })
        for id in pairs(ns.db.bonds) do ns.db.bonds[id] = nil end
        local bond = makeBond("t-msg", "master")
        bond.log = {}
        bond.rules = ns.Rules:New(); bond.rules.on = true; bond.favor = 0
        replies(function(out)
            MOCK.Now(MOCK.clock + 10)
            assert_true(P:Slash("HEEL", true), "by name")
            assert_eq(out.PUP.text, "Heel, @[Testslave].", "text"); assert_eq(out.PUP.label, nil, "saved without Obey")
            MOCK.Now(MOCK.clock + 10)
            assert_true(P:Slash("Kneel.", true), "by text"); assert_true(out.PUP.hint and out.PUP.wait == 60, "asks")
            local n = out.PUP.n
            if not ns.USE_C_TIMER or not C_Timer then
                hear("Testslave", "WHISPER", { op = "PUR", id = bond.id, n = n, ok = true })
                assert_eq(bond.favor, ns.Rules:Cfg(bond).obey, "favor")
                hear("Testslave", "WHISPER", { op = "PUR", id = bond.id, n = n, ok = true })
                assert_eq(bond.favor, ns.Rules:Cfg(bond).obey, "counted once")
            end
            ns.Bonds.peerVersion.Testslave = "0.8.2"
            assert_true(not P:Send(bond, "Hi", true), "too old")
            ns.Bonds.peerVersion.Testslave = nil
        end)
        ns.MasterActions.Message(bond)
        assert_true(shows("heel") and shows("Message - Testslave"), "window")
        ns.ControlBar:Refresh(); ns.MainWindow:Select(bond.id)
        ns.db.bonds["t-msg"] = nil
    end)
    P:Delete(P:Saved()[1]); assert_eq(#P:Saved(), 0, "deleted")
    -- a long one wraps
    ns.HUD:Banner(string.rep("word ", 50), "")
    ns.HUD:HideBanner(string.rep("word ", 50))
end)

T("mutual: test mode, windows and menus", function()
    local printed = #MOCK.chat
    local realTimer2, realPopup = ns.USE_C_TIMER, StaticPopup_Show
    ns.USE_C_TIMER = false
    local asked
    StaticPopup_Show = function(which, text, _, data) asked = data end
    local function run(n) for _ = 1, n do MOCK.Now(MOCK.clock + 1); for _, f in ipairs(MOCK.frames) do
        this, arg1 = f, 1
        if f._scripts.OnUpdate then pcall(f._scripts.OnUpdate, f, 1) end
    end end end
    local ok, err = pcall(function()
        ns.TestMode:Toggle(); run(2)
        for _, a in ipairs(ns.TestMode.ACTS.mistress) do if a[1] == "Ask for my collar too" then a[2]() end end
        run(2)
        assert_true(asked and asked.yes, "asked")
        asked.yes(); run(5)
        local worn = ns.db.bonds.testmistress
        local given = ns.Mutual:Pair(worn)
        assert_true(given, "a pair")
        ns.MainWindow:Select("testmistress")
        assert_eq(ns.MainWindow.Bond(), worn, "her collar")
        ns.MainWindow:Select(given.id)
        assert_eq(ns.MainWindow.Bond(), given, "mine")
        assert_true(ns.Control:Command(given, "Come"), "she can be ordered"); run(4)
        ns.Leash:SetClipped(given, true); run(2)
        -- from the form, with a collar in return
        ns.OfferComposer:Open("Test Pet")
        ns.Bonds:End(ns.db.bonds.testpet, true)
        ns.Bonds:Offer({ { key = "Test Pet", addr = "Test Pet" } }, ns.Bonds:NewSettings(), { mutual = true }); run(5)
        assert_eq(#ns.Mutual:List(), 2, "Test Pet's too")
        -- the popup
        ns.Net:Dispatch(ns.Serialize({ op = "OF", id = "t-mu", s = ns.Bonds:NewSettings(), others = {}, pr = ns.Tokens.PRESETS.she, mu = true }), "Test Mistress", "WHISPER")
        ns.OfferPopup:Show("t-mu")
        local popup
        for _, f in ipairs(MOCK.frames) do
            if f._name == "CollaredOfferPopup" then popup = f end
        end
        assert_true(popup.mutual:GetText():find("to her too", 1, true), "says what it does")
        assert_eq(popup.title:GetText(), "A mutual bond is offered", "title")
        ns.Bonds:DeclineOffer("t-mu")
        -- ending it: a menu, then a question
        ns.Mutual:EndMenu(UIParent, given, "?")
        local menu
        for _, f in ipairs(MOCK.frames) do if f._name == "CollaredMenu" then menu = f end end
        assert_eq(#menu.items, 2, "which side")
        menu.items[2].fn(); asked.fn()
        assert_true(not ns.db.bonds.testmistress and not ns.db.bonds[given.id], "both over")
        ns.WordsEditor:Create(UIParent):Refresh(); ns.TokensWindow:Toggle(); ns.TokensWindow:Toggle()
        ns.TestMode:Toggle()
    end)
    ns.USE_C_TIMER, StaticPopup_Show = realTimer2, realPopup
    if ns.TestMode:On() then ns.TestMode:Toggle() end
    assert_true(ok, err)
    for i = printed + 1, #MOCK.chat do assert_true(not MOCK.chat[i]:find("error in", 1, true), MOCK.chat[i]) end
end)

if MOCK.modern then T("Forever: what a gagged slave types goes out garbled", function()
    local function Type(text)
        local n = #MOCK.sent
        MOCK.ModernType(text)
        local m = MOCK.sent[n + 1]
        return m and m.text, m and m.type
    end
    local realTimer, kept = ns.USE_C_TIMER, ns.db.bonds
    ns.USE_C_TIMER, ns.db.bonds = false, {}
    local ok, err = pcall(function()
        -- a real master's bond
        local bond = makeBond("t-gag", "slave")
        bond.gag = { on = true, channels = { SAY = true, YELL = true }, style = "mmph" }
        assert_eq(Type("please let me go"), ns.Gag:Garble("please let me go", "mmph"), "say")
        local text, kind = Type("/y please let me go")
        assert_eq(text, ns.Gag:Garble("please let me go", "mmph"), "yell"); assert_eq(kind, "YELL", "channel")
        assert_eq(Type("/p hello there"), "hello there", "a channel that isn't gagged")
        assert_eq(Type("((brb))"), "((brb))", "out of character")
        bond.gag.style = "blocked"
        assert_eq(Type("hello there"), nil, "blocked")
        bond.gag.on = false
        assert_eq(Type("hello there"), "hello there", "ungagged")
        ns.db.bonds["t-gag"] = nil
        -- Test Mistress's button
        ns.TestMode:Toggle()
        local function run(t) for _ = 1, t * 10 do MOCK.Now(MOCK.clock + 0.1)
            for _, f in ipairs(MOCK.frames) do local s = f._scripts.OnUpdate; if s then pcall(s, f, 0.1) end end end end
        run(2)
        local function Press() for _, a in ipairs(ns.TestMode.ACTS.mistress) do if a[1] == "Gag / ungag me" then a[2]() end end run(2) end
        Press(); assert_true(Type("hello there") ~= "hello there", "gagged by Test Mistress")
        Press(); assert_eq(Type("hello there"), "hello there", "ungagged by her")
    end)
    if ns.TestMode:On() then ns.TestMode:Toggle() end
    ns.USE_C_TIMER, ns.db.bonds = realTimer, kept
    assert_true(ok, err)
end) end

print(string.rep("-", 46))
if MOCK.failures and MOCK.failures > 0 then
    print(MOCK.failures .. " TEST(S) FAILED")
else
    print("ALL TESTS PASSED")
end
