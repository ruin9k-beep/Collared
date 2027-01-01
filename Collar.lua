-- Collared: the collar itself.
--
-- Item mode uses Total RP 3: Extended. Collared brings its own item, the
-- Leather Collar, and every collar copy carries the id of its bond in the
-- item's own variables, so a collar only works for its own bond and does
-- nothing for anyone else who ends up with it.
--   "Equipped": in one of the 16 character slots around the model in the
--   TRP3 inventory (not the quick bag slot, not inside a bag).
--   "Carried": anywhere in the TRP3 inventory.
-- Plain mode (or a slave without TRP3 Extended): the collar is always on.
--
-- Right-clicking (using) a collar in the TRP3 inventory opens Collared.

local ns = Collared
local Collar = {}
ns.Collar = Collar

Collar.DEFAULT_ID = "CollaredLeatherCollar"
Collar.VAR = "collaredBond"

Collar.DEFAULT_CLASS = {
    TY = "IT",
    securityLevel = 3,
    BA = {
        NA = "Leather Collar",
        DE = "A sturdy collar with a small brass bell.",
        IC = "INV_Jewelry_Necklace_07",
        QA = 2,
        WE = 100,
        VA = 0,
        WA = true,
        US = true,
        LE = "Collared",
        RI = "Right-click: open Collared",
    },
    US = { SC = "onUse", AC = "Open Collared" },
    SC = { onUse = { ST = {} } },
    MD = { MO = "NO", V = 1, CB = "Collared", SB = "Collared" },
}

local function API() return TRP3_API end

function Collar:Available()
    local api = API()
    local inv = api and api.inventory
    -- Extended turned off in TRP3's module list: its functions are there, but nothing behind them runs
    local m = api and api.module
    if m and m.isModuleLoaded and not m.isModuleLoaded("trp3_extended") then return false end
    return (inv and inv.getInventory and inv.addItem and api.extended and api.extended.getClass) and true or false
end

---------------------------------------------------------------------------
-- The default item, known to TRP3 every time Collared loads
---------------------------------------------------------------------------
local function Install()
    local db = TRP3_DB
    local api = API()
    local ext = api and api.extended
    if not db then return end
    local id, class = Collar.DEFAULT_ID, Collar.DEFAULT_CLASS
    if db.inner and db.inner[id] ~= class then db.inner[id] = class end
    if db.global and ext and ext.registerObject and db.global[id] ~= class then
        pcall(ext.registerObject, id, class, 0)
    end
end
Collar.Install = Install

---------------------------------------------------------------------------
-- Finding collars in the TRP3 inventory
---------------------------------------------------------------------------
-- Calls fn(slot, container, slotID, depth, path) for every item slot; path
-- is the slot's place from the top ("17/3": slot 3 of the bag in slot 17).
local function Walk(container, depth, fn, prefix)
    for slotID, slot in pairs(container and container.content or {}) do
        if type(slot) == "table" and slot.id then
            local path = (prefix or "") .. slotID
            fn(slot, container, slotID, depth, path)
            if slot.content then Walk(slot, depth + 1, fn, path .. "/") end
        end
    end
end
Collar.Walk = Walk

-- The container and slot at a path from Walk, or nil.
function Collar:SlotAt(path)
    local container = API().inventory.getInventory()
    local parts = {}
    for p in ns.gmatch(tostring(path or ""), "[^/]+") do table.insert(parts, p) end
    if not parts[1] then return nil end
    for i = 1, ns.len(parts) - 1 do container = container and container.content and container.content[parts[i]] end
    local slotID = parts[ns.len(parts)]
    local slot = container and container.content and container.content[slotID]
    if type(slot) ~= "table" or not slot.id then return nil end
    return container, slotID, slot
end

function Collar:IsBag(class)
    local inv = API().inventory
    return class and inv.isContainerByClass and inv.isContainerByClass(class) and true or false
end

-- Where is this bond's collar? "equipped", "carried" or nil
function Collar:Where(bondID)
    if not self:Available() then return nil end
    local ok, inv = pcall(API().inventory.getInventory)
    if not ok or not inv then return nil end
    local where
    Walk(inv, 0, function(slot, container, slotID, depth)
        if slot.vars and slot.vars[Collar.VAR] == bondID then
            local n = tonumber(slotID)
            if depth == 0 and n and n >= 1 and n <= 16 then
                where = "equipped"
            elseif not where then
                where = "carried"
            end
        end
    end)
    return where
