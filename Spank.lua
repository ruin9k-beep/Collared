-- Collared: spanking. The master spanks the slave at one of four powers;
-- each spank adds sting, which fades a few seconds after the spanking
-- stops. The slave's Collared picks the slave's reaction from how hard the
-- spank was (a step harsher once they're sore), posts it as the slave's
-- Collared emote (no game emote or animation plays), and tells the master
-- the new sting. At full sting (100%) the slave is overwhelmed. Sting can
-- build past that, up to the master's cap, so they stay overwhelmed longer
-- as it fades; what's shown never goes past 100% (Spank:Shown). How much
-- each power stings, where the levels start, the cap and the fade are the
-- master's settings (Spank.CFG, Options > Spanking), sent with the bond.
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
-- (how much each stings is the master's setting: Spank.CFG.powers)
    { id = "light",  label = "Light",  flavor = "a playful swat",   portrait = "LAUGH" },
    { id = "medium", label = "Medium", flavor = "a firm smack",     portrait = "CRY" },
    { id = "hard",   label = "Hard",   flavor = "a stinging spank", portrait = "CRY" },
    { id = "brutal", label = "Brutal", flavor = "all your strength", portrait = "CRY" },
}
Spank.BY_ID = {}
for i, p in ipairs(Spank.POWERS) do p.n = i; Spank.BY_ID[p.id] = p end

Spank.MAX = 100          -- overwhelmed (and the most that's ever shown)
Spank.VARIANTS = 3       -- reactions per power

-- The master's settings (Options > Spanking), sent to their slaves with
-- every bond (bond.spcfg); the slave's Collared plays by their master's.
Spank.CFG = {
    powers = { light = 6, medium = 14, hard = 26, brutal = 45 },   -- sting each spank adds
    stinging = 25,   -- sting where each level starts (warm is anything above 0)
    burning = 50,
    sore = 75,       -- (and from here, reactions come out a step harsher)
    cap = 200,       -- the sting cap: how high it can go (meters stop at 100)
    fadeAfter = 3,   -- seconds after the last spank before sting fades
    fadeRate = 2,    -- sting a second while it fades
}
Spank.LIMITS = {
    power = { 0, 200 }, stinging = { 1, 97 }, burning = { 2, 98 }, sore = { 3, 99 },
    cap = { 100, 1000 }, fadeAfter = { 0, 600 }, fadeRate = { 0.1, 200 },
}

local function Clamp(k, v, def)
    v = tonumber(v)
    if not v then return def end
    local l = Spank.LIMITS[k]
    if l then v = math.max(l[1], math.min(l[2], v)) end
    return v
end

-- Only well-formed settings (from a partner, or saved): every field there,
-- in range, the levels in order. Missing ones are the defaults.
function Spank.CleanCfg(t)
    t = type(t) == "table" and t or {}
    local D = Spank.CFG
    local out = { powers = {} }
    local src = type(t.powers) == "table" and t.powers or {}
    for _, p in ipairs(Spank.POWERS) do out.powers[p.id] = Clamp("power", src[p.id], D.powers[p.id]) end
    for _, k in ipairs({ "stinging", "burning", "sore", "cap", "fadeAfter", "fadeRate" }) do out[k] = Clamp(k, t[k], D[k]) end
    if out.burning <= out.stinging then out.burning = math.min(98, out.stinging + 1) end
    if out.sore <= out.burning then out.sore = math.min(99, out.burning + 1) end
    return out
end

function Spank:MyCfg()
    local o = ns.db and ns.db.options and ns.db.options.spank
    return o and o.cfg or nil
end

-- The settings a bond plays by: the master's (mine, for no bond or an
-- older bond of mine). Always checked and complete.
local cfgCache = setmetatable({}, { __mode = "k" })
local DEFAULT_CFG
function Spank:Cfg(bond)
    local src
    if bond then src = bond.spcfg or (bond.role == "master" and self:MyCfg()) or nil
    else src = self:MyCfg() end
    if not src then DEFAULT_CFG = DEFAULT_CFG or self.CleanCfg(nil); return DEFAULT_CFG end
    local c = cfgCache[src]
    if not c then c = self.CleanCfg(src); cfgCache[src] = c end
    return c
end
function Spank:CfgEdited() for k in pairs(cfgCache) do cfgCache[k] = nil end end
-- sting levels, as the spank scripts' filter and the names know them
Spank.TIERS = { "untouched", "warm", "stinging", "burning", "sore", "overwhelmed" }

---------------------------------------------------------------------------
-- Names: the master's words for spanking (Options > Spanking), sent with
-- every bond's settings (bond.spnames). Each is also a token ({spank}
-- {rear} {stingwarm}...), plus {power} (the spank's power, lowercase) and
-- {stingword} (how much it stings now, lowercase).
---------------------------------------------------------------------------
Spank.NAMES = {
    spank = "spank", spanks = "spanks", spanking = "spanking", spanked = "spanked",
    sting = "sting", rear = "rear", backside = "backside", pants = "pants",
    powerlight = "Light", powermedium = "Medium", powerhard = "Hard", powerbrutal = "Brutal",
    powerlightflavor = "a playful swat", powermediumflavor = "a firm smack",
    powerhardflavor = "a stinging spank", powerbrutalflavor = "all your strength",
    stinguntouched = "Untouched", stingwarm = "Warm", stingstinging = "Stinging", stingburning = "Burning",
    stingsore = "Sore", stingoverwhelmed = "Overwhelmed",
    spankwaiting = "They're waiting to see what you'll do.",
    spankfaded = "The {sting} has faded.",
    spanknote = "The {sting} fades soon after you stop.",
}
-- Options rows: a label, then up to five names side by side ("wide": one long text)
Spank.NAME_ROWS = {
    { "Spank (verb)", "spank", "spanks", "spanking", "spanked", g = "words", sub = { "base (to spank)", "he/she form (spanks)", "-ing (spanking)", "past (spanked)" } },
    { "Nouns", "sting", "rear", "backside", "pants", g = "words" },
    { "Powers", "powerlight", "powermedium", "powerhard", "powerbrutal", g = "powers" },
    { "Powers in a phrase", "powerlightflavor", "powermediumflavor", "powerhardflavor", "powerbrutalflavor", g = "powers" },
    { "Sting words", "stinguntouched", "stingwarm", "stingstinging", "stingburning", "stingsore", g = "sting" },
    { "Sting word at maximum", "stingoverwhelmed", g = "sting" },
    { "Panel: waiting", "spankwaiting", wide = true, g = "texts" },
    { "Panel: faded", "spankfaded", wide = true, g = "texts" },
    { "Panel: note", "spanknote", wide = true, g = "texts" },
}
Spank.NAME_MAX = 120
Spank.TOKEN = { power = true, stingword = true }
for k in pairs(Spank.NAMES) do Spank.TOKEN[k] = true end

ns.GameKit.Mixin(Spank, { opt = "spank", field = "spnames", inner = { "sting" }, prefix = "SP_", word = "spank" })
local Cap = Spank.Cap




-- A power's name, lowercase ("light"), as {power} gives it.
function Spank:PowerWord(power, bond)
    if not self.BY_ID[power or ""] then return "" end
    return string.lower(self:Names(bond)["power" .. power])
end

-- Token values for emotes and scripts.
function Spank:Tokens(bond, ctx)
    local n = self:Names(bond)
    for k in pairs(self.NAMES) do if ctx[k] == nil then ctx[k] = n[k] end end
    local s = bond and (bond.role == "slave" and self.mine[bond.id] or self.seen[bond.id]) or nil
    if ctx.power == nil then ctx.power = s and self:PowerWord(s.p, bond) or "" end
    if ctx.stingword == nil then ctx.stingword = string.lower(self:Word(self:Now(s, bond), bond)) end
end


-- Sting now, from a { sting, at } record, fading by the bond's settings.
function Spank:Now(s, bond)
    if not s then return 0 end
    local c = self:Cfg(bond)
    local idle = GetTime() - (s.at or 0) - c.fadeAfter
    if idle <= 0 then return s.sting or 0 end
    return math.max(0, (s.sting or 0) - idle * c.fadeRate)
end

-- How much it stings, as a level: 0 untouched, 1 warm, 2 stinging,
-- 3 burning, 4 sore, 5 overwhelmed (Spank.TIERS[level + 1]).
function Spank:Tier(st, bond)
    st = tonumber(st) or 0
    local c = self:Cfg(bond)
    if st <= 0 then return 0 end
    if st < c.stinging then return 1 end
    if st < c.burning then return 2 end
    if st < c.sore then return 3 end
    if st < self.MAX then return 4 end
    return 5
end

-- Sting in words (the bond's master's words), the way both sides see it
-- (no numbers outside Options).
function Spank:Word(st, bond)
    return self:Names(bond)["sting" .. self.TIERS[self:Tier(st, bond) + 1]]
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
function Spank:Hit(s, power, bond)
    local p = self.BY_ID[power]
    if not p then return nil end
    local c = self:Cfg(bond)
    local before = self:Now(s, bond)
    if before <= 0 then s.count = 0 end
    s.count = (s.count or 0) + 1
    s.sting = math.min(c.cap, before + c.powers[p.id])
    s.at = GetTime()
    s.p, s.calmed = power, nil
    if s.sting >= self.MAX then return "ouchmax", "KNEEL" end
    local tier = math.min(ns.len(self.POWERS), p.n + (before >= c.sore and 1 or 0))
    local tp = self.POWERS[tier]
    -- one of that power's reactions the slave hasn't turned off
    local on = {}
    for v = 1, self.VARIANTS do
        local id = "ouch" .. tp.id .. v
        local text, enabled = ns.Emotes:Setting(id, bond)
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
        r = reaction, tok = portrait, line = type(line) == "string" and line or nil, p = s.p }
