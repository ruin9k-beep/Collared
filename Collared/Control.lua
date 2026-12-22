-- Collared: what the master can order a slave to do.
--   Control:Command(bond, name)          Come, Sit, Kneel... (obeyed at once;
--                                        following waits for Obey)
--   Control:ForceEmote(bond, token, at)  the slave's character performs it
--   Control:Inspect(bond)                gold, bags, TRP3 inventory
--   (Strip: Strip.lua)
--   Control:Take(bond, request)          items and gold (game trade) and
--                                        TRP3 items (sent straight across)
-- Accepting the collar accepts all of it: both sides check only that the
-- collar is on (and two actions a second at most).

local ns = Collared
local Control = { inspect = {}, take = {} }
ns.Control = Control

Control.EMOTES = {
    { "DANCE", "Dance" }, { "KNEEL", "Kneel" }, { "BEG", "Beg" }, { "BOW", "Bow" }, { "CURTSEY", "Curtsey" },
    { "CRY", "Cry" }, { "CHEER", "Cheer" }, { "SALUTE", "Salute" }, { "WAVE", "Wave" }, { "LAUGH", "Laugh" },
    { "APPLAUD", "Applaud" }, { "KISS", "Kiss" }, { "FLEX", "Flex" }, { "ROAR", "Roar" }, { "SHY", "Shy" },
    { "POINT", "Point" }, { "SIT", "Sit" }, { "STAND", "Stand" }, { "SLEEP", "Sleep" }, { "LAYDOWN", "Lay down" },
    { "CHICKEN", "Chicken" }, { "RUDE", "Rude" },
}

local function Perform(token, target) return ns.Emote(token, target) end

local function CantEmote()
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return "dead" end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return "in combat" end
    if IsMounted and IsMounted() then return "mounted" end
    if IsFlying and IsFlying() then return "flying" end
    if IsSwimming and IsSwimming() then return "swimming" end
    if UnitOnTaxi and UnitOnTaxi("player") then return "on a flight" end
    return nil
end

-- Plays an emote on my character. Returns nil when it played, or why not.
local function PlayEmote(token, target)
    local why = CantEmote()
    if why then return why end
    local ok, res = Perform(token, target)
    if not ok then return "the game refused it" end
    if res == false then return "not available to this character" end
    return nil
end

-- Every game emote Collared plays (forced emotes, commands that play one)
-- waits its turn here: one at a time, at least EMOTE_GAP seconds apart.
-- WoW Forever may stop taking input after a burst of emotes played by an
-- addon. A few can wait; more than that are refused.
Control.EMOTE_GAP = 3
Control.EMOTE_WAITING = 3
local emoteQueue, lastEmote, emoteTimer = {}, nil, false

local function NextEmote()
    if not emoteQueue[1] or emoteTimer then return end
    local wait = lastEmote and (lastEmote + Control.EMOTE_GAP - GetTime()) or 0
    if wait > 0 then
        emoteTimer = true
        ns:After(wait, function() emoteTimer = false; NextEmote() end)
        return
    end
    local job = table.remove(emoteQueue, 1)
    if job.still and not job.still() then return NextEmote() end
    local why = PlayEmote(job.token, job.target and job.target() or nil)
    if not why then lastEmote = GetTime() end
    job.done(why)
    NextEmote()
end

-- Plays a game emote when its turn comes: done(why) after (why nil: it
-- played). still(), if given, is checked first (false: forget it).
function Control:QueueEmote(token, target, done, still)
    if ns.len(emoteQueue) >= self.EMOTE_WAITING then done("too many emotes at once") return end
    table.insert(emoteQueue, { token = token, target = target, done = done, still = still })
    NextEmote()
end

local function FindCommand(bond, name)
    for _, c in ipairs(ns.Bonds.COMMANDS) do if c.name == name then return c end end
    for _, c in ipairs(bond.commands or {}) do if c.name == name then return c end end
    return { name = name }
end

function Control:CommandList(bond)
    local out, seen = {}, {}
    for _, c in ipairs(ns.Bonds.COMMANDS) do table.insert(out, c); seen[string.lower(c.name)] = true end
    -- a master's own command with a built-in's name (an older "Dance") shows once
    for _, c in ipairs(bond.commands or {}) do
        if type(c.name) == "string" and not seen[string.lower(c.name)] then
            table.insert(out, c); seen[string.lower(c.name)] = true
        end
    end
    return out
