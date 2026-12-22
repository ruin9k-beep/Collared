-- Collared: Strip. The master orders the slave out of one piece of gear, or
-- out of everything that shows on the character. The slave's Collared
-- takes it off into the bags, after counting the free bag space: only what
-- fits comes off, and the master is told what stayed on and why.
--   Strip:Order(bond, slots)      master: slots = "all" or { slot id, ... }
--   master -> slave  SG  { slots }
--   slave -> master  SGR { done = { slot ids }, left = { { s = slot id, why } } }
-- Armor can't be changed in combat or while dead, so those are refused.
-- If the game won't move gear without a keypress, what's left waits on the
-- slave's Obey button.
--
-- Pants (the Spank panel): the master pulls the slave's pants down (their
-- leg armor comes off into the bags, the same way) and back up (the very
-- piece Collared took off goes back on).
--   master -> slave  PN  { down = true / false }
--   slave -> master  PNR { down, ok, why }
--
-- Dress: the master has the slave put back on everything Collared took off,
-- or put on any piece of gear from their bags (rings, trinkets and
-- one-handed weapons into the slot the master picks).
--   master -> slave  WQ  {}                     what can you wear?
--   slave -> master  WR  { w = wardrobe }
--   master -> slave  DR  { all = true } or { b, s, item = item id, slot }
--   slave -> master  DRR { done = { slot ids }, left = { { s, why } }, all, w = wardrobe, gear }
-- wardrobe: { items = { { b, s, id, n, q, ic, f = { slot ids it fits }, st = slot it was stripped from } },
--             stripped = { slot ids Collared took off that can go back on } }

local ns = Collared
local Strip = {}
ns.Strip = Strip

-- The pieces that show on a character, in the order they come off:
-- { slot id, name, what the emote calls it }
Strip.SLOTS = {
    { 16, "Main hand", "weapon" }, { 17, "Off hand", "off-hand" }, { 1, "Head", "helm" },
    { 15, "Back", "cloak" }, { 3, "Shoulders", "shoulder guards" }, { 10, "Hands", "gloves" },
    { 9, "Wrists", "bracers" }, { 6, "Waist", "belt" }, { 8, "Feet", "boots" },
    { 7, "Legs", "leggings" }, { 5, "Chest", "chest piece" }, { 19, "Tabard", "tabard" },
    { 4, "Shirt", "shirt" },
}
Strip.BY_SLOT = {}
for _, s in ipairs(Strip.SLOTS) do Strip.BY_SLOT[s[1]] = s end

-- Every slot Collared can dress (the visible ones, and jewelry, trinkets
-- and the ranged slot), and the order pieces go on in.
Strip.SLOT_INFO = {
    [2] = { 2, "Neck", "necklace" }, [11] = { 11, "Finger 1", "ring" }, [12] = { 12, "Finger 2", "ring" },
    [13] = { 13, "Trinket 1", "trinket" }, [14] = { 14, "Trinket 2", "trinket" }, [18] = { 18, "Ranged", "ranged weapon" },
}
for _, s in ipairs(Strip.SLOTS) do Strip.SLOT_INFO[s[1]] = s end
Strip.DRESS_ORDER = { 4, 19, 5, 7, 8, 6, 9, 10, 3, 15, 1, 2, 11, 12, 13, 14, 16, 17, 18 }

function Strip:SlotName(slot) local d = self.SLOT_INFO[tonumber(slot)]; return d and d[2] or "?" end
function Strip:SlotWord(slot) local d = self.SLOT_INFO[tonumber(slot)]; return d and d[3] or "gear" end

