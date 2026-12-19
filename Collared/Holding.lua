-- Collared: the holding-weights minigame (namespace ns.Holding, formerly
-- ns.Weights). NOTE on naming: "weight" in this file means the minigame object
-- the slave holds in their hand - not a TRP3 item stat and not bond.weightItem
-- (which is the TRP3 Extended ITEM used to represent that object, the same way
-- a collar can be one). Saved options key stays "options.weights", wire ops
-- stay "WT"/"WTR", emote ids stay "wt*" - all kept for save/version compat.
-- The master makes the slave hold a weight - small (light),
-- medium, large (heavy) or oversized (massive) - and tiredness builds every
-- second they hold it, fading a few seconds after the weight is set down, the
-- way sting fades after a spanking. While they hold, the slave's Collared
-- posts an emote when something happens - a jump, a blow taken in combat,
-- sitting down, or a stumble now and then while running - with the text
-- picked from how tired they are (the tiers are set in Options). At the
-- give-up point the weight drops on its own.
--   Holding:Order(bond, weight)    master: "light", "medium", "heavy", "massive"
--   Holding:SetDown(bond)          master: let go
--   master -> slave  WT  { w = weight id; no w means set down }
--   slave -> master  WTR { tired (0-100), over (the real tiredness, past 100),
--                          w, r = the event's emote id, line }
-- Every text (the master's four orders, the slave's take / set-down / drop,
-- and the four events in each of the four tiredness tiers) can be changed
-- or turned off in Options.

local ns = Collared
local Holding = {}
ns.Holding = Holding

Holding.WEIGHTS = {
-- flavor: what the master's button says it is (no numbers: this is roleplay)
-- rate: tiredness a second while it's held
    { id = "light", size = "light",   label = "Small",     flavor = "a light weight",   rate = 4 },
    { id = "medium", size = "medium",  label = "Medium",    flavor = "a medium weight",  rate = 8 },
    { id = "heavy", size = "heavy",   label = "Large",     flavor = "a heavy weight",   rate = 14 },
    { id = "massive", size = "massive", label = "Oversized", flavor = "a massive weight", rate = 24 },
}
Holding.BY_ID = {}
for _, w in ipairs(Holding.WEIGHTS) do Holding.BY_ID[w.id] = w end

-- The tiredness a second each weight class builds while it's held, and the
-- tiredness a second that comes back after it is set down. The master's copy
-- lives on the bond (wtRates, in Bonds.SHARED) and is what their slaves run
-- on; without one, these built-in rates are used.
Holding.DEF_RATES = { light = 4, medium = 8, heavy = 14, massive = 24, recover = 6 }
Holding.RATE_KEYS = { "light", "medium", "heavy", "massive", "recover" }

Holding.MAX = 100        -- spent (and the most that's ever shown)
Holding.CAP = 200        -- how far tiredness can build past that, unseen
Holding.FADE_AFTER = 3   -- seconds after the weight is set down before it fades
Holding.FADE_RATE = 6    -- tiredness a second while it fades (holding is steady work, so it recovers fast)
Holding.EVENT_GAP = 5    -- seconds between two event emotes for the same slave
Holding.TIERS = { "fresh", "straining", "failing", "spent" }
-- The words both sides see for this game: the nouns and verbs every part of
-- it is written with. A master's copy lives on the bond (wtTerms, in
-- Bonds.SHARED) and is what their slaves see; without one, these defaults
-- are used. Verbs appear in present-tense frames ("Make them hold a weight",
-- "Let them set down", "the weight is set down"); nouns drop into any spot.
Holding.DEF_TERMS = {
    object  = "weight",      -- noun: the thing they hold
    tired   = "tiredness",   -- noun: what the meter measures
    hold    = "hold",        -- verb: what the master orders
    setdown = "set down",    -- verb: when the weight goes back down
    drop    = "drop",        -- verb: when they can't hold on any longer
    rest    = "Rested",      -- the meter's words, lightest to heaviest
    steady  = "Steady",
    strain  = "Straining",
    fail    = "Failing",
    spent   = "Spent",
}
Holding.TERM_KEYS = { "object", "tired", "hold", "setdown", "drop",
    "rest", "steady", "strain", "fail", "spent" }
Holding.TERMLABELS = {
    object = "The thing held", tired = "What the meter is",
    hold = "Hold (verb)", setdown = "Set down (verb)", drop = "Drop (verb)",
    rest = "Rested word", steady = "Steady word", strain = "Straining word",
    fail = "Failing word", spent = "Spent word",
}
Holding.TERTIPS = {
    object = "What they hold is called this everywhere: the buttons, the logs, the meter.",
    tired = "The word for what builds while they hold and fades after.",
    hold = "Used in tips like \"Make them hold a weight\".",
    setdown = "Used in \"Let them set down\" and \"the weight is set down\".",
    drop = "Used when they give up: \"They drop the weight\".",
    rest = "The meter's word at no tiredness.",
    steady = "The meter's word while the hold is fresh.",
    strain = "The meter's word from the straining point.",
    fail = "The meter's word from the failing point.",
    spent = "The meter's word at the top.",
}
Holding.DEF = { straining = 40, failing = 75, giveUp = 100, runEvery = 30,
    jump = true, hurt = true, sit = true, run = true }

ns:On("DB_READY", function()
    ns.db.options.weights = ns.Defaults(ns.db.options.weights or {}, ns.Copy(Holding.DEF))
    local wopt = ns.db.options.weights
    wopt.terms = ns.Defaults(type(wopt.terms) == "table" and wopt.terms or {}, ns.Copy(Holding.DEF_TERMS))
end)

local function BondById(id)
    for _, b in pairs(ns.db.bonds) do if b.id == id then return b end end
end

---------------------------------------------------------------------------
-- Tiredness tiers: the ranges the emote scripts read, set in the slave's
-- Options (straining at, failing at, give up at)
---------------------------------------------------------------------------
function Holding:Tiers()
    local o = (ns.db and ns.db.options and ns.db.options.weights) or self.DEF
    local lo = math.max(1, math.floor(tonumber(o.straining) or self.DEF.straining))
    local hi = math.max(lo + 1, math.floor(tonumber(o.failing) or self.DEF.failing))
    return lo, math.min(hi, self.MAX - 1)
end

-- 1 fresh, 2 straining, 3 failing, 4 spent
function Holding:Tier(tired)
    local lo, hi = self:Tiers()
    tired = tonumber(tired) or 0
    if tired >= self.MAX then return 4 end
    if tired >= hi then return 3 end
    if tired >= lo then return 2 end
    return 1
end

-- Tiredness now, from a { tired, at, w } record (fades once the weight is
-- down). bond is optional: with one, the master's synced recovery rate and
-- freeze apply - frozen holds the value exactly where it stands.
function Holding:Now(s, bond)
    if not s then return 0 end
    if self:Frozen(bond) then return s.tired or 0 end
    if s.w then return s.tired or 0 end
    local idle = GetTime() - (s.at or 0) - self.FADE_AFTER
    if idle <= 0 then return s.tired or 0 end
    return math.max(0, (s.tired or 0) - idle * self:Recover(bond))
end

-- The words for one bond: the master's synced copy (bond.wtTerms) over the
-- defaults. Safe on anything - a bond with no words simply gets the defaults.
function Holding:Terms(bond)
    local out = ns.Copy(self.DEF_TERMS)
    local src = bond and bond.wtTerms
    if type(src) == "table" then
        for _, k in ipairs(self.TERM_KEYS) do
            local v = src[k]
            if type(v) == "string" and v ~= "" then out[k] = v end
        end
    end
    return out
end

-- Tiredness in words, the way both sides see it (no numbers outside Options).
-- bond is optional: without one the defaults are used.
function Holding:Word(t, bond)
    t = tonumber(t) or 0
    local w = self:Terms(bond)
    if t <= 0 then return w.rest end
    return ({ w.steady, w.strain, w.fail, w.spent })[self:Tier(t)]
end

-- The slave's own meter: the words of whichever active bond they're under.
function Holding:WordFor(t)
    for _, b in pairs(ns.db.bonds or {}) do
        if b.role == "slave" and b.status == "active" then return self:Word(t, b) end
    end
    return self:Word(t)
end

-- What a weight is, in this bond's words ("a light dumbbell").
function Holding:Flavor(w, bond)
    return ("a %s %s"):format(w.size or "light", self:Terms(bond).object)
end

-- The Weights button's tip, in this bond's words.
function Holding:OrderTip(bond)
    local w = self:Terms(bond)
    return ("Make them %s a %s: small, medium, large or oversized"):format(w.hold, w.object)
end

-- The build-up rates for one bond: the master's synced copy (bond.wtRates)
-- over the built-in defaults - one rate per weight class plus the recovery
-- rate. Safe on anything - a bond with no rates simply gets the defaults.
function Holding:Rates(bond)
    local out = ns.Copy(self.DEF_RATES)
    local src = bond and bond.wtRates
    if type(src) == "table" then
        for _, k in ipairs(self.RATE_KEYS) do
            local n = tonumber(src[k])
            if n then out[k] = math.max(0, math.min(100, n)) end
        end
    end
    return out
end

-- The tiredness a second one weight class builds while it's held.
function Holding:Rate(id, bond)
    return self:Rates(bond)[id] or self.DEF_RATES[id] or 4
end

-- The tiredness a second that comes back after the weight is set down.
function Holding:Recover(bond)
    return self:Rates(bond).recover
end

-- Frozen: the master is holding the value exactly where it stands.
function Holding:Frozen(bond)
    return bond and bond.wtFrozen == true
end

-- Master: push the Options rates to every active bond, the same way the
-- words are pushed - the slave's side then runs on the master's copy.
function Holding:PushRates()
    if not (ns.db and ns.db.options and ns.db.options.weights) then return end
    local rates = ns.db.options.weights.rates
    if type(rates) ~= "table" then return end
    for _, b in pairs(ns.db.bonds or {}) do
        if b.role == "master" and b.status == "active" then
            ns.Bonds:Update(b, { wtRates = ns.Copy(rates) })
        end
    end
end

-- Master: set the slave's tiredness by hand, for the sake of the story.
-- The slave applies it and reports the new value straight back (WTS -> WTR),
-- so the master's panel follows along even when nothing is being held.
function Holding:SetTired(bond, t)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    t = math.max(0, math.min(self.MAX, math.floor(tonumber(t) or 0)))
    ns.Bonds:Send(bond, { op = "WTS", t = t })
    ns.Bonds:Log(bond, "The " .. self:Terms(bond).tired .. " is set to " .. self:Word(t, bond))
    return true
end

-- Master: send the local words to every active bond, and on to its slave
-- (wtTerms is in Bonds.SHARED, so the SET carries them like anything else).
function Holding:PushTerms()
    if not (ns.db and ns.db.options and ns.db.options.weights) then return end
    local terms = ns.db.options.weights.terms
    if type(terms) ~= "table" then return end
    for _, b in pairs(ns.db.bonds or {}) do
        if b.role == "master" and b.status == "active" then
            ns.Bonds:Update(b, { wtTerms = ns.Copy(terms) })
        end
    end
end

-- The meter's red: from a warm amber to a deep red as it builds.
function Holding:Color(t)
    local u = math.min(1, (tonumber(t) or 0) / self.MAX)
    return 0.85 - 0.35 * u, 0.60 - 0.40 * u, 0.24 - 0.14 * u
end

function Holding:Shown(t) return math.floor(math.min(self.MAX, tonumber(t) or 0) + 0.5) end

-- What the slave's Collared tells the master: tiredness is never over 100
-- (so a master on an older Collared can't draw it past full), and over
-- carries the hidden part above that, so the master's panel fades it on time.
function Holding:Report(s, reaction, line)
    local t = math.floor((s.tired or 0) + 0.5)
    return { op = "WTR", tired = math.min(self.MAX, t), over = t > self.MAX and t or nil,
        w = s.w, r = reaction, line = type(line) == "string" and line or nil }
end

---------------------------------------------------------------------------
-- Slave
---------------------------------------------------------------------------
Holding.mine = {}        -- [bond id] = { tired, at, w }

-- Something happened while they're holding (a jump, a blow taken, sitting,
-- running): the reaction for their tiredness tier, if that event is on and
-- one hasn't gone out too recently.
Holding.lastEv = {}      -- [bond id] = when the last event emote went out
function Holding:Event(bond, s, ev)
    if not bond or not s or not s.w then return end
    local o = ns.db.options.weights
    if not o or o[ev] == false then return end
    local now = GetTime()
    if self.lastEv[bond.id] and now - self.lastEv[bond.id] < self.EVENT_GAP then return end
    local id = "wt" .. self.TIERS[self:Tier(s.tired or 0)] .. ev
    local text, on = ns.Emotes:Setting(id)
    if not on or text == "" then return end
    self.lastEv[bond.id] = now
    local line = ns.Emotes:Send(bond, id)
    if line then ns.Bonds:Send(bond, self:Report(s, id, line)) end
end

ns.Bonds:OnPartner("WT", "slave", function(bond, msg, key)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "weight", why) return end
    local s = Holding.mine[bond.id] or {}
    Holding.mine[bond.id] = s
    local w = type(msg.w) == "string" and Holding.BY_ID[msg.w] or nil
    if w then
        if s.w ~= w.id then
            s.w = w.id
            s.tired = s.tired or 0
            s.at = GetTime()
            s.sent = 0
            local o = ns.db.options.weights
            Holding.nextRun[bond.id] = GetTime() + math.max(5, tonumber(o and o.runEvery) or Holding.DEF.runEvery) * (0.75 + math.random() * 0.5)
            local line = ns.Emotes:Send(bond, "wttake")
            ns.Bonds:Send(bond, Holding:Report(s, "wttake", line))
            s.iname = bond.weightItem and bond.weightItem.name
            local wtT = Holding:Terms(bond)
            ns.Bonds:Log(bond, "Given a " .. wtT.object .. " (" .. w.id .. (s.iname and (", " .. s.iname) or "") .. ") - " ..
                string.lower(Holding:Word(s.tired, bond)))
        elseif (bond.weightItem and bond.weightItem.name) ~= s.iname then
            -- still holding the same weight, but what they hold in it changed
            s.iname = bond.weightItem and bond.weightItem.name
            ns.Bonds:Log(bond, "The " .. Holding:Terms(bond).object .. " is up: " ..
                (s.iname or ("the " .. Holding:Terms(bond).object .. " itself")))
        end
    elseif s.w then
        s.w = nil
        s.at = GetTime()
        local line = ns.Emotes:Send(bond, "wtsetdown")
        ns.Bonds:Send(bond, Holding:Report(s, "wtsetdown", line))
        ns.Bonds:Log(bond, "The " .. Holding:Terms(bond).object .. " is " .. Holding:Terms(bond).setdown)
    end
    ns:Fire("TIRED_CHANGED")
end)

