-- Collared: weights. The master makes the slave hold a weight - small (light),
-- medium, large (heavy) or oversized (massive) - and tiredness builds every
-- second they hold it, fading a few seconds after the weight is set down, the
-- way sting fades after a spanking. While they hold, the slave's Collared
-- posts an emote when something happens - a jump, a blow taken in combat,
-- sitting down, or a stumble now and then while running - with the text
-- picked from how tired they are (the tiers are set in Options). At the
-- give-up point the weight drops on its own.
--   Weights:Order(bond, weight)    master: "light", "medium", "heavy", "massive"
--   Weights:SetDown(bond)          master: let go
--   master -> slave  WT  { w = weight id; no w means set down }
--   slave -> master  WTR { tired (0-100), over (the real tiredness, past 100),
--                          w, r = the event's emote id, line }
-- Every text (the master's four orders, the slave's take / set-down / drop,
-- and the four events in each of the four tiredness tiers) can be changed
-- or turned off in Options.

local ns = Collared
local Weights = {}
ns.Weights = Weights

Weights.WEIGHTS = {
-- flavor: what the master's button says it is (no numbers: this is roleplay)
-- rate: tiredness a second while it's held
    { id = "light",   label = "Small",     flavor = "a light weight",   rate = 4 },
    { id = "medium",  label = "Medium",    flavor = "a medium weight",  rate = 8 },
    { id = "heavy",   label = "Large",     flavor = "a heavy weight",   rate = 14 },
    { id = "massive", label = "Oversized", flavor = "a massive weight", rate = 24 },
}
Weights.BY_ID = {}
for _, w in ipairs(Weights.WEIGHTS) do Weights.BY_ID[w.id] = w end

Weights.MAX = 100        -- spent (and the most that's ever shown)
Weights.CAP = 200        -- how far tiredness can build past that, unseen
Weights.FADE_AFTER = 3   -- seconds after the weight is set down before it fades
Weights.FADE_RATE = 6    -- tiredness a second while it fades (holding is steady work, so it recovers fast)
Weights.EVENT_GAP = 5    -- seconds between two event emotes for the same slave
Weights.TIERS = { "fresh", "straining", "failing", "spent" }
local WORDS = { "Rested", "Steady", "Straining", "Failing", "Spent" }
Weights.DEF = { straining = 40, failing = 75, giveUp = 100, runEvery = 30,
    jump = true, hurt = true, sit = true, run = true }

ns:On("DB_READY", function()
    ns.db.options.weights = ns.Defaults(ns.db.options.weights or {}, ns.Copy(Weights.DEF))
end)

local function BondById(id)
    for _, b in pairs(ns.db.bonds) do if b.id == id then return b end end
end

---------------------------------------------------------------------------
-- Tiredness tiers: the ranges the emote scripts read, set in the slave's
-- Options (straining at, failing at, give up at)
---------------------------------------------------------------------------
function Weights:Tiers()
    local o = (ns.db and ns.db.options and ns.db.options.weights) or self.DEF
    local lo = math.max(1, math.floor(tonumber(o.straining) or self.DEF.straining))
    local hi = math.max(lo + 1, math.floor(tonumber(o.failing) or self.DEF.failing))
    return lo, math.min(hi, self.MAX - 1)
end

-- 1 fresh, 2 straining, 3 failing, 4 spent
function Weights:Tier(tired)
    local lo, hi = self:Tiers()
    tired = tonumber(tired) or 0
    if tired >= self.MAX then return 4 end
    if tired >= hi then return 3 end
    if tired >= lo then return 2 end
    return 1
end

-- Tiredness now, from a { tired, at, w } record (fades once the weight is down).
function Weights:Now(s)
    if not s then return 0 end
    if s.w then return s.tired or 0 end
    local idle = GetTime() - (s.at or 0) - self.FADE_AFTER
    if idle <= 0 then return s.tired or 0 end
    return math.max(0, (s.tired or 0) - idle * self.FADE_RATE)
end

-- Tiredness in words, the way both sides see it (no numbers outside Options).
function Weights:Word(t)
    t = tonumber(t) or 0
    if t <= 0 then return WORDS[1] end
    return WORDS[self:Tier(t)]
end

-- The meter's red: from a warm amber to a deep red as it builds.
function Weights:Color(t)
    local u = math.min(1, (tonumber(t) or 0) / self.MAX)
    return 0.85 - 0.35 * u, 0.60 - 0.40 * u, 0.24 - 0.14 * u
end

function Weights:Shown(t) return math.floor(math.min(self.MAX, tonumber(t) or 0) + 0.5) end

-- What the slave's Collared tells the master: tiredness is never over 100
-- (so a master on an older Collared can't draw it past full), and over
-- carries the hidden part above that, so the master's panel fades it on time.
function Weights:Report(s, reaction, line)
    local t = math.floor((s.tired or 0) + 0.5)
    return { op = "WTR", tired = math.min(self.MAX, t), over = t > self.MAX and t or nil,
        w = s.w, r = reaction, line = type(line) == "string" and line or nil }
end

---------------------------------------------------------------------------
-- Slave
---------------------------------------------------------------------------
Weights.mine = {}        -- [bond id] = { tired, at, w }

-- Something happened while they're holding (a jump, a blow taken, sitting,
-- running): the reaction for their tiredness tier, if that event is on and
-- one hasn't gone out too recently.
Weights.lastEv = {}      -- [bond id] = when the last event emote went out
function Weights:Event(bond, s, ev)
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
    local s = Weights.mine[bond.id] or {}
    Weights.mine[bond.id] = s
    local w = type(msg.w) == "string" and Weights.BY_ID[msg.w] or nil
    if w then
        if s.w ~= w.id then
            s.w = w.id
            s.tired = s.tired or 0
            s.at = GetTime()
            s.sent = 0
            local o = ns.db.options.weights
            Weights.nextRun[bond.id] = GetTime() + math.max(5, tonumber(o and o.runEvery) or Weights.DEF.runEvery) * (0.75 + math.random() * 0.5)
            local line = ns.Emotes:Send(bond, "wttake")
            ns.Bonds:Send(bond, Weights:Report(s, "wttake", line))
            s.iname = bond.weightItem and bond.weightItem.name
            ns.Bonds:Log(bond, "Given a weight (" .. w.id .. (s.iname and (", " .. s.iname) or "") .. ") - " ..
                string.lower(Weights:Word(s.tired)))
        elseif (bond.weightItem and bond.weightItem.name) ~= s.iname then
            -- still holding the same weight, but what they hold in it changed
            s.iname = bond.weightItem and bond.weightItem.name
            ns.Bonds:Log(bond, "Now holding " .. (s.iname or "the weight itself"))
        end
    elseif s.w then
        s.w = nil
        s.at = GetTime()
        local line = ns.Emotes:Send(bond, "wtsetdown")
        ns.Bonds:Send(bond, Weights:Report(s, "wtsetdown", line))
        ns.Bonds:Log(bond, "Weight set down")
    end
    ns:Fire("TIRED_CHANGED")
end)

-- The highest tiredness from any bond (for the slave's meter).
function Weights:MyTired()
    local best = 0
    for _, s in pairs(self.mine) do best = math.max(best, self:Now(s)) end
    return best
end

---------------------------------------------------------------------------
-- Master
---------------------------------------------------------------------------
Weights.seen = {}        -- [bond id] = { tired, at, w, r, line } as the slave reported it

function Weights:Order(bond, weight)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    if not self.BY_ID[weight] then return false, "no such weight" end
    ns.Emotes:Send(bond, "wt" .. weight)
    ns.Bonds:Send(bond, { op = "WT", w = weight })
    return true
end

function Weights:SetDown(bond)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    ns.Bonds:Send(bond, { op = "WT" })
    return true
end

ns.Bonds:OnPartner("WTR", "master", function(bond, msg, key)
    local prev = Weights.seen[bond.id]
    local w = type(msg.w) == "string" and msg.w or nil
    Weights.seen[bond.id] = { tired = math.min(Weights.CAP, tonumber(msg.over) or tonumber(msg.tired) or 0), at = GetTime(),
        w = w, r = type(msg.r) == "string" and msg.r or nil, line = type(msg.line) == "string" and msg.line or nil }
    if prev then
        if w and not prev.w then ns.Bonds:Log(bond, "Weight taken up")
        elseif not w and prev.w then ns.Bonds:Log(bond, "Weight set down - " .. string.lower(Weights:Word(Weights.seen[bond.id].tired))) end
    end
    ns:Fire("TIRED_CHANGED", bond.id)
end)

---------------------------------------------------------------------------
-- Holding: the tiredness build-up, the give-up, and what the game does
-- around it (jumping, blows taken, sitting, running)
---------------------------------------------------------------------------
Weights.nextRun = {}     -- [bond id] = when the next "while running" emote may go out
local holdLast = {}      -- where they were last tick (1.12 has no IsPlayerMoving)

ns:Every(0.25, function()
    if not ns.db then return end
    local now = GetTime()
    local o = ns.db.options.weights
    local any = false
    for id, s in pairs(Weights.mine) do
        if s.w then
            any = true
            local w = Weights.BY_ID[s.w]
            if w then
                s.tired = math.min(Weights.CAP, (s.tired or 0) + w.rate * 0.25)
                s.at = now
                -- the master's panel follows along while it's held
                if not s.sent or now - s.sent >= 1 then
                    s.sent = now
                    local bond = BondById(id)
                    if bond then ns.Bonds:Send(bond, Weights:Report(s)) end
                end
                -- given up: the weight drops on its own
                local giveUp = tonumber(o and o.giveUp) or Weights.DEF.giveUp
                if s.tired >= giveUp then
                    local bond = BondById(id)
                    s.w = nil
                    s.at = now
                    if bond then
                        local line = ns.Emotes:Send(bond, "wtdrop")
                        ns.Bonds:Send(bond, Weights:Report(s, "wtdrop", line))
                        ns.Bonds:Log(bond, "Gave up - " .. string.lower(Weights:Word(s.tired)))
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
        local every = math.max(5, tonumber(o and o.runEvery) or Weights.DEF.runEvery)
        for id in pairs(Weights.mine) do
            Weights.nextRun[id] = now + every * (0.75 + math.random() * 0.5)
        end
        return
    end
    -- running: a stumble now and then
    local every = math.max(5, tonumber(o and o.runEvery) or Weights.DEF.runEvery)
    for id, s in pairs(Weights.mine) do
        if s.w and now >= (Weights.nextRun[id] or 0) then
            Weights.nextRun[id] = now + every * (0.75 + math.random() * 0.5)
            Weights:Event(BondById(id), s, "run")
        end
    end
end)

-- jumping (the same way Collared's scripts catch a landing)
local airborne
ns:Every(0.1, function()
    if not ns.db then return end
    local holding = false
    for _, s in pairs(Weights.mine) do if s.w then holding = true break end end
    if not holding then airborne = nil return end
    if IsFalling and IsFalling() then
        airborne = airborne or GetTime()
    elseif airborne then
        local t = GetTime() - airborne
        airborne = nil
        if t > 0.35 then
            for id, s in pairs(Weights.mine) do
                if s.w then Weights:Event(BondById(id), s, "jump") end
            end
        end
    end
end)

-- sitting down (resting counts, the way an innkeeper's rest does too)
ns:On("PLAYER_UPDATE_RESTING", function()
    if not (IsResting and IsResting()) then return end
    for id, s in pairs(Weights.mine) do
        if s.w then Weights:Event(BondById(id), s, "sit") end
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
        for id, s in pairs(Weights.mine) do
            if s.w then Weights:Event(BondById(id), s, "hurt") end
        end
    end
    lastHp = hp
end)

-- death ends the hold without a word about it
ns:On("PLAYER_DEAD", function()
    for _, s in pairs(Weights.mine) do
        if s.w then s.w, s.at = nil, GetTime() end
    end
    ns:Fire("TIRED_CHANGED")
end)