-- Which slots a kind of gear goes in.
local FITS = {
    INVTYPE_HEAD = { 1 }, INVTYPE_NECK = { 2 }, INVTYPE_SHOULDER = { 3 }, INVTYPE_BODY = { 4 },
    INVTYPE_CHEST = { 5 }, INVTYPE_ROBE = { 5 }, INVTYPE_WAIST = { 6 }, INVTYPE_LEGS = { 7 },
    INVTYPE_FEET = { 8 }, INVTYPE_WRIST = { 9 }, INVTYPE_HAND = { 10 }, INVTYPE_FINGER = { 11, 12 },
    INVTYPE_TRINKET = { 13, 14 }, INVTYPE_CLOAK = { 15 }, INVTYPE_WEAPON = { 16, 17 },
    INVTYPE_2HWEAPON = { 16 }, INVTYPE_WEAPONMAINHAND = { 16 }, INVTYPE_SHIELD = { 17 },
    INVTYPE_WEAPONOFFHAND = { 17 }, INVTYPE_HOLDABLE = { 17 }, INVTYPE_RANGED = { 18 },
    INVTYPE_RANGEDRIGHT = { 18 }, INVTYPE_THROWN = { 18 }, INVTYPE_RELIC = { 18 }, INVTYPE_TABARD = { 19 },
}

local function Worn(slot) return ns.GearID(slot) end

-- What this character wears in the visible slots: { { s = slot, id = item id } }
function Strip:MyGear()
    local out = {}
    for _, s in ipairs(self.SLOTS) do
        local id = Worn(s[1])
        if id then table.insert(out, { s = s[1], id = id }) end
    end
    return out
end

-- Why gear can't be changed right now, or nil.
local function CantChange()
    if ns.InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) then return "in combat" end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return "dead" end
    if UnitOnTaxi and UnitOnTaxi("player") then return "on a flight" end
    return nil
end

-- Empty slots in bags that take any item (no profession bags).
local function FreeBagSlots()
    local out = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local _, family = ns.BagFree(bag)
        if family == 0 then
            for slot = 1, ns.BagSlots(bag) do
                if not ns.BagLink(bag, slot) then table.insert(out, { bag, slot }) end
            end
        end
    end
    return out
end
Strip.FreeBagSlots = FreeBagSlots

-- Which of these slots to take off, and where each piece goes. Pieces with
-- no free bag slot stay on.
local function Plan(slots, left)
    local wanted = {}
    if slots == "all" then
        for _, s in ipairs(Strip.SLOTS) do table.insert(wanted, s[1]) end
    else
        for _, id in ipairs(type(slots) == "table" and slots or {}) do
            id = tonumber(id)
            if id and Strip.BY_SLOT[id] then table.insert(wanted, id) end
        end
    end
    local free, plan = FreeBagSlots(), {}
    for _, slot in ipairs(wanted) do
        if Worn(slot) then
            local spot = table.remove(free, 1)
            if spot then table.insert(plan, { slot = slot, bag = spot[1], bslot = spot[2] })
            else table.insert(left, { s = slot, why = "no bag space" }) end
        end
    end
    return plan
end

local function TakeOff(p)
    p.link = GetInventoryItemLink and GetInventoryItemLink("player", p.slot)
    ClearCursor()
    PickupInventoryItem(p.slot)
    if CursorHasItem and not CursorHasItem() then return end
    ns.Control.Pickup(p.bag, p.bslot)
    ClearCursor()   -- anything still held goes back where it was
end

-- The emote's word for what came off.
local function Gear(done, all)
    if all or ns.len(done) ~= 1 then return "gear" end
    return Strip.BY_SLOT[done[1]][3]
end

-- What a strip tells the master, and posts: report(bond, done, left, all).
local function StripReport(bond, done, left, all)
    if done[1] then ns.Emotes:Send(bond, "strip", { gear = Gear(done, all) }) end
    ns.Bonds:Send(bond, { op = "SGR", done = done, left = left })
    local names = {}
    for _, s in ipairs(done) do table.insert(names, Strip.BY_SLOT[s][3]) end
    ns.Bonds:Log(bond, "Stripped" .. (names[1] and (": " .. table.concat(names, ", ")) or ": nothing came off") ..
        (left[1] and (" (" .. ns.len(left) .. " stayed on)") or ""))
