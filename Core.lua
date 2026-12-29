-- Collared: core. The namespace, saved data, events, timers and small helpers
-- every other file uses.
--
-- Saved data (per character, CollaredCharDB):
--   bonds[id]      every collar this character holds (as master) or wears
--                  (as slave); see Bonds.lua for a bond's fields
--   pronouns       this character's pronouns (Tokens.lua)
--   titles         default titles for new bonds and the window's tabs
--   options        everything in the Options window
--   me             this character's name as other players' messages name it
--                  ("First Last") and the address whispers go to

Collared = Collared or {}
local ns = Collared

ns.VERSION = ns.AddonVersion() or "0.8.4"
ns.PROTOCOL = 1

ns.COLOR = {
    gold = "e8c66a", text = "ece5d6", muted = "a89f8d", emote = "ff8040",
    good = "a8d89a", bad = "f2a898", warn = "f2c4bb",
}

---------------------------------------------------------------------------
-- Printing
---------------------------------------------------------------------------
function ns:Print(msg)
    local f = DEFAULT_CHAT_FRAME
    if f then f:AddMessage("|cff" .. ns.COLOR.gold .. "Collared:|r " .. tostring(msg)) end
end

function ns:Debug(msg)
    if ns.db and ns.db.options and ns.db.options.debug then ns:Print("|cff888888" .. tostring(msg) .. "|r") end
end

---------------------------------------------------------------------------
-- Events: ns:On("EVENT", fn) - any number of handlers per event
---------------------------------------------------------------------------
local handlers = {}
local eventFrame = ns.CreateFrame("Frame")
ns.eventFrame = eventFrame

function ns:On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        pcall(eventFrame.RegisterEvent, eventFrame, event)
    end
    table.insert(handlers[event], fn)
end

-- Internal messages between Collared's own files, ns:Fire("BOND_CHANGED", id)
local internal = {}
function ns:Listen(name, fn)
    internal[name] = internal[name] or {}
    table.insert(internal[name], fn)
end
function ns:Fire(name, a1, a2, a3, a4, a5)
    for _, fn in ipairs(internal[name] or {}) do
        local ok, err = pcall(fn, a1, a2, a3, a4, a5)
        if not ok then ns:Print("error in " .. name .. ": " .. tostring(err)) end
    end
end

-- Events that still run while Collared is off here (see "Off in
-- battlegrounds" below): loading, and finding out where we are.
local ALWAYS = { ADDON_LOADED = true, PLAYER_LOGIN = true, PLAYER_ENTERING_WORLD = true,
    ZONE_CHANGED_NEW_AREA = true, PLAYER_LOGOUT = true }

eventFrame:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5, a6, a7, a8, a9)
    if ns.suspended and not ALWAYS[event] then return end
    for _, fn in ipairs(handlers[event] or {}) do
        local ok, err = pcall(fn, a1, a2, a3, a4, a5, a6, a7, a8, a9)
        if not ok then ns:Print("error in " .. event .. ": " .. tostring(err)) end
    end
end)

---------------------------------------------------------------------------
-- Timers
---------------------------------------------------------------------------
-- Forever's C_Timer; on 1.12, Collared's own list (run below)
local timers = {}
-- While Collared is off (ns.suspended), a timer that comes due does nothing,
-- unless always is set.
function ns:After(seconds, fn, always)
    if not always then
        local inner = fn
        fn = function() if not ns.suspended then return inner() end end
    end
    if ns.USE_C_TIMER and C_Timer and C_Timer.After then
        C_Timer.After(seconds, fn)
    else
        table.insert(timers, { at = GetTime() + seconds, fn = fn })
    end
end

local tickers = {}
function ns:Every(seconds, fn)
    table.insert(tickers, { every = seconds, left = seconds, fn = fn })
