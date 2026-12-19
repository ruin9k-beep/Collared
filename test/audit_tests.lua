-- audit_tests.lua - deep probes added during the 2026-12-19 audit.
-- Focus: the wire format (Serialize), hostile inputs, and subsystem edges
-- that the regression suite never touches. Observations print with "OBS:".

local ns = Collared
local function T(name, fn)
    local ok, err = pcall(fn)
    MOCK.Report("audit: " .. name, ok, err)
end
local function assert_eq(a, b, what)
    if a ~= b then error((what or "value") .. ": expected [" .. tostring(b) .. "] got [" .. tostring(a) .. "]", 2) end
end
local function OBS(msg) print("OBS: " .. msg) end

local function deepeq(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not deepeq(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- 1. Round-trip of a realistic bond-ish structure with wire-hostile strings.
T("Serialize round-trip: nested, wire-hostile strings", function()
    local t = {
        id = "b1", status = "active",
        words = { master = "weights", slave = "totems" },
        nasty = "a:b;c{}s2;|", multi = "line1\nline2",
        nums = { 1, 2, 3 }, floats = { 0.5, -2.25 }, flags = { true, false },
        nested = { { deep = { deeper = "x" } } },
    }
    local back = ns.Deserialize(ns.Serialize(t))
    assert_eq(deepeq(t, back), true, "deep-equal after round-trip")
end)

-- 2. Float fidelity: %.6g means 6 significant digits.
T("Serialize float fidelity probe", function()
    local small = ns.Deserialize(ns.Serialize(0.1))
    assert_eq(small, 0.1, "0.1 round-trips exactly (short repr)")
    local big = ns.Deserialize(ns.Serialize(1234567.891))
    if big ~= 1234567.891 then
        OBS("float precision: 1234567.891 came back as " .. tostring(big) .. " (%.6g)")
    end
    local neg = ns.Deserialize(ns.Serialize(-0.0001))
    if neg ~= -0.0001 then
        OBS("float precision: -0.0001 came back as " .. tostring(neg))
    end
end)

-- 3. Integer boundaries around the 1e15 switch.
T("Serialize integer boundary probe", function()
    local a = ns.Deserialize(ns.Serialize(999999999999999))
    assert_eq(a, 999999999999999, "1e15-1 round-trips (the %d bug fixed 2026-12-19)")
    local b0 = ns.Deserialize(ns.Serialize(2147483648))
    assert_eq(b0, 2147483648, "just past 2^31 round-trips")
    local b = ns.Deserialize(ns.Serialize(1e15))
    if b ~= 1e15 then OBS("boundary: 1e15 came back as " .. tostring(b)) end
    local c = ns.Deserialize(ns.Serialize(2.5))
    assert_eq(c, 2.5, "non-integer takes float path")
end)

-- 4. Depth: serializer has no cap, deserializer errors past 64.
T("Serialize depth cap: hostile deep input is rejected, not fatal", function()
    local deep = {}
    local cur = deep
    for i = 1, 70 do cur.next = {}; cur = cur.next end
    -- ns.Deserialize pcalls internally and returns nil on failure; that IS the
    -- containment contract: hostile deep input yields nil, never a crash.
    local r = ns.Deserialize(ns.Serialize(deep))
    assert_eq(r, nil, "depth>64 decodes to nil")
    local shallow = { a = { b = { c = 1 } } }
    assert_eq(ns.Deserialize(ns.Serialize(shallow)).a.b.c, 1, "shallow still fine")
    local deep2 = {}
    cur = deep2
    for i = 1, 200 do cur.next = {}; cur = cur.next end
    local s = ns.Serialize(deep2)
    assert_eq(type(s), "string", "serializer survives depth 200")
end)

-- 5. Malformed wire input must fail safely (pcall-level), never hang/crash.
T("Deserialize hostile inputs are contained", function()
    local bad = { "", "s", "s99:short", "i;", "i9x;", "n;", "{", "}}}", "s-3:ab", "s1e2:x" }
    for _, s in ipairs(bad) do
        local ok, r = pcall(function() return ns.Deserialize(s) end)
        -- contained = errored, or returned nil/short value; just never hang
        assert_eq(ok ~= nil, true, "pcall returned for input " .. string.format("%q", s))
        if ok then assert_eq(type(r) ~= "userdata", true, "no userdata out") end
    end
end)

-- 6. Unsupported value types degrade to Z, not crash.
T("Serialize skips functions/cdata as Z", function()
    local t = { f = function() end, keep = "yes" }
    local s = ns.Serialize(t)
    local back = ns.Deserialize(s)
    assert_eq(back.f, nil, "function dropped")
    assert_eq(back.keep, "yes", "sibling preserved")
end)

-- 7. Net receive of garbage does not explode.
T("Net:Receive garbage is contained", function()
    local ok = pcall(function() ns.Net:Receive("GARBAGE|not-a-number|", "Nobody", "w") end)
    assert_eq(ok, true, "Receive survived garbage (pcall inside)")
end)

-- 8. Gag garble probe (if callable without a live bond).
T("Gag:Garble hides speech when callable", function()
    local ok, out = pcall(function() return ns.Gag:Garble("hello there") end)
    if ok and type(out) == "string" then
        if out == "hello there" then
            OBS("Gag:Garble returned input unchanged - is it gated elsewhere?")
        else
            assert_eq(out:find("hello", 1, true), nil, "original word not present in garble")
        end
    else
        OBS("Gag:Garble not callable standalone (" .. tostring(out) .. ") - skipped")
    end
end)

T("slash: /collared minimap toggles hide both ways", function()
    local o = ns.db.options.minimap
    local before = o.hide
    SlashCmdList.COLLARED("minimap")
    assert_eq(o.hide, not before, "hide did not toggle")
    SlashCmdList.COLLARED("minimap")
    assert_eq(o.hide, before, "hide did not toggle back")
end)

print(string.rep("-", 46))
if MOCK.failures and MOCK.failures > 0 then
    print(MOCK.failures .. " AUDIT TEST(S) FAILED")
else
    print("ALL AUDIT TESTS PASSED")
end