end

-- Takes off what the plan says (all at once, so it works inside an Obey
-- press too), then looks a moment later at what actually came off.
-- o: all, viaObey, report (StripReport unless given), label (for Obey)
local function Run(bond, plan, left, o)
    for _, p in ipairs(plan) do pcall(TakeOff, p) end
    ns:After(1, function()
        if not ns.Bonds:Get(bond.id) then return end
        local done, stuck = {}, {}
        for _, p in ipairs(plan) do
            if Worn(p.slot) then table.insert(stuck, p.slot)
            else
                table.insert(done, p.slot)
                if p.link then ns.db.stripped[p.slot] = p.link end   -- for putting it back on
            end
        end
        if stuck[1] and not o.viaObey then
            -- the game wants a keypress: the slave's next Obey press does the rest
            local name = ns.Tokens:Name(bond.partner)
            for _, s in ipairs(stuck) do table.insert(left, { s = s, why = "waiting for the Obey press" }) end
            ns.Obey:Push({ kind = "strip", bond = bond, label = (o.label or "Strip") .. " for " .. name, expires = GetTime() + 120,
                run = function() Strip:Do(bond, stuck, { all = o.all, viaObey = true, report = o.report, label = o.label }) end }, true)
            if ns.HUD then ns.HUD:Banner(name .. " orders you to strip", "Press Obey to take it off"); ns.HUD:Flash() end
        else
            for _, s in ipairs(stuck) do table.insert(left, { s = s, why = "the game wouldn't move it" }) end
        end
        local report = o.report or StripReport
        report(bond, done, left, o.all)
    end)
end

-- Slave: take off these slots ("all" or a list) for this bond.
-- o (optional): all, viaObey, report, label, what (for a refusal)
function Strip:Do(bond, slots, o)
    o = o or {}
    o.all = o.all or slots == "all"
    local why = CantChange()
    if why then ns.Bonds:Refuse(bond, o.what or "strip", why) return end
    local left = {}
    local plan = Plan(slots, left)
    if not plan[1] and not left[1] then
        local report = o.report or StripReport
        report(bond, {}, {}, o.all)
        return
    end
    Run(bond, plan, left, o)
end

local BagLink = ns.BagLink

local function LinkID(link) return link and tonumber(ns.match(link, "item:(%d+)")) or nil end

-- Where a piece is in my bags, by its item link (or, failing that, by its
-- item id).
local function FindInBags(link, id)
    local byID
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, ns.Control.BagSlots(bag) do
            local l = BagLink(bag, slot)
            if l and link and l == link then return bag, slot, l end
            if l and id and not byID and LinkID(l) == id then byID = { bag, slot, l } end
        end
    end
    if byID then return byID[1], byID[2], byID[3] end
end

