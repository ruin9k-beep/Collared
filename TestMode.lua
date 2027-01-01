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
    local text, on = ns.Emotes:Setting(event, b)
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
        for id, b in pairs(ns.db.bonds) do
            if b.partner == key and b.leash and b.leash.on and not T.away[key] then
                ns.Net:Dispatch(ns.Serialize({ op = "P", id = id, v = ns.PROTOCOL, map = e.map, x = e.x, y = e.y,
                    taxi = e.taxi }), key, "WHISPER")
            end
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
local PET_BUFFS = { "Arcane Intellect", "Power Word: Fortitude", "Mark of the Wild" }
local petBuffs = PET_BUFFS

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

-- They take a collar, and give one in return when it's asked for.
local function TakesCollar(key, msg, pr, titles)
    From(key, { op = "OR", id = msg.id }, 0.3)
    From(key, { op = "OA", id = msg.id, pr = pr, trp3 = false, mu = msg.mu }, 1.5)
    From(key, { op = "ST", id = msg.id, worn = true }, 1.7)
    if msg.mu then
        local s = ns.Bonds:NewSettings()
        s.mode, s.tag, s.titles = "plain", "Property of " .. key, titles
        From(key, { op = "OF", id = "test" .. ns.NewID(), s = s, others = { ns:Me() }, pr = pr, re = msg.id }, 2)
    end
end

-- They walk or run as ordered.
local function KeepsPace(key, msg)
    local p = msg.s and msg.s.pace
    T.paceSeen = T.paceSeen or {}
    if not p or p.mode == "free" or p.at == T.paceSeen[msg.id] then return end
    T.paceSeen[msg.id] = p.at
    ns:After(1, function() if T.on then Emote(key, msg.id, p.mode == "walk" and "pacewalks" or "paceruns") end end)
    From(key, { op = "PCR", id = msg.id, mode = p.mode, ok = true }, 1)
end

local function PetAnswers(msg)
    local op, id = msg.op, msg.id
    if op == "OF" then
        TakesCollar(PET, msg, ns.Tokens.PRESETS.they, { master = "Keeper", slave = "Pet" })
    elseif op == "CMD" then
        if msg.follow then PetFollows(msg.name)
        else
            ns:After(1.5, function() if T.on then Emote(PET, PET_BOND, "obey", { command = msg.name }) end end)
            From(PET, { op = "CR", id = id, name = msg.name, result = "obeyed", tok = msg.emote }, 1.5)
        end
    elseif op == "TUG" then
        PetFollows(nil)
    elseif op == "SET" then
        KeepsPace(PET, msg)
    elseif op == "BQ" then
        From(PET, { op = "BL", id = id, b = ns.Copy(petBuffs) }, 0.3)
    elseif op == "BX" then
        local done, kept = {}, {}
        for _, n in ipairs(petBuffs) do table.insert((not msg.n or msg.n == n) and done or kept, n) end
        petBuffs = kept
        if done[1] then
            ns:After(1, function() if T.on then Emote(PET, PET_BOND, "buffdrop", { buff = msg.n }) end end)
        end
        From(PET, { op = "BR", id = id, done = done, left = {}, b = ns.Copy(petBuffs) }, 1)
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
        local reaction = ns.Spank:Hit(T.petSting, msg.p, ns.Bonds:Get(PET_BOND))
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
    elseif op == "PUP" then
        if msg.label then From(PET, { op = "PUR", id = id, n = msg.n, ok = true }, 2) end
    elseif op == "WQ" then
        From(PET, { op = "WR", id = id, w = PetWardrobe() }, 0.5)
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
    elseif op == "WT" then
        T:PetWeight(msg.w, msg.p)
    elseif op == "WTS" then
        T:PetTired(msg.t)
    elseif op == "FV" then
        -- praised or scolded: their rule script for it, as a real slave's Collared would
        local b = ns.Bonds:Get(PET_BOND)
        if b and msg.kind then
            local trig = msg.kind == "scold" and "RU_SCOLDED" or "RU_PRAISED"
            ns:After(0.8, function() if T.on and T.PetScript then T.PetScript(trig, ns.Rules:TierId(ns.Rules:Favor(b), b)) end end)
        end
    end
end

