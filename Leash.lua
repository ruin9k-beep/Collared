-- Collared: the leash.
--
-- While a leash is clipped on, master and slave send each other where they
-- are once a second (hidden addon whispers), with whether they're on a
-- flight path, dead, or in a dungeon or raid. Each side knows how far apart
-- they are, the leash lines point the way, and the slave's Collared notices
-- when the leash pulls taut. Both must be on the same map; anywhere else the
-- leash is "out of reach".
--
-- The leash pauses (no taut checks, no tugs, no following) while either of
-- them is offline, on a flight path, dead, or - if the master's bond setting
-- says so - in a dungeon or raid, and picks up again 3 seconds after the
-- last of those ends.
--
-- An addon can't move a character, so a tug (or a taut leash) gets the
-- slave's Obey button ready to follow the master; the slave's own press is
-- what makes them follow.

local ns = Collared
local Leash = { pos = {}, taut = {}, lastTaut = {}, pausedWhy = {}, graceUntil = {} }
ns.Leash = Leash

local FRESH = 5            -- seconds before a silent partner counts as offline
local GRACE = 3              -- seconds a pause outlasts its reason
local TAUT_EMOTE_EVERY = 20

function Leash:Clipped(bond)
    return bond and bond.leash and bond.leash.on and ns.Bonds:Active(bond) and true or false
end

local function PauseInInstances(bond)
    return not (bond.leash and bond.leash.pauseInstances == false)
end

-- What I know of the partner right now: { map, x, y, taxi, dead, inst } or
-- nil when they're offline. Leashed partners report every second; others
-- only through their beacon.
function Leash:PartnerState(bond)
    local p = self.pos[bond.id]
    if p and GetTime() - p.t < FRESH then return p end
    if bond.leash and bond.leash.on and ns.Bonds:Active(bond) then
        -- leashed partners talk every second; silence means offline
        if p or not ns.Net:Online(bond.partner) then return nil end
    end
    local e = ns.Net:Seen(bond.partner)
    if e and ns.Net:Online(bond.partner) then return e end
    return nil
end

-- Why the leash is paused right now (text), or nil.
function Leash:PauseReason(bond)
    local taxi, dead, inst = ns.Net:MyState()
    if taxi then return "you're in flight" end
    if dead then return "you're dead" end
    if inst and PauseInInstances(bond) then return "paused in a dungeon" end
    local s = self:PartnerState(bond)
    if not s then return ns.Net:InGroup(bond.partner) and "offline" or "not in your group" end
    if s.taxi then return "in flight" end
    if s.dead then return "dead" end
    if s.inst and PauseInInstances(bond) then return "paused in a dungeon" end
    return nil
end

-- Paused (with the reason), including the 3 seconds after a pause ends.
function Leash:Paused(bond)
    local why = self:PauseReason(bond)
    if why then return why end
    local g = self.graceUntil[bond.id]
    if g and GetTime() < g then return "resuming" end
    return nil
end

function Leash:PartnerPos(bond)
    local s = self:PartnerState(bond)
    if s then return s.map, s.x, s.y end
    return nil
end

function Leash:Distance(bond)
    -- 1.12 with UnitXP_SP3: exact, when the game can see them
    if ns.EXT.unitxp then
        local d = ns.UnitDistance(ns.Net:UnitFor(bond.partner))
        if d then return d end
    end
    local m1, x1, y1 = ns.Net:MyPosition()
    local m2, x2, y2 = self:PartnerPos(bond)
    return ns.Net.Distance(m1, x1, y1, m2, x2, y2)
end