end

function Collar:FindSlot(bondID, classID)
    local found
    local inv = API().inventory.getInventory()
    Walk(inv, 0, function(slot, container, slotID, depth)
        if slot.vars and slot.vars[Collar.VAR] == bondID and (not classID or slot.id == classID) then
            -- a copy already in a character slot wins
            if not found or (depth == 0 and found.depth ~= 0) then
                found = { container = container, slotID = slotID, depth = depth }
            end
        end
    end)
    return found
end

function Collar:ItemData(bond, from)
    local vars = from and ns.Copy(from.vars) or {}
    vars[Collar.VAR] = bond.id
    return { vars = vars, madeBy = from and from.madeBy or nil }
end

-- The item a bond's collar is: the master's own, or the default.
function Collar:ClassFor(bond)
    if bond.item and bond.item.custom and bond.item.class then return bond.item.class end
    return Collar.DEFAULT_ID
end

-- The first free character slot (the 16 around the model). The second slot
-- on the left, near the neck, first.
local SLOT_ORDER = { "2", "1", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15", "16" }
function Collar:FreeCharacterSlot()
    local inv = API().inventory.getInventory()
    for _, id in ipairs(SLOT_ORDER) do
        if not (inv.content and inv.content[id]) then return id end
    end
    return nil
end

-- Puts this bond's collar on: into a free character slot of the TRP3
-- inventory, making a new one (the default collar) if the slave has none.
-- Returns true, or false, why (text) and what went wrong: "full" (no free
-- character slot), "waiting" (the item's data hasn't come yet) or "failed".
-- from: a copy of this collar in another TRP3 profile, whose own variables
-- the new one keeps.
function Collar:Equip(bond, from)
    if not self:Available() then return false, "no TRP3 Extended" end
    local api = API()
    local inv = api.inventory.getInventory()
    local want = self:ClassFor(bond)
    local found = self:FindSlot(bond.id, want)
    if found and found.depth == 0 and tonumber(found.slotID) and tonumber(found.slotID) <= 16 then return true end
    local free = self:FreeCharacterSlot()
    if found then
        if not free then return false, "all 16 character slots are full", "full" end
        -- move it, the way TRP3 moves items itself (keeps its windows right)
        if TRP3_Extended and TRP3_Extended.TriggerEvent and TRP3_Extended.Events and TRP3_Extended.Events.ON_SLOT_SWAP then
            TRP3_Extended:TriggerEvent(TRP3_Extended.Events.ON_SLOT_SWAP, found.container, found.slotID, inv, free)
        else
            inv.content[free] = found.container.content[found.slotID]
            found.container.content[found.slotID] = nil
        end
        if self:Where(bond.id) == "equipped" then return true end
        return false, "TRP3 didn't move it", "failed"
    end
    Install()
    if want ~= Collar.DEFAULT_ID and not (api.extended.classExists and api.extended.classExists(want)) then
        return false, "the collar's item hasn't arrived yet", "waiting"
    end
    local data = self:ItemData(bond, from)
    local ok, result
    if free then
        ok, result = pcall(api.inventory.addItem, inv, want, data, false, free)
    else
        ok, result = pcall(api.inventory.addItem, nil, want, data)
    end
    if not ok or (result ~= nil and result ~= 0) then return false, "TRP3 couldn't add it (" .. tostring(result) .. ")", "failed" end
    if not free then return false, "all 16 character slots are full, so it went in your bag", "full" end
    return true
end

-- Every copy of this bond's collar that's some other item than it is now
-- (the master picked a new one): { container, slotID, slot, worn }, worn first.
function Collar:OldCopies(bond)
    local want, out = self:ClassFor(bond), {}
    Walk(API().inventory.getInventory(), 0, function(slot, container, slotID, depth)
        if slot.vars and slot.vars[Collar.VAR] == bond.id and slot.id ~= want then
            local n = tonumber(slotID)
            local e = { container = container, slotID = slotID, slot = slot, worn = (depth == 0 and n and n <= 16) and true or false }
            table.insert(out, e.worn and 1 or ns.len(out) + 1, e)
        end
    end)
    return out
end

-- Swaps the bond's old collar item for the one it is now, in the same slot:
-- a worn collar stays worn, a carried one stays carried. Returns "equipped"
-- or "carried", nil if there's no old one, or false and why. The item's
-- data must be here already.
function Collar:Swap(bond)
    local old = self:OldCopies(bond)
    local first = old[1]
    if not first then return nil end
    local inv = API().inventory
    local have = self:FindSlot(bond.id, self:ClassFor(bond))
    if have and first.worn and not (have.depth == 0 and tonumber(have.slotID) <= 16) then
        -- the new one is in a bag while the old one is worn (0.8.5 and
        -- older left both): it moves to the old one's slot
        first.container.content[first.slotID] = have.container.content[have.slotID]
        have.container.content[have.slotID] = nil
    elseif not have then
        first.container.content[first.slotID] = nil
        local ok, result = pcall(inv.addItem, first.container, self:ClassFor(bond), self:ItemData(bond), false, first.slotID)
        if not ok or (result ~= nil and result ~= 0) then
            first.container.content[first.slotID] = first.slot
            return false, "TRP3 couldn't add it (" .. tostring(result) .. ")"
        end
    end
    for _, e in ipairs(old) do
        if e.container.content[e.slotID] == e.slot then e.container.content[e.slotID] = nil end
    end
    if inv.recomputeAllInventory then pcall(inv.recomputeAllInventory) end
    if TRP3_Extended and TRP3_Extended.TriggerEvent and TRP3_Extended.Events then
        pcall(TRP3_Extended.TriggerEvent, TRP3_Extended, TRP3_Extended.Events.REFRESH_BAG)
    end
    return self:Where(bond.id)
end

-- Item classes in my TRP3 inventory a master could pick as a collar.
function Collar:MyItems()
    local out, seen = {}, {}
    if not self:Available() then return out end
    local api = API()
    Walk(api.inventory.getInventory(), 0, function(slot)
        if not seen[slot.id] and slot.id ~= Collar.DEFAULT_ID then
            seen[slot.id] = true
            local class = api.extended.getClass(slot.id)
            if class and class.BA and not self:IsBag(class) then
                table.insert(out, { class = slot.id, name = class.BA.NA or slot.id, icon = class.BA.IC })
            end
        end
    end)
    -- items made in TRP3's own creation tools, even if none is in the bags
    for id, class in pairs(TRP3_DB and TRP3_DB.my or {}) do
        if not seen[id] and type(class) == "table" and class.TY == "IT" and class.BA and not self:IsBag(class) then
            seen[id] = true
            table.insert(out, { class = id, name = class.BA.NA or id, icon = class.BA.IC })
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

---------------------------------------------------------------------------
-- Giving the slave their collar
--
-- The default Leather Collar is made right in the slave's TRP3 inventory.
-- A master's own collar is a TRP3 item the slave's TRP3 doesn't know yet,
-- so the slave's Collared asks the master's for the item's data and keeps
-- it exactly the way TRP3 keeps items received in a TRP3 trade (with TRP3's
-- security checks on anything the item can do), then makes the collar.
-- Either way it goes straight into a character slot.
---------------------------------------------------------------------------
local function Report(bond, name, ok, why, code)
    if ok then
        ns:Print("You're wearing " .. (name or "the collar") .. ": it's in your TRP3 inventory's character slots.")
    elseif code == "full" then
        ns:Print((name or "The collar") .. " is in your TRP3 inventory, but " .. why .. ". Free a character slot and move it there to wear it.")
    elseif code == "waiting" then
        -- the item's data is on its way
    else
        ns:Print("TRP3 couldn't add the collar (" .. tostring(why) .. "). It works without an item for now.")
        bond.noTRP3 = true
    end
end

local function CollarName(bond)
    return bond.item and bond.item.custom and bond.item.name or "the Leather Collar"
end

local function HaveClass(want)
    local ext = API().extended
    return want == Collar.DEFAULT_ID or (ext.classExists and ext.classExists(want)) and true or false
end

-- Slave: the collar's item data is here. It takes the old collar's place,
-- or goes on as a new one. The master hears how a swap went (CW).
local stuck = {}   -- [bond id] = the item that couldn't be swapped in
local function Give(bond)
    bond.awaitingItem = nil
    local at, why = Collar:Swap(bond)
    if at == nil then
        Report(bond, CollarName(bond), Collar:Equip(bond))
        return
    end
    if at == "equipped" then
        Report(bond, CollarName(bond), true)
    elseif at then
        ns:Print("Your collar is now " .. CollarName(bond) .. ". It's in your TRP3 inventory.")
    else
        stuck[bond.id] = Collar:ClassFor(bond)
        ns:Print("Your collar couldn't be changed to " .. CollarName(bond) .. ": " .. why .. ". You keep the old one for now.")
    end
    ns.Bonds:Send(bond, { op = "CW", why = why })
end

-- Slave: a new item that hasn't taken the old one's place yet, because its
-- data got lost or the master was away: asked for again, a few times.
local asks = {}   -- [bond id] = { class, n, at }
local function Refit(bond)
    local want = Collar:ClassFor(bond)
    if stuck[bond.id] == want then return end
    if not bond.awaitingItem and not Collar:OldCopies(bond)[1] then return end
    if HaveClass(want) then Give(bond) return end
    local a = asks[bond.id]
    if not a or a.class ~= want then a = { class = want, n = 0, at = -60 }; asks[bond.id] = a end
    if a.n >= 4 or GetTime() - a.at < 60 or not ns.Net:Online(bond.partner) then return end
    a.n, a.at = a.n + 1, GetTime()
    bond.awaitingItem = true
    ns.Bonds:Send(bond, { op = "CQ", class = want })
end

-- Master: the slave's collar was swapped for the item I picked, or not.
ns.Bonds:OnPartner("CW", "master", function(bond, msg, key)
    local name = ns.Tokens:Name(key)
    local text = msg.why and (name .. "'s collar item couldn't be changed: " .. tostring(msg.why) .. ".")
        or (name .. "'s collar is now " .. CollarName(bond) .. ".")
    ns.Bonds:Log(bond, text)
    ns.Bonds:Notice(text)
    ns.Bonds:Changed(bond)
end)

function Collar:Provide(bond)
    if bond.role ~= "slave" or bond.mode ~= "item" then return end
    if not self:Available() then return end
    Install()
    bond.awaitingItem, stuck[bond.id] = nil, nil
    local want = self:ClassFor(bond)
    if not HaveClass(want) then
        bond.awaitingItem = true
        asks[bond.id] = { class = want, n = 1, at = GetTime() }
        ns.Bonds:Send(bond, { op = "CQ", class = want })
        ns:Print("Getting " .. tostring(bond.item.name or "your collar") .. " from " .. ns.Tokens:Name(bond.partner) .. "...")
        return
    end
    Give(bond)
    self:Check()
end

function Collar:OnAccepted(bond)
    if bond.mode ~= "item" then bond.worn = true return end
    if not self:Available() then
        bond.worn = true
        ns:Print("You don't have Total RP 3: Extended, so this collar works without an item.")
        return
    end
    self:Provide(bond)
end

-- Master: the slave accepted.
function Collar:OnPartnerAccepted(bond, theyHaveTRP3)
    if bond.mode ~= "item" then return end
    if not theyHaveTRP3 then
        ns:Print(ns.Tokens:Name(bond.partner) .. " doesn't have TRP3 Extended: their collar works without an item.")
    end
end

-- Master: send the item's data, only for this bond's own collar.
ns.Bonds:OnPartner("CQ", "master", function(bond, msg, key, addr)
    if not (bond.item and bond.item.custom and bond.item.class == msg.class) then return end
    if not Collar:Available() then return end
    local class = API().extended.getClass(msg.class)
    if not class or class.missing then
        ns:Print("Couldn't send " .. tostring(bond.item.name) .. ": it's no longer in your TRP3 database.")
        return
    end
    ns.Bonds:Send(bond, { op = "CD", class = msg.class, data = class })
end)

-- Keeps an item's data sent by another player exactly the way TRP3 keeps
-- data that comes with a TRP3 trade (with TRP3's security checks on
-- anything the item can do), unless a copy as new is already here.
function Collar:Learn(id, class, sender)
    local api = API()
    local ext = api.extended
    if type(id) ~= "string" or type(class) ~= "table" then return end
    local have = ext.classExists and ext.classExists(id) and ext.getClass(id)
    local newer = not have or ((have.MD and have.MD.V or 0) < (class.MD and class.MD.V or 0))
    if not (newer and TRP3_DB and TRP3_DB.exchange) then return end
    TRP3_DB.exchange[id] = class
    if api.security and api.security.computeSecurity then pcall(api.security.computeSecurity, id, class) end
    if ext.unregisterObject then pcall(ext.unregisterObject, id) end
    pcall(ext.registerObject, id, class, 0)
    if api.script and api.script.clearRootCompilation then pcall(api.script.clearRootCompilation, id) end
    if api.security and api.security.registerSender then pcall(api.security.registerSender, id, sender) end
    if TRP3_Extended and TRP3_Extended.TriggerEvent and TRP3_Extended.Events then
        pcall(TRP3_Extended.TriggerEvent, TRP3_Extended, TRP3_Extended.Events.REFRESH_BAG)
        pcall(TRP3_Extended.TriggerEvent, TRP3_Extended, TRP3_Extended.Events.ON_OBJECT_UPDATED)
    end
end

-- Slave: keep the item's data, then wear it.
ns.Bonds:OnPartner("CD", "slave", function(bond, msg, key, addr)
    if bond.mode ~= "item" or Collar:ClassFor(bond) ~= msg.class or type(msg.data) ~= "table" then return end
    if not Collar:Available() then return end
    Collar:Learn(msg.class, msg.data, addr)
    if bond.awaitingItem and HaveClass(msg.class) then Give(bond) end   -- (not again, if it was asked for twice)
    Collar:Check()
end)

---------------------------------------------------------------------------
-- TRP3 profiles (slave side)
--
-- TRP3 keeps one inventory per profile. The collar belongs to the
-- character, so when the profile changes it moves to the new one, as worn
-- (or as carried) as it was. bond.itemAt is where it was last seen, which
-- is all that's left to go by when the old profile was deleted.
---------------------------------------------------------------------------
-- The current profile's id and data, or nil while TRP3 has none loaded.
function Collar:Profile()
    local p = API() and API().profile
    if not (p and p.getPlayerCurrentProfileID and p.getPlayerCurrentProfile) then return nil end
    local ok, id = pcall(p.getPlayerCurrentProfileID)
    local ok2, data = pcall(p.getPlayerCurrentProfile)
    if ok and ok2 and id and type(data) == "table" then return id, data end
    return nil
end

function Collar:ProfileByID(id)
    local p = API().profile
    local all = p.getProfiles and p.getProfiles()
    return id and all and all[id] or nil
end

-- fn(slot, container, slotID, depth) for every item in the other profiles.
function Collar:EachElsewhere(fn)
    local p = API().profile
    local _, current = self:Profile()
    for _, data in pairs(p.getProfiles and p.getProfiles() or {}) do
        if data ~= current and type(data.inventory) == "table" then Walk(data.inventory, 0, fn) end
    end
end

local function Follow(bond)
    local from, fromAt
    Collar:EachElsewhere(function(slot, _, slotID, depth)
        if slot.vars and slot.vars[Collar.VAR] == bond.id and fromAt ~= "equipped" then
            local n = tonumber(slotID)
            from, fromAt = slot, (depth == 0 and n and n <= 16) and "equipped" or "carried"
        end
    end)
    local was = bond.itemAt or fromAt
    if was and not Collar:Where(bond.id) then
        local ok, why, code
        if was == "equipped" then
            ok, why, code = Collar:Equip(bond, from)
        else
            Install()
            local done, result = pcall(API().inventory.addItem, nil, Collar:ClassFor(bond), Collar:ItemData(bond, from))
            ok = done and (result == nil or result == 0)
            why, code = tostring(result), "failed"
        end
        if not ok and bond.worn then
            Report(bond, bond.item and bond.item.name or "the collar", false, why, code)
            bond.noTRP3 = true   -- no room for it here: it works without the item until it's worn again
        end
    end
    if Collar:Where(bond.id) then
        Collar:EachElsewhere(function(slot, container, slotID)
            if slot.vars and slot.vars[Collar.VAR] == bond.id then container.content[slotID] = nil end
        end)
    end
end

-- Notices a new profile and brings the collars (and, through TRP3_PROFILE,
-- the weights) along. False while TRP3 has no profile to look in.
function Collar:CheckProfile()
    if not self:Available() then return false end
    local id = self:Profile()
    if not id then return false end
    local old = ns.db.trp3Profile
    if old == id then return true end
    ns.db.trp3Profile = id
    for _, bond in pairs(ns.db.bonds) do
        if bond.role == "slave" and bond.status == "active" and bond.mode == "item" then Follow(bond) end
    end
    ns:Fire("TRP3_PROFILE", old)
    return true
end

-- A collar working without its item (TRP3 Extended was off, or adding it
-- failed): tried again once a session, when its item can be had.
local tried = {}
local function TryAgain(bond)
    if tried[bond.id] then return end
    local want = Collar:ClassFor(bond)
    if want ~= Collar.DEFAULT_ID and not API().extended.classExists(want) and not ns.Net:Online(bond.partner) then return end
    tried[bond.id] = true
    Collar:Provide(bond)
end

---------------------------------------------------------------------------
-- Is it on? (slave side)
---------------------------------------------------------------------------
local function OnByRule(bond, where)
    if bond.wornRule == "carried" then return where ~= nil end
    return where == "equipped"
end

function Collar:Check()
    if ns.suspended then return end
    local available = self:Available()
    local ready = available and self:CheckProfile()
    for _, bond in pairs(ns.db.bonds) do
        if bond.role == "slave" and bond.status == "active" then
            local worn
            if bond.mode ~= "item" or not available then
                worn = true
            elseif not ready then
                worn = bond.worn   -- TRP3 has no profile loaded: nothing to go by
            else
                Refit(bond)
                local where = self:Where(bond.id)
                if where == "carried" and bond.autoEquip then
                    bond.autoEquip = nil
                    if self:Equip(bond) then where = "equipped" end
                elseif where == "equipped" then
                    bond.autoEquip = nil
                end
                if bond.noTRP3 and not OnByRule(bond, where) then
                    TryAgain(bond)
                    where = self:Where(bond.id)
                end
                bond.itemAt = where
                worn = OnByRule(bond, where)
                if worn then bond.noTRP3 = nil elseif bond.noTRP3 then worn = true end
            end
            if bond.worn ~= worn then
                local before = bond.worn
                bond.worn = worn
                ns.Bonds:ReportWorn(bond)
                if before ~= nil and bond.mode == "item" then
                    ns.Emotes:Send(bond, worn and "equip" or "remove")
                    ns.Bonds:Log(bond, worn and "You put the collar on." or "You took the collar off.")
                end
                ns.Bonds:Changed(bond)
                ns.Net:Beacon()
            end
        end
    end
end

ns:Every(3, function() if ns.db then Collar:Check() end end)   -- (TRP3 events catch most changes sooner)

---------------------------------------------------------------------------
-- TRP3 events: item used (open Collared), inventory changes (check now)
---------------------------------------------------------------------------
local hooked = false
local function Hook()
    if hooked then return end
    local api = API()
    if not (api and api.RegisterCallback and TRP3_Extended and TRP3_Extended.Events) then return end
    hooked = true
    local ev = TRP3_Extended.Events
    if ev.TRP3_ITEM_USED then
        api.RegisterCallback(TRP3_Extended, ev.TRP3_ITEM_USED, function(_, itemID)
            if not itemID or ns.suspended then return end
            local isCollar = itemID == Collar.DEFAULT_ID
            for _, b in pairs(ns.db.bonds) do
                if b.item and b.item.class == itemID then isCollar = true end
            end
            if isCollar and ns.MainWindow then ns.MainWindow:Open() end
        end)
    end
    local core = TRP3_Addon and TRP3_Addon.Events
    if core and core.REGISTER_PROFILES_LOADED then
        api.RegisterCallback(TRP3_Addon, core.REGISTER_PROFILES_LOADED, function() ns:After(0.1, function() Collar:Check() end) end)
    end
    for _, e in ipairs({ "ON_SLOT_SWAP", "ON_SLOT_REMOVE", "REFRESH_BAG" }) do
        if ev[e] then
            api.RegisterCallback(TRP3_Extended, ev[e], function() ns:After(0.1, function() Collar:Check() end) end)
        end
    end
end

ns:On("ADDON_LOADED", function(name)
    if name == "Collared" or name == "totalRP3" or name == "totalRP3_Extended" then Install(); Hook() end
end)
ns:On("PLAYER_ENTERING_WORLD", function() Install(); Hook(); ns:After(2, function() Collar:Check() end) end)

---------------------------------------------------------------------------
-- Tooltips: "Collared by ..." on players whose beacons say so.
-- With TRP3's own character tooltips on (its "Characters and companions
-- tooltip" module), the line goes on TRP3's tooltip and the game's tooltip
-- is left alone. Without them, it goes on the game's tooltip.
---------------------------------------------------------------------------
local function Global(name)
    if getglobal then return getglobal(name) end
    return _G[name]
end

-- The line for this unit, or nil
local function CollaredLine(unit)
    if ns.suspended or type(unit) ~= "string" then return nil end
    local ok, isPlayer = pcall(UnitIsPlayer, unit)
    if not ok or not ns.Plain(isPlayer) then return nil end
    local key, e = ns.Net:KeyForUnit(unit)
    if not e or type(e.cb) ~= "table" or not e.cb[1] then return nil end
    local names = {}
    for _, m in ipairs(e.cb) do table.insert(names, ns.Tokens:Name(m)) end
    return ns.Emotes.MARKER .. "Collared by " .. table.concat(names, ", ")
end

local function HasLine(tooltip, line)
    local name = tooltip.GetName and tooltip:GetName()
    if not name then return false end
    for i = 1, tooltip:NumLines() do
        local fs = Global(name .. "TextLeft" .. i)
        if fs and ns.Plain(fs:GetText()) == line then return true end
    end
    return false
end

-- Are TRP3's character tooltips showing instead of the game's?
local function TRP3TooltipsOn()
    if ns.IS112 or not TRP3_CharacterTooltip or not TRP3_API then return false end
    local m = TRP3_API.module
    if m and m.isModuleLoaded then return m.isModuleLoaded("trp3_tooltips") and true or false end
    local act = TRP3_Configuration and TRP3_Configuration.MODULE_ACTIVATION
    return not (act and act.trp3_tooltips == false)
end

-- The game's tooltip (TRP3 tooltips off, or no TRP3)
local function OnGameTooltip(tooltip, unit)
    if tooltip ~= GameTooltip or TRP3TooltipsOn() then return end
    if type(unit) ~= "string" then
        local ok, _, u = pcall(tooltip.GetUnit, tooltip)
        unit = ok and ns.Plain(u) or nil
    end
    local line = CollaredLine(unit)
    -- 1.12 can reach here twice for one tooltip (SetUnit and mouseover)
    if not line or HasLine(tooltip, line) then return end
    tooltip:AddLine(line, 0.91, 0.78, 0.42)
    tooltip:Show()
end

-- TRP3's character tooltip: TRP3 builds it from scratch and shows it each
-- time; the line goes on after, and Show() again sizes it to fit.
local addingToTRP3
local function OnTRP3Tooltip(tooltip)
    if addingToTRP3 or not TRP3TooltipsOn() then return end
    local unit = ns.Plain(tooltip.targetType)
    local line = CollaredLine(unit)
    if not line or HasLine(tooltip, line) then return end
    tooltip:AddLine(line, 0.91, 0.78, 0.42)
    addingToTRP3 = true
    pcall(tooltip.Show, tooltip)
    addingToTRP3 = false
end

local trp3Hooked
local function HookTRP3Tooltip()
    if trp3Hooked or ns.IS112 or not TRP3_CharacterTooltip or not hooksecurefunc then return end
    trp3Hooked = true
    hooksecurefunc(TRP3_CharacterTooltip, "Show", function(self)
        local ok, err = pcall(OnTRP3Tooltip, self)
        if not ok then ns:Debug("TRP3 tooltip: " .. tostring(err)) end
    end)
end
HookTRP3Tooltip()
ns:On("ADDON_LOADED", function(name) if name == "totalRP3" then HookTRP3Tooltip() end end)
ns:On("PLAYER_LOGIN", HookTRP3Tooltip)

local function SafeGameTooltip(tooltip, unit)
    local ok, err = pcall(OnGameTooltip, tooltip, unit)
    if not ok then ns:Debug("tooltip: " .. tostring(err)) end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
    -- (the post-call gets the tooltip's data table, not a unit: OnGameTooltip asks the tooltip)
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip) SafeGameTooltip(tooltip) end)
elseif ns.IS112 and GameTooltip and GameTooltip.SetUnit then
    -- 1.12: after the game fills in a unit's tooltip
    local setUnit = GameTooltip.SetUnit
    GameTooltip.SetUnit = function(self, unit)
        setUnit(self, unit)
        SafeGameTooltip(self, unit)
    end
    -- players in the world: the game fills the tooltip itself, no SetUnit
    ns:On("UPDATE_MOUSEOVER_UNIT", function()
        if GameTooltip:IsVisible() then SafeGameTooltip(GameTooltip, "mouseover") end
    end)
elseif GameTooltip and GameTooltip.HookScript then
    pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tooltip) SafeGameTooltip(tooltip) end)
end
