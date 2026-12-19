-- Collared: spanking. The master spanks the slave at one of four powers;
-- each spank adds sting, which fades a few seconds after the spanking
-- stops. The slave's Collared picks the slave's reaction from how hard the
-- spank was (a step harsher once they're sore), posts it as the slave's
-- Collared emote (no game emote or animation plays), and tells the master
-- the new sting. At full sting (100%) the slave is overwhelmed. Sting can
-- build past that, up to 200, so they stay overwhelmed longer as it fades;
-- what's shown never goes past 100% (Spank:Shown).
--   Spank:Order(bond, power)      master: "light", "medium", "hard", "brutal"
--   master -> slave  SP  { p = power }
--   slave -> master  SPR { sting (0-100), over (the real sting, when past 100),
--                         count, r = the reaction's emote id, tok = how the
--                         master's portraits of the slave move }
-- Every text (the master's spanks, three reactions per power and the
-- overwhelmed one) can be changed or turned off in Options.

local ns = Collared
local Spank = {}
ns.Spank = Spank

Spank.POWERS = {
-- portrait: how the master's portraits of the slave move (only there)
-- flavor: what the master's button says it is (no numbers: this is roleplay)
    { id = "light",  label = "Light",  flavor = "a playful swat",   sting = 6,  portrait = "LAUGH" },
    { id = "medium", label = "Medium", flavor = "a firm smack",     sting = 14, portrait = "CRY" },
    { id = "hard",   label = "Hard",   flavor = "a stinging spank", sting = 26, portrait = "CRY" },
    { id = "brutal", label = "Brutal", flavor = "all your strength", sting = 45, portrait = "CRY" },
}
Spank.BY_ID = {}
for i, p in ipairs(Spank.POWERS) do p.n = i; Spank.BY_ID[p.id] = p end

Spank.SORE = 75          -- from here, reactions come out a step harsher
Spank.MAX = 100          -- overwhelmed (and the most that's ever shown)
Spank.CAP = 200          -- how far sting can build past that, unseen
Spank.FADE_AFTER = 3     -- seconds after the last spank before sting fades
Spank.FADE_RATE = 2      -- sting a second while it fades
Spank.VARIANTS = 3       -- reactions per power

-- Sting now, from a { sting, at } record.
function Spank:Now(s)
    if not s then return 0 end
    local idle = GetTime() - (s.at or 0) - self.FADE_AFTER
    if idle <= 0 then return s.sting or 0 end
    return math.max(0, (s.sting or 0) - idle * self.FADE_RATE)
end

-- Sting in words, the way both sides see it (no numbers outside Options).
function Spank:Word(st)
    st = tonumber(st) or 0
    if st <= 0 then return "Untouched" end
    if st < 25 then return "Warm" end
    if st < 50 then return "Stinging" end
    if st < 75 then return "Burning" end
    if st < self.MAX then return "Sore" end
    return "Overwhelmed"
end

-- The meter's red: from a warm pink to a deep red as it builds.
function Spank:Color(st)
    local t = math.min(1, (tonumber(st) or 0) / self.MAX)
    return 0.80 - 0.25 * t, 0.40 - 0.31 * t, 0.36 - 0.27 * t
end

-- Sting as a whole number, never over 100 (Options and tests only).
function Spank:Shown(st) return math.floor(math.min(self.MAX, tonumber(st) or 0) + 0.5) end

-- One spank on a { sting, count, at } record: returns the reaction's emote
-- id and how the portraits move. (Also used by test mode's pretend slave.)
function Spank:Hit(s, power)
    local p = self.BY_ID[power]
    if not p then return nil end
    local before = self:Now(s)
    if before <= 0 then s.count = 0 end
    s.count = (s.count or 0) + 1
    s.sting = math.min(self.CAP, before + p.sting)
    s.at = GetTime()
    if s.sting >= self.MAX then return "ouchmax", "KNEEL" end
    local tier = math.min(ns.len(self.POWERS), p.n + (before >= self.SORE and 1 or 0))
    local tp = self.POWERS[tier]
    -- one of that power's reactions the slave hasn't turned off
    local on = {}
    for v = 1, self.VARIANTS do
        local id = "ouch" .. tp.id .. v
        local text, enabled = ns.Emotes:Setting(id)
        if enabled and text ~= "" then table.insert(on, id) end
    end
    return on[1] and on[math.random(ns.len(on))] or nil, tp.portrait
end

-- What the slave's Collared tells the master: sting is never over 100 (so
-- a master on an older Collared can't draw it past full), and over carries
-- the hidden part above that, so the master's panel fades it on time.
-- line: the reaction as it went out, for the master's panel.
function Spank:Report(s, reaction, portrait, line)
    local st = math.floor((s.sting or 0) + 0.5)
    return { op = "SPR", sting = math.min(self.MAX, st), over = st > self.MAX and st or nil, count = s.count,
        r = reaction, tok = portrait, line = type(line) == "string" and line or nil }
end

---------------------------------------------------------------------------
-- Slave
---------------------------------------------------------------------------
Spank.mine = {}          -- [bond id] = { sting, count, at }

-- The highest sting from any bond (for the slave's meter).
function Spank:MySting()
    local best = 0
    for _, s in pairs(self.mine) do best = math.max(best, self:Now(s)) end
    return best
end

ns.Bonds:OnPartner("SP", "slave", function(bond, msg, key)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "spank", why) return end
    if not Spank.BY_ID[msg.p] then return end
    local s = Spank.mine[bond.id] or {}
    Spank.mine[bond.id] = s
    local reaction, portrait = Spank:Hit(s, msg.p)
    local line = reaction and ns.Emotes:Send(bond, reaction)
    ns.Bonds:Send(bond, Spank:Report(s, reaction, portrait, line))
    ns.Bonds:Log(bond, "Spanked (" .. msg.p .. ") - " .. string.lower(Spank:Word(s.sting)))
    ns:Fire("STING_CHANGED")
end)

---------------------------------------------------------------------------
-- Master
---------------------------------------------------------------------------
Spank.seen = {}          -- [bond id] = { sting, count, at, r } as the slave's Collared reported it

function Spank:Order(bond, power)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    if not self.BY_ID[power] then return false, "no such power" end
    ns.Emotes:Send(bond, "spank" .. power)
    ns.Bonds:Send(bond, { op = "SP", p = power })
    return true
end

ns.Bonds:OnPartner("SPR", "master", function(bond, msg, key)
    Spank.seen[bond.id] = { sting = math.min(Spank.CAP, tonumber(msg.over) or tonumber(msg.sting) or 0), count = tonumber(msg.count) or 0, at = GetTime(),
        r = type(msg.r) == "string" and msg.r or nil, line = type(msg.line) == "string" and msg.line or nil }
    ns.Bonds:Log(bond, "Spank - " .. string.lower(Spank:Word(Spank.seen[bond.id].sting)))
    if msg.tok and ns.Portraits then ns.Portraits:Play(key, msg.tok) end
    ns:Fire("STING_CHANGED", bond.id)
end)