end
eventFrame:SetScript("OnUpdate", function(_, elapsed)
    if timers[1] then
        local due, now = {}, GetTime()
        for i = ns.getn(timers), 1, -1 do
            if timers[i].at <= now then table.insert(due, 1, table.remove(timers, i)) end
        end
        table.sort(due, function(a, b) return a.at < b.at end)
        for _, t in ipairs(due) do
            local ok, err = pcall(t.fn)
            if not ok then ns:Debug("timer: " .. tostring(err)) end
        end
    end
    if ns.suspended then return end
    for _, t in ipairs(tickers) do
        t.left = t.left - elapsed
        if t.left <= 0 then
            t.left = t.every
            local ok, err = pcall(t.fn)
            if not ok then ns:Debug("ticker: " .. tostring(err)) end
        end
    end
end)

---------------------------------------------------------------------------
-- Off in battlegrounds (always: the game blocks what Collared needs there)
-- and in raids (Options). While off, Collared sends and hears nothing, its
-- timers and game events stop, chat goes out untouched and its on-screen
-- pieces hide. ns.suspended says why ("battleground" / "raid"), or nil.
---------------------------------------------------------------------------
ns.suspended = nil

-- 1.12 without IsInInstance: raids by zone name
local RAID_ZONES = {
    ["Molten Core"] = true, ["Onyxia's Lair"] = true, ["Blackwing Lair"] = true,
    ["Zul'Gurub"] = true, ["Ruins of Ahn'Qiraj"] = true, ["Ahn'Qiraj"] = true,
    ["Temple of Ahn'Qiraj"] = true, ["Naxxramas"] = true, ["Emerald Sanctum"] = true,
    ["Tower of Karazhan"] = true, ["Lower Karazhan Halls"] = true, ["Upper Karazhan Halls"] = true,
}

-- "pvp" (battleground or arena), "raid" or nil
function ns.InstanceKind()
    if IsInInstance then
        local inside, kind = IsInInstance()
        inside, kind = ns.Plain(inside), ns.Plain(kind)
        if inside then
            if kind == "pvp" or kind == "arena" then return "pvp" end
            if kind == "raid" then return "raid" end
            return nil
        end
    end
    if GetBattlefieldStatus then
        for i = 1, (MAX_BATTLEFIELD_QUEUES or 3) do
            local ok, status = pcall(GetBattlefieldStatus, i)
            if ok and status == "active" then return "pvp" end
        end
    end
    if not IsInInstance and GetRealZoneText and RAID_ZONES[GetRealZoneText() or ""] then return "raid" end
    return nil
end

function ns:CheckSuspended()
    if not ns.db then return end
    local kind = ns.InstanceKind()
    local why
    if kind == "pvp" then why = "battleground"
    elseif kind == "raid" and ns.db.options.offInRaids then why = "raid" end
    if why == ns.suspended then return end
    local was = ns.suspended
    ns.suspended = why
    if why then
        ns:Print("Collared is off in this " .. why .. ". It turns back on when you leave.")
    elseif was then
        ns:Print("Collared is back on.")
    end
    ns:Fire("SUSPEND_CHANGED", why, was)
end

ns:On("PLAYER_ENTERING_WORLD", function() ns:CheckSuspended() end)
ns:On("ZONE_CHANGED_NEW_AREA", function() ns:CheckSuspended() end)
-- the zone can come in late after a loading screen
ns:On("PLAYER_ENTERING_WORLD", function() ns:After(3, function() ns:CheckSuspended() end, true) end)

-- Collared's windows close when it goes off (Options and Tokens stay usable)
local WINDOWS = { "CollaredMainWindow", "CollaredBondSettings", "CollaredDress", "CollaredInspect",
    "CollaredOfferComposer", "CollaredOfferPopup", "CollaredRules", "CollaredSpank", "CollaredWeights",
    "CollaredTestPanel", "CollaredPacks", "CollaredMenu" }
ns:Listen("SUSPEND_CHANGED", function(why)
    if not why then return end
    for _, name in ipairs(WINDOWS) do
        local w = getglobal and getglobal(name) or _G[name]
        if w and w.IsShown and w:IsShown() then w:Hide() end
    end
end)

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------
function ns.Copy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = ns.Copy(v) end
    return out
end