-- The slots a piece of gear goes in (nil if it isn't gear), and its kind.
local function Fits(id)
    local _, _, loc = ns.ItemInfo(id)
    local fits = loc and FITS[loc]
    if fits and loc == "INVTYPE_WEAPON" and not ns.CanDualWield() then fits = { 16 } end
    return fits, loc
end

local WARDROBE_MAX = 60

-- Slave: the gear in my bags, and what Collared took off that can go back on.
function Strip:MyWardrobe()
    local items, strippedBy = {}, {}
    for slot, link in pairs(ns.db.stripped) do strippedBy[link] = slot end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, ns.Control.BagSlots(bag) do
            local id, _, quality, _, _, icon = ns.Control.ItemInfo(bag, slot)
            local fits = id and Fits(id)
            if fits and ns.len(items) < WARDROBE_MAX then
                local link = BagLink(bag, slot)
                local name = ns.ItemInfo(id) or (link and ns.match(link, "%[(.-)%]"))
                table.insert(items, { b = bag, s = slot, id = id, n = name, q = quality, ic = icon, f = fits,
                    st = link and strippedBy[link] or nil })
            end
        end
    end
    local stripped = {}
    for slot, link in pairs(ns.db.stripped) do
        if not Worn(slot) and FindInBags(link) then table.insert(stripped, slot) end
    end
    table.sort(stripped)
    return { items = items, stripped = stripped }
end

-- Slave: put these pieces on, all at once (so it works inside an Obey
-- press too), then look a moment later at what's on. jobs: { { slot, link,
-- id } }. o: report(done, left), viaObey, label, banner
local function Dress(bond, jobs, o)
    local done, left, tried = {}, {}, {}
    for _, j in ipairs(jobs) do local j = j
        if Worn(j.slot) == j.id then table.insert(done, j.slot)
        else
            local bag, bslot = FindInBags(j.link, j.id)
            if not bag then table.insert(left, { s = j.slot, why = "it's not in their bags any more" })
            else
                pcall(function()
                    ClearCursor()
                    ns.Control.Pickup(bag, bslot)
                    if EquipCursorItem then EquipCursorItem(j.slot) else PickupInventoryItem(j.slot) end
                    ClearCursor()
                end)
                table.insert(tried, j)
            end
        end
    end
    local function Finish()
        for _, s in ipairs(done) do ns.db.stripped[s] = nil end
        o.report(done, left)
    end
    if not tried[1] then Finish() return end
    ns:After(1, function()
        if not ns.Bonds:Get(bond.id) then return end
        local stuck = {}
        for _, j in ipairs(tried) do
            if Worn(j.slot) == j.id then table.insert(done, j.slot) else table.insert(stuck, j) end
        end
        if stuck[1] and not o.viaObey then
            -- the game wants a keypress: the slave's next Obey press does the rest
            local name = ns.Tokens:Name(bond.partner)
            for _, j in ipairs(stuck) do table.insert(left, { s = j.slot, why = "waiting for the Obey press" }) end
            ns.Obey:Push({ kind = "strip", bond = bond, label = (o.label or "Dress") .. " for " .. name, expires = GetTime() + 120,
                run = function()
                    local why = CantChange()
                    if not why then Dress(bond, stuck, { viaObey = true, report = o.report, label = o.label }) return end
                    local l = {}
                    for _, j in ipairs(stuck) do table.insert(l, { s = j.slot, why = why }) end
                    o.report({}, l)
                end }, true)
            if ns.HUD then ns.HUD:Banner(o.banner or (name .. " orders you to dress"), "Press Obey to put it on"); ns.HUD:Flash() end
        else
            for _, j in ipairs(stuck) do table.insert(left, { s = j.slot, why = "the game wouldn't put it on" }) end
        end
        Finish()
    end)
end

-- Slave: put back on the piece Collared last took off from this slot.
-- report(ok, why) once it's known.
function Strip:PutOn(bond, slot, report)
    local why = CantChange()
    if why then report(false, why) return end
    if Worn(slot) then report(true) return end
    local link = ns.db.stripped[slot]
    if not (link and FindInBags(link)) then
        report(false, link and "it's not in their bags any more" or "there's nothing to put back on")
        return
    end
    Dress(bond, { { slot = slot, link = link, id = LinkID(link) } }, {
        banner = ns.Tokens:Name(bond.partner) .. " lets you dress",
        report = function(done, left) report(done[1] ~= nil, (not done[1]) and left[1] and left[1].why or nil) end })
end

-- What a dress tells the master, and posts.
local function DressReport(bond, done, left, all)
    if done[1] then ns.Emotes:Send(bond, "dress", { gear = (all or ns.len(done) ~= 1) and "gear" or Strip:SlotWord(done[1]) }) end
    ns.Bonds:Send(bond, { op = "DRR", done = done, left = left, all = all, w = Strip:MyWardrobe(), gear = Strip:MyGear() })
    local names = {}
    for _, s in ipairs(done) do table.insert(names, Strip:SlotWord(s)) end
    ns.Bonds:Log(bond, "Dressed" .. (names[1] and (": " .. table.concat(names, ", ")) or ": nothing went on") ..
        (left[1] and (" (" .. ns.len(left) .. " didn't)") or ""))