end

---------------------------------------------------------------------------
-- Slave
---------------------------------------------------------------------------
Spank.mine = {}          -- [bond id] = { sting, count, at }

-- The highest sting from any bond (for the slave's meter), and its bond.
function Spank:MySting()
    local best, bestBond = 0, nil
    for id, s in pairs(self.mine) do
        local b = ns.db and ns.db.bonds[id]
        local st = self:Now(s, b)
        if st > best then best, bestBond = st, b end
    end
    return best, bestBond
end

-- The master's spank script for this moment, at how much it stings now,
-- or else Collared's own emote (emote nil: no fallback). Returns the line
-- that went out, and whether a script wrote it.
function Spank:React(bond, trigger, emote, extra, st)
    local level = self.TIERS[self:Tier(st or self:Now(self.mine[bond.id], bond), bond) + 1]
    local line = ns.Scripts and ns.Scripts:RunFor(bond, trigger, level, extra, true)
    if line then return line, true end
    if emote then return ns.Emotes:Send(bond, emote, extra), false end
    return nil, false
end

ns.Bonds:OnPartner("SP", "slave", function(bond, msg, key)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "spank", why) return end
    if not Spank.BY_ID[msg.p] then return end
    local s = Spank.mine[bond.id] or {}
    Spank.mine[bond.id] = s
    local was = Spank:Tier(Spank:Now(s, bond), bond)
    local reaction, portrait = Spank:Hit(s, msg.p, bond)
    local extra = { power = Spank:PowerWord(msg.p, bond) }
    -- the master's reaction script for this sting level, or Collared's own reaction
    local line, scripted = Spank:React(bond, "SP_HIT", reaction, extra, s.sting)
    if scripted then reaction = "SP_HIT" end
    ns.Bonds:Send(bond, Spank:Report(s, reaction, portrait, line))
    -- a new sting level: the master's script for it, if there is one
    if Spank:Tier(s.sting, bond) > was then
        local tl = Spank:React(bond, "SP_TIER", nil, extra, s.sting)
        if tl then ns.Bonds:Send(bond, Spank:Report(s, "SP_TIER", nil, tl)) end
    end
    ns.Bonds:Log(bond, "Spanked (" .. msg.p .. ") - " .. string.lower(Spank:Word(s.sting, bond)))
    ns:Fire("STING_CHANGED")
end)

