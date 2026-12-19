-- Collared: test mode. A pretend slave ("Test Pet") and a pretend master
-- ("Test Mistress") to try everything alone. They send and answer exactly
-- the messages a real player's Collared would, and post the same emotes;
-- nothing leaves the client. The Test panel has a column for each:
--   Test Mistress (her collar on you): everything a master can do to you.
--   Test Pet (your collar on them): what a slave does that you'd see.
-- What your Collared sends to the pretend master is printed in chat, so you
-- can see what a real master would be told.

local ns = Collared
local UI = ns.UI
local T = { on = false, away = {}, far = {}, flying = {} }
ns.TestMode = T

local PET, MISTRESS = "Test Pet", "Test Mistress"
local FAKE = { [PET] = true, [MISTRESS] = true }
local PET_BOND, MISTRESS_BOND = "testpet", "testmistress"

function T:On() return self.on end
function T:IsFake(key) return key and FAKE[key] and true or false end
function T:FakeKeys() return self.on and { PET, MISTRESS } or {} end

-- A message as if a pretend player sent it.
local function From(key, msg, delay)
    ns:After(delay or 0.6, function()
        if not T.on then return end
        msg.v = ns.PROTOCOL
        ns.Net:Dispatch(ns.Serialize(msg), key, "WHISPER")
    end)
end

-- A pretend player's Collared emote, as their Collared would post it.
local function Emote(key, bondID, event, extra)
    local b = ns.Bonds:Get(bondID)
    if not b then return end
    local text, on = ns.Emotes:Setting(event)
    if not on or text == "" then return end
    ns.Emotes:Show({ id = ns.NewID(), line = ns.Tokens:Line(key, ns.Tokens:Render(text, ns.Tokens:Context(b, extra))) })
end

-- Where they are: beside you (Test Mistress a little farther), or 30 yards
-- off when they've "walked away"; gone while "offline". Like a real
-- Collared, each says where it is every second while its leash is on.
local function Keep()
    if not T.on then return end
    local map, x, y = ns.Net:MyPosition()
    for key in pairs(FAKE) do
        local e = ns.Net.dir[key] or {}
        ns.Net.dir[key] = e
        e.addr, e.map = key, map or "test"
        e.seen = (not T.away[key]) and GetTime() or 0
        e.x = (x or 0) + (key == PET and 6 or 12) + (T.far[key] and 30 or 0)
        e.y = (y or 0) + 3
        e.taxi = T.flying[key] or nil
        e.pr = key == PET and ns.Tokens.PRESETS.they or ns.Tokens.PRESETS.she
        e.zone = GetRealZoneText and GetRealZoneText() or "Test"
        local b = ns.Bonds:Get(key == PET and PET_BOND or MISTRESS_BOND)
        if b and b.leash and b.leash.on and not T.away[key] then
            ns.Net:Dispatch(ns.Serialize({ op = "P", id = b.id, v = ns.PROTOCOL, map = e.map, x = e.x, y = e.y,
                taxi = e.taxi }), key, "WHISPER")
        end
    end
end
ns:Every(1, Keep)

local SAMPLE_BAGS = {
    { b = 0, s = 1, id = 2589, c = 20, q = 1 }, { b = 0, s = 2, id = 4306, c = 14, q = 1 },
    { b = 0, s = 3, id = 6948, c = 1, q = 1, bd = true }, { b = 0, s = 4, id = 2447, c = 7, q = 1 },
    { b = 0, s = 5, id = 858, c = 5, q = 1 }, { b = 0, s = 6, id = 2840, c = 12, q = 1 },
    { b = 0, s = 7, id = 4338, c = 6, q = 1 }, { b = 0, s = 8 }, { b = 0, s = 9 }, { b = 0, s = 10 },
}
local PET_GEAR = { { s = 16, id = 25 }, { s = 5, id = 6098 }, { s = 4, id = 6096 }, { s = 7, id = 1395 }, { s = 8, id = 47 } }
local PET_NAMES = { [25] = "Worn Shortsword", [6098] = "Neophyte's Robe", [6096] = "Apprentice's Shirt",
    [1395] = "Apprentice's Pants", [47] = "Footpad's Shoes", [2504] = "Worn Shortbow", [4560] = "Fine Scimitar" }
-- gear in their bags that was never worn: { id, slots it fits }
local PET_SPARE = { { id = 2504, f = { 18 } }, { id = 4560, f = { 16, 17 } } }
local petGear, petOff, petSpare

