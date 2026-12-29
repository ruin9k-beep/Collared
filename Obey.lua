-- Collared: the Obey button (and its keybind).
--
-- Some things only happen when the slave presses something: the game won't
-- let an addon make a character follow, or accept a trade, by itself. Those
-- wait here, newest follow first, and the slave's next press of Obey (the
-- on-screen button or its key) does the one at the front.
--   Obey:ArmFollow(bond, why)  follow the master (a tug, a taut leash, Come)
--   Obey:Push(item)            anything else: { kind, bond, label, run }
--       macro = "/cancelaura X"   run as a secure macro on that press
--       binding = "TOGGLERUN"     something only one of the game's own keys
--                                 can do: Obey's key becomes that key while
--                                 the item is first; a mouse click can't do
--                                 it, and calls the item's click() instead.
--                                 On 1.12 Obey's key stays Obey's: the slave
--                                 presses the game's key
--       onDrop(reason)            called if it leaves the queue undone
--   Obey:Cancel(bondID, kind, why, reason)
-- A command that leaves the queue without being done (it expired, the leash
-- paused, a newer order replaced it) is reported to the master as not done.
-- Following runs through a secure macro button ("/follow"), so it works even
-- though Collared is an addon; it can't be re-pointed during combat, so a
-- follow armed in combat is ready when combat ends.

local ns = Collared
local Obey = { queue = {} }
ns.Obey = Obey

BINDING_HEADER_COLLARED = "Collared"
_G["BINDING_NAME_CLICK CollaredObeyButton:LeftButton"] = "Obey"

local button = ns.CreateFrame("Button", "CollaredObeyButton", UIParent, "SecureActionButtonTemplate")
button:SetSize(150, 52)
-- Keybinds click on the key going down when "ActionButtonUseKeyDown" is on
-- (the default), mouse clicks on the way up; both are registered and only
-- the one that matches the setting does anything. 1.12 has no such setting
-- and clicks once, on the way up: every click counts there.
button:RegisterForClicks("AnyUp", "AnyDown")
local function Wanted(down)
    if ns.IS112 then return true end
    local keyDown = GetCVarBool and GetCVarBool("ActionButtonUseKeyDown") or false
    return (down and true or false) == (keyDown and true or false)
end
button:SetAttribute("type", nil)
button:Hide()
Obey.button = button

-- (1.12 has no protected buttons: a fight changes nothing there)
local function InCombat() return not ns.IS112 and ns.InCombatLockdown() end

function Obey:Top() return self.queue[1] end
-- What a click on the button does: only the key can do a "binding" item.
function Obey:ClickTop()
    local top = self.queue[1]
    return not (top and top.binding) and top or nil
end