-- Test Pet holds a weight like a real slave's Collared would: tiredness
-- builds, your weight scripts for each new tier play, it's reported every
-- second, and it drops at the give-up point.
local function PetScript(trigger, tier)
    local b = ns.Bonds:Get(PET_BOND)
    if not b then return nil end
    for _, sc in ipairs(b.scripts or {}) do
        if sc.trigger == trigger and not sc.off and sc.text and sc.text ~= "" and (not sc.tier or sc.tier == "any" or sc.tier == tier) then
            local line = ns.Tokens:Line(PET, ns.Tokens:Render(sc.text, ns.Tokens:Context(b, { placeid = T.petHold and T.petHold.p })))
            ns.Emotes:Show({ id = ns.NewID(), line = line })
            return line
        end
    end
end

T.PetScript = PetScript

local function PetSays(event, s)
    local b = ns.Bonds:Get(PET_BOND)
    local text, on = ns.Emotes:Setting(event, b)
    if not (b and on and text ~= "") then return nil end
    local line = ns.Tokens:Line(PET, ns.Tokens:Render(text, ns.Tokens:Context(b, { placeid = s.p })))
    ns.Emotes:Show({ id = ns.NewID(), line = line })
    return line
end

local function PetReport(s, r, line)
    local rep = ns.Weights:Report(s, r, line)
    rep.id = PET_BOND
    From(PET, rep, 0.1)
end

function T:PetTired(t)
    local b = ns.Bonds:Get(PET_BOND)
    self.petHold = self.petHold or {}
    local s = self.petHold
    ns.Weights:Now(s, b)
    s.tired, s.at = tonumber(t) or 0, GetTime()
    s.tier = ns.Weights:Tier(s.tired, b)
    PetReport(s)
end

function T:PetWeight(w, p)
    local W = ns.Weights
    self.petHold = self.petHold or {}
    local s = self.petHold
    p = W.PLACE[tostring(p)] and p or "out"
    if w and W.BY_ID[w] then
        if s.w == w and s.p == p then return end
        local b = ns.Bonds:Get(PET_BOND)
        s.tired = W:Now(s, b)
        s.w, s.p, s.at, s.tier = w, p, GetTime(), W:Tier(s.tired, b)
        ns:After(0.6, function() if T.on then PetReport(s, "wttake", PetSays("wttake", s)) end end)
    elseif s.w then
        s.w, s.at = nil, GetTime()
        ns:After(0.6, function() if T.on then PetReport(s, "wtsetdown", PetSays("wtsetdown", s)) end end)
    end
end

ns:Every(1, function()
    local s = T.on and T.petHold
    if not (s and s.w) then return end
    local W = ns.Weights
    local b = ns.Bonds:Get(PET_BOND)
    local c = W:Cfg(b)
    W:Now(s, b)
    if not W:Frozen(b) then s.tired = math.min(c.cap, (s.tired or 0) + c.sizes[s.w].rate) end
    s.at = GetTime()
    local tier = W:Tier(s.tired, b)
    local r, line
    if tier > (s.tier or 1) then
        s.tier = tier
        r, line = "WT_TIER", PetScript("WT_TIER", W.TIERS[tier])
    end
    if not W:Frozen(b) and s.tired >= c.giveUp then
        s.w = nil
        r, line = "wtdrop", PetSays("wtdrop", s)
    end
    PetReport(s, r, line)
end)

---------------------------------------------------------------------------
-- What your Collared tells the pretend master, shown in chat
---------------------------------------------------------------------------
local function Told(text) ns:Print("|cffa89f8d[test] Test Mistress's Collared hears:|r " .. text) end