end

---------------------------------------------------------------------------
-- Commands
---------------------------------------------------------------------------
function Control:Command(bond, name)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    local c = FindCommand(bond, name)
    ns.Emotes:Send(bond, "command", { command = c.name })
    ns.Bonds:Send(bond, { op = "CMD", name = c.name, follow = c.follow, emote = c.emote })
    ns.Bonds:Log(bond, "Command: " .. c.name)
    return true
end

-- Commands are obeyed at once wherever the game allows it: an emote plays
-- (or fails, and the master is told why), a command with no action is just
-- acknowledged. Only following needs the slave's own Obey press.
function Control:ObeyCommand(bond, c)
    if not ns.Bonds:Get(bond.id) then return end
    local function Done(why)
        if why then
            ns.Bonds:Send(bond, { op = "CR", name = c.name, result = "failed: " .. why })
            ns.Bonds:Log(bond, c.name .. " - couldn't: " .. why)
        else
            ns.Emotes:Send(bond, "obey", { command = c.name })
            ns.Bonds:Send(bond, { op = "CR", name = c.name, result = "obeyed", tok = c.emote })
            ns.Bonds:Log(bond, c.name .. " - obeyed")
        end
    end
    if c.emote then
        self:QueueEmote(c.emote, nil, Done, function() return ns.Bonds:Get(bond.id) ~= nil end)
    else
        Done(nil)
    end
end

ns.Bonds:OnPartner("CMD", "slave", function(bond, msg, key, addr)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Send(bond, { op = "CR", name = tostring(msg.name or "?"), result = "failed: " .. why }) return end
    local c = { name = tostring(msg.name or "?"), follow = msg.follow,
        emote = type(msg.emote) == "string" and ns.match(msg.emote, "^[%u_]+$") and msg.emote or nil }
    ns.Bonds:Log(bond, ns.Tokens:Name(key) .. " commanded: " .. c.name)
    if c.follow then
        if ns.Leash:Paused(bond) then
            ns.Bonds:Send(bond, { op = "CR", name = c.name, result = "failed: " .. ns.Leash:Paused(bond) })
            return
        end
        ns.Obey:ArmFollow(bond, "command", c.name)
        if ns.HUD then ns.HUD:Banner(ns.Tokens:Name(key) .. ": \"" .. c.name .. "!\"", "Press Obey to follow"); ns.HUD:Flash() end
        return
    end
    Control:ObeyCommand(bond, c)
end)

ns.Bonds:OnPartner("CR", "master", function(bond, msg, key, addr)
    ns.Bonds:Log(bond, tostring(msg.name) .. " - " .. tostring(msg.result))
    if msg.tok and ns.Portraits then ns.Portraits:Play(key, msg.tok) end
    ns.Bonds:Changed(bond)
end)

---------------------------------------------------------------------------
-- Forced emotes
---------------------------------------------------------------------------
function Control:ForceEmote(bond, token, atMaster)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    ns.Bonds:Send(bond, { op = "FE", tok = token, at = atMaster and true or false })
    ns.Bonds:Log(bond, "Forced emote: /" .. string.lower(token))
    return true
end

ns.Bonds:OnPartner("FE", "slave", function(bond, msg, key, addr)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Send(bond, { op = "FR", tok = msg.tok, ok = false, why = why }) return end
    local token = string.upper(tostring(msg.tok or ""))
    if not ns.match(token, "^[%u_]+$") then return end
    Control:QueueEmote(token, msg.at and function() return ns.Net:UnitFor(key) or key end or nil, function(why)
        ns.Bonds:Send(bond, { op = "FR", tok = token, ok = why == nil, why = why })
        ns.Bonds:Log(bond, "Made to /" .. string.lower(token) .. (why and (" - failed: " .. why) or ""))
    end, function() return ns.Bonds:Get(bond.id) ~= nil end)
end)

ns.Bonds:OnPartner("FR", "master", function(bond, msg, key, addr)
    local tok = "/" .. string.lower(tostring(msg.tok))
    if msg.ok then
        ns.Bonds:Log(bond, tok .. " - played")
        if ns.Portraits then ns.Portraits:Play(key, msg.tok) end
    else
        ns.Bonds:Log(bond, tok .. " - failed: " .. tostring(msg.why))
        ns.Bonds:Notice(ns.Tokens:Name(key) .. " couldn't " .. tok .. ": " .. tostring(msg.why) .. ".")
    end
    ns.Bonds:Changed(bond)
end)