-- The highest tiredness from any bond (for the slave's meter).
function Holding:MyTired()
    local best = 0
    for id, s in pairs(self.mine) do best = math.max(best, self:Now(s, BondById(id))) end
    return best
end

-- The master sets the tiredness by hand (roleplay): the value jumps to the
-- number they chose, and the slave's Collared reports it straight back so
-- the master's panel follows along. Freezing still holds whatever is set.
ns.Bonds:OnPartner("WTS", "slave", function(bond, msg, key)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "weight", why) return end
    local t = math.max(0, math.min(Holding.CAP, math.floor(tonumber(msg.t) or 0)))
    local s = Holding.mine[bond.id] or {}
    Holding.mine[bond.id] = s
    s.tired = t
    s.at = GetTime() -- the recovery grace starts from now, holding or not
    ns.Bonds:Send(bond, Holding:Report(s))
    local wtT = Holding:Terms(bond)
    ns.Bonds:Log(bond, "The " .. wtT.tired .. " is set to " .. Holding:Word(t, bond))
    ns:Fire("TIRED_CHANGED")
end)

---------------------------------------------------------------------------
-- Master
---------------------------------------------------------------------------
Holding.seen = {}        -- [bond id] = { tired, at, w, r, line } as the slave reported it

function Holding:Order(bond, weight)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    if not self.BY_ID[weight] then return false, "no such weight" end
    ns.Emotes:Send(bond, "wt" .. weight)
    ns.Bonds:Send(bond, { op = "WT", w = weight })
    return true