-- Your collar on Test Mistress (a mutual bond): she follows, obeys commands,
-- keeps the pace ordered and plays emotes; the rest of what a slave does is Test Pet's.
local function MistressAnswers(msg)
    local op, id = msg.op, msg.id
    if op == "TUG" or (op == "CMD" and msg.follow) then
        ns:After(2, function() if T.on then Emote(MISTRESS, id, "follow") end end)
        From(MISTRESS, { op = "FOL", id = id }, 2)
        if op == "CMD" then From(MISTRESS, { op = "CR", id = id, name = msg.name, result = "obeyed" }, 2) end
    elseif op == "CMD" then
        ns:After(1.5, function() if T.on then Emote(MISTRESS, id, "obey", { command = msg.name }) end end)
        From(MISTRESS, { op = "CR", id = id, name = msg.name, result = "obeyed", tok = msg.emote }, 1.5)
    elseif op == "FE" then
        From(MISTRESS, { op = "FR", id = id, tok = msg.tok, ok = true }, 0.8)
    elseif op == "PUP" then
        if msg.label then From(MISTRESS, { op = "PUR", id = id, n = msg.n, ok = true }, 2) end
    elseif op == "SET" then
        KeepsPace(MISTRESS, msg)
    elseif op == "SY" then
        From(MISTRESS, { op = "ST", id = id, worn = true }, 0.5)
    else
        local what = ({ BQ = "buffs", BX = "buffs", IQ = "inspect", TK = "take", WQ = "wardrobe" })[op]
        if what then From(MISTRESS, { op = "NO", id = id, what = what, why = "only Test Pet can do that in test mode" }, 0.5) end
    end
end