---------------------------------------------------------------------------
-- Inspect
---------------------------------------------------------------------------
-- id, count, quality, bound, quest item, icon (Compat files)
local ItemInfo, BagSlots = ns.BagItem, ns.BagSlots
Control.ItemInfo, Control.BagSlots = ItemInfo, BagSlots

-- Keeps only well-formed gear entries ({ s = slot id, id = item id }) out of
-- stored inspect data; a partner's report is not trusted field by field.
function Control.CleanGear(gear)
    if type(gear) ~= "table" then return nil end
    local out = {}
    for _, g in ipairs(gear) do
        if type(g) == "table" and tonumber(g.s) then table.insert(out, { s = tonumber(g.s), id = g.id }) end
    end
    return out
end

-- Same policy for the rest of an inspect report: the window concatenates and
-- sorts these fields ("b:s" keys, slot math) and feeds ids to GetItemInfo, so
-- only well-formed entries are kept. Bags are capped well over the real maximum
-- (5 bags x 36 slots); a partner cannot send an endless list.
function Control.CleanBags(bags)
    if type(bags) ~= "table" then return {} end
    local out = {}
    for _, g in ipairs(bags) do
        if ns.getn(out) >= 500 then break end
        if type(g) == "table" and tonumber(g.b) and tonumber(g.s) then
            local e = { b = tonumber(g.b), s = tonumber(g.s) }
            local id = tonumber(g.id)
            if id then
                e.id = id
                e.c = tonumber(g.c) or 1
                e.q = tonumber(g.q) or 1
                e.bd = g.bd and true or nil
                e.ic = type(g.ic) == "string" and g.ic or nil
            end
            table.insert(out, e)
        end
    end
    return out
end

function Control.CleanTRP3(list)
    if type(list) ~= "table" then return nil end
    local out = {}
    for _, g in ipairs(list) do
        if ns.getn(out) >= 500 then break end
        if type(g) == "table" and type(g.k) == "string" then
            table.insert(out, { k = g.k,
                n = type(g.n) == "string" and g.n or nil,
                c = tonumber(g.c) or 1,
                i = type(g.i) == "string" and g.i or nil,
                collar = g.collar and true or nil })
        end
    end
    return out
end

function Control:MyBags()
    local out = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, BagSlots(bag) do
            local id, count, quality, bound, quest, icon = ItemInfo(bag, slot)
            if id then
                table.insert(out, { b = bag, s = slot, id = id, c = count, q = quality, bd = (bound or quest) and true or nil, ic = icon })
            else
                table.insert(out, { b = bag, s = slot })
            end
        end
    end
    return out
end

-- TRP3 items (not bags): { k = path key ("17/3": slot 3 of the bag in
-- slot 17), n = name, c = count, i = icon, collar }
function Control:MyTRP3()
    if not ns.Collar:Available() then return nil end
    local out = {}
    local ok = pcall(ns.Collar.Walk, TRP3_API.inventory.getInventory(), 0, function(slot, container, slotID, depth, path)
        local class = TRP3_API.extended.getClass(slot.id)
        if class and not ns.Collar:IsBag(class) then
            table.insert(out, { k = path, n = (class.BA and class.BA.NA) or tostring(slot.id),
                c = tonumber(slot.count) or 1, i = class.BA and class.BA.IC,
                collar = slot.vars and slot.vars[ns.Collar.VAR] and true or nil })
        end
    end)
    if not ok then return nil end
    table.sort(out, function(a, b) return a.k < b.k end)
    return out
end

function Control:Inspect(bond)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    ns.Bonds:Send(bond, { op = "IQ" })
    ns.Bonds:Log(bond, "Inspected their gold and bags.")
    return true
end

ns.Bonds:OnPartner("IQ", "slave", function(bond, msg, key, addr)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "inspect", why) return end
    ns.Bonds:Send(bond, { op = "IR", gold = GetMoney and GetMoney() or 0, bags = Control:MyBags(), trp3 = Control:MyTRP3(),
        gear = ns.Strip:MyGear() })
    ns.Bonds:Log(bond, ns.Tokens:Name(key) .. " looked through your gold and bags.")
end)

