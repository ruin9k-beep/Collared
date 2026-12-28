-- Collared: pronouns, names and emote text tokens.
--
-- Emote text is written as what follows the actor's name ("tugs on {slave}'s
-- leash."). Tokens:
--   {master} {slave} {other}      names (TRP3 roleplay names where known)
--   {mastertitle} {slavetitle}    the bond's titles ("Mistress", "Pet")
--   {slavehe} {slavehim} {slavehis} {slavehers} {slavehimself}
--   {slaveis} {slavehas} {slaves} (the "s" of a verb: land{slaves})
--   ...and the same for {master...} and {other...}
--   {tag} {command} {emote} (the emote someone aimed at the slave)
--   {gear} (what Strip takes off or Dress puts on: "gloves", or "gear" for several)
--   {weight} {weights} {tiredness} {weightsize} {weightname} {tier} (the
--   master's names for the weights feature, and what's held now)
--   {spank} {sting} {rear} {power} {stingword}... (the master's spanking
--   words, Spank.NAMES; Options > Tokens lists them all)
--   {favor} {rule} {favorword} {ruleword}... (the master's rules words,
--   Rules.NAMES, the slave's favor now, and the word that broke a rule)
--   {pace} {paceword} {pacekey} {buff}... (Orders.lua: walk or run, the key
--   that switches, the buff given up, and the master's words, Orders.NAMES)
--   {mutual} {mutuals}... (Mutual.lua: my words for two players who wear each
--   other's collars, Mutual.NAMES)
--   {popuptext} {popup}... (Popups.lua: what a pop-up message says, and my
--   words for them, Popups.NAMES)
-- A token that starts a sentence is capitalized.
--
-- Names travel as "@[First Last]" markers and are turned into names by
-- whoever shows the text, so everyone sees the names their own TRP3 knows.

local ns = Collared
local Tokens = {}
ns.Tokens = Tokens

Tokens.PRESETS = {
    he   = { he = "he", him = "him", his = "his", hers = "his", himself = "himself", is = "is", has = "has", s = "s" },
    she  = { he = "she", him = "her", his = "her", hers = "hers", himself = "herself", is = "is", has = "has", s = "s" },
    they = { he = "they", him = "them", his = "their", hers = "theirs", himself = "themself", is = "are", has = "have", s = "" },
}
Tokens.FORMS = { "he", "him", "his", "hers", "himself", "is", "has", "s" }

-- Pronoun tables a partner sends us (beacon, PR, offer) are not trusted:
-- Render returns the forms verbatim and a non-string value would break the
-- gsub. Keep only the known forms, string values only; nil if none are.
function Tokens.Clean(pr)
    if type(pr) ~= "table" then return nil end
    local out = {}
    for _, f in ipairs(Tokens.FORMS) do
        if type(pr[f]) == "string" then out[f] = pr[f] end
    end
    if not next(out) then return nil end
    return out
end

function Tokens:MyPronouns()
    local p = ns.db and ns.db.pronouns or {}
    local base = self.PRESETS[p.preset] or self.PRESETS.they
    if p.preset ~= "custom" then return ns.Copy(base) end
    local out = {}
    for _, f in ipairs(self.FORMS) do out[f] = (p[f] and p[f] ~= "") and p[f] or base[f] end
    return out
end

-- Pronouns of another player: from their beacon, or from the bond.
function Tokens:PronounsOf(key)
    if ns:IsMe(key) then return self:MyPronouns() end
    local e = ns.Net and ns.Net:Seen(key)
    if e and type(e.pr) == "table" then return e.pr end
    if ns.Bonds then
        for _, b in pairs(ns.db.bonds) do
            if b.partner == key and type(b.partnerPr) == "table" then return b.partnerPr end
        end
    end
    return self.PRESETS.they
end

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------
local function TRP3Name(key)
    local api = TRP3_API
    local reg = api and api.register
    if not (reg and reg.getUnitRPNameWithID) then return nil end
    local ids = {}
    local unit = ns.Net and ns.Net:UnitFor(key)
    if unit and api.utils and api.utils.str and api.utils.str.getUnitID then
        local ok, id = pcall(api.utils.str.getUnitID, unit)
        if ok and id then table.insert(ids, id) end
    end
    local e = ns.Net and ns.Net:Seen(key)
    if e and e.addr then table.insert(ids, e.addr) end
    local realm = GetRealmName and GetRealmName()
    if realm then
        realm = string.gsub(realm, "[%s%-]", "")
        table.insert(ids, key .. "-" .. realm)
        table.insert(ids, ns.FirstName(key) .. "-" .. realm)
    end
    for _, id in ipairs(ids) do
        local ok, rp = pcall(reg.getUnitRPNameWithID, id)
        if ok and type(rp) == "string" and rp ~= "" and rp ~= id and not string.find(rp, "%-") then return rp end
    end
    return nil
end

local nameCache = {}
function Tokens:Name(key)
    if not key or key == "" then return "someone" end
    if ns.db and ns.db.options.rpNames == false then return key end
    local c = nameCache[key]
    if c and GetTime() - c.at < 30 then return c.name end
    local name = TRP3Name(key) or ns.RPName(key) or key   -- TRP3 (Forever), TurtleRP (1.12)
    nameCache[key] = { name = name, at = GetTime() }
    return name
end

function Tokens:Mark(key) return "@[" .. (key or "someone") .. "]" end

-- "@[Key]" markers -> names
function Tokens:Names(text)
    return (string.gsub(text or "", "@%[(.-)%]", function(k) return self:Name(k) end))
end

---------------------------------------------------------------------------
-- Rendering
---------------------------------------------------------------------------
-- ctx: master, slave, other (keys), mastertitle, slavetitle, tag, command,
--      masterPr, slavePr, otherPr (pronoun tables; looked up when missing), and the
--      weight names (Weights:Tokens)
local WEIGHT_TOKENS = { weight = true, weights = true, tiredness = true, weightsize = true, weightname = true, tier = true }
function Tokens:Render(template, ctx)
    ctx = ctx or {}
    local mp = ctx.masterPr or self:PronounsOf(ctx.master)
    local sp = ctx.slavePr or self:PronounsOf(ctx.slave)
    local text = string.gsub(template or "", "{(%w+)}", function(tok)
        local t = string.lower(tok)
        if t == "master" then return self:Mark(ctx.master) end
        if t == "slave" then return self:Mark(ctx.slave) end
        if t == "other" then return self:Mark(ctx.other) end
        if t == "mastertitle" then return ctx.mastertitle or "Master" end
        if t == "slavetitle" then return ctx.slavetitle or "Slave" end
        if t == "tag" then return ctx.tag or "" end
        if t == "command" then return ctx.command or "" end
        if t == "emote" then return ctx.emote or "" end
        if t == "gear" then return ctx.gear or "gear" end
        if (WEIGHT_TOKENS[t] or (ns.Weights and ns.Weights.TOKEN[t]) or (ns.Spank and ns.Spank.TOKEN and ns.Spank.TOKEN[t])
            or (ns.Rules and ns.Rules.TOKEN[t]) or (ns.Orders and ns.Orders.TOKEN[t])
            or (ns.Mutual and ns.Mutual.TOKEN[t]) or (ns.Popups and ns.Popups.TOKEN[t]))
            and ctx[t] ~= nil then return ctx[t] end
        local who, form = ns.match(t, "^(master)(%a+)$")
        if not who then who, form = ns.match(t, "^(slave)(%a+)$") end
        if not who then who, form = ns.match(t, "^(other)(%a+)$") end
        if who then
            local p = who == "master" and mp or who == "slave" and sp or ctx.otherPr or self:PronounsOf(ctx.other)
            if p and p[form] ~= nil then return p[form] end
        end
        return "{" .. tok .. "}"   -- unknown token: left as written (nil would drop it on 1.12)
    end)
    return self:Capitalize(text)
end

-- Capitalizes the first letter of each sentence after the first (the text
-- follows the actor's name, so its own start is mid-sentence).
function Tokens:Capitalize(text)
    text = string.gsub(text, "([%.!%?]%s+)(%l)", function(p, c) return p .. string.upper(c) end)
    return text
end

-- The whole line as shown: the actor's name, then the text ("'s" and
-- punctuation join the name without a space).
function Tokens:Line(actor, text)
    text = text or ""
    local sep = " "
    if ns.match(text, "^['’,%.:;!%?]") then sep = "" end
    return self:Mark(actor) .. sep .. text
end

-- A bond's token context. With no bond: my own name, titles and pronouns as
-- the master, and the slave's side unknown.
function Tokens:Context(bond, extra)
    local ctx
    if bond then
        ctx = {
            master = ns.Bonds:Master(bond), slave = ns.Bonds:Slave(bond),
            mastertitle = bond.titles and bond.titles.master,
            slavetitle = bond.titles and bond.titles.slave,
            tag = bond.tag,
        }
    else
        local t = ns.db.titles or {}
        ctx = { master = ns:Me(), mastertitle = t.master, slavetitle = t.slave,
            masterPr = self:MyPronouns(), slavePr = self.PRESETS.they }
    end
    for k, v in pairs(extra or {}) do ctx[k] = v end
    if ns.Weights then ns.Weights:Tokens(bond, ctx) end
    if ns.Spank and ns.Spank.Tokens then ns.Spank:Tokens(bond, ctx) end
    if ns.Rules then ns.Rules:Tokens(bond, ctx) end
    if ns.Orders then ns.Orders:Tokens(bond, ctx) end
    if ns.Mutual then ns.Mutual:Tokens(bond, ctx) end
    if ns.Popups then ns.Popups:Tokens(bond, ctx) end
    return ctx
end