-- Test Mistress changes a setting on her collar (sent like a real master's).
local function MistressSets(changes, note)
    local b = ns.Bonds:Get(MISTRESS_BOND)
    if not b then return end
    local s = ns.Bonds.Shared(b)
    for k, v in pairs(changes) do s[k] = v end
    s.rev = (b.rev or 1) + 1
    From(MISTRESS, { op = "SET", id = MISTRESS_BOND, s = s, note = note }, 0.1)
end

local function MistressHears(msg)
    if msg.op == "OF" then
        TakesCollar(MISTRESS, msg, ns.Tokens.PRESETS.she, { master = "Mistress", slave = ns.db.titles.slave })
        return
    end
    local b = ns.Bonds:Get(msg.id)
    if b and b.role == "master" then return MistressAnswers(msg) end
    local op = msg.op
    if op == "CR" then Told(tostring(msg.name) .. " - " .. tostring(msg.result))
    elseif op == "FR" then Told("/" .. string.lower(tostring(msg.tok)) .. (msg.ok and " played" or (" failed: " .. tostring(msg.why))))
    elseif op == "FOL" then Told("you followed her")
    elseif op == "BE" then
        Told("you changed the settings of your collar")
        MistressSets(msg.s or {})
        From(MISTRESS, { op = "BK", id = msg.id, n = msg.n }, 0.2)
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
    elseif op == "PCR" then Told("ordered to " .. tostring(msg.mode) .. ": " .. (msg.ok and "you obeyed" or msg.broke and "you aren't obeying" or msg.back and "you are obeying again" or "waiting for your key press"))
    elseif op == "BR" then
        local kept = {}
        for _, l in ipairs(msg.left or {}) do table.insert(kept, tostring(l.n) .. " (" .. tostring(l.why) .. ")") end
        Told("buffs dismissed: " .. (msg.done and msg.done[1] and table.concat(msg.done, ", ") or "none") .. (kept[1] and ("; kept: " .. table.concat(kept, ", ")) or ""))
    elseif op == "PUR" then Told(msg.ok and "you obeyed the message" or ("you didn't obey the message: " .. tostring(msg.why)))
    elseif op == "ST" then Told(msg.worn and "your collar is on" or "your collar is off")
    elseif op == "TT" then Told(msg.taut and "the leash pulled taut" or "the leash is slack again")
    elseif op == "SPR" then Told("sting: " .. ns.Spank:Word(msg.over or msg.sting))
    elseif op == "PNR" then Told((msg.down and "pants down" or "pants up") .. (msg.ok and "" or (" - " .. tostring(msg.why))))
    elseif op == "RUV" then Told("you broke a rule: " .. (msg.kind == "honor" and "no honorific" or ("\"" .. tostring(msg.word) .. "\"")))
    elseif op == "WTR" then
        local b = ns.Bonds:Get(MISTRESS_BOND)
        local n = ns.Weights:Names(b)
        if msg.r or not T.lastWTR or GetTime() - T.lastWTR > 5 then
            T.lastWTR = GetTime()
            Told((msg.w and (n.holding .. " " .. n[msg.w .. "Flavor"]) or ("no " .. n.weight)) .. ", " .. n.tiredness .. ": "
                .. string.lower(ns.Weights:Word(msg.over or msg.tired, b)) .. (msg.r and (" (" .. msg.r .. ")") or ""))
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
    petBuffs = ns.Copy(PET_BUFFS)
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
    self.mistressPants, self.petHold, self.lastWTR = nil, nil, nil
    if self.on then
        Keep()
        MakeBonds()
        ns:Print("Test mode on: \"Test Pet\" wears your collar and you wear \"Test Mistress's\". The Test panel controls both. /collared test turns it off.")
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
    { "Send me a message", function(self)
        local function Message(asks)
            local m = { op = "PUP", id = MISTRESS_BOND, n = ns.NewID(), text = "Come here and stand beside me, " .. ns.Tokens:Mark(ns:Me()) .. "." }
            if asks then
                m.hint = "Press Obey to obey " .. ns.Tokens:Mark(MISTRESS) .. "."
                m.label = "Obey " .. ns.Tokens:Mark(MISTRESS) .. ": \"" .. m.text .. "\""
            end
            From(MISTRESS, m, 0.1)
        end
        Menu(self, { { "Ask me to press Obey", function() Message(true) end }, { "Only show it", function() Message() end } })
    end, true },
    { "Command", function(self)
        local list = {}
        for _, c in ipairs(ns.Bonds.COMMANDS) do local c = c
            table.insert(list, { c.name, function()
                Emote(MISTRESS, MISTRESS_BOND, "command", { command = c.name })
                From(MISTRESS, { op = "CMD", id = MISTRESS_BOND, name = c.name, follow = c.follow, emote = c.emote }, 0.1)
            end })
        end
        for _, mode in ipairs(ns.Orders.MODES) do local mode = mode
            local n = ns.Orders:Names(ns.Bonds:Get(MISTRESS_BOND))
            table.insert(list, { n[mode == "free" and "pacefree" or mode], function()
                local b = ns.Bonds:Get(MISTRESS_BOND); if not b then return end
                Emote(MISTRESS, MISTRESS_BOND, "paceorder" .. mode)
                MistressSets({ pace = { mode = mode, at = math.max(time(), (b.pace and b.pace.at or 0) + 1) } }, ns.Orders:PaceNote(b, mode))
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
    { "Dismiss my buffs", function(self)
        local function Order(name)
            Emote(MISTRESS, MISTRESS_BOND, "bufforder", { buff = name })
            From(MISTRESS, { op = "BX", id = MISTRESS_BOND, n = name }, 0.1)
        end
        local list = { { ns.Orders:Say(ns.Bonds:Get(MISTRESS_BOND), "buffsall"), function() Order() end } }
        for _, n in ipairs(ns.Orders:MyBuffs()) do local n = n table.insert(list, { n, function() Order(n) end }) end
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
        local b = ns.Bonds:Get(MISTRESS_BOND)
        local n = ns.Weights:Names(b)
        local list = {}
        for _, w in ipairs(ns.Weights:Offered(b)) do local w = w
            table.insert(list, { n[w.id] .. "  |cffa89f8d" .. n[w.id .. "Flavor"] .. "|r", function()
                -- somewhere different each time
                local places = ns.Weights.PLACES
                local p = places[math.random(ns.len(places))]
                Emote(MISTRESS, MISTRESS_BOND, "wt" .. w.id, { weightsize = n[w.id .. "Flavor"], weightname = n[w.id], placeid = p })
                From(MISTRESS, { op = "WT", id = MISTRESS_BOND, w = w.id, p = p }, 0.1)
            end })
        end
        table.insert(list, { "Let me " .. n.setdown .. " the " .. n.weight, function() From(MISTRESS, { op = "WT", id = MISTRESS_BOND }, 0.1) end })
        Menu(self, list)
    end, true },
    { "Pants down / up", function()
        T.mistressPants = not T.mistressPants
        Emote(MISTRESS, MISTRESS_BOND, T.mistressPants and "pantsdown" or "pantsup")
        From(MISTRESS, { op = "PN", id = MISTRESS_BOND, down = T.mistressPants }, 0.1)
    end },
    { "Set rules on me / lift them", function()
        local b = ns.Bonds:Get(MISTRESS_BOND); if not b then return end
        local r = ns.Copy(b.rules or ns.Rules:New())
        r.on = not r.on
        if r.on then r.forbidden, r.honorifics, r.honorWhisper, r.honorName = "no, never, damn*", "{mastertitle}, ma'am", true, true end
        MistressSets({ rules = r }, r.on and "You have rules now: never say no, never or damn; call her Mistress or ma'am when you speak to or of her." or "Your rules were lifted.")
    end },
    { "Praise / scold me", function(self)
        local function Say(kind)
            local b = ns.Bonds:Get(MISTRESS_BOND); if not b then return end
            local c = ns.Rules:Cfg(b)
            T.mistressFavor = math.max(-100, math.min(100, (T.mistressFavor or 0) + (kind == "scold" and -c.scold or c.praise)))
            Emote(MISTRESS, MISTRESS_BOND, kind)
            From(MISTRESS, { op = "FV", id = MISTRESS_BOND, favor = T.mistressFavor, kind = kind }, 0.1)
        end
        Menu(self, { { ns.Rules:Names(nil).praise, function() Say("praise") end }, { ns.Rules:Names(nil).scold, function() Say("scold") end } })
    end, true },
    { "Make me post an ambient script", function()
        local b = ns.Bonds:Get(MISTRESS_BOND); if not b then return end
        if not ns.Ambient:Fire(b, true) then ns:Print("No ambient script fits right now, or they're all on cooldown.") end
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
        T.offerID = "test" .. ns.NewID()
        From(MISTRESS, { op = "OF", id = T.offerID, s = s, others = { ns:Me(), PET }, pr = ns.Tokens.PRESETS.she }, 0.1)
    end },
    { "Ask for my collar too", function() From(MISTRESS, { op = "MQ", id = MISTRESS_BOND }, 0.1) end },
    { "Take that offer back", function()
        if T.offerID then From(MISTRESS, { op = "OC", id = T.offerID }, 0.1) end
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
    { "Break the pace order / obey again", function()
        local b = ns.Bonds:Get(PET_BOND)
        local mode = b and ns.Orders:InForce(b)
        if not mode then ns:Print("Order Test Pet to walk or run first.") return end
        local broke = ns.Orders:PaceState(b) ~= "broke"
        From(PET, { op = "PCR", id = PET_BOND, mode = mode, broke = broke or nil, back = not broke or nil }, 0.1)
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
    { "Break one of your rules", function()
        local b = ns.Bonds:Get(PET_BOND); if not b then return end
        if not ns.Rules:On(b) then ns:Print("Turn Test Pet's rules on first (Collared > Test Pet > Rules).") return end
        local t = ns.Rules.Terms(b.rules.forbidden)[1]
        local word = t and t.text or "no"
        Emote(PET, PET_BOND, "ruleslip", { ruleword = word })
        From(PET, { op = "RUV", id = PET_BOND, kind = "word", word = word }, 0.1)
    end },
    { "Post an ambient script", function()
        local b = ns.Bonds:Get(PET_BOND); if not b then return end
        local sc = ns.Ambient:Pick(b, { AM_ANY = "any", AM_NEAR = "any", AM_FAVOR = ns.Rules:TierId(ns.Rules:Favor(b), b) })
        if not sc then ns:Print("Test Pet's collar has no ambient script that fits (Bond settings > Ambient).") return end
        ns.Emotes:Show({ id = ns.NewID(), line = ns.Tokens:Line(PET, ns.Tokens:Render(sc.text, ns.Tokens:Context(b))) })
    end },
    { "Post a collar script", function()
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
        local p = UI:Window("CollaredTestPanel", 520, 760, "Test mode")
        local function Column(x, title, sub, acts)
            UI:Label(p, title, 13, UI.C.gold):SetPoint("TOPLEFT", x, -48)
            local s = UI:Label(p, sub, 10); s:SetPoint("TOPLEFT", x, -66); s:SetWidth(236)
            for i, a in ipairs(acts) do
                local b = UI:Button(p, a[1] .. (a[3] and (" " .. UI.ICON.down) or ""), 236, 26, a[2])
                b:SetPoint("TOPLEFT", x, -94 - (i - 1) * 28)
            end
        end
        Column(14, "Test Mistress", "Test Mistress is your master. These buttons do things to you as her.", MISTRESS_ACTS)
        Column(268, "Test Pet", "Test Pet is your slave. These buttons do things a real slave might do.", PET_ACTS)
        p:SetPoint("LEFT", UIParent, "LEFT", 40, 0)
        self.panel = p
    end
    self.panel:Show()
end

ns:Listen("DB_READY", ClearBonds)