end

function Holding:SetDown(bond)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    ns.Bonds:Send(bond, { op = "WT" })
    return true
end

ns.Bonds:OnPartner("WTR", "master", function(bond, msg, key)
    local prev = Holding.seen[bond.id]
    local w = type(msg.w) == "string" and msg.w or nil
    Holding.seen[bond.id] = { tired = math.min(Holding.CAP, tonumber(msg.over) or tonumber(msg.tired) or 0), at = GetTime(),
        w = w, r = type(msg.r) == "string" and msg.r or nil, line = type(msg.line) == "string" and msg.line or nil }
    if prev then
        local wtT = Holding:Terms(bond)
        if w and not prev.w then ns.Bonds:Log(bond, "The " .. wtT.object .. " is up")
        elseif not w and prev.w then ns.Bonds:Log(bond, "The " .. wtT.object .. " is " .. wtT.setdown .. " - " ..
            string.lower(Holding:Word(Holding.seen[bond.id].tired, bond))) end
    end
    ns:Fire("TIRED_CHANGED", bond.id)
end)

---------------------------------------------------------------------------
-- Holding: the tiredness build-up, the give-up, and what the game does
-- around it (jumping, blows taken, sitting, running)
---------------------------------------------------------------------------
Holding.nextRun = {}     -- [bond id] = when the next "while running" emote may go out
local holdLast = {}      -- where they were last tick (1.12 has no IsPlayerMoving)