end

ns.Bonds:OnPartner("SG", "slave", function(bond, msg, key)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "strip", why) return end
    ns.Bonds:Log(bond, ns.Tokens:Name(key) .. " ordered you to strip.")
    Strip:Do(bond, msg.slots == "all" and "all" or msg.slots)
end)

ns.Bonds:OnPartner("WQ", "slave", function(bond, msg, key)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "wardrobe", why) return end
    ns.Bonds:Send(bond, { op = "WR", w = Strip:MyWardrobe() })
end)

-- Slave: dress as ordered: everything Collared took off, or one piece from
-- the bags into one slot.
ns.Bonds:OnPartner("DR", "slave", function(bond, msg, key)
    local why = ns.Bonds:Why(bond, "in") or CantChange()
    if why then ns.Bonds:Refuse(bond, "dress", why) return end
    ns.Bonds:Log(bond, ns.Tokens:Name(key) .. " ordered you to dress.")
    local all = msg.all and true or nil
    local jobs, left = {}, {}
    if all then
        for _, slot in ipairs(Strip.DRESS_ORDER) do
            local link = ns.db.stripped[slot]
            if link then
                if Worn(slot) then ns.db.stripped[slot] = nil           -- something else went on there since
                elseif FindInBags(link) then table.insert(jobs, { slot = slot, link = link, id = LinkID(link) })
                else ns.db.stripped[slot] = nil; table.insert(left, { s = slot, why = "it's not in their bags any more" }) end
            end
        end
    else
        local slot, id = tonumber(msg.slot), tonumber(msg.item)
        local bag, bslot = tonumber(msg.b), tonumber(msg.s)
        local link = bag and bslot and BagLink(bag, bslot)
        if LinkID(link) ~= id then
            link = nil
            if id then
                local _, _, found = FindInBags(nil, id)   -- a lone call: all 3 returns land
                link = found
            end
        end
        local fits, loc
        if id then fits, loc = Fits(id) end
        local goes = false
        for _, f in ipairs(fits or {}) do if f == slot then goes = true end end
        if not slot then
        elseif not link then table.insert(left, { s = slot, why = "it's not in their bags any more" })
        elseif not goes then table.insert(left, { s = slot, why = "it doesn't go there" })
        elseif loc == "INVTYPE_2HWEAPON" and Worn(17) and not FreeBagSlots()[1] then
            table.insert(left, { s = slot, why = "no bag space for the off-hand" })
        else
            table.insert(jobs, { slot = slot, link = link, id = id })
        end
    end
    local first = left
    Dress(bond, jobs, { report = function(done, l)
        for _, x in ipairs(first) do table.insert(l, x) end
        first = {}
        DressReport(bond, done, l, all)
    end })
end)

local LEGS = 7

-- Slave: pants down or back up.
Strip.bared = {}   -- [bond id] = true while my pants are down (slave side: ambient flavor)
ns.Bonds:OnPartner("PN", "slave", function(bond, msg, key)
    local down = msg.down and true or false
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, down and "pants down" or "pants up", why) return end
    local function Tell(ok, why)
        ns.Bonds:Send(bond, { op = "PNR", down = down, ok = ok, why = why })
        ns.Bonds:Log(bond, (down and "Pants down" or "Pants up") .. (ok and "" or (" - " .. tostring(why))))
    end
    if down then
        if not Worn(LEGS) then Tell(false, "not wearing any") return end
        Strip:Do(bond, { LEGS }, { what = "pants down", label = "Pants down", report = function(b, done, left)
            if done[1] then Strip.bared[b.id] = true; ns.Spank:React(b, "SP_BARED", "bared") end
            Tell(done[1] ~= nil, left[1] and left[1].why or nil)
        end })
    else
        Strip:PutOn(bond, LEGS, function(ok, why)
            if ok then Strip.bared[bond.id] = nil; ns.Spank:React(bond, "SP_COVERED", "covered") end
            Tell(ok, why)
        end)
    end