-- The sting fading away: the master's script for it, once per spanking.
ns:Every(1, function()
    if not ns.db then return end
    for id, s in pairs(Spank.mine) do
        local bond = ns.db.bonds[id]
        if (s.sting or 0) > 0 and not s.calmed and Spank:Now(s, bond) <= 0 then
            s.calmed = true
            if bond then
                local line = Spank:React(bond, "SP_CALM", nil, { power = Spank:PowerWord(s.p, bond) }, 0)
                if line then
                    s.sting = 0
                    ns.Bonds:Send(bond, Spank:Report(s, "SP_CALM", nil, line))
                end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Master
---------------------------------------------------------------------------
Spank.seen = {}          -- [bond id] = { sting, count, at, r } as the slave's Collared reported it

function Spank:Order(bond, power)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    if not self.BY_ID[power] then return false, "no such power" end
    ns.Emotes:Send(bond, "spank" .. power, { power = self:PowerWord(power, bond) })
    ns.Bonds:Send(bond, { op = "SP", p = power })
    return true
end

ns.Bonds:OnPartner("SPR", "master", function(bond, msg, key)
    Spank.seen[bond.id] = { sting = math.min(Spank:Cfg(bond).cap, tonumber(msg.over) or tonumber(msg.sting) or 0), count = tonumber(msg.count) or 0, at = GetTime(),
        r = type(msg.r) == "string" and msg.r or nil, line = type(msg.line) == "string" and msg.line or nil,
        p = Spank.BY_ID[msg.p or ""] and msg.p or nil }
    ns.Bonds:Log(bond, Spank.Cap(Spank:Names(bond).spank) .. " - " .. string.lower(Spank:Word(Spank.seen[bond.id].sting, bond)))
    if msg.tok and ns.Portraits then ns.Portraits:Play(key, msg.tok) end
    ns:Fire("STING_CHANGED", bond.id)
end)

---------------------------------------------------------------------------
-- Spank scripts (like collar scripts, written by the master, run on the
-- slave): SP_HIT (the reaction to a spank; it replaces Collared's own
-- reaction when one goes out), SP_TIER (the sting reaches a new level),
-- SP_CALM (it fades away), SP_BARED / SP_COVERED (pants down / up; they
-- replace those emotes). Each can be kept to one sting level.
---------------------------------------------------------------------------
Spank.DEFAULT_SCRIPTS = {
    { trigger = "SP_TIER", tier = "stinging", text = "squirms as the {sting} starts to build." },
    { trigger = "SP_TIER", tier = "burning",  text = "'s {backside} is burning now, each breath a little ragged." },
    { trigger = "SP_TIER", tier = "sore",     text = "whimpers, {slavehis} {rear} sore and glowing." },
    { trigger = "SP_CALM",                    text = "'s {sting} finally fades to a warm glow." },
}
for _, sc in ipairs(Spank.DEFAULT_SCRIPTS) do sc.chance, sc.cooldown = 100, 0 end


ns:Listen("DB_READY", function()
    local o = ns.db.options
    o.spank = o.spank or {}
    o.spank.names = o.spank.names or {}
    o.spank.cfg = Spank.CleanCfg(o.spank.cfg)
    if not o.spank.scripts then o.spank.scripts = ns.Copy(Spank.DEFAULT_SCRIPTS) end
    -- my older bonds as a master get my spank words and the spank scripts, once
    for _, b in pairs(ns.db.bonds) do
        if b.role == "master" and b.status == "active" and not b.test and not b.spnames then
            b.scripts = b.scripts or {}
            local has = false
            for _, sc in ipairs(b.scripts) do if Spank:IsScript(sc) then has = true end end
            if not has then
                for _, sc in ipairs(o.spank.scripts) do table.insert(b.scripts, ns.Copy(sc)) end
            end
            b.spnames = ns.Copy(o.spank.names)
            b.rev = (b.rev or 1) + 1   -- the slave gets them at the next check-in
        end
        if b.role == "master" and b.status == "active" and not b.test and not b.spcfg then
            b.spcfg = ns.Copy(o.spank.cfg)
            b.rev = (b.rev or 1) + 1
        end
    end
end)

-- New bonds (Bonds:NewSettings): my spank words and default spank scripts.
function Spank:NewBondSettings(s)
    local o = (ns.db and ns.db.options.spank) or {}
    s.spnames = ns.Copy(o.names or {})
    s.spcfg = ns.Copy(o.cfg or self.CleanCfg(nil))
    for _, sc in ipairs(o.scripts or self.DEFAULT_SCRIPTS) do table.insert(s.scripts, ns.Copy(sc)) end
end

-- My spank words changed (Options): every slave of mine gets them (once
-- the typing stops).
local namesDue
function Spank:NamesChanged()
    self:CfgEdited()
    ns:Fire("STING_CHANGED")
    if namesDue then return end
    namesDue = true
    ns:After(1.5, function()
        namesDue = nil
        local o = ns.db.options.spank
        o.cfg = Spank.CleanCfg(o.cfg)
        Spank:CfgEdited()
        local names, cfg = ns.Copy(o.names or {}), ns.Copy(o.cfg)
        for _, b in pairs(ns.db.bonds) do
            if b.role == "master" and b.status == "active" then
                local ch = {}
                if ns.Serialize(b.spnames or {}) ~= ns.Serialize(names) then ch.spnames = names end
                if ns.Serialize(b.spcfg or {}) ~= ns.Serialize(cfg) then ch.spcfg = cfg end
                if next(ch) then ns.Bonds:Update(b, ch, nil, nil) end
            end
        end
        ns:Fire("STING_CHANGED")
    end)
end
Spank.SettingsChanged = Spank.NamesChanged

-- (SendScripts: GameKit.lua)