ns:Every(0.25, function()
    if not ns.db then return end
    local now = GetTime()
    local o = ns.db.options.weights
    local any = false
    for id, s in pairs(Holding.mine) do
        if s.w then
            any = true
            local w = Holding.BY_ID[s.w]
            if w then
                local bond = BondById(id)
                -- frozen: the value holds exactly where it stands - no build
                if not Holding:Frozen(bond) then
                    s.tired = math.min(Holding.CAP, (s.tired or 0) + Holding:Rate(w.id, bond) * 0.25)
                end
                s.at = now
                -- the master's panel follows along while it's held
                if not s.sent or now - s.sent >= 1 then
                    s.sent = now
                    if bond then ns.Bonds:Send(bond, Holding:Report(s)) end
                end
                -- given up: the weight drops on its own (never while frozen)
                local giveUp = tonumber(o and o.giveUp) or Holding.DEF.giveUp
                if not Holding:Frozen(bond) and s.tired >= giveUp then
                    s.w = nil
                    s.at = now
                    if bond then
                        local line = ns.Emotes:Send(bond, "wtdrop")
                        ns.Bonds:Send(bond, Holding:Report(s, "wtdrop", line))
                        local wtT = Holding:Terms(bond)
                        ns.Bonds:Log(bond, "They " .. wtT.drop .. " the " .. wtT.object .. " - " ..
                            string.lower(Holding:Word(s.tired, bond)))
                    end
                    ns:Fire("TIRED_CHANGED")
                end
            end
        end
    end
    if not any then return end

    -- moving (1.12 has no IsPlayerMoving, so it watches the position)
    local moving = false
    if ns.IS112 then
        local _, x, y = ns.MyPosition()
        if x and holdLast.x and y and holdLast.y then
            moving = (math.abs(x - holdLast.x) + math.abs(y - holdLast.y)) > 0.03
        end
        holdLast.x, holdLast.y = x, y
    elseif IsPlayerMoving then
        moving = (IsPlayerMoving() and true) or false
    end
    local idle = (IsMounted and IsMounted()) or (IsSwimming and IsSwimming()) or (IsFlying and IsFlying())
    if not moving or idle then
        -- the stumble timer waits until they're really on the move
        local every = math.max(5, tonumber(o and o.runEvery) or Holding.DEF.runEvery)
        for id in pairs(Holding.mine) do
            Holding.nextRun[id] = now + every * (0.75 + math.random() * 0.5)
        end
        return
    end
    -- running: a stumble now and then
    local every = math.max(5, tonumber(o and o.runEvery) or Holding.DEF.runEvery)
    for id, s in pairs(Holding.mine) do
        if s.w and now >= (Holding.nextRun[id] or 0) then
            Holding.nextRun[id] = now + every * (0.75 + math.random() * 0.5)
            Holding:Event(BondById(id), s, "run")
        end
    end
end)