-- Master: the slave's Collared refused an order (inspect, take, tug).
ns.Bonds:OnPartner("NO", "master", function(bond, msg, key)
    local what, why = tostring(msg.what or "that"), tostring(msg.why or "no reason given")
    ns.Bonds:Log(bond, what .. " - refused: " .. why)
    ns.Bonds:Notice(ns.Tokens:Name(key) .. "'s collar refused " .. what .. ": " .. why .. ".")
    if msg.what == "inspect" then
        Control.inspect[bond.id] = { why = why, at = time() }
        ns:Fire("INSPECT_RESULT", bond.id)
    end
    if msg.what == "wardrobe" then
        ns.Strip.wardrobe[bond.id] = { why = why, at = time() }
        ns:Fire("WARDROBE", bond.id)
    end
    ns.Bonds:Changed(bond)
end)

ns.Bonds:OnPartner("IR", "master", function(bond, msg, key, addr)
    Control.inspect[bond.id] = { gold = msg.gold, bags = Control.CleanBags(msg.bags), trp3 = Control.CleanTRP3(msg.trp3),
        gear = Control.CleanGear(msg.gear), at = time() }
    ns:Fire("INSPECT_RESULT", bond.id)
end)

---------------------------------------------------------------------------
-- Take
---------------------------------------------------------------------------
-- request: { items = { {b, s, id}, ... }, gold = copper, trp3 = { key, ... } }
function Control:Take(bond, req)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    local wantsTrade = (req.items and req.items[1]) or (tonumber(req.gold) or 0) > 0
    if wantsTrade then
        local unit = ns.Net:UnitFor(bond.partner)
        if not unit then return false, "target " .. ns.Tokens:Name(bond.partner) .. " (or group with them) so a trade can open" end
        if CheckInteractDistance and not CheckInteractDistance(unit, 2) then
            return false, ns.Tokens:Name(bond.partner) .. " is too far away to trade"
        end
        if InitiateTrade then InitiateTrade(unit) end
    end
    ns.Bonds:Send(bond, { op = "TK", items = req.items, gold = req.gold, trp3 = req.trp3, guid = ns.UnitGUID("player") })
    local parts = {}
    if req.items and req.items[1] then table.insert(parts, ns.len(req.items) .. " items") end
    if (tonumber(req.gold) or 0) > 0 then table.insert(parts, ns.Money(req.gold)) end
    if req.trp3 and req.trp3[1] then table.insert(parts, ns.len(req.trp3) .. " TRP3 items") end
    ns.Bonds:Log(bond, "Take: " .. table.concat(parts, ", "))
    return true
end

-- Is the open trade with this master? By the GUID the master's Take sent,
-- or by name where there are no GUIDs (1.12 without SuperWoW).
local function TradePartnerIs(guid, key)
    if not (UnitExists and UnitExists("NPC")) then return false end
    local theirs = ns.UnitGUID("NPC")
    if guid and theirs then return theirs == guid end
    return key and ns.SameName(ns.UnitFullName("NPC"), key) or false
end

local function FreeTradeSlot()
    for i = 1, (MAX_TRADE_ITEMS or 7) - 1 do
        if GetTradePlayerItemInfo then
            local name = GetTradePlayerItemInfo(i)
            if not name then return i end
        else
            return i
        end
    end
    return nil
end

local Pickup = ns.PickupBag
Control.Pickup = Pickup

-- Put what was asked for into the open trade window, one item at a time:
-- the trade window takes an item only after the server confirms the last
-- one, so the next goes in on TRADE_PLAYER_ITEM_CHANGED (or a fallback timer).
local function Finish(self, id, req, bond)
    if req.finished then return end
    req.finished = true
    ns.Obey:Push({ kind = "trade", bond = bond, label = "Hand over to " .. ns.Tokens:Name(bond.partner),
        run = function() if AcceptTrade then AcceptTrade() end end, expires = GetTime() + 60 }, true)
    if ns.HUD then ns.HUD:Banner(ns.Tokens:Name(bond.partner) .. " takes from you", "Press Obey to hand it over"); ns.HUD:Flash() end
    ns.Bonds:Send(bond, { op = "TKR", placed = req.placed or 0, left = ns.len(req.items) })
    if not req.items[1] and (req.gold or 0) == 0 then self.take[id] = nil end
end