-- Obey's key as one of the game's own (nil: Obey's again). Not in combat.
local boundTo, boundKey
local function BindKey(command)
    if ns.IS112 or not (SetOverrideBinding and ClearOverrideBindings) then return end
    local key = command and Obey:Key() or nil
    if not key then command = nil end
    if command == boundTo and key == boundKey then return end
    ClearOverrideBindings(button)
    boundTo, boundKey = nil, nil
    if command then
        SetOverrideBinding(button, true, key, command)
        boundTo, boundKey = command, key
    end
end

-- The macro that follows this bond's master.
local function FollowMacro(bond)
    local unit = ns.Net:UnitFor(bond.partner)
    if unit and (string.find(unit, "^party") or string.find(unit, "^raid") or unit == "target" or unit == "focus") then
        return "/follow " .. unit
    end
    return "/target " .. bond.partner .. "\n/follow"
end

local pendingAttr = false
-- With nothing waiting, Obey follows a master: the nearest one holding a
-- leash on you, or else the nearest whose collar you wear. Masters whose
-- leash is paused (offline, in flight, dead, in a dungeon) are skipped.
function Obey:IdleMaster()
    local best, bestD, bestLeashed
    for _, b in pairs(ns.db.bonds) do
        if b.role == "slave" and ns.Bonds:Active(b) and not ns.Leash:Paused(b) then
            local leashed = ns.Leash:Clipped(b)
            local d = ns.Leash:Distance(b) or 1e6
            local better = false
            if not best then better = true
            elseif leashed ~= bestLeashed then better = leashed
            else better = d < bestD end
            if better then best, bestD, bestLeashed = b, d, leashed end
        end
    end
    return best
end

function Obey:UpdateButton()
    -- (the button can't change in combat, but the text under it can)
    if InCombat() then pendingAttr = true; ns:Fire("OBEY_CHANGED") return end
    pendingAttr = false
    local first = self:Top()
    BindKey(not ns.suspended and first and first.binding or nil)
    local top = self:ClickTop()
    self.idle = not first and ns.db and not ns.suspended and self:IdleMaster() or nil
    local follow = not ns.suspended and ((top and top.kind == "follow" and top.bond) or self.idle)
    if follow then
        button:SetAttribute("type", "macro")
        button:SetAttribute("macrotext", FollowMacro(follow))
    elseif top and top.macro and not ns.suspended then
        button:SetAttribute("type", "macro")
        button:SetAttribute("macrotext", top.macro)
    else
        button:SetAttribute("type", nil)
        button:SetAttribute("macrotext", nil)
    end
    ns:Fire("OBEY_CHANGED")
end
-- (this comes just before keys are locked for the fight: Obey's key is its own again)
ns:On("PLAYER_REGEN_DISABLED", function() if boundTo then BindKey(nil); pendingAttr = true end end)
ns:On("PLAYER_REGEN_ENABLED", function() if pendingAttr then Obey:UpdateButton() end end)
-- off in a battleground / raid: the button stops following; back on: it picks up again
ns:Listen("SUSPEND_CHANGED", function() Obey:UpdateButton() end)
ns:Every(2, function()
    if not InCombat() then Obey:UpdateButton() end
    -- follows for paused leashes are dropped; old entries expire
    local now = GetTime()
    local changed = false
    for i = ns.len(Obey.queue), 1, -1 do
        local q = Obey.queue[i]
        local paused = q.kind == "follow" and ns.Leash:Paused(q.bond)
        if paused or (q.expires and now > q.expires) then
            Obey:Drop(i, paused and ("the leash is paused (" .. paused .. ")") or "it took too long")
            changed = true
        end
    end
    if changed then Obey:UpdateButton() end
end)

function Obey:Push(item, front)
    item.at = GetTime()
    item.expires = item.expires or (GetTime() + 300)
    if front then table.insert(self.queue, 1, item) else table.insert(self.queue, item) end
    self:UpdateButton()
end

-- Takes an item out of the queue without doing it. A command tells the
-- master it wasn't carried out, and why.
function Obey:Drop(i, reason)
    local q = table.remove(self.queue, i)
    if q and q.onDrop and ns.Bonds:Get(q.bond.id) then q.onDrop(reason or "cancelled") end
    if q and q.command and ns.Bonds:Get(q.bond.id) then
        ns.Bonds:Send(q.bond, { op = "CR", name = q.command, result = "not done: " .. (reason or "cancelled") })
        ns.Bonds:Log(q.bond, q.command .. " - not done: " .. (reason or "cancelled"))
    end
end

-- Drops what matches: a bond (nil: any), a kind (nil: any), and what armed
-- a follow ("tug", "taut", "command"; nil: any).
function Obey:Cancel(bondID, kind, why, reason)
    for i = ns.len(self.queue), 1, -1 do
        local q = self.queue[i]
        if (not bondID or q.bond.id == bondID) and (not kind or q.kind == kind) and (not why or q.why == why) then
            self:Drop(i, reason)
        end
    end
    self:UpdateButton()
end

-- A bond that ended, or a collar that came off, takes its orders with it.
ns:Listen("BOND_CHANGED", function()
    local changed = false
    for i = ns.len(Obey.queue), 1, -1 do
        local q = Obey.queue[i]
        if q and not ns.Bonds:Active(ns.Bonds:Get(q.bond.id)) then
            Obey:Drop(i, "the collar is off")
            changed = true
        end
    end
    if changed then Obey:UpdateButton() end
end)

function Obey:ArmFollow(bond, why, command)
    if ns.Leash:Paused(bond) then return end   -- nobody can follow right now
    -- a newer follow replaces any older one
    for i = ns.len(self.queue), 1, -1 do if self.queue[i].kind == "follow" then self:Drop(i, "a newer order replaced it") end end
    self:Push({ kind = "follow", bond = bond, why = why, command = command,
        label = (command and (command .. ": ") or "") .. "Follow " .. ns.Tokens:Name(bond.partner),
        expires = GetTime() + 120 }, true)
end

-- Runs the front item (called by the button before its secure action).
button:SetScript("PreClick", function(self, mouse, down)
    if ns.suspended or not Wanted(down) then return end
    local top = Obey:ClickTop()
    if not top then
        local first = Obey:Top()
        if first and first.click then first.click() end
        return
    end
    if top.kind ~= "follow" then
        if not InCombat() and not top.macro then self:SetAttribute("type", nil) end
        table.remove(Obey.queue, 1)
        if top.run then
            local ok, err = pcall(top.run)
            if not ok then ns:Debug("obey: " .. tostring(err)) end
        end
        -- this press is used up: the button gets its next job after it
        Obey.consumed = true
    end
end)

button:SetScript("PostClick", function(self, mouse, down)
    if ns.suspended or not Wanted(down) then return end
    if Obey.consumed then
        Obey.consumed = nil
        if not InCombat() then Obey:UpdateButton() else pendingAttr = true; ns:Fire("OBEY_CHANGED") end
        return
    end
    local top = Obey:ClickTop()
    if button:GetAttribute("type") ~= "macro" then return end
    local bond
    if top and top.kind == "follow" then
        table.remove(Obey.queue, 1)
        bond = top.bond
    elseif not top and Obey.idle then
        bond, top = Obey.idle, {}
    else
        return
    end
    if ns.Bonds:Get(bond.id) then
        ns.Emotes:Send(bond, "follow")
        ns.Bonds:Send(bond, { op = "FOL" })
        if top.command then ns.Bonds:Send(bond, { op = "CR", name = top.command, result = "obeyed" }) end
        ns.Bonds:Log(bond, "You followed " .. ns.Tokens:Name(bond.partner) .. ".")
    end
    Obey:UpdateButton()
end)

ns.Bonds:OnPartner("FOL", "master", function(bond, msg, key, addr)
    ns.Bonds:Log(bond, ns.Tokens:Name(key) .. " followed you.")
    ns.Bonds:Changed(bond)
end)

-- Pressing Obey with nothing waiting does nothing (debug mode says so).
local saidEmpty = 0
button:HookScript("OnClick", function(self, mouse, down)
    if not Wanted(down) then return end
    if not Obey:Top() and GetTime() - saidEmpty > 5 then
        saidEmpty = GetTime()
        ns:Debug("nothing to obey right now")
    end
end)

---------------------------------------------------------------------------
-- Keybind (Options)
---------------------------------------------------------------------------
function Obey:Key()
    if boundKey then return boundKey end
    local key = GetBindingKey and GetBindingKey("CLICK CollaredObeyButton:LeftButton")
    return key
end

function Obey:SetKey(key)
    if InCombat() then ns:Print("Can't change keybinds in combat.") return end
    BindKey(nil)
    local old = self:Key()
    if old and SetBinding then SetBinding(old, nil) end
    if key and key ~= "" then ns.SetBindingClick(key, "CollaredObeyButton", "LeftButton") end
    if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
    ns:Fire("OBEY_CHANGED")
end
