-- Collared: weights with Total RP 3: Extended (WoW Forever).
--
-- While a slave holds, TRP3 shows it two ways (each the master's to turn
-- off, Options > Weights):
--   The weight is a real TRP3 item: Collared's own for its size (1 kg to
--   20 kg), or the TRP3 item the master picked for that size, sent across
--   with its data the way a master's own collar is. It's held while it's
--   in one of the 16 character slots (or, if the master says so, anywhere
--   in the TRP3 inventory). Moving it out lets it go - without leave, as
--   if set down, or not at all, as the master chose. It's taken back when
--   it's set down unless the master lets the slave keep it. How fast it
--   tires them is the master's rate for the size, whatever the item weighs.
--   A TRP3 aura, "Holding ...", that anyone with TRP3 Extended sees when
--   they inspect the slave, even without Collared; its text follows the
--   tier. After it's set down, an "Aching arms" aura lasts as long as the
--   tiredness takes to fade.
-- The names are the master's (Weights:Names). Without TRP3 Extended, or
-- with it turned off in Options > Weights, holding works as before.

local ns = Collared
local W = ns.Weights
local T = {}
ns.WeightsTRP3 = T

T.VAR = "collaredWeight"
T.HOLD_AURA = "CollaredHoldingAura"
T.ACHE_AURA = "CollaredAchingAura"
T.ITEM = { light = "CollaredWeightLight", medium = "CollaredWeightMedium",
    heavy = "CollaredWeightHeavy", massive = "CollaredWeightMassive" }
local IS_ITEM = {}
for _, id in pairs(T.ITEM) do IS_ITEM[id] = true end
local ICON = { light = "INV_Stone_WeightStone_01", medium = "INV_Stone_WeightStone_02",
    heavy = "INV_Stone_WeightStone_04", massive = "INV_Stone_WeightStone_05" }
local MD = { MO = "NO", V = 1, CB = "Collared", SB = "Collared" }

local function API() return TRP3_API end
local Cap = W.Cap

-- Can it be used here? (TRP3 Extended loaded; the master wants an item)
function T:Ext() return ns.Collar and ns.Collar:Available() or false end

-- Kilograms in my TRP3 inventory (TRP3 keeps it in grams, worked out
-- whenever the inventory changes), or nil without TRP3 Extended.
function T:CarriedKg()
    if not self:Ext() then return nil end
    local inv = API().inventory
    local ok, g = pcall(function() return inv.getContainerWeight and inv.getContainerWeight() end)
    g = ok and tonumber(g)
    return g and g / 1000 or nil
end
function T:On(bond) return self:Ext() and W:Cfg(bond).trp3 or false end
function T:Auras(bond)
    local api = API()
    if bond and not W:Cfg(bond).aura then return false end
    return api and api.extended and api.extended.auras and api.extended.auras.apply and true or false
end

-- The TRP3 item class for a size: the master's pick, or Collared's own.
function T:ClassFor(bond, size)
    local sz = W:Cfg(bond).sizes[size]
    return sz and sz.item and sz.item.class or T.ITEM[size], sz and sz.item and true or false
end

local function NoArticle(s) return (string.gsub(s or "", "^[Aa]n? ", "")) end

---------------------------------------------------------------------------
-- The item and aura classes, named in the bond's words
---------------------------------------------------------------------------
local function Register(id, class)
    local db, api = TRP3_DB, API()
    if not db then return end
    if db.inner then db.inner[id] = class end
    if db.global and api and api.extended and api.extended.registerObject and db.global[id] ~= class then
        pcall(api.extended.registerObject, id, class, 0)
    end
end