end)

---------------------------------------------------------------------------
-- Master
---------------------------------------------------------------------------
function Strip:Order(bond, slots)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    local what = slots == "all" and "gear" or (self.BY_SLOT[slots[1]] and self.BY_SLOT[slots[1]][3]) or "gear"
    ns.Emotes:Send(bond, "striporder", { gear = what })
    ns.Bonds:Send(bond, { op = "SG", slots = slots })
    ns.Bonds:Log(bond, "Strip: " .. (slots == "all" and "everything visible" or what))
    return true
end

-- Dress: what they can wear, then everything you stripped or one piece.
Strip.wardrobe = {}   -- [bond id] = { items, stripped, at } or { why, at }, as the slave's Collared last said

function Strip:AskWardrobe(bond)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    ns.Bonds:Send(bond, { op = "WQ" })
    return true
end

-- item nil: everything Collared took off them. item: a wardrobe entry, and the slot it goes in.
function Strip:Dress(bond, item, slot)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    if item then
        ns.Emotes:Send(bond, "dressorder", { gear = self:SlotWord(slot) })
        ns.Bonds:Send(bond, { op = "DR", b = item.b, s = item.s, item = item.id, slot = slot })
        ns.Bonds:Log(bond, "Dress: " .. tostring(item.n or ("item " .. tostring(item.id))) .. " (" .. self:SlotName(slot) .. ")")
    else
        ns.Emotes:Send(bond, "dressorder", { gear = "gear" })
        ns.Bonds:Send(bond, { op = "DR", all = true })
        ns.Bonds:Log(bond, "Dress: everything you stripped")
    end
    return true
end

-- A partner's wardrobe report is not trusted field by field (same policy as
-- CleanGear/CleanBags): the Dress window shows n/q/ic and feeds id to
-- GetItemInfo, and the DR order echoes b/s/slot back over the wire.
local function CleanWardrobe(w)
    if type(w) ~= "table" then return end
    local items = {}
    if type(w.items) == "table" then
        for _, it in ipairs(w.items) do
            if ns.getn(items) >= 500 then break end
            if type(it) == "table" then
                local id = tonumber(it.id)
                if id then
                    local fits = {}
                    if type(it.f) == "table" then
                        for _, s in ipairs(it.f) do
                            local n = tonumber(s)
                            if n and n >= 0 and n <= 24 then table.insert(fits, n) end
                            if ns.getn(fits) >= 4 then break end
                        end
                    end
                    table.insert(items, { b = tonumber(it.b), s = tonumber(it.s), id = id,
                        n = type(it.n) == "string" and it.n or nil,
                        q = tonumber(it.q) or 1,
                        ic = type(it.ic) == "string" and it.ic or nil,
                        f = fits, st = tonumber(it.st) or nil })
                end
            end
        end
    end
    local stripped = {}
    if type(w.stripped) == "table" then
        for _, v in ipairs(w.stripped) do
            if ns.getn(stripped) >= 100 then break end
            table.insert(stripped, v)
        end
    end
    Strip.wardrobe[w.bondId] = { items = items, stripped = stripped, at = time() }
    ns:Fire("WARDROBE", w.bondId)
end

local function SetWardrobe(bond, w)
    if type(w) ~= "table" then return end
    CleanWardrobe(setmetatable({ bondId = bond.id }, { __index = w }))
end

ns.Bonds:OnPartner("WR", "master", function(bond, msg) SetWardrobe(bond, msg.w) end)

