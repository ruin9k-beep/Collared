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
        wtTerms = { object = "totems", tired = "strain" },
        wtRates = { light = 9, medium = 33, heavy = 66, massive = 99, recover = 12 },
        wtFrozen = false, tired = 0,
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

T("Holding:Terms: bond words override defaults", function()
    local bond = makeBond("t-terms", "master")
    local w = ns.Holding:Terms(bond)
    assert_eq(w.object, "totems", "object")
    assert_eq(w.tired, "strain", "tired")
    assert_eq(w.hold, ns.Holding.DEF_TERMS.hold, "unset word falls back")
    -- and with no bond, pure defaults:
    assert_eq(ns.Holding:Terms(nil).object, "weight", "default object")
end)

T("Holding: master-set rates win and clamp", function()
    local bond = makeBond("t-rates", "master")
    assert_eq(ns.Holding:Rate("light", bond), 9, "light rate")
    assert_eq(ns.Holding:Recover(bond), 12, "recover rate")
    bond.wtRates = { light = 500, recover = -5 }
    assert_eq(ns.Holding:Rate("light", bond), 100, "clamped high")
    assert_eq(ns.Holding:Recover(bond), 0, "clamped low")
end)

T("Holding:Frozen reflects the master's flag", function()
    local bond = makeBond("t-frozen", "master")
    assert_true(not ns.Holding:Frozen(bond), "unfrozen")
    bond.wtFrozen = true
    assert_true(ns.Holding:Frozen(bond), "frozen")
end)

T("emote line carries the bond's custom words", function()
    local bond = makeBond("t-emote", "master")
    MOCK.Now(1000)  -- clear the 0.8s anti-spam window
    MOCK.ClearSent()
    local line = ns.Emotes:SendText(bond, "{master} makes {slave} hold the {object}.")
    assert_true(line, "a line was produced")
    assert_true(line:find("totems", 1, true), "custom word 'totems' in line, got: " .. tostring(line))
    assert_true(not line:find("weight", 1, true), "default word gone")
end)

T("emote anti-spam: same bond+id twice in 0.8s sends once", function()
    local bond = makeBond("t-spam", "master")
    MOCK.Now(2000)
    MOCK.ClearSent()
    local a = ns.Emotes:SendText(bond, "{master} holds {slave}'s {object}.", nil, "spamtest")
    local b = ns.Emotes:SendText(bond, "{master} holds {slave}'s {object}.", nil, "spamtest")
    assert_true(a, "first send")
    assert_eq(b, false, "second send suppressed")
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

print(string.rep("-", 46))
if MOCK.failures and MOCK.failures > 0 then
    print(MOCK.failures .. " TEST(S) FAILED")
else
    print("ALL TESTS PASSED")
end