-- (Re)registers the classes with this bond's names. A class already known
-- is renamed in place, so items and auras that exist follow along.
function T:Install(bond)
    local n = W:Names(bond)
    local api = API()
    local function Get(id) return api and api.extended and api.extended.classExists and api.extended.classExists(id) and api.extended.getClass(id) end
    for _, w in ipairs(W.WEIGHTS) do
        local id = T.ITEM[w.id]
        local class = Get(id) or (TRP3_DB and TRP3_DB.inner and TRP3_DB.inner[id])
        if type(class) ~= "table" or not class.BA then
            class = { TY = "IT", securityLevel = 3, BA = {}, US = { SC = "onUse", AC = "Check" }, SC = { onUse = { ST = {} } }, MD = MD }
        end
        class.BA.NA = Cap(NoArticle(n[w.id .. "Flavor"]))
        class.BA.DE = W:Say(bond, "itemtext")
        class.BA.IC = ICON[w.id]
        class.BA.QA = 1
        class.BA.WE = w.grams
        class.BA.VA = 0
        class.BA.US = true
        class.BA.LE = "Collared"
        class.BA.RI = W:Say(bond, "itemuse")
        Register(id, class)
    end
    local hold = Get(T.HOLD_AURA) or (TRP3_DB and TRP3_DB.inner and TRP3_DB.inner[T.HOLD_AURA])
    if type(hold) ~= "table" or not hold.BA then hold = { TY = "AU", securityLevel = 3, BA = {}, MD = MD } end
    hold.BA.NA = W:Say(bond, "aurahold")
    hold.BA.DE = "${desc}"
    hold.BA.CA = "Collared"
    hold.BA.IC = ICON.heavy
    hold.BA.HE, hold.BA.CC, hold.BA.WE = false, false, true
    hold.BA.DU = nil
    Register(T.HOLD_AURA, hold)
    local ache = Get(T.ACHE_AURA) or (TRP3_DB and TRP3_DB.inner and TRP3_DB.inner[T.ACHE_AURA])
    if type(ache) ~= "table" or not ache.BA then ache = { TY = "AU", securityLevel = 3, BA = {}, MD = MD } end
    ache.BA.NA = W:Say(bond, "auraache")
    ache.BA.DE = "${desc}"
    ache.BA.CA = "Collared"
    ache.BA.IC = "Ability_Warrior_EndlessRage"
    ache.BA.HE, ache.BA.CC, ache.BA.WE = false, false, true
    Register(T.ACHE_AURA, ache)
end

---------------------------------------------------------------------------
-- Auras
---------------------------------------------------------------------------
local function HoldText(bond, s)
    return W:Say(bond, "auraholdtext")
end

local function SetDesc(id, text)
    local au = API().extended.auras
    if au.setVariable then pcall(au.setVariable, id, "=", "desc", text) end
end

function T:ShowHolding(bond, s)
    if not self:Auras(bond) then return end
    local au = API().extended.auras
    if au.remove and au.isActive and au.isActive(T.ACHE_AURA) then pcall(au.remove, T.ACHE_AURA) end
    pcall(au.apply, T.HOLD_AURA)
    SetDesc(T.HOLD_AURA, HoldText(bond, s))
end

function T:ShowAching(bond, s)
    local au = self:Auras() and API().extended.auras
    if au and au.remove then pcall(au.remove, T.HOLD_AURA) end
    if not self:Auras(bond) then return end
    local t = s.tired or 0
    if t <= 0 then return end
    local c = W:Cfg(bond)
    local secs = math.floor(c.fadeAfter + t / c.fadeRate + 0.5)
    local class = API().extended.getClass(T.ACHE_AURA)
    if class and class.BA then class.BA.DU = secs end
    pcall(au.apply, T.ACHE_AURA, "=")
    if au.setDuration then pcall(au.setDuration, T.ACHE_AURA, secs, "=") end
    local n = W:Names(bond)
    SetDesc(T.ACHE_AURA, W:Say(bond, "auraachetext"))
end

---------------------------------------------------------------------------
-- The item
---------------------------------------------------------------------------
-- Every copy of a bond's weight in my TRP3 inventory: { container, slotID, slot, depth }
local function Copies(bondID)
    local out = {}
    local ok, inv = pcall(API().inventory.getInventory)
    if not ok or not inv then return out end
    ns.Collar.Walk(inv, 0, function(slot, container, slotID, depth)
        if slot.vars and slot.vars[T.VAR] and (not bondID or slot.vars[T.VAR] == bondID) then
            table.insert(out, { container = container, slotID = slotID, slot = slot, depth = depth })
        end
    end)
    return out
end