ns.Bonds:OnPartner("DRR", "master", function(bond, msg, key)
    local name = ns.Tokens:Name(key)
    local done, left = type(msg.done) == "table" and msg.done or {}, type(msg.left) == "table" and msg.left or {}
    local names, why = {}, {}
    for _, s in ipairs(done) do table.insert(names, Strip:SlotWord(s)) end
    for _, l in ipairs(left) do
        if type(l) == "table" and l.why ~= "waiting for the Obey press" then
            table.insert(why, Strip:SlotWord(l.s) .. " (" .. tostring(l.why) .. ")")
        end
    end
    ns.Bonds:Log(bond, "Dress - " .. (names[1] and ("on: " .. table.concat(names, ", ")) or (msg.all and "nothing to put back on" or "nothing went on")) ..
        (why[1] and ("; didn't: " .. table.concat(why, ", ")) or ""))
    if why[1] then ns.Bonds:Notice(name .. " couldn't put on " .. table.concat(why, ", ") .. ".") end
    if done[1] then
        for _, s in ipairs(done) do if tonumber(s) == LEGS then Strip.pants[bond.id] = nil end end
        ns:Fire("STING_CHANGED", bond.id)
    end
    SetWardrobe(bond, msg.w)
    local seen = ns.Control.inspect[bond.id]
    if seen then seen.gear = ns.Control.CleanGear(msg.gear) end
    ns.Bonds:Changed(bond)
end)

-- Pants: down (true) or back up.
Strip.pants = {}   -- [bond id] = true while their pants are down, as the slave's Collared reported

function Strip:Pants(bond, down)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    ns.Emotes:Send(bond, down and "pantsdown" or "pantsup")
    ns.Bonds:Send(bond, { op = "PN", down = down })
    return true
end

ns.Bonds:OnPartner("PNR", "master", function(bond, msg, key)
    local down = msg.down and true or false
    if msg.ok then Strip.pants[bond.id] = down or nil end
    if not msg.ok and msg.why ~= "waiting for the Obey press" then
        ns.Bonds:Notice(ns.Tokens:Name(key) .. "'s pants " .. (down and "stayed up" or "stayed down") .. ": " .. tostring(msg.why) .. ".")
    end
    ns.Bonds:Log(bond, (down and "Pants down" or "Pants up") .. " - " .. (msg.ok and "done" or tostring(msg.why)))
    ns:Fire("STING_CHANGED", bond.id)
end)

ns.Bonds:OnPartner("SGR", "master", function(bond, msg, key)
    local name = ns.Tokens:Name(key)
    local done, left = type(msg.done) == "table" and msg.done or {}, type(msg.left) == "table" and msg.left or {}
    local names = {}
    for _, s in ipairs(done) do
        local d = Strip.BY_SLOT[tonumber(s)]
        if d then table.insert(names, d[3]) end
    end
    local why = {}
    for _, l in ipairs(left) do
        local d = type(l) == "table" and Strip.BY_SLOT[tonumber(l.s)]
        if d then table.insert(why, d[3] .. " (" .. tostring(l.why) .. ")") end
    end
    ns.Bonds:Log(bond, "Strip - " .. (names[1] and ("off: " .. table.concat(names, ", ")) or "nothing to take off") ..
        (why[1] and ("; stayed on: " .. table.concat(why, ", ")) or ""))
    if why[1] then ns.Bonds:Notice(name .. " kept on " .. table.concat(why, ", ") .. ".") end
    -- what the master last saw them wearing
    local seen = ns.Control.inspect[bond.id]
    if seen and seen.gear then
        local off = {}
        for _, s in ipairs(done) do off[tonumber(s)] = true end
        for i = ns.len(seen.gear), 1, -1 do if off[seen.gear[i].s] then table.remove(seen.gear, i) end end
    end
    ns.Bonds:Changed(bond)
end)