-- Fills in missing keys of t from defaults (deeply), keeping what t has.
function ns.Defaults(t, defaults)
    for k, v in pairs(defaults) do
        if t[k] == nil then
            t[k] = ns.Copy(v)
        elseif type(v) == "table" and type(t[k]) == "table" and not v[1] then
            ns.Defaults(t[k], v)
        end
    end
    return t
end

-- #v (Lua 5.0 has no # operator): a string's length or a list's
function ns.len(v)
    if type(v) == "string" then return string.len(v) end
    return ns.getn(v)
end

-- a % b (Lua 5.0 has no % operator)
function ns.mod(a, b) return a - math.floor(a / b) * b end

-- Values the game hides from addons ("secret" values) count as unknown.
function ns.Plain(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

function ns.Trim(s) return (string.gsub(s or "", "^%s*(.-)%s*$", "%1")) end

function ns.NewID()
    local id = string.format("%x%04x", ns.mod(time(), 2147483647), math.random(0, 65535))
    return id
end

-- "First Last-Realm" -> "First Last" (players on our realm)
function ns.ShortKey(sender)
    if not sender then return nil end
    local s = sender
    if Ambiguate then s = Ambiguate(sender, "short") or sender end
    return s
end

-- The first word of a name.
function ns.FirstName(key)
    return key and (ns.match(key, "^[^%s%-]+") or key) or nil
end

-- Do these two name the same character? WoW Forever characters have a
-- first and last name ("Lirien Ashby"); some parts of the game give the
-- whole name and some only the first, so a name with no last name matches
-- a full name with the same first name, and two full names must be equal.
function ns.SameName(a, b)
    if not a or not b then return false end
    a, b = ns.ShortKey(a), ns.ShortKey(b)
    if a == b then return true end
    local aFull, bFull = string.find(a, " ", 1, true) ~= nil, string.find(b, " ", 1, true) ~= nil
    if aFull and bFull then return false end
    return ns.FirstName(a) == ns.FirstName(b)
end

-- The name the game gives for a unit, whole if it can.
function ns.UnitFullName(unit)
    local name
    if GetUnitName then name = GetUnitName(unit, false) end
    if not name or name == "" then name = UnitName(unit) end
    return name and ns.ShortKey(name) or nil
end

function ns.Money(copper)
    copper = tonumber(copper) or 0
    local g = math.floor(copper / 10000)
    local s = math.floor(ns.mod(copper, 10000) / 100)
    local c = ns.mod(copper, 100)
    return string.format("|cffffd100%dg|r |cffc7c7cf%ds|r |cffeda55f%dc|r", g, s, c)
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------
ns.CHAR_DEFAULTS = {
    bonds = {},
    me = {},
    stripped = {},   -- [slot id] = link of what Collared last took off (Pants up puts it back)
    pronouns = { preset = "they" },
    titles = { master = "Master", masters = "Masters", slave = "Slave", slaves = "Slaves" },
    options = {
        block = {},
        obeyButton = true,
        flash = true,
        logCap = 5000,
        range = 60,
        muteOthers = false,
        marker = true,
        rpNames = true,
        emotes = {},
        minimap = { angle = 215, hide = false },
        windows = {},
        offInRaids = false,   -- turn Collared off inside raid instances
    },
}

-- Saved-data layout version. When a release changes the shape of
-- CHAR_DEFAULTS or of stored bonds, bump DB_VERSION and add a migration
-- step for each new version: MIGRATIONS[N] converts data written by
-- version N-1 into version N's shape. Steps run once, oldest first.
ns.DB_VERSION = 1
ns.MIGRATIONS = {
    -- [2] = function(db) ... end,
}

function ns:Migrate(db)
    local from = db.version or 0
    if from >= ns.DB_VERSION then return end
    for v = from + 1, ns.DB_VERSION do
        local step = ns.MIGRATIONS[v]
        if step then
            local ok, err = pcall(step, db)
            if not ok then
                -- stop here: the step runs again next login, on the same data
                ns:Debug("migration to v" .. v .. ": " .. tostring(err))
                return
            end
        end
        db.version = v
    end
end

ns:On("ADDON_LOADED", function(name)
    if name ~= "Collared" then return end
    -- a brand-new character is already in today's shape; saved data without
    -- a version predates versioning. Migrate first, then fill in defaults,
    -- so migrations see the data as it was saved.
    local fresh = CollaredCharDB == nil
    CollaredCharDB = CollaredCharDB or {}
    CollaredDB = CollaredDB or {}
    if fresh then CollaredCharDB.version = ns.DB_VERSION end
    CollaredCharDB.version = CollaredCharDB.version or 0
    ns:Migrate(CollaredCharDB)
    ns.db = ns.Defaults(CollaredCharDB, ns.CHAR_DEFAULTS)
    ns.global = CollaredDB
    ns:Fire("DB_READY")
end)

ns:On("PLAYER_LOGIN", function()
    ns:Fire("LOGIN")
end)

-- The name this character goes by in messages ("First Last"). Learned from
-- our own messages (Net.lua); UnitName until then.
function ns:Me()
    return (ns.db and ns.db.me and ns.db.me.key) or ns.UnitFullName("player")
end

function ns:IsMe(key)
    if not key then return false end
    if ns.db and ns.db.me and ns.db.me.key then return ns.ShortKey(key) == ns.db.me.key end
    return ns.SameName(key, ns.UnitFullName("player"))
end

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------
SLASH_COLLARED1 = "/collared"
SLASH_COLLARED2 = "/collar"
SlashCmdList["COLLARED"] = function(msg)
    msg = ns.Trim(string.lower(msg or ""))
    if msg == "options" or msg == "opt" then
        if ns.Options then ns.Options:Toggle() end
    elseif msg == "test" then
        if ns.TestMode then ns.TestMode:Toggle() end
    elseif msg == "debug" then
        ns.db.options.debug = not ns.db.options.debug
        ns:Print("debug " .. (ns.db.options.debug and "on" or "off"))
    elseif msg == "minimap" then
        local m = ns.db.options.minimap
        m.hide = not m.hide
        ns.MinimapRefresh()
        ns:Print("The minimap button is " .. (m.hide and "hidden." or "shown."))
    elseif msg == "uicheck" then
        -- what the game says about the main window's button labels (for fixing display problems)
        local w = CollaredMainWindow
        if not (w and w.tabs) then ns:Print("Open the Collared window first.") return end
        for k, b in pairs(w.tabs) do
            local l = b.label
            local font, size = l:GetFont()
            local p, rel, rp, x, y = l:GetPoint(1)
            local where = tostring(p) .. " of " .. (rel == b and "its button" or (rel == UIParent and "the screen" or tostring(rel and rel.GetName and rel:GetName()))) ..
                " " .. tostring(rp) .. " " .. tostring(x) .. "," .. tostring(y)
            local cx, cy = l:GetCenter()
            local bx, by = b:GetCenter()
            ns:Print(string.format("%s: text '%s', shown %s, label %dx%d at %s (center %s,%s; button's %s,%s), button %dx%d, font %s %s, text width %d, color %s",
                k, tostring(l:GetText()), tostring(l:IsVisible()), l:GetWidth() or -1, l:GetHeight() or -1, where,
                tostring(cx and math.floor(cx)), tostring(cy and math.floor(cy)), tostring(bx and math.floor(bx)), tostring(by and math.floor(by)),
                b:GetWidth() or -1, b:GetHeight() or -1, tostring(font), tostring(size), l:GetStringWidth() or -1,
                table.concat({ l:GetTextColor() }, " ")))
        end
    elseif msg == "packs" or msg == "pack" then
        if ns.Packs then ns.Packs:Toggle() end
    elseif msg == "net" then
        if ns.Net then ns.Net:Report() end
    elseif msg == "help" then
        ns:Print("/collared - open the window; /collared options; /collared test - test mode; /collared packs - share or import; /collared minimap - hide or show the minimap button; /collared net - show connection details; /ce <text> - send your own Collared emote; /cpop <text> - show a message on your slave's screen and ask for Obey; /cnote <text> - the same without Obey")
    else
        if ns.MainWindow then ns.MainWindow:Toggle() end
    end
end

function Collared_OnAddonCompartmentClick()
    if ns.MainWindow then ns.MainWindow:Toggle() end
end