-- Is it held? In a character slot, or (the master's "carried") anywhere.
local function InHand(bondID, carried)
    for _, c in ipairs(Copies(bondID)) do
        local n = tonumber(c.slotID)
        if carried or (c.depth == 0 and n and n >= 1 and n <= 16) then return true end
    end
    return false
end

local function RemoveCopies(bondID)
    local inv = API().inventory
    for _, c in ipairs(Copies(bondID)) do
        if inv.removeSlotContent then
            pcall(inv.removeSlotContent, c.container, c.slotID, c.slot)
        else
            c.container.content[c.slotID] = nil
        end
    end
end

-- Puts this size's item into a free character slot (or the bags, when the
-- master lets it be carried). True once it's held. The master's own item
-- is asked for first if this TRP3 doesn't know it yet.
function T:GiveItem(bond, s)
    local api = API()
    local c = W:Cfg(bond)
    local class, custom = self:ClassFor(bond, s.w)
    RemoveCopies(bond.id)
    if custom and not (api.extended.classExists and api.extended.classExists(class)) then
        s.waiting = class
        ns.Bonds:Send(bond, { op = "WIQ", class = class })
        return false
    end
    s.waiting = nil
    local free = ns.Collar:FreeCharacterSlot()
    if not free and c.slots ~= "carried" then
        ns:Print("Your 16 TRP3 character slots are full, so the " .. W:Names(bond).weight .. " isn't a TRP3 item this time.")
        return false
    end
    local inv = api.inventory.getInventory()
    local ok, result
    if free then ok, result = pcall(api.inventory.addItem, inv, class, { vars = { [T.VAR] = bond.id } }, false, free)
    else ok, result = pcall(api.inventory.addItem, nil, class, { vars = { [T.VAR] = bond.id } }) end
    if not ok or (result ~= nil and result ~= 0) then return false end
    return InHand(bond.id, c.slots == "carried")
end

-- Master: the data of a TRP3 item I picked for one of this bond's sizes.
ns.Bonds:OnPartner("WIQ", "master", function(bond, msg)
    if not T:Ext() or type(msg.class) ~= "string" then return end
    local mine = false
    for _, sz in pairs(W:Cfg(bond).sizes) do if sz.item and sz.item.class == msg.class then mine = true end end
    if not mine then return end
    local class = API().extended.getClass(msg.class)
    if not class or class.missing then
        ns:Print("Couldn't send " .. msg.class .. ": it's no longer in your TRP3 database.")
        return
    end
    ns.Bonds:Send(bond, { op = "WID", class = msg.class, data = class })
end)

-- Slave: keep it the way TRP3 keeps traded items, then hold it.
ns.Bonds:OnPartner("WID", "slave", function(bond, msg, key, addr)
    if not T:Ext() or type(msg.class) ~= "string" or type(msg.data) ~= "table" then return end
    local s = W.mine[bond.id]
    if not (s and s.w and s.waiting == msg.class) then return end
    ns.Collar:Learn(msg.class, msg.data, addr)
    s.item = T:GiveItem(bond, s) or nil
end)

---------------------------------------------------------------------------
-- What Weights.lua tells it
---------------------------------------------------------------------------
function T:Taken(bond, s)
    s.item, s.waiting = nil, nil
    if not self:Ext() then return end
    self:Install(bond)
    if self:On(bond) then s.item = self:GiveItem(bond, s) or nil end
    self:ShowHolding(bond, s)
end

function T:TierChanged(bond, s)
    if self:Ext() and self:Auras(bond) then SetDesc(T.HOLD_AURA, HoldText(bond, s)) end
end

function T:Released(bond, s)
    s.item, s.waiting = nil, nil
    if not self:Ext() then return end
    if not W:Cfg(bond).keepItem then RemoveCopies(bond.id) end
    -- another bond may still have them holding
    for id, o in pairs(W.mine) do
        if o.w and id ~= bond.id then
            local b = ns.db.bonds[id]
            if b then self:ShowHolding(b, o) end
            return
        end
    end
    self:ShowAching(bond, s)
end

-- Moving the weight out of the character slots (or destroying it): what
-- the master chose - without leave, as if set down, or nothing.
ns:Every(2, function()
    -- (a new TRP3 profile is another inventory: the weight comes along first)
    if not ns.db or not ns.Collar:CheckProfile() then return end
    for id, s in pairs(W.mine) do
        local b = ns.db.bonds[id]
        if b and s.w and s.item then
            local c = W:Cfg(b)
            if not InHand(id, c.slots == "carried") then
                local n = W:Names(b)
                if c.letGo == "disobey" then
                    W:Release(b, s, "wtletgo", Cap(n.weight) .. " " .. n.setdownpast .. " " .. n.withoutleave)
                elseif c.letGo == "setdown" then
                    W:Release(b, s, "wtsetdown", Cap(n.weight) .. " " .. n.setdownpast .. " (moved out)")
                else
                    s.item = nil   -- holding goes on, without the item
                end
            end
        end
    end
end)