---------------------------------------------------------------------------
-- Test Pet holding a weight: tiredness builds every second the way a real
-- slave's does, a WTR report follows along, something they hold it through
-- gets emoted now and then, and at the give-up point the weight drops on
-- its own. Your Weights panel (master side) watches it exactly as it would
-- watch a real slave.
---------------------------------------------------------------------------
local petW, petWnext

-- The fake pet's emote for a weight event, with the line to report along
-- with it (the way the real slave's Collared sends it).
local function PetHoldEmote(id)
    local text, on = ns.Emotes:Setting(id)
    if not on or text == "" then return nil end
    local b = ns.Bonds:Get(PET_BOND)
    if not b then return nil end
    local line = ns.Tokens:Line(PET, ns.Tokens:Render(text, ns.Tokens:Context(b, { other = ns:Me() })))
    ns.Emotes:Show({ id = ns.NewID(), line = line })
    return line
end

-- A WT order from you (the pretend slave's master): take one, or set down.
local function PetHoldOrder(msg)
    local w = type(msg.w) == "string" and ns.Holding.BY_ID[msg.w] or nil
    if w then
        petW = { tired = 0, w = w.id, at = GetTime() }
        petWnext = GetTime() + 6 + math.random() * 8
        local rep = ns.Holding:Report(petW, "wttake", PetHoldEmote("wttake"))
        rep.id = PET_BOND
        From(PET, rep, 0.5)
    elseif petW and petW.w then
        petW.w, petW.at = nil, GetTime()
        local rep = ns.Holding:Report(petW, "wtsetdown", PetHoldEmote("wtsetdown"))
        rep.id = PET_BOND
        From(PET, rep, 0.5)
    end
end

ns:Every(1, function()
    if not T.on or not (petW and petW.w) then return end
    local w = ns.Holding.BY_ID[petW.w]
    if not w then return end
    local o = (ns.db and ns.db.options and ns.db.options.weights) or ns.Holding.DEF
    petW.tired = math.min(ns.Holding.CAP, petW.tired + w.rate)
    petW.at = GetTime()
    -- the master's panel follows along while it's held
    local rep = ns.Holding:Report(petW)
    rep.id = PET_BOND
    From(PET, rep, 0.5)
    -- given up: the weight drops on its own
    if petW.tired >= (tonumber(o.giveUp) or ns.Holding.DEF.giveUp) then
        petW.w, petW.at = nil, GetTime()
        local drop = ns.Holding:Report(petW, "wtdrop", PetHoldEmote("wtdrop"))
        drop.id = PET_BOND
        From(PET, drop, 0.5)
        return
    end
    -- something happens while they hold (tiered, like the real thing)
    if GetTime() >= (petWnext or 0) then
        petWnext = GetTime() + math.max(5, tonumber(o.runEvery) or ns.Holding.DEF.runEvery) * (0.75 + math.random() * 0.5)
        local evs = {}
        for _, ev in ipairs({ "jump", "hurt", "sit", "run" }) do if o[ev] ~= false then table.insert(evs, ev) end end
        if evs[1] then
            local id = "wt" .. ns.Holding.TIERS[ns.Holding:Tier(petW.tired)] .. evs[math.random(#evs)]
            local line = PetHoldEmote(id)
            if line then
                local r = ns.Holding:Report(petW, id, line)
                r.id = PET_BOND
                From(PET, r, 0.5)
            end
        end
    end
end)

---------------------------------------------------------------------------
-- The pretend slave answers your orders
---------------------------------------------------------------------------
local function PetFollows(command)
    if T.away[PET] or T.flying[PET] then
        if command then From(PET, { op = "CR", id = PET_BOND, name = command, result = "failed: the leash is paused" }, 1) end
        return
    end
    ns:After(2, function() if T.on then Emote(PET, PET_BOND, "follow") end end)
    From(PET, { op = "FOL", id = PET_BOND }, 2)
    if command then From(PET, { op = "CR", id = PET_BOND, name = command, result = "obeyed" }, 2) end
end

-- What Test Pet could put on: what was taken off them, and their spare gear.
local function PetWardrobe()
    local items, stripped, n = {}, {}, 0
    for _, g in ipairs(petOff) do
        n = n + 1
        table.insert(items, { b = 0, s = n, id = g.id, n = PET_NAMES[g.id], q = 1, f = { g.s }, st = g.s })
        table.insert(stripped, g.s)
    end
    for _, g in ipairs(petSpare) do
        n = n + 1
        table.insert(items, { b = 0, s = n, id = g.id, n = PET_NAMES[g.id], q = 2, f = ns.Copy(g.f) })
    end
    table.sort(stripped)
    return { items = items, stripped = stripped }
end

local function PetWears(slot, id)
    for i = ns.len(petGear), 1, -1 do if petGear[i].s == slot then table.remove(petGear, i) end end
    table.insert(petGear, { s = slot, id = id })
end

local function PetAnswers(msg)
    local op, id = msg.op, msg.id
    if op == "OF" then
        From(PET, { op = "OR", id = id }, 0.3)
        From(PET, { op = "OA", id = id, pr = ns.Tokens.PRESETS.they, trp3 = false }, 1.5)
    elseif op == "CMD" then
        if msg.follow then PetFollows(msg.name)
        else
            ns:After(1.5, function() if T.on then Emote(PET, PET_BOND, "obey", { command = msg.name }) end end)
            From(PET, { op = "CR", id = id, name = msg.name, result = "obeyed", tok = msg.emote }, 1.5)
        end
    elseif op == "TUG" then
        PetFollows(nil)
    elseif op == "FE" then
        From(PET, { op = "FR", id = id, tok = msg.tok, ok = true }, 0.8)
    elseif op == "IQ" then
        From(PET, { op = "IR", id = id, gold = 421763, bags = SAMPLE_BAGS, gear = ns.Copy(petGear),
            trp3 = { { k = "2", n = "Leather Collar", c = 1, i = "INV_Jewelry_Necklace_07", collar = true },
                { k = "17/3", n = "Love letter", c = 1, i = "INV_Letter_15" } } }, 0.8)
    elseif op == "TK" then
        From(PET, { op = "TKR", id = id, placed = ns.len(msg.items or {}), left = 0 }, 1)
        if msg.trp3 and msg.trp3[1] then From(PET, { op = "TI", id = id, items = {}, why = "it's a test player" }, 1) end
    elseif op == "SG" then
        -- what they wear comes off (they have room for three pieces)
        local done, left, room = {}, {}, 3
        for i = ns.len(petGear), 1, -1 do
            local g = petGear[i]
            local wanted = msg.slots == "all"
            for _, s in ipairs(type(msg.slots) == "table" and msg.slots or {}) do if tonumber(s) == g.s then wanted = true end end
            if wanted then
                if room > 0 then room = room - 1; table.insert(done, g.s); table.insert(petOff, table.remove(petGear, i))
                else table.insert(left, { s = g.s, why = "no bag space" }) end
            end
        end
        if done[1] then
            local gear = (ns.len(done) == 1 and ns.Strip.BY_SLOT[done[1]][3]) or "gear"
            ns:After(1, function() if T.on then Emote(PET, PET_BOND, "strip", { gear = gear }) end end)
        end
        From(PET, { op = "SGR", id = id, done = done, left = left }, 1)
    elseif op == "SP" then
        -- they react like a real slave's Collared would (with your own reaction texts)
        T.petSting = T.petSting or {}
        local reaction = ns.Spank:Hit(T.petSting, msg.p)
        if reaction then ns:After(0.6, function() if T.on then Emote(PET, PET_BOND, reaction) end end) end
        local rep = ns.Spank:Report(T.petSting, reaction)
        rep.id = id
        From(PET, rep, 0.6)
    elseif op == "PN" then
        -- their leggings (slot 7) come off, or go back on
        local legs
        for i, g in ipairs(petGear) do if g.s == 7 then legs = i end end
        local off
        for i, g in ipairs(petOff) do if g.s == 7 then off = i end end
        if msg.down and legs then
            table.insert(petOff, table.remove(petGear, legs))
            ns:After(0.6, function() if T.on then Emote(PET, PET_BOND, "bared") end end)
            From(PET, { op = "PNR", id = id, down = true, ok = true }, 0.6)
        elseif not msg.down and off and not legs then
            table.insert(petGear, table.remove(petOff, off))
            ns:After(0.6, function() if T.on then Emote(PET, PET_BOND, "covered") end end)
            From(PET, { op = "PNR", id = id, down = false, ok = true }, 0.6)
        else
            From(PET, { op = "PNR", id = id, down = msg.down, ok = false,
                why = msg.down and "not wearing any" or "there's nothing to put back on" }, 0.6)
        end
    elseif op == "WQ" then
        From(PET, { op = "WR", id = id, w = PetWardrobe() }, 0.5)
    elseif op == "WT" then
        -- you've ordered them to take (or set down) a weight
        PetHoldOrder(msg)
    elseif op == "DR" then
        -- they put on what you stripped, or the piece you picked (what it replaces goes to their bags)
        local done = {}
        if msg.all then
            for i = ns.len(petOff), 1, -1 do
                local g = table.remove(petOff, i)
                PetWears(g.s, g.id); table.insert(done, g.s)
            end
        else
            local list, from = petOff, nil
            for i, g in ipairs(petOff) do if g.id == msg.item then from = i end end
            if not from then list = petSpare; for i, g in ipairs(petSpare) do if g.id == msg.item then from = i end end end
            if from then
                local g = table.remove(list, from)
                for _, w in ipairs(petGear) do if w.s == msg.slot then table.insert(petSpare, { id = w.id, f = { w.s } }) end end
                PetWears(msg.slot, g.id); table.insert(done, msg.slot)
            end
        end
        if done[1] then
            local gear = (ns.len(done) == 1 and not msg.all) and ns.Strip:SlotWord(done[1]) or "gear"
            ns:After(1, function() if T.on then Emote(PET, PET_BOND, "dress", { gear = gear }) end end)
        end
        From(PET, { op = "DRR", id = id, done = done, all = msg.all, gear = ns.Copy(petGear), w = PetWardrobe(),
            left = done[1] and {} or { { s = msg.slot or 0, why = msg.all and "there's nothing to put back on" or "it's not in their bags any more" } } }, 1)
    elseif op == "SY" then
        From(PET, { op = "ST", id = id, worn = not T.petCollarOff }, 0.5)
    end
end

---------------------------------------------------------------------------
-- What your Collared tells the pretend master, shown in chat
---------------------------------------------------------------------------
local function Told(text) ns:Print("|cffa89f8d[test] Test Mistress's Collared hears:|r " .. text) end

local function MistressHears(msg)
    local op = msg.op
    if op == "CR" then Told(tostring(msg.name) .. " - " .. tostring(msg.result))
    elseif op == "FR" then Told("/" .. string.lower(tostring(msg.tok)) .. (msg.ok and " played" or (" failed: " .. tostring(msg.why))))
    elseif op == "FOL" then Told("you followed her")
    elseif op == "NO" then Told("refused " .. tostring(msg.what) .. ": " .. tostring(msg.why))
    elseif op == "IR" then
        local n = 0
        for _, it in ipairs(msg.bags or {}) do if it.id then n = n + 1 end end
        Told("your gold (" .. ns.Money(msg.gold) .. "), " .. n .. " bag items, " .. ns.len(msg.gear or {}) .. " pieces of visible gear")
    elseif op == "SGR" then
        local off, kept = {}, {}
        for _, s in ipairs(msg.done or {}) do local sl = ns.Strip.BY_SLOT[tonumber(s)] table.insert(off, sl and sl[3] or tostring(s)) end
        for _, l in ipairs(msg.left or {}) do local sl = ns.Strip.BY_SLOT[tonumber(l.s)] table.insert(kept, (sl and sl[3] or tostring(l.s)) .. " (" .. tostring(l.why) .. ")") end
        Told("strip - off: " .. (off[1] and table.concat(off, ", ") or "nothing") .. (kept[1] and ("; kept on: " .. table.concat(kept, ", ")) or ""))
    elseif op == "WR" then
        local w = msg.w or {}
        Told(ns.len(w.items or {}) .. " pieces of gear in your bags, " .. ns.len(w.stripped or {}) .. " of them stripped off you")
    elseif op == "DRR" then
        local on, not_ = {}, {}
        for _, s in ipairs(msg.done or {}) do table.insert(on, ns.Strip:SlotWord(s)) end
        for _, l in ipairs(msg.left or {}) do table.insert(not_, ns.Strip:SlotWord(l.s) .. " (" .. tostring(l.why) .. ")") end
        Told("dress - on: " .. (on[1] and table.concat(on, ", ") or "nothing") .. (not_[1] and ("; didn't: " .. table.concat(not_, ", ")) or ""))
    elseif op == "ST" then Told(msg.worn and "your collar is on" or "your collar is off")
    elseif op == "TT" then Told(msg.taut and "the leash pulled taut" or "the leash is slack again")
    elseif op == "SPR" then Told("sting: " .. ns.Spank:Word(msg.over or msg.sting))
    elseif op == "PNR" then Told((msg.down and "pants down" or "pants up") .. (msg.ok and "" or (" - " .. tostring(msg.why))))
    elseif op == "WTR" then
        -- you're the one holding now; the reports come every second while
        -- you do, so only the meaningful ones are said out loud here
        if msg.r and msg.r ~= T.lastWTR then
            T.lastWTR = msg.r
            Told(msg.line and (ns.Tokens:Names(msg.line) .. "  |cffa89f8d(" .. string.lower(ns.Holding:Word(msg.tired)) .. ")|r")
                or ("tiredness while holding: " .. ns.Holding:Word(msg.tired)))
        elseif not msg.w and T.lastWTR then
            T.lastWTR = nil
            Told("weight set down - " .. string.lower(ns.Holding:Word(msg.tired)))
        end
    end
end

-- Handles a whisper to a pretend player. True if it was one.
function T:Intercept(addr, msg)
    if not FAKE[addr] then return false end
    if not self.on then return true end
    if addr == PET then PetAnswers(msg) else MistressHears(msg) end
    return true
end

---------------------------------------------------------------------------
-- The pretend bonds
---------------------------------------------------------------------------
local function MakeBonds()
    -- my pretend slave
    local s = ns.Bonds:NewSettings()
    s.id, s.role, s.partner, s.partnerAddr = PET_BOND, "master", PET, PET
    s.status, s.worn, s.created, s.log, s.test = "active", true, time(), {}, true
    s.titles = { master = ns.db.titles.master, slave = "Pet" }
    ns.db.bonds[s.id] = s
    -- my pretend master
    local m = ns.Bonds:NewSettings()
    m.id, m.role, m.partner, m.partnerAddr = MISTRESS_BOND, "slave", MISTRESS, MISTRESS
    m.status, m.worn, m.created, m.log, m.test = "active", true, time(), {}, true
    m.mode = "plain"
    m.titles = { master = "Mistress", slave = ns.db.titles.slave }
    m.tag = "Property of Test Mistress"
    m.leash = { on = true, length = 15 }
    ns.db.bonds[m.id] = m
    petGear, petOff, petSpare = ns.Copy(PET_GEAR), {}, ns.Copy(PET_SPARE)
end

-- pretend bonds (and any collar accepted from a pretend player) never
-- outlive test mode
local function ClearBonds()
    for id, b in pairs(ns.db.bonds) do
        if b.test or FAKE[b.partner] then ns.db.bonds[id] = nil end
    end
end

function T:Toggle()
    self.on = not self.on
    self.away, self.far, self.flying, self.petCollarOff, self.petSting = {}, {}, {}, nil, nil
    self.mistressPants, self.lastWTR = nil, nil
    petW, petWnext = nil, nil
    if self.on then
        Keep()
        MakeBonds()
        ns:Print("Test mode on: \"Test Pet\" wears your collar and you wear \"Test Mistress's\". The Test panel plays both. /collared test turns it off.")
        self:Panel()
    else
        ns.Obey:Cancel(nil, nil, nil, "test mode ended")
        ClearBonds()
        for key in pairs(FAKE) do ns.Net.dir[key] = nil end
        if self.panel then self.panel:Hide() end
        ns:Print("Test mode off.")
    end
    ns.Bonds:Changed(nil)
    if ns.Options then ns.Options:Refresh() end
end

---------------------------------------------------------------------------
-- The Test panel
---------------------------------------------------------------------------
-- Test Mistress changes a setting on her collar (sent like a real master's).
local function MistressSets(changes, note)
    local b = ns.Bonds:Get(MISTRESS_BOND)
    if not b then return end
    local s = ns.Bonds.Shared(b)
    for k, v in pairs(changes) do s[k] = v end
    s.rev = (b.rev or 1) + 1
    From(MISTRESS, { op = "SET", id = MISTRESS_BOND, s = s, note = note }, 0.1)
end

local function Toggle(tbl, key) tbl[key] = not tbl[key] or nil; return tbl[key] end

local function Menu(anchor, list)
    local items = {}
    for _, it in ipairs(list) do table.insert(items, { label = it[1], fn = it[2] }) end
    UI:Menu(anchor, items)
end

local MISTRESS_ACTS = {
    { "Clip / unclip my leash", function()
        local b = ns.Bonds:Get(MISTRESS_BOND); if not b then return end
        local l = ns.Copy(b.leash or {}); l.on = not l.on
        Emote(MISTRESS, MISTRESS_BOND, l.on and "leashon" or "leashoff")
        MistressSets({ leash = l }, l.on and "The leash is clipped on." or "The leash is unclipped.")
    end },
    { "Tug my leash", function()
        Emote(MISTRESS, MISTRESS_BOND, "tug")
        From(MISTRESS, { op = "TUG", id = MISTRESS_BOND }, 0.1)
    end },
    { "Command", function(self)
        local list = {}
        for _, c in ipairs(ns.Bonds.COMMANDS) do local c = c
            table.insert(list, { c.name, function()
                Emote(MISTRESS, MISTRESS_BOND, "command", { command = c.name })
                From(MISTRESS, { op = "CMD", id = MISTRESS_BOND, name = c.name, follow = c.follow, emote = c.emote }, 0.1)
            end })
        end
        Menu(self, list)
    end, true },
    { "Force emote", function(self)
        local list = {}
        for _, e in ipairs(ns.Control.EMOTES) do local e = e
            table.insert(list, { e[2], function() From(MISTRESS, { op = "FE", id = MISTRESS_BOND, tok = e[1] }, 0.1) end })
        end
        Menu(self, list)
    end, true },
    { "Gag / ungag me", function()
        local b = ns.Bonds:Get(MISTRESS_BOND); if not b then return end
        local g = ns.Copy(b.gag); g.on = not g.on
        Emote(MISTRESS, MISTRESS_BOND, g.on and "gagon" or "gagoff")
        MistressSets({ gag = g }, g.on and "You have been gagged." or "Your gag was removed.")
    end },
    { "Strip me", function(self)
        local function Order(slots, gear)
            Emote(MISTRESS, MISTRESS_BOND, "striporder", { gear = gear })
            From(MISTRESS, { op = "SG", id = MISTRESS_BOND, slots = slots }, 0.1)
        end
        local list = { { "Everything visible", function() Order("all", "gear") end } }
        for _, s in ipairs(ns.Strip.SLOTS) do local s = s table.insert(list, { s[2], function() Order({ s[1] }, s[3]) end }) end
        Menu(self, list)
    end, true },
    { "Dress me", function(self)
        local function Order(m, gear)
            Emote(MISTRESS, MISTRESS_BOND, "dressorder", { gear = gear })
            m.op, m.id = "DR", MISTRESS_BOND
            From(MISTRESS, m, 0.1)
        end
        local list = { { "Put it all back on", function() Order({ all = true }, "gear") end } }
        for _, it in ipairs(ns.Strip:MyWardrobe().items) do local it = it
            for _, slot in ipairs(it.f) do local slot = slot
                table.insert(list, { tostring(it.n or it.id) .. (ns.len(it.f) > 1 and ("  |cffa89f8d(" .. ns.Strip:SlotName(slot) .. ")|r") or ""),
                    function() Order({ b = it.b, s = it.s, item = it.id, slot = slot }, ns.Strip:SlotWord(slot)) end })
            end
            if ns.len(list) >= 16 then break end
        end
        Menu(self, list)
    end, true },
    { "Spank me", function(self)
        local list = {}
        for _, p in ipairs(ns.Spank.POWERS) do local p = p
            table.insert(list, { p.label, function()
                Emote(MISTRESS, MISTRESS_BOND, "spank" .. p.id)
                From(MISTRESS, { op = "SP", id = MISTRESS_BOND, p = p.id }, 0.1)
            end })
        end
        Menu(self, list)
    end, true },
    { "Make me hold a weight", function(self)
        local list = {}
        for _, w in ipairs(ns.Holding.WEIGHTS) do local w = w
            table.insert(list, { w.label .. "  |cffa89f8d(" .. w.flavor .. ")|r", function()
                Emote(MISTRESS, MISTRESS_BOND, "wt" .. w.id)
                From(MISTRESS, { op = "WT", id = MISTRESS_BOND, w = w.id }, 0.1)
            end })
        end
        table.insert(list, { "Let me set it down", function()
            From(MISTRESS, { op = "WT", id = MISTRESS_BOND }, 0.1)
        end })
        Menu(self, list)
    end, true },
    { "Pants down / up", function()
        T.mistressPants = not T.mistressPants
        Emote(MISTRESS, MISTRESS_BOND, T.mistressPants and "pantsdown" or "pantsup")
        From(MISTRESS, { op = "PN", id = MISTRESS_BOND, down = T.mistressPants }, 0.1)
    end },
    { "Inspect me", function() From(MISTRESS, { op = "IQ", id = MISTRESS_BOND }, 0.1) end },
    { "Emote at me (/pat)", function() From(MISTRESS, { op = "EA", tok = "PAT" }, 0.1) end },
    { "Walk away / come back", function() Toggle(T.far, MISTRESS); Keep() end },
    { "Take a flight / land", function() Toggle(T.flying, MISTRESS); Keep() end },
    { "Log out / come back", function()
        From(MISTRESS, { op = Toggle(T.away, MISTRESS) and "BYE" or "HI" }, 0.1)
    end },
    { "Offer me another collar", function()
        local s = ns.Bonds:NewSettings()
        s.titles = { master = "Keeper", slave = "Ward" }
        s.tag = "Property of Test Mistress"
        From(MISTRESS, { op = "OF", id = "test" .. ns.NewID(), s = s, others = { ns:Me(), PET }, pr = ns.Tokens.PRESETS.she }, 0.1)
    end },
}

local PET_ACTS = {
    { "Pull the leash taut / come back", function()
        local b = ns.Bonds:Get(PET_BOND)
        if not (b and b.leash and b.leash.on) then ns:Print("Clip a leash on Test Pet first.") return end
        local far = Toggle(T.far, PET)
        Keep()
        if far then Emote(PET, PET_BOND, "taut") end
        From(PET, { op = "TT", id = PET_BOND, taut = far, d = far and 36 or nil }, 0.1)
    end },
    { "Take the collar off / put it on", function()
        local off = Toggle(T, "petCollarOff")
        Emote(PET, PET_BOND, off and "remove" or "equip")
        From(PET, { op = "ST", id = PET_BOND, worn = not off }, 0.1)
    end },
    { "Take a flight / land", function() Toggle(T.flying, PET); Keep() end },
    { "Log out / come back", function()
        From(PET, { op = Toggle(T.away, PET) and "BYE" or "HI" }, 0.1)
    end },
    { "Their collar script (bell)", function()
        local b = ns.Bonds:Get(PET_BOND)
        local sc = b and b.scripts and b.scripts[1]
        if not sc then ns:Print("Test Pet's collar has no scripts.") return end
        local line = ns.Tokens:Line(PET, ns.Tokens:Render(sc.text, ns.Tokens:Context(b, { other = ns:Me() })))
        ns.Emotes:Show({ id = ns.NewID(), line = line })
    end },
}

-- without TRP3 (1.12) collars are plain and never come off
if ns.IS112 and not ns.Collar:Available() then
    for i = ns.len(PET_ACTS), 1, -1 do
        if PET_ACTS[i][1] == "Take the collar off / put it on" then table.remove(PET_ACTS, i) end
    end
end

T.ACTS = { mistress = MISTRESS_ACTS, pet = PET_ACTS }

function T:Panel()
    if not self.panel then
        local p = UI:Window("CollaredTestPanel", 520, 640, "Test mode")
        local function Column(x, title, sub, acts)
            UI:Label(p, title, 13, UI.C.gold):SetPoint("TOPLEFT", x, -48)
            local s = UI:Label(p, sub, 10); s:SetPoint("TOPLEFT", x, -66); s:SetWidth(236)
            for i, a in ipairs(acts) do
                local b = UI:Button(p, a[1] .. (a[3] and (" " .. UI.ICON.down) or ""), 236, 28, a[2])
                b:SetPoint("TOPLEFT", x, -94 - (i - 1) * 32)
            end
        end
        Column(14, "Test Mistress", "Her collar on you: what a master can do to you.", MISTRESS_ACTS)
        Column(268, "Test Pet", "Your collar on them: what a slave does that you'd see. Use your own buttons for the rest.", PET_ACTS)
        p:SetPoint("LEFT", UIParent, "LEFT", 40, 0)
        self.panel = p
    end
    self.panel:Show()
end

ns:Listen("DB_READY", ClearBonds)