-- How far off my facing the partner is, in degrees (0 = straight ahead,
-- going round the way BloomRoute's arrow does), or nil.
function Leash:Turn(bond)
    local m1, x1, y1 = ns.Net:MyPosition()
    local m2, x2, y2 = self:PartnerPos(bond)
    if not (m1 and m2 and tostring(m1) == tostring(m2) and x1 and x2) then return nil end
    local facing = ns.PlayerFacing()
    if not facing then return nil end
    local dx, dy = x2 - x1, y2 - y1
    if dx * dx + dy * dy < 1 then return nil end
    return ns.mod(math.deg(math.atan2(dx, -dy)) + math.deg(facing), 360)
end

-- How far someone is, in words (Collared shows no yards outside the
-- settings: this is roleplay). With a leash, against its length.
function Leash:Nearness(d, length)
    if not d then return nil end
    if d <= 4 then return "at your side" end
    if length then
        if d < length * 0.75 then return "leash slack" end
        if d <= length then return "leash pulling" end
        return "straining at the leash"
    end
    if d <= 15 then return "close by" end
    if d <= 40 then return "nearby" end
    if d <= 100 then return "in sight" end
    return "far away"
end

-- A leash's length, in words.
function Leash:LengthWord(length)
    length = length or 15
    if length <= 8 then return "a short leash" end
    if length <= 22 then return "a leash" end
    return "a long leash"
end

-- One line of leash status, as shown on screen: text, and whether the leash
-- is working.
function Leash:Status(bond)
    local why = self:Paused(bond)
    if why then return why, false end
    local d = self:Distance(bond)
    if self.taut[bond.id] then return "leash taut", true end
    if not d then return "out of reach", true end
    return self:Nearness(d, bond.leash and bond.leash.length or 15), true
end

function Leash:Forget(id)
    self.pos[id], self.taut[id], self.lastTaut[id], self.pausedWhy[id], self.graceUntil[id] = nil, nil, nil, nil, nil
end

---------------------------------------------------------------------------
-- Positions, pauses and taut, once a second
---------------------------------------------------------------------------
-- Leashed partners hear where I am every second. Every partner hears at
-- once when I take a flight, die, come back, or enter or leave a dungeon.
local lastState
ns:Every(1, function()
    if not ns.db then return end
    local map, x, y
    local taxi, dead, inst = ns.Net:MyState()
    local state = tostring(taxi) .. tostring(dead) .. tostring(inst)
    local changed = state ~= lastState
    lastState = state
    if not ns.Bonds.leaving then
        for _, b in pairs(ns.db.bonds) do
            if b.status == "active" and ns.Net:Online(b.partner) and (changed or (b.leash and b.leash.on)) then
                if not map then map, x, y = ns.Net:MyPosition() end
                ns.Bonds:Send(b, { op = "P", map = map, x = x and math.floor(x * 10) / 10, y = y and math.floor(y * 10) / 10,
                    taxi = taxi or nil, dead = dead or nil, inst = inst })
            end
        end
    end
    Leash:CheckPauses()
    Leash:CheckTaut()
end)

ns.Bonds:OnPartner("P", nil, function(bond, msg, key, addr)
    Leash.pos[bond.id] = { map = msg.map, x = msg.x, y = msg.y, taxi = msg.taxi, dead = msg.dead, inst = msg.inst, t = GetTime() }
    -- the newest word on where they are and what they're doing
    local e = ns.Net.dir[key]
    if e then
        e.seen, e.map, e.x, e.y = GetTime(), msg.map, msg.x, msg.y
        e.taxi, e.dead, e.inst = msg.taxi, msg.dead, msg.inst
    end
end)

-- Notices pauses starting and ending (for the grace period and to drop a
-- waiting follow).
function Leash:CheckPauses()
    for _, b in pairs(ns.db.bonds) do
        if b.status == "active" then
            local why = self:PauseReason(b)
            local was = self.pausedWhy[b.id]
            if why and not was then
                self.pausedWhy[b.id] = why
                self.taut[b.id] = nil
                if b.role == "slave" and ns.Obey then ns.Obey:Cancel(b.id, "follow", nil, "the leash is paused (" .. why .. ")") end
                ns.Bonds:Changed(b)
            elseif not why and was then
                self.pausedWhy[b.id] = nil
                self.graceUntil[b.id] = GetTime() + GRACE
                ns.Bonds:Changed(b)
            elseif why then
                self.pausedWhy[b.id] = why
            end
        end
    end
end

function Leash:CheckTaut()
    for _, b in pairs(ns.db.bonds) do
        if b.role == "slave" and self:Clipped(b) and not self:Paused(b) then
            local taut, d = self:PastLength(b)
            if taut and not self.taut[b.id] then
                self.taut[b.id] = true
                local master = ns.Tokens:Name(b.partner)
                -- (both leashed, and theirs is taut already: said once is enough)
                local other = ns.Mutual:Pair(b)
                local said = other and self.taut[other.id]
                if not said then ns.Bonds:Notice("The leash pulls taut: " .. master .. " is " .. math.floor(d) .. " yards away.") end
                ns.Bonds:Send(b, { op = "TT", taut = true, d = math.floor(d) })
                if not said and (not self.lastTaut[b.id] or GetTime() - self.lastTaut[b.id] > TAUT_EMOTE_EVERY) then
                    self.lastTaut[b.id] = GetTime()
                    ns.Emotes:Send(b, "taut")
                end
                if ns.Obey then ns.Obey:ArmFollow(b, "taut") end
                if ns.HUD then ns.HUD:Flash() end
            elseif not taut and self.taut[b.id] then
                self.taut[b.id] = nil
                ns.Bonds:Send(b, { op = "TT", taut = false })
                -- back in range settles the leash's own pulls (taut, tug), not a Come
                if ns.Obey then ns.Obey:Cancel(b.id, "follow", "taut"); ns.Obey:Cancel(b.id, "follow", "tug") end
            end
        elseif b.role == "slave" and self.taut[b.id] then
            self.taut[b.id] = nil
            ns.Bonds:Send(b, { op = "TT", taut = false })
        end
    end
end

ns.Bonds:OnPartner("TT", "master", function(bond, msg, key, addr)
    Leash.taut[bond.id] = msg.taut and true or nil
    local other = ns.Mutual:Pair(bond)
    if msg.taut and not (other and Leash.taut[other.id]) then
        ns.Bonds:Notice("Your leash on " .. ns.Tokens:Name(key) .. " pulls taut (" .. tostring(msg.d or "?") .. " yards).")
    end
    ns.Bonds:Changed(bond)
end)

---------------------------------------------------------------------------
-- Master actions
---------------------------------------------------------------------------
function Leash:SetClipped(bond, on)
    if bond.role ~= "master" or not ns.Bonds:Active(bond) then return end
    local leash = ns.Copy(bond.leash or {})
    leash.on = on and true or false
    ns.Bonds:Update(bond, { leash = leash }, on and "The leash is clipped on." or "The leash is unclipped.")
    ns.Emotes:Send(bond, on and "leashon" or "leashoff")
    if not on then self:Forget(bond.id) end
end

-- Is the leash past its length?
function Leash:PastLength(bond)
    local d = self:Distance(bond)
    return d and d > (tonumber(bond.leash and bond.leash.length) or 15) or false, d
end

-- Can the master tug right now? (true) or (false, why)
function Leash:CanTug(bond)
    if bond.role ~= "master" then return false, "they're not your slave" end
    local why = ns.Bonds:Why(bond)
    if why then return false, why end
    if not (bond.leash and bond.leash.on) then return false, "no leash is clipped on" end
    why = self:Paused(bond)
    if why then return false, "the leash is paused (" .. why .. ")" end
    return true
end

function Leash:Tug(bond)
    local ok, why = self:CanTug(bond)
    if not ok then return false, why end
    if not ns.Bonds:Allow(bond, "out") then return false, "only two actions per second are allowed" end
    -- taut as the slave's Collared last reported it
    ns.Emotes:Send(bond, self.taut[bond.id] and "tugtaut" or "tug")
    ns.Bonds:Send(bond, { op = "TUG" })
    ns.Bonds:Log(bond, "You tugged the leash.")
    return true
end

ns.Bonds:OnPartner("TUG", "slave", function(bond, msg, key, addr)
    local why = ns.Bonds:Why(bond, "in")
        or (not (bond.leash and bond.leash.on) and "no leash is clipped on")
        or (Leash:Paused(bond) and ("the leash is paused (" .. Leash:Paused(bond) .. ")"))
    if why then ns.Bonds:Refuse(bond, "tug", why) return end
    ns.Bonds:Log(bond, ns.Tokens:Name(key) .. " tugged your leash.")
    if ns.HUD then ns.HUD:Banner(ns.Tokens:Name(key) .. " tugs your leash", "Press Obey to follow"); ns.HUD:Flash() end
    if ns.Obey then ns.Obey:ArmFollow(bond, "tug") end
    ns:Fire("TUGGED", bond.id)
end)