-- TRP3 has to know the classes from the start, held or not: it drops auras
-- it doesn't know while it loads, and shows a kept weight as a missing item.
local function InstallAny()
    local bond
    for id in pairs(W.mine) do bond = bond or ns.db.bonds[id] end
    for _, b in pairs(ns.db.bonds) do
        if b.role == "slave" and b.status == "active" then bond = bond or b end
    end
    T:Install(bond)
end
ns:Listen("DB_READY", InstallAny)

-- At login: copies and auras no hold needs any more are cleared away.
local function Tidy()
    if not ns.db or not T:Ext() then return end
    InstallAny()
    local holding = false
    for _, c in ipairs(Copies(nil)) do
        local id = c.slot.vars[T.VAR]
        local s = W.mine[id]
        local b = ns.db.bonds[id]
        local keep = b and W:Cfg(b).keepItem
        if not (s and s.w and s.item) and not keep then
            pcall(API().inventory.removeSlotContent, c.container, c.slotID, c.slot)
        end
    end
    for id, s in pairs(W.mine) do
        if s.w then
            holding = true
            local b = ns.db.bonds[id]
            if b then T:Install(b); T:ShowHolding(b, s) end
        end
    end
    if not holding and T:Auras() and API().extended.auras.isActive and API().extended.auras.isActive(T.HOLD_AURA) then
        pcall(API().extended.auras.remove, T.HOLD_AURA)
    end
end

-- Another TRP3 profile: what's held moves there, item and aura, and the
-- aching goes with it. old: the id of the profile left, if it's still there.
ns:Listen("TRP3_PROFILE", function(old)
    for id, s in pairs(W.mine) do
        local b = ns.db.bonds[id]
        if b and s.w and s.item and not InHand(id, W:Cfg(b).slots == "carried") then
            T:Install(b)
            s.item = T:GiveItem(b, s) or nil
        end
    end
    ns.Collar:EachElsewhere(function(slot, container, slotID)
        local id = slot.vars and slot.vars[T.VAR]
        local b = id and ns.db.bonds[id]
        local s = id and W.mine[id]
        if b and ((s and s.w) or not W:Cfg(b).keepItem) then container.content[slotID] = nil end
    end)
    local _, current = ns.Collar:Profile()
    local left = ns.Collar:ProfileByID(old)
    if left and left ~= current and type(left.auras) == "table" then
        for i = ns.getn(left.auras), 1, -1 do
            local id = left.auras[i].id
            if id == T.HOLD_AURA or id == T.ACHE_AURA then table.remove(left.auras, i) end
        end
    end
    Tidy()
    if not T:Auras() then return end
    local aching, most = nil, 0
    for id, s in pairs(W.mine) do
        local b = ns.db.bonds[id]
        if s.w then return end
        local t = b and W:Now(s, b) or 0
        if t > most then aching, most = b, t end
    end
    if aching and not API().extended.auras.isActive(T.ACHE_AURA) then T:ShowAching(aching, { tired = most }) end
end)

local hooked
local function Hook()
    if hooked then return end
    local api = API()
    if not (api and api.RegisterCallback and TRP3_Extended and TRP3_Extended.Events and TRP3_Extended.Events.TRP3_ITEM_USED) then return end
    hooked = true
    api.RegisterCallback(TRP3_Extended, TRP3_Extended.Events.TRP3_ITEM_USED, function(_, itemID)
        if ns.suspended then return end
        local mine = IS_ITEM[itemID]
        for id, s in pairs(W.mine) do
            local b = ns.db.bonds[id]
            if s.w and b and T:ClassFor(b, s.w) == itemID then mine = true end
        end
        if not mine then return end
        local t, bond = W:MyTired()
        local n = W:Names(bond)
        ns:Print(Cap(n.tiredness) .. ": " .. string.lower(W:Word(t, bond)) .. ".")
    end)
end

ns:On("PLAYER_ENTERING_WORLD", function()
    ns:After(3, function() Hook(); Tidy() end)
end)