function Control:FillTrade()
    for id, req in pairs(self.take) do
        local bond = ns.Bonds:Get(id)
        if bond and not req.finished and TradePartnerIs(req.guid, bond.partner)
            and (req.items[1] or (req.gold or 0) > 0 or req.placing) then
            req.placing = nil
            if (req.gold or 0) > 0 then
                ns.SetTradeMoney(math.min(req.gold, GetMoney()))
                req.gold = 0
            end
            while req.items[1] do
                local it = table.remove(req.items, 1)
                if ItemInfo(it.b, it.s) == it.id then
                    local t = FreeTradeSlot()
                    if not t then table.insert(req.items, 1, it) break end
                    ClearCursor()
                    Pickup(it.b, it.s)
                    if ClickTradeButton then ClickTradeButton(t) end
                    ClearCursor()
                    req.placed = (req.placed or 0) + 1
                    if req.items[1] and FreeTradeSlot() then
                        -- wait for the server before the next one
                        req.placing = GetTime()
                        local at = req.placing
                        ns:After(1.5, function()
                            if req.placing == at then Control:FillTrade() end
                        end)
                        return
                    end
                    break
                end
            end
            Finish(self, id, req, bond)
            return
        end
    end
end

ns:On("TRADE_SHOW", function()
    for _, req in pairs(Control.take) do req.finished = nil; req.placed = 0; req.placing = nil end
    ns:After(0.3, function() Control:FillTrade() end)
end)
ns:On("TRADE_PLAYER_ITEM_CHANGED", function()
    for _, req in pairs(Control.take) do
        if req.placing then ns:After(0.2, function() Control:FillTrade() end) return end
    end
end)
ns:On("TRADE_CLOSED", function()
    ns.Obey:Cancel(nil, "trade")
    for _, req in pairs(Control.take) do req.placing = nil; req.finished = nil end
end)

ns.Bonds:OnPartner("TK", "slave", function(bond, msg, key, addr)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "take", why) return end
    local items = {}
    for _, it in ipairs(msg.items or {}) do
        if tonumber(it.b) and tonumber(it.s) and tonumber(it.id) then
            table.insert(items, { b = tonumber(it.b), s = tonumber(it.s), id = tonumber(it.id) })
        end
    end
    Control.take[bond.id] = { items = items, gold = math.max(0, tonumber(msg.gold) or 0), guid = msg.guid }
    ns.Bonds:Log(bond, ns.Tokens:Name(key) .. " takes from you.")
    if TradeFrame and TradeFrame:IsShown() then Control:FillTrade() end
    if type(msg.trp3) == "table" and msg.trp3[1] then Control:GiveTRP3(bond, msg.trp3) end
end)

---------------------------------------------------------------------------
-- TRP3 items go straight across in Collared's own messages, carrying what
-- TRP3's own trade carries: each item (its count and its own variables)
-- and, for items the master's TRP3 may not know, the item's data. The
-- master's Collared adds them to the master's TRP3 inventory and says how
-- many of each arrived; only those leave the slave's inventory.
--   slave  -> master  TI  { items = { {k, id, count, vars, madeBy} }, classes = { [rootID] = data } }
--   master -> slave   TIA { got = { [k] = how many arrived }, why }
---------------------------------------------------------------------------
local MAX_CLASS = 30000          -- characters of item data one message may carry
local MAX_CLASSES = 60000       -- characters of item data all of one message may carry
local giving = {}                -- [bond id] = { [k] = { container, slotID, slot } }

local function RootID(id)
    local sep = TRP3_API.extended.ID_SEPARATOR or " "
    return (ns.match(id, "^(.-)" .. string.gsub(sep, "%p", "%%%0")) or id)
end

function Control:GiveTRP3(bond, keys)
    if not ns.Collar:Available() then
        ns.Bonds:Send(bond, { op = "TI", items = {}, why = "they don't have TRP3 Extended" })
        return
    end
    local ext = TRP3_API.extended
    local items, classes, mine, total = {}, {}, {}, 0
    for _, k in ipairs(keys) do
        k = tostring(k)
        local container, slotID, slot = ns.Collar:SlotAt(k)
        local class = slot and ext.getClass(slot.id)
        if slot and class and not ns.Collar:IsBag(class) and not (slot.vars and slot.vars[ns.Collar.VAR]) then
            table.insert(items, { k = k, id = slot.id, count = tonumber(slot.count) or 1,
                vars = ns.Copy(slot.vars), madeBy = type(slot.madeBy) == "string" and slot.madeBy or nil })
            mine[k] = { container, slotID, slot }
            -- items from TRP3's own database every TRP3 Extended has; the rest go with their data
            local root = RootID(slot.id)
            if not classes[root] and not (TRP3_DB and TRP3_DB.inner and TRP3_DB.inner[root]) then
                local data = ext.getClass(root)
                local size = data and not data.missing and ns.len(ns.Serialize(data))
                if size and size <= MAX_CLASS and total + size <= MAX_CLASSES then
                    classes[root] = data
                    total = total + size
                end
            end
        end
    end
    giving[bond.id] = mine
    ns.Bonds:Send(bond, { op = "TI", items = items, classes = classes })
