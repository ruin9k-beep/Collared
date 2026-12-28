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

print(string.rep("-", 46))
if MOCK.failures and MOCK.failures > 0 then
    print(MOCK.failures .. " TEST(S) FAILED")
else
    print("ALL TESTS PASSED")
end