-- jumping (the same way Collared's scripts catch a landing)
local airborne
ns:Every(0.1, function()
    if not ns.db then return end
    local holding = false
    for _, s in pairs(Holding.mine) do if s.w then holding = true break end end
    if not holding then airborne = nil return end
    if IsFalling and IsFalling() then
        airborne = airborne or GetTime()
    elseif airborne then
        local t = GetTime() - airborne
        airborne = nil
        if t > 0.35 then
            for id, s in pairs(Holding.mine) do
                if s.w then Holding:Event(BondById(id), s, "jump") end
            end
        end
    end
end)

-- sitting down (resting counts, the way an innkeeper's rest does too)
ns:On("PLAYER_UPDATE_RESTING", function()
    if not (IsResting and IsResting()) then return end
    for id, s in pairs(Holding.mine) do
        if s.w then Holding:Event(BondById(id), s, "sit") end
    end
end)

-- a blow taken in combat
local lastHp
ns:On("PLAYER_LOGIN", function() lastHp = UnitHealth and ns.Plain(UnitHealth("player")) end)
ns:On("UNIT_HEALTH", function(unit)
    if unit ~= "player" or not ns.db then return end
    local hp = UnitHealth and ns.Plain(UnitHealth("player"))
    if not hp then return end
    if lastHp and hp < lastHp and InCombat and InCombat() then
        for id, s in pairs(Holding.mine) do
            if s.w then Holding:Event(BondById(id), s, "hurt") end
        end
    end
    lastHp = hp
end)

-- death ends the hold without a word about it
ns:On("PLAYER_DEAD", function()
    for _, s in pairs(Holding.mine) do
        if s.w then s.w, s.at = nil, GetTime() end
    end
    ns:Fire("TIRED_CHANGED")
end)