end

-- Master: add what came to my TRP3 inventory.
ns.Bonds:OnPartner("TI", "master", function(bond, msg, key, addr)
    local name = ns.Tokens:Name(key)
    if not ns.Collar:Available() then
        ns.Bonds:Send(bond, { op = "TIA", got = {}, why = "you don't have TRP3 Extended" })
        ns.Bonds:Notice("You need TRP3 Extended to take " .. name .. "'s TRP3 items.")
        return
    end
    if msg.why then ns.Bonds:Notice("Can't take " .. name .. "'s TRP3 items: " .. tostring(msg.why) .. ".") return end
    for root, data in pairs(type(msg.classes) == "table" and msg.classes or {}) do ns.Collar:Learn(root, data, addr) end
    local api = TRP3_API
    local got, gotAll, missed = {}, 0, 0
    for _, it in ipairs(type(msg.items) == "table" and msg.items or {}) do
        local n = 0
        if type(it) == "table" and type(it.id) == "string" and api.extended.classExists(it.id) then
            local data = { count = math.max(1, tonumber(it.count) or 1),
                vars = type(it.vars) == "table" and it.vars or nil, madeBy = type(it.madeBy) == "string" and it.madeBy or nil }
            local ok, code, count = pcall(api.inventory.addItem, nil, it.id, data)
            if ok then n = (code == 0 or code == nil) and data.count or (tonumber(count) or 0) end
        end
        if n > 0 then got[tostring(it.k)] = n; gotAll = gotAll + 1 end
        if n < (tonumber(it and it.count) or 1) then missed = missed + 1 end
    end
    ns.Bonds:Send(bond, { op = "TIA", got = got })
    ns.Bonds:Log(bond, "Took " .. gotAll .. " TRP3 items from " .. name .. (missed > 0 and (" (" .. missed .. " didn't fit)") or "") .. ".")
    if missed > 0 then ns.Bonds:Notice(missed .. " of " .. name .. "'s TRP3 items didn't fit in your TRP3 inventory; they keep them.") end
    ns.Bonds:Changed(bond)
end)

-- Slave: what arrived leaves my inventory.
ns.Bonds:OnPartner("TIA", "slave", function(bond, msg, key)
    local mine = giving[bond.id] or {}
    giving[bond.id] = nil
    if msg.why then ns.Bonds:Log(bond, "Your TRP3 items stayed with you: " .. tostring(msg.why) .. ".") return end
    local n = 0
    for k, count in pairs(type(msg.got) == "table" and msg.got or {}) do
        local m = mine[k]
        count = tonumber(count) or 0
        -- only the very slot that was sent, still where it was
        if m and count > 0 and m[1].content and m[1].content[m[2]] == m[3] then
            local have = tonumber(m[3].count) or 1
            if count >= have then
                local inv = TRP3_API.inventory
                if inv.removeSlotContent then pcall(inv.removeSlotContent, m[1], m[2], m[3])
                else m[1].content[m[2]] = nil end
            else
                m[3].count = have - count
            end
            n = n + 1
        end
    end
    if TRP3_Extended and TRP3_Extended.TriggerEvent and TRP3_Extended.Events then
        pcall(TRP3_Extended.TriggerEvent, TRP3_Extended, TRP3_Extended.Events.REFRESH_BAG)
    end
    ns.Bonds:Log(bond, ns.Tokens:Name(key) .. " took " .. n .. " of your TRP3 items.")
    ns.Bonds:Changed(bond)
end)

ns.Bonds:OnPartner("TKR", "master", function(bond, msg, key, addr)
    if (tonumber(msg.left) or 0) > 0 then
        ns.Bonds:Notice(ns.Tokens:Name(key) .. " put " .. tostring(msg.placed) .. " items in the trade; " ..
            tostring(msg.left) .. " more after this one (open another trade).")
    end
end)
