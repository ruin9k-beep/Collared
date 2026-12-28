-- Collared: rules and favor. The master sets standing rules for a slave
-- (per bond, in the Rules panel): words they mustn't say, and honorifics
-- they must use when they speak to or about their master. The slave's
-- Collared checks what they send, as they send it (Gag.lua's hooks), and
-- tells the master when a rule is broken; it can also stop the message.
-- The master's Collared keeps the slave's favor (-100 to 100): broken
-- rules cost it, obeyed commands and played emotes earn it, the master
-- can praise or scold, and it drifts back toward neutral over time.
--   slave -> master  RUV { kind = "word" / "honor", word }
--   master -> slave  FV  { favor, kind = "praise" / "scold" / nil }
-- How much each thing is worth, where the favor levels start and the drift
-- are the master's settings (Rules.CFG, Options > Rules), sent with the
-- bond (bond.rucfg). The master's words for it all (Rules.NAMES) are
-- tokens and editable (Options > Words), sent as bond.runames.

local ns = Collared
local Rules = {}
ns.Rules = Rules

Rules.MIN, Rules.MAX = -100, 100
-- favor levels, lowest first (the rule scripts' filter)
Rules.TIERS = { "disgrace", "thinice", "tolerated", "good", "favored", "cherished" }

-- The master's settings (Options > Rules), sent to their slaves with every bond.
Rules.CFG = {
    slip = 5,        -- favor lost for a forbidden word
    honor = 3,       -- favor lost for a missing honorific
    letgo = 4,       -- favor lost for setting a weight down without leave
    pace = 3,        -- favor lost for breaking an order to walk or run
    obey = 2,        -- favor earned for an obeyed command
    emote = 1,       -- favor earned for a forced emote played
    praise = 5,      -- the Praise button
    scold = 5,       -- the Scold button
    drift = 2,       -- favor an hour it drifts back toward 0
    disgrace = -60,  -- favor where each level starts (at or below for the low ones)
    thinice = -20,
    good = 20,       -- (at or above for the high ones; Tolerated is in between)
    favored = 50,
    cherished = 80,
}
Rules.LIMITS = {
    slip = { 0, 100 }, honor = { 0, 100 }, letgo = { 0, 100 }, pace = { 0, 100 }, obey = { 0, 100 }, emote = { 0, 100 },
    praise = { 0, 100 }, scold = { 0, 100 }, drift = { 0, 50 },
    disgrace = { -99, -2 }, thinice = { -98, -1 }, good = { 1, 97 }, favored = { 2, 98 }, cherished = { 3, 99 },
}
Rules.AMOUNTS = { "slip", "honor", "letgo", "pace", "obey", "emote", "praise", "scold", "drift" }
Rules.LEVELS = { "disgrace", "thinice", "good", "favored", "cherished" }

local function Clamp(k, v, def)
    v = tonumber(v)
    if not v then return def end
    local l = Rules.LIMITS[k]
    if l then v = math.max(l[1], math.min(l[2], v)) end
    return v
end

-- Only well-formed settings: every field, in range, the levels in order.
function Rules.CleanCfg(t)
    t = type(t) == "table" and t or {}
    local out = {}
    for k, def in pairs(Rules.CFG) do out[k] = Clamp(k, t[k], def) end
    if out.thinice <= out.disgrace then out.thinice = out.disgrace + 1 end
    if out.favored <= out.good then out.favored = math.min(98, out.good + 1) end
    if out.cherished <= out.favored then out.cherished = math.min(99, out.favored + 1) end
    return out
end

function Rules:MyCfg()
    local o = ns.db and ns.db.options and ns.db.options.rules
    return o and o.cfg or nil
end

local cfgCache = setmetatable({}, { __mode = "k" })
local DEFAULT_CFG
function Rules:Cfg(bond)
    local src
    if bond then src = bond.rucfg or (bond.role == "master" and self:MyCfg()) or nil
    else src = self:MyCfg() end
    if not src then DEFAULT_CFG = DEFAULT_CFG or self.CleanCfg(nil); return DEFAULT_CFG end
    local c = cfgCache[src]
    if not c then c = self.CleanCfg(src); cfgCache[src] = c end
    return c
end
function Rules:CfgEdited() for k in pairs(cfgCache) do cfgCache[k] = nil end end

---------------------------------------------------------------------------
-- The rules on one bond (bond.rules, the master's; sent with the bond)
---------------------------------------------------------------------------
Rules.TEXT_MAX = 400
function Rules.Clean(t)
    if type(t) ~= "table" then return nil end
    local function s(v, max) return type(v) == "string" and string.sub(string.gsub(v, "[|\r\n]", ""), 1, max) or "" end
    return {
        on = t.on and true or false,
        forbidden = s(t.forbidden, Rules.TEXT_MAX),
        honorifics = s(t.honorifics, 200),
        block = t.block and true or false,
        honorWhisper = t.honorWhisper and true or false,
        honorName = t.honorName and true or false,
        emotes = t.emotes and true or false,
    }
end

function Rules:New()
    return { on = false, forbidden = "", honorifics = "{mastertitle}", block = false,
        honorWhisper = true, honorName = false, emotes = false }
end

---------------------------------------------------------------------------
-- Words: the master's (Options > Words), each a token too
---------------------------------------------------------------------------
Rules.NAMES = {
    rule = "rule", rules = "rules", favor = "favor", honorific = "honorific",
    favordisgrace = "In disgrace", favorthinice = "On thin ice", favortolerated = "Tolerated",
    favorgood = "In good standing", favorfavored = "Favored", favorcherished = "Cherished",
    praise = "Praise", scold = "Scold",
    praiseflavor = "reward them", scoldflavor = "correct them",
    ruleson = "{rules} on", rulesoff = "{rules} off",
    rulesopen = "Open the {rules} panel...",
    rulebroke = "You broke a {rule}: \"{ruleword}\".",
    rulehonorbroke = "You forgot your {honorific}.",
    rulefavornow = "Your {favor} is now: {favorlevel}.",
    rulesnone = "No {rules} are set.",
    rulesnote = "Breaking {rules} costs {favor}. Obeying commands earns it back.",
}
Rules.NAME_ROWS = {
    { "Nouns", "rule", "rules", "favor", "honorific", g = "words" },
    { "Buttons", "praise", "scold", g = "words" },
    { "Button descriptions", "praiseflavor", "scoldflavor", g = "words" },
    { "Rules on, rules off", "ruleson", "rulesoff", g = "words" },
    { "Menu: open panel", "rulesopen", wide = true, g = "texts" },
    { "Low favor levels", "favordisgrace", "favorthinice", "favortolerated", g = "favor", sub = { "lowest", "low", "middle" } },
    { "High favor levels", "favorgood", "favorfavored", "favorcherished", g = "favor", sub = { "good", "high", "highest" } },
    { "Slave: broke a rule", "rulebroke", wide = true, g = "texts" },
    { "Slave: no honorific", "rulehonorbroke", wide = true, g = "texts" },
    { "Slave: favor changed", "rulefavornow", wide = true, g = "texts" },
    { "Panel: no rules", "rulesnone", wide = true, g = "texts" },
    { "Panel: note", "rulesnote", wide = true, g = "texts" },
}
Rules.NAME_MAX = 160
Rules.TOKEN = { favorword = true, ruleword = true, favorlevel = true }
for k in pairs(Rules.NAMES) do Rules.TOKEN[k] = true end

ns.GameKit.Mixin(Rules, { opt = "rules", field = "runames", inner = { "rule", "rules", "favor", "honorific" }, prefix = "RU_", word = "rule" })

---------------------------------------------------------------------------
-- Favor
---------------------------------------------------------------------------
-- The favor level (1-6, Rules.TIERS) at this favor, by the bond's settings.
function Rules:Tier(favor, bond)
    local c = self:Cfg(bond)
    favor = tonumber(favor) or 0
    if favor <= c.disgrace then return 1 end
    if favor <= c.thinice then return 2 end
    if favor >= c.cherished then return 6 end
    if favor >= c.favored then return 5 end
    if favor >= c.good then return 4 end
    return 3
end
function Rules:TierId(favor, bond) return self.TIERS[self:Tier(favor, bond)] end
function Rules:Word(favor, bond) return self:Names(bond)["favor" .. self:TierId(favor, bond)] end

-- The meter's color: red in disgrace, amber in the middle, gold when favored.
function Rules:Color(favor)
    local t = ((tonumber(favor) or 0) - self.MIN) / (self.MAX - self.MIN)
    if t < 0.5 then return 0.75, 0.25 + 0.5 * t, 0.2 end
    return 0.75 + 0.2 * (t - 0.5), 0.5 + 0.3 * (t - 0.5), 0.2
end

function Rules:Favor(bond) return tonumber(bond and bond.favor) or 0 end

-- Token values for emotes and scripts.
function Rules:Tokens(bond, ctx)
    local n = self:Names(bond)
    for k in pairs(self.NAMES) do if ctx[k] == nil then ctx[k] = n[k] end end
    local f = self:Favor(bond)
    if ctx.favorword == nil then ctx.favorword = string.lower(self:Word(f, bond)) end
    if ctx.favorlevel == nil then ctx.favorlevel = self:Word(f, bond) end
    if ctx.ruleword == nil then ctx.ruleword = "" end
end

---------------------------------------------------------------------------
-- Matching words
---------------------------------------------------------------------------
-- Text as words: lowercase, letters and digits (and apostrophes inside
-- words), one space between, a space at each end.
function Rules.Normalize(s)
    s = string.lower(tostring(s or ""))
    s = string.gsub(s, "[^%w']+", " ")
    s = string.gsub(" " .. s .. " ", " '+", " ")
    s = string.gsub(s, "'+ ", " ")
    s = string.gsub(s, "%s+", " ")
    return s
end

-- A comma-separated list as terms: { text, normalized, prefix = ends in * }
function Rules.Terms(list)
    local out = {}
    for part in ns.gmatch((list or "") .. ",", "([^,]*),") do
        local raw = ns.Trim(part)
        if raw ~= "" then
            local prefix = string.sub(raw, -1) == "*"
            local norm = ns.Trim(Rules.Normalize(prefix and string.sub(raw, 1, -2) or raw))
            if norm ~= "" then table.insert(out, { text = raw, norm = norm, prefix = prefix }) end
        end
    end
    return out
end

-- Does the normalized text hold this term (as whole words; a prefix term
-- as the start of a word)?
function Rules.Has(norm, term)
    if term.prefix then return string.find(norm, " " .. term.norm, 1, true) ~= nil end
    return string.find(norm, " " .. term.norm .. " ", 1, true) ~= nil
end

-- The honorifics for a bond, tokens filled in ("{mastertitle}" -> "mistress").
function Rules:Honorifics(bond, r)
    r = r or bond.rules or {}
    local text = ns.Tokens:Names(ns.Tokens:Render(r.honorifics or "", ns.Tokens:Context(bond)))
    return self.Terms(text)
end

-- Does this message speak of the master (their first name, or their
-- roleplay name's first word)?
local function Mentions(norm, bond)
    local names = { ns.FirstName(bond.partner), ns.FirstName(ns.Tokens:Name(bond.partner)) }
    for _, n in ipairs(names) do
        local w = n and ns.Trim(Rules.Normalize(n))
        if w and w ~= "" and string.find(norm, " " .. w .. " ", 1, true) then return true end
    end
    return false
end

-- What, if anything, this message breaks: kind ("word" or "honor") and
-- the word. chatType and target as the game sends them.
function Rules:Breaks(bond, r, msg, chatType, target)
    local norm = self.Normalize(msg)
    if chatType ~= "EMOTE" or r.emotes then
        for _, t in ipairs(self.Terms(r.forbidden)) do
            if self.Has(norm, t) then
                -- the word as said ("damnit" for "damn*")
                local at = t.prefix and string.find(norm, " " .. t.norm, 1, true)
                return "word", at and ns.match(norm, "^ (%S+)", at) or t.text
            end
        end
    end
    if chatType == "EMOTE" then return nil end
    local toMaster = (chatType == "WHISPER" and r.honorWhisper and target and ns.SameName(target, bond.partner))
    if toMaster or (r.honorName and Mentions(norm, bond)) then
        local hs = self:Honorifics(bond, r)
        if hs[1] then
            for _, h in ipairs(hs) do if self.Has(norm, h) then return nil end end
            return "honor", hs[1].text
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Slave: checking what goes out
---------------------------------------------------------------------------
local CHECKED = { SAY = true, YELL = true, EMOTE = true, WHISPER = true, PARTY = true, PARTY_LEADER = true,
    RAID = true, RAID_LEADER = true, INSTANCE_CHAT = true, INSTANCE_CHAT_LEADER = true, GUILD = true, OFFICER = true }
local last = { msg = nil, at = 0, out = nil }
local lastBroke = {}     -- [bond id] = when it last told the master
Rules.BROKE_GAP = 8

-- The text to send (msg), or nil to send nothing. One message can pass
-- both of Gag's hooks: it's checked (and reported) once.
function Rules:Check(msg, chatType, target)
    if not ns.db or type(msg) ~= "string" or msg == "" then return msg end
    if not CHECKED[chatType or ""] or string.sub(msg, 1, 1) == "/" then return msg end
    if ns.Gag and ns.Gag:IsOOC(msg) then return msg end
    local now = GetTime()
    if last.msg == msg and now - last.at < 3 then return last.out end
    local out = msg
    for _, bond in pairs(ns.db.bonds) do
        local r = bond.rules
        if bond.role == "slave" and type(r) == "table" and r.on and ns.Bonds:Active(bond) then
            local kind, word = self:Breaks(bond, r, msg, chatType, target)
            if kind then
                self:Broke(bond, kind, word)
                if r.block then out = nil end
            end
        end
    end
    last.msg, last.at, last.out = msg, now, out
    return out
end

-- A rule was broken: the master is told, the slave's script for it (or
-- Collared's own emote) goes out, and the slave is told what it was.
function Rules:Broke(bond, kind, word)
    local now = GetTime()
    if lastBroke[bond.id] and now - lastBroke[bond.id] < self.BROKE_GAP then return end
    lastBroke[bond.id] = now
    local extra = { ruleword = word or "" }
    ns.Bonds:Send(bond, { op = "RUV", kind = kind, word = word })
    local tier = self:TierId(self:Favor(bond), bond)
    local line = ns.Scripts and ns.Scripts:RunFor(bond, "RU_BROKEN", tier, extra, true)
    if not line then ns.Emotes:Send(bond, kind == "honor" and "rulehonor" or "ruleslip", extra) end
    ns.Bonds:Notice(self:Say(bond, kind == "honor" and "rulehonorbroke" or "rulebroke", extra))
    ns.Bonds:Log(bond, "Broke a rule: " .. (kind == "honor" and "no honorific" or ("\"" .. tostring(word) .. "\"")))
end

-- The master's word on favor.
ns.Bonds:OnPartner("FV", "slave", function(bond, msg)
    local f = tonumber(msg.favor)
    if not f then return end
    local was = Rules:Tier(Rules:Favor(bond), bond)
    bond.favor = math.max(Rules.MIN, math.min(Rules.MAX, f))
    local now = Rules:Tier(bond.favor, bond)
    local tier = Rules.TIERS[now]
    if msg.kind == "praise" then ns.Scripts:RunFor(bond, "RU_PRAISED", tier, nil, true)
    elseif msg.kind == "scold" then ns.Scripts:RunFor(bond, "RU_SCOLDED", tier, nil, true) end
    if now ~= was then
        ns:After(1.5, function()
            if ns.Bonds:Get(bond.id) then ns.Scripts:RunFor(bond, "RU_FAVOR", tier, nil, true) end
        end)
        ns.Bonds:Notice(Rules:Say(bond, "rulefavornow"))
    end
    ns:Fire("FAVOR_CHANGED", bond.id)
end)

---------------------------------------------------------------------------
-- Master: keeping favor
---------------------------------------------------------------------------
Rules.LOG_MAX = 50

-- Changes the slave's favor by delta (why: what for, for the log), and
-- tells them. kind: "praise" or "scold" (their scripts for it run).
function Rules:Adjust(bond, delta, why, kind)
    if not bond or bond.role ~= "master" then return end
    delta = tonumber(delta) or 0
    if delta == 0 and not kind then return end
    local was = self:Favor(bond)
    bond.favor = math.max(self.MIN, math.min(self.MAX, was + delta))
    bond.favorAt = time()
    bond.favorLog = bond.favorLog or {}
    table.insert(bond.favorLog, { t = time(), d = delta, s = why })
    while ns.len(bond.favorLog) > self.LOG_MAX do table.remove(bond.favorLog, 1) end
    local n = self:Names(bond)
    ns.Bonds:Log(bond, self.Cap(n.favor) .. " " .. (delta >= 0 and "+" or "") .. string.format("%.0f", delta) .. " (" .. tostring(why) .. ") - " .. self:Word(bond.favor, bond))
    ns.Bonds:Send(bond, { op = "FV", favor = math.floor(bond.favor + 0.5), kind = kind })
    ns:Fire("FAVOR_CHANGED", bond.id)
end

-- Rules on? (Favor moves only where the master uses rules.)
function Rules:On(bond) return type(bond.rules) == "table" and bond.rules.on and true or false end

-- Praise or scold: the master's emote, and the favor.
function Rules:Praise(bond, scold)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    local c = self:Cfg(bond)
    ns.Emotes:Send(bond, scold and "scold" or "praise")
    local n = self:Names(bond)
    self:Adjust(bond, scold and -c.scold or c.praise, scold and string.lower(n.scold) or string.lower(n.praise), scold and "scold" or "praise")
    return true
end

function Rules:Reset(bond)
    if bond.role ~= "master" then return end
    bond.favor, bond.favorLog = 0, {}
    ns.Bonds:Send(bond, { op = "FV", favor = 0 })
    ns:Fire("FAVOR_CHANGED", bond.id)
end

ns.Bonds:OnPartner("RUV", "master", function(bond, msg, key)
    if not Rules:On(bond) then return end
    local c = Rules:Cfg(bond)
    local honor = msg.kind == "honor"
    local word = type(msg.word) == "string" and string.sub(msg.word, 1, 60) or "?"
    Rules:Adjust(bond, -(honor and c.honor or c.slip), honor and ("forgot \"" .. word .. "\"") or ("said \"" .. word .. "\""))
    if ns.HUD then ns.HUD:Notice(ns.Tokens:Name(key) .. ": " .. (honor and "no honorific" or ("broke a rule (\"" .. word .. "\")"))) end
end)

-- Obedience earns favor (Control.lua's and Weights.lua's reports).
ns.Bonds:OnPartner("CR", "master", function(bond, msg)
    if Rules:On(bond) and msg.result == "obeyed" then Rules:Adjust(bond, Rules:Cfg(bond).obey, "obeyed: " .. tostring(msg.name)) end
end)
ns.Bonds:OnPartner("PCR", "master", function(bond, msg)
    if not Rules:On(bond) or not bond.pace or msg.mode ~= bond.pace.mode then return end
    local name = ns.Orders:Names(bond)[msg.mode]
    if msg.ok then Rules:Adjust(bond, Rules:Cfg(bond).obey, "obeyed: " .. name)
    elseif msg.broke then Rules:Adjust(bond, -Rules:Cfg(bond).pace, "disobeyed: " .. name) end
end)
-- A buff order counts once nothing of it is still waiting for the Obey press.
ns.Bonds:OnPartner("BR", "master", function(bond, msg)
    if not Rules:On(bond) or type(msg.done) ~= "table" or not msg.done[1] then return end
    for _, l in ipairs(type(msg.left) == "table" and msg.left or {}) do
        if type(l) == "table" and l.why == ns.Orders.WAITING then return end
    end
    Rules:Adjust(bond, Rules:Cfg(bond).obey, "obeyed: " .. ns.Orders:Names(bond).buffs)
end)
ns.Bonds:OnPartner("FR", "master", function(bond, msg)
    if Rules:On(bond) and msg.ok then Rules:Adjust(bond, Rules:Cfg(bond).emote, "/" .. string.lower(tostring(msg.tok))) end
end)
ns.Bonds:OnPartner("WTR", "master", function(bond, msg)
    if Rules:On(bond) and msg.r == "wtletgo" then
        local n = ns.Weights and ns.Weights:Names(bond)
        Rules:Adjust(bond, -Rules:Cfg(bond).letgo, n and (n.setdownpast .. " " .. n.withoutleave) or "let go")
    end
end)

-- Drift back toward neutral, by the hour.
ns:Every(60, function()
    if not ns.db then return end
    local now = time()
    for _, b in pairs(ns.db.bonds) do
        if b.role == "master" and b.status == "active" and b.favor and b.favor ~= 0 then
            local rate = Rules:Cfg(b).drift
            local at = tonumber(b.favorAt) or now
            local hours = (now - at) / 3600
            if rate > 0 and hours > 0 then
                local was = Rules:Tier(b.favor, b)
                local step = math.min(math.abs(b.favor), rate * hours)
                b.favor = b.favor - (b.favor > 0 and step or -step)
                b.favorAt = now
                if Rules:Tier(b.favor, b) ~= was then
                    ns.Bonds:Send(b, { op = "FV", favor = math.floor(b.favor + 0.5) })
                    ns.Bonds:Log(b, Rules.Cap(Rules:Names(b).favor) .. " drifted - " .. Rules:Word(b.favor, b))
                end
                ns:Fire("FAVOR_CHANGED", b.id)
            else
                b.favorAt = now
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Rule scripts: RU_BROKEN (breaks a rule; replaces Collared's own emote),
-- RU_PRAISED, RU_SCOLDED, RU_FAVOR (favor reaches a level). Each can be
-- kept to one favor level.
---------------------------------------------------------------------------
Rules.DEFAULT_SCRIPTS = {
    { trigger = "RU_PRAISED", text = "beams at the praise, standing a little straighter." },
    { trigger = "RU_SCOLDED", text = "flinches at the scolding, eyes dropping to the floor." },
    { trigger = "RU_FAVOR", tier = "disgrace", text = "hangs {slavehis} head, painfully aware of {slavehis} disgrace." },
    { trigger = "RU_FAVOR", tier = "cherished", text = "practically glows in {slavehis} {mastertitle}'s {favor}." },
}
for _, sc in ipairs(Rules.DEFAULT_SCRIPTS) do sc.chance, sc.cooldown = 100, 0 end

ns:Listen("DB_READY", function()
    local o = ns.db.options
    o.rules = o.rules or {}
    o.rules.names = o.rules.names or {}
    o.rules.cfg = Rules.CleanCfg(o.rules.cfg)
    if not o.rules.scripts then o.rules.scripts = ns.Copy(Rules.DEFAULT_SCRIPTS) end
    -- my older bonds as a master: my rule words and settings, once (rules start off)
    for _, b in pairs(ns.db.bonds) do
        if b.role == "master" and b.status == "active" and not b.test and not b.rucfg then
            b.runames = ns.Copy(o.rules.names)
            b.rucfg = ns.Copy(o.rules.cfg)
            b.rules = b.rules or Rules:New()
            b.rev = (b.rev or 1) + 1
        end
    end
end)

function Rules:NewBondSettings(s)
    local o = (ns.db and ns.db.options.rules) or {}
    s.runames = ns.Copy(o.names or {})
    s.rucfg = ns.Copy(o.cfg or self.CleanCfg(nil))
    s.rules = self:New()
    for _, sc in ipairs(o.scripts or self.DEFAULT_SCRIPTS) do table.insert(s.scripts, ns.Copy(sc)) end
end

-- My rule words or settings changed (Options): every slave of mine gets them.
local namesDue
function Rules:NamesChanged()
    self:CfgEdited()
    ns:Fire("FAVOR_CHANGED")
    if namesDue then return end
    namesDue = true
    ns:After(1.5, function()
        namesDue = nil
        local o = ns.db.options.rules
        o.cfg = Rules.CleanCfg(o.cfg)
        Rules:CfgEdited()
        local names, cfg = ns.Copy(o.names or {}), ns.Copy(o.cfg)
        for _, b in pairs(ns.db.bonds) do
            if b.role == "master" and b.status == "active" then
                local ch = {}
                if ns.Serialize(b.runames or {}) ~= ns.Serialize(names) then ch.runames = names end
                if ns.Serialize(b.rucfg or {}) ~= ns.Serialize(cfg) then ch.rucfg = cfg end
                if next(ch) then ns.Bonds:Update(b, ch, nil, nil) end
            end
        end
        ns:Fire("FAVOR_CHANGED")
    end)
end
Rules.SettingsChanged = Rules.NamesChanged
