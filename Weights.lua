-- Collared: weights. The master makes the slave hold a weight - small (light),
-- medium, large (heavy) or oversized (massive) - and tiredness builds every
-- second they hold it, fading a few seconds after the weight is set down, the
-- way sting fades after a spanking. While they hold, the slave's weight
-- scripts (written by the master, like collar scripts) post emotes when
-- something happens - a jump, a blow taken in combat, sitting down, a stumble
-- now and then while running, or reaching a new tier of tiredness. At the
-- give-up point the weight drops on its own.
--   Weights:Order(bond, weight, place)  master: "light", "medium", "heavy", "massive";
--                                  place: where it's held (Weights.PLACES), "out" if nil
--   Weights:SetDown(bond)          master: let go
--   Weights:Freeze(bond, on)       master: tiredness stands still (bond.wtFrozen)
--   Weights:SetTired(bond, t)      master: sets their tiredness by hand
--   master -> slave  WT  { w = weight id; no w means set down; p = place id }
--                    WTS { t = the tiredness to set }
--   slave -> master  WTR { tired (0-100), over (the real tiredness, past 100),
--                          w, p, r = what happened (an emote or script trigger), line }
-- Every name (the weight itself, the four sizes, tiredness and the tier
-- words) is the master's to change (Options > Weights); the names travel to
-- the slave with the bond's settings and fill the {weight} tokens.

local ns = Collared
local Weights = {}
ns.Weights = Weights

Weights.WEIGHTS = {
-- rate: tiredness a second while it's held (the master's to change).
-- grams: Collared's own TRP3 item for the size weighs this much.
    { id = "light",   grams = 1000 },
    { id = "medium",  grams = 3000 },
    { id = "heavy",   grams = 8000 },
    { id = "massive", grams = 20000 },
}
Weights.BY_ID = {}
for _, w in ipairs(Weights.WEIGHTS) do Weights.BY_ID[w.id] = w end

Weights.MAX = 100        -- spent (and the most that's ever shown)
Weights.RELOAD = 120     -- seconds away (a /reload, a quick relog) that a hold survives
Weights.TIERS = { "fresh", "straining", "failing", "spent" }

---------------------------------------------------------------------------
-- The master's settings: how holding works for their slaves. Kept in the
-- master's Options (options.weights.cfg) and sent with every bond's
-- settings (bond.wtcfg); the slave's Collared plays by their master's.
---------------------------------------------------------------------------
Weights.CFG = {
    -- each size: rate (tiredness a second, whatever the item weighs), off
    -- (not offered), item (a TRP3 item of the master's: { class, name, icon })
    sizes = {
        light   = { rate = 4 },
        medium  = { rate = 8 },
        heavy   = { rate = 14 },
        massive = { rate = 24 },
    },
    straining = 40,    -- tiredness where straining starts
    failing = 75,      -- where failing starts
    giveUp = 100,      -- where they drop it on their own
    cap = 200,         -- the tiredness cap: how high it can go (meters stop at MAX, 100)
    fadeAfter = 3,     -- seconds after it's set down before tiredness fades
    fadeRate = 6,      -- tiredness a second while it fades
    eventGap = 5,      -- seconds between two weight scripts for one slave
    runEvery = 30,     -- seconds between "now and then running" scripts, on average
    trp3 = true,       -- the weight is a TRP3 item (slaves with TRP3 Extended)
    aura = true,       -- and a TRP3 aura shows it
    slots = "character", -- it counts as held: "character" (one of the 16 character slots) or "carried" (anywhere)
    letGo = "disobey", -- moving it out: "disobey" (told, without leave), "setdown" (as if told) or "ignore"
    keepItem = false,  -- the slave keeps the TRP3 item after it's set down
    encumber = 0,      -- extra tiredness a second, while holding, per 10 kg in their TRP3 bags (0: off)
    encumberFree = 20, -- kg they carry before it counts
}
-- (number settings: the lowest and highest a master can pick)
Weights.LIMITS = {
    rate = { 0, 200 }, straining = { 1, 98 }, failing = { 2, 99 }, giveUp = { 5, 1000 }, cap = { 100, 1000 },
    fadeAfter = { 0, 600 }, fadeRate = { 0.1, 200 }, eventGap = { 0, 600 }, runEvery = { 5, 600 },
    encumber = { 0, 50 }, encumberFree = { 0, 1000 },
}
Weights.LET_GO = { { "disobey", "It counts as disobeying" }, { "setdown", "It counts as setting it down" }, { "ignore", "Nothing happens" } }
Weights.SLOTS = { { "character", "In a character slot" }, { "carried", "Anywhere in their TRP3 bags" } }

local function Clamp(k, v, def)
    v = tonumber(v)
    if not v then return def end
    local l = Weights.LIMITS[k]
    if l then v = math.max(l[1], math.min(l[2], v)) end
    return v
end
local function OneOf(list, v, def)
    for _, e in ipairs(list) do if e[1] == v then return v end end
    return def
end

-- Only well-formed settings (from a partner, or saved): every field there,
-- in range. Missing ones are the defaults.
function Weights.CleanCfg(t)
    t = type(t) == "table" and t or {}
    local D = Weights.CFG
    local out = { sizes = {} }
    for _, w in ipairs(Weights.WEIGHTS) do
        local src = type(t.sizes) == "table" and type(t.sizes[w.id]) == "table" and t.sizes[w.id] or {}
        local sz = { rate = Clamp("rate", src.rate, D.sizes[w.id].rate), off = src.off and true or nil }
        local it = src.item
        if type(it) == "table" and type(it.class) == "string" and it.class ~= "" then
            sz.item = { class = it.class, name = type(it.name) == "string" and string.sub(it.name, 1, 60) or it.class,
                icon = type(it.icon) == "string" and it.icon or nil }
        end
        out.sizes[w.id] = sz
    end
    for _, k in ipairs({ "straining", "failing", "giveUp", "cap", "fadeAfter", "fadeRate", "eventGap", "runEvery", "encumber", "encumberFree" }) do
        out[k] = Clamp(k, t[k], D[k])
    end
    if out.failing <= out.straining then out.failing = math.min(99, out.straining + 1) end
    if out.giveUp > out.cap then out.giveUp = out.cap end
    out.trp3 = t.trp3 ~= false
    out.aura = t.aura ~= false
    out.keepItem = t.keepItem and true or false
    out.slots = OneOf(Weights.SLOTS, t.slots, D.slots)
    out.letGo = OneOf(Weights.LET_GO, t.letGo, D.letGo)
    return out
end

-- My settings as a master (Options), as saved (not yet checked).
function Weights:MyCfg()
    local o = ns.db and ns.db.options and ns.db.options.weights
    return o and o.cfg or nil
end

-- The settings a bond plays by: the master's, sent with the bond (or mine,
-- for an older bond of mine that has none yet; mine for no bond). Always
-- checked and complete.
local cfgCache = setmetatable({}, { __mode = "k" })
local DEFAULT_CFG
function Weights:Cfg(bond)
    local src
    if bond then src = bond.wtcfg or (bond.role == "master" and self:MyCfg()) or nil
    else src = self:MyCfg() end
    if not src then DEFAULT_CFG = DEFAULT_CFG or self.CleanCfg(nil); return DEFAULT_CFG end
    local c = cfgCache[src]
    if not c then c = self.CleanCfg(src); cfgCache[src] = c end
    return c
end
function Weights:CfgEdited() for k in pairs(cfgCache) do cfgCache[k] = nil end end

-- Sizes the master offers, in order.
function Weights:Offered(bond)
    local c, out = self:Cfg(bond), {}
    for _, w in ipairs(self.WEIGHTS) do if not c.sizes[w.id].off then table.insert(out, w) end end
    return out
end

---------------------------------------------------------------------------
-- Names: everything the feature calls things, the master's to change
---------------------------------------------------------------------------
-- Every one is also a token, {weight} {holds} {arm}... (lowercase), in
-- emotes, weight scripts and the longer texts below.
Weights.NAMES = {
    -- nouns
    weight = "weight", weights = "weights", tiredness = "tiredness",
    light = "Small",      lightFlavor = "a light {weight}",
    medium = "Medium",    mediumFlavor = "a medium {weight}",
    heavy = "Large",      heavyFlavor = "a heavy {weight}",
    massive = "Oversized", massiveFlavor = "a massive {weight}",
    rested = "Rested", steady = "Steady", straining = "Straining", failing = "Failing", spent = "Spent",
    arm = "arm", arms = "arms", hand = "hand", ground = "ground",
    -- verbs: base, he/she form, -ing, past
    hold = "hold", holds = "holds", holding = "holding", held = "held",
    takeup = "take up", takesup = "takes up", takingup = "taking up", takenup = "taken up",
    setdown = "set down", setsdown = "sets down", settingdown = "setting down", setdownpast = "set down",
    drop = "drop", drops = "drops", dropping = "dropping", dropped = "dropped",
    giveup = "give up", givesup = "gives up", givingup = "giving up", gaveup = "gave up",
    withoutleave = "without leave",
    freeze = "freeze", unfreeze = "unfreeze", frozen = "frozen", unfrozen = "unfrozen",
    -- longer texts (tokens work in these)
    aurahold = "Holding the {weight}",
    auraholdtext = "Made to {hold} {weightsize} {place} by {master}. {Tiredness}: {tier}.",
    auraache = "Aching {arms}",
    auraachetext = "{Arms} are still aching from {holding} the {weight}.",
    itemtext = "{Held} {place}, at your master's order.",
    itemuse = "Right-click to see how tired your {arm} is",
    panelwaiting = "They're waiting to see what you'll do.",
    panelholding = "They're {holding} it, for now.",
    panelfaded = "The {tiredness} has faded.",
    -- where it's held (Weights.PLACES): its name, a phrase ("{place}"), and
    -- the body words {arm} {arms} {hand} take while it's held there.
    -- Held out uses arm, arms and hand above.
    placeout = "Held out", placeoutPhrase = "out at {arm}'s length",
    placeleft = "Left hand", placeleftPhrase = "in {slavehis} left hand",
    placeleftArm = "left arm", placeleftArms = "left arm", placeleftHand = "left hand",
    placeright = "Right hand", placerightPhrase = "in {slavehis} right hand",
    placerightArm = "right arm", placerightArms = "right arm", placerightHand = "right hand",
    placeboth = "Both hands", placebothPhrase = "in both hands",
    placebothArm = "arms", placebothArms = "arms", placebothHand = "hands",
    placeteeth = "Teeth", placeteethPhrase = "between {slavehis} teeth",
    placeteethArm = "jaw", placeteethArms = "jaw", placeteethHand = "teeth",
    placefoot = "Foot", placefootPhrase = "balanced on one foot",
    placefootArm = "leg", placefootArms = "legs", placefootHand = "foot",
    placetail = "Tail", placetailPhrase = "hanging from {slavehis} tail",
    placetailArm = "tail", placetailArms = "tail", placetailHand = "tail",
    placehead = "Head", placeheadPhrase = "balanced on {slavehis} head",
    placeheadArm = "neck", placeheadArms = "neck", placeheadHand = "head",
}
-- Where a weight can be held, in the master's menu order.
Weights.PLACES = { "out", "left", "right", "both", "teeth", "foot", "tail", "head" }
Weights.PLACE = {}
for _, p in ipairs(Weights.PLACES) do Weights.PLACE[p] = true end
-- Options rows: a label, then up to five names side by side ("wide": one long text)
-- (a place row's words, in order)
local VERB_SUB = { "base form", "he/she form", "-ing form", "past form" }
Weights.VERB_SUB = VERB_SUB
local PLACE_SUB = { "name", "phrase, {place}", "{arm}", "{arms}", "{hand}" }
Weights.NAME_ROWS = {
    { "Weight (singular, plural)", "weight", "weights", g = "names" },
    { "Sizes", "light", "medium", "heavy", "massive", g = "names" },
    { "Sizes in a phrase", "lightFlavor", "mediumFlavor", "heavyFlavor", "massiveFlavor", g = "names" },
    { "Word for tiredness", "tiredness", g = "names" },
    { "Levels of tiredness", "rested", "steady", "straining", "failing", "spent", g = "names" },
    { "Body parts and ground", "arm", "arms", "hand", "ground", g = "verbs" },
    { "Hold", "hold", "holds", "holding", "held", g = "verbs", sub = VERB_SUB },
    { "Take up", "takeup", "takesup", "takingup", "takenup", g = "verbs", sub = VERB_SUB },
    { "Set down", "setdown", "setsdown", "settingdown", "setdownpast", g = "verbs", sub = VERB_SUB },
    { "Drop", "drop", "drops", "dropping", "dropped", g = "verbs", sub = VERB_SUB },
    { "Give up", "giveup", "givesup", "givingup", "gaveup", g = "verbs", sub = VERB_SUB },
    { "Without permission", "withoutleave", g = "verbs" },
    { "Freeze", "freeze", "unfreeze", "frozen", "unfrozen", g = "verbs", sub = { "base form", "base form, undo", "past form", "past form, undo" } },
    { "TRP3 aura name", "aurahold", wide = true, g = "texts" },
    { "TRP3 aura text", "auraholdtext", wide = true, g = "texts" },
    { "TRP3 aura name afterwards", "auraache", wide = true, g = "texts" },
    { "TRP3 aura text afterwards", "auraachetext", wide = true, g = "texts" },
    { "TRP3 item text", "itemtext", wide = true, g = "texts" },
    { "  right-click", "itemuse", wide = true, g = "texts" },
    { "Panel: waiting", "panelwaiting", wide = true, g = "texts" },
    { "Panel: holding", "panelholding", wide = true, g = "texts" },
    { "Panel: faded", "panelfaded", wide = true, g = "texts" },
    -- where it's held: name, phrase, then arm / arms / hand while held there
    { "Held out", "placeout", "placeoutPhrase", place = true, g = "places", sub = PLACE_SUB },
    { "Left hand", "placeleft", "placeleftPhrase", "placeleftArm", "placeleftArms", "placeleftHand", place = true, g = "places", sub = PLACE_SUB },
    { "Right hand", "placeright", "placerightPhrase", "placerightArm", "placerightArms", "placerightHand", place = true, g = "places", sub = PLACE_SUB },
    { "Both hands", "placeboth", "placebothPhrase", "placebothArm", "placebothArms", "placebothHand", place = true, g = "places", sub = PLACE_SUB },
    { "Teeth", "placeteeth", "placeteethPhrase", "placeteethArm", "placeteethArms", "placeteethHand", place = true, g = "places", sub = PLACE_SUB },
    { "Foot", "placefoot", "placefootPhrase", "placefootArm", "placefootArms", "placefootHand", place = true, g = "places", sub = PLACE_SUB },
    { "Tail", "placetail", "placetailPhrase", "placetailArm", "placetailArms", "placetailHand", place = true, g = "places", sub = PLACE_SUB },
    { "Head", "placehead", "placeheadPhrase", "placeheadArm", "placeheadArms", "placeheadHand", place = true, g = "places", sub = PLACE_SUB },
}
Weights.NAME_MAX = 120
-- every name as a token ({weight} {holds} {lightflavor}...), plus the ones
-- that follow what's held
Weights.TOKEN = { weightsize = true, weightname = true, tier = true, place = true, placename = true }
for k in pairs(Weights.NAMES) do Weights.TOKEN[string.lower(k)] = true end
local TIER_WORDS = { "rested", "steady", "straining", "failing", "spent" }

ns.GameKit.Mixin(Weights, { opt = "weights", field = "wtnames", inner = { "weights", "weight" }, prefix = "WT_", word = "weight" })
local Cap = Weights.Cap




function Weights:Label(id, bond) return self:Names(bond)[id] end

function Weights:Flavor(id, bond) return self:Names(bond)[id .. "Flavor"] end

---------------------------------------------------------------------------
-- Defaults (Options), and the scripts that come with a new bond
---------------------------------------------------------------------------
Weights.DEFAULT_SCRIPTS = {
    { trigger = "WT_JUMP", tier = "fresh",     text = "jumps with the {weight}, {slavehis} {arm} never wavering." },
    { trigger = "WT_JUMP", tier = "straining", text = "jumps, {slavehis} {arm} jinking with the effort." },
    { trigger = "WT_JUMP", tier = "failing",   text = "lands heavy from a jump, {slavehis} tired {arm} buckling for a moment." },
    { trigger = "WT_JUMP", tier = "spent",     text = "lands and has to brace {slavehis} whole body to keep the {weight} up." },
    { trigger = "WT_HURT", tier = "fresh",     text = "takes the blow without flinching, {slavehis} {arm} jerking all the same." },
    { trigger = "WT_HURT", tier = "straining", text = "grits {slavehis} teeth through the blow; the {weight} dips." },
    { trigger = "WT_HURT", tier = "failing",   text = "cries out as the blow rattles straight down {slavehis} tired {arm}." },
    { trigger = "WT_HURT", tier = "spent",     text = "can barely stand under the next blow, the {weight} dragging {slavehis} {arm} down." },
    { trigger = "WT_SIT",  tier = "fresh",     text = "sits down, the {weight} still {held} steady." },
    { trigger = "WT_SIT",  tier = "straining", text = "sits down slowly, {slavehis} {arm} trembling with the change." },
    { trigger = "WT_SIT",  tier = "failing",   text = "sits and instantly regrets it, {slavehis} {arm} shaking under the {weight}." },
    { trigger = "WT_SIT",  tier = "spent",     text = "sits, fighting to keep the {weight} from dragging {slavehis} {arm} down." },
    { trigger = "WT_RUN",  tier = "fresh",     text = "moves off at a jog, the {weight} swinging a little with each step." },
    { trigger = "WT_RUN",  tier = "straining", text = "runs with {slavehis} {arm} burning, the {weight} bouncing with every stride." },
    { trigger = "WT_RUN",  tier = "failing",   text = "stumbles along, {slavehis} {arm} threatening to give out." },
    { trigger = "WT_RUN",  tier = "spent",     text = "scarcely able to keep up, the {weight} pulling {slavehis} {arm} out of true." },
    { trigger = "WT_TIER", tier = "straining", text = "'s {arm} begins to tremble under the {weight}." },
    { trigger = "WT_TIER", tier = "failing",   text = "'s {arm} sags; the {weight} is winning." },
    { trigger = "WT_TIER", tier = "spent",     text = "is spent, {holding} the {weight} up on will alone." },
}
for _, sc in ipairs(Weights.DEFAULT_SCRIPTS) do sc.chance, sc.cooldown = 100, 0 end

-- The event emotes of older Collareds (one per tier and event), which the
-- default scripts replace: a player's own wording of them carries over.
local OLD_EMOTE = { jump = "WT_JUMP", hurt = "WT_HURT", sit = "WT_SIT", run = "WT_RUN" }


ns:Listen("DB_READY", function()
    local o = ns.db.options
    local fresh = o.weights == nil or o.weights.scripts == nil
    o.weights = o.weights or {}
    o.weights.names = o.weights.names or {}
    -- the holding numbers used to be each slave's own: they're the master's now
    if not o.weights.cfg then
        local old = o.weights
        o.weights.cfg = Weights.CleanCfg({ straining = old.straining, failing = old.failing, giveUp = old.giveUp,
            runEvery = old.runEvery, trp3 = old.trp3 })
    else
        o.weights.cfg = Weights.CleanCfg(o.weights.cfg)
    end
    for _, k in ipairs({ "straining", "failing", "giveUp", "runEvery", "trp3" }) do o.weights[k] = nil end
    if fresh then
        local list = ns.Copy(Weights.DEFAULT_SCRIPTS)
        for _, sc in ipairs(list) do
            for ev, trig in pairs(OLD_EMOTE) do
                if trig == sc.trigger then
                    local old = o.emotes and o.emotes["wt" .. sc.tier .. ev]
                    if old then
                        if old.text and old.text ~= "" then sc.text = old.text end
                        if old.off then sc.off = true end
                        o.emotes["wt" .. sc.tier .. ev] = nil
                    end
                    -- the old on/off switch for each kind of event
                    if o.weights[ev] == false then sc.off = true end
                end
            end
        end
        o.weights.scripts = list
    end
    for ev in pairs(OLD_EMOTE) do o.weights[ev] = nil end
    -- my older bonds as a master get the weight scripts and my names once
    for _, b in pairs(ns.db.bonds) do
        if b.role == "master" and b.status == "active" and not b.test and not b.wtnames then
            b.scripts = b.scripts or {}
            local has = false
            for _, sc in ipairs(b.scripts) do if Weights:IsScript(sc) then has = true end end
            if not has then
                for _, sc in ipairs(o.weights.scripts) do table.insert(b.scripts, ns.Copy(sc)) end
            end
            b.wtnames = ns.Copy(o.weights.names)
            b.rev = (b.rev or 1) + 1   -- the slave gets them at the next check-in
        end
        if b.role == "master" and b.status == "active" and not b.test and not b.wtcfg then
            b.wtcfg = ns.Copy(o.weights.cfg)
            b.rev = (b.rev or 1) + 1
        end
    end
end)

-- New bonds (Bonds:NewSettings): my names and my default weight scripts.
function Weights:NewBondSettings(s)
    local o = (ns.db and ns.db.options.weights) or {}
    s.wtnames = ns.Copy(o.names or {})
    s.wtcfg = ns.Copy(o.cfg or self.CleanCfg(nil))
    for _, sc in ipairs(o.scripts or self.DEFAULT_SCRIPTS) do table.insert(s.scripts, ns.Copy(sc)) end
end

-- My names or settings changed (Options): every slave of mine gets them
-- (once the typing stops).
local namesDue
function Weights:NamesChanged()
    self:CfgEdited()
    if ns.ControlBar and ns.ControlBar.Refresh then ns.ControlBar:Refresh() end
    ns:Fire("TIRED_CHANGED")
    if namesDue then return end
    namesDue = true
    ns:After(1.5, function()
        namesDue = nil
        local o = ns.db.options.weights
        o.cfg = Weights.CleanCfg(o.cfg)
        Weights:CfgEdited()
        local names, cfg = ns.Copy(o.names or {}), ns.Copy(o.cfg)
        for _, b in pairs(ns.db.bonds) do
            if b.role == "master" and b.status == "active" then
                local ch = {}
                if ns.Serialize(b.wtnames or {}) ~= ns.Serialize(names) then ch.wtnames = names end
                if ns.Serialize(b.wtcfg or {}) ~= ns.Serialize(cfg) then ch.wtcfg = cfg end
                if next(ch) then ns.Bonds:Update(b, ch, nil, nil) end
            end
        end
        ns:Fire("TIRED_CHANGED")
    end)
end
Weights.SettingsChanged = Weights.NamesChanged

-- (SendScripts: GameKit.lua)

local function BondById(id)
    for _, b in pairs(ns.db.bonds) do if b.id == id then return b end end
end

---------------------------------------------------------------------------
-- Tiredness tiers: the ranges the scripts read, from the master's settings
-- (straining at, failing at; giving up is checked on its own)
---------------------------------------------------------------------------
function Weights:Tiers(bond)
    local c = self:Cfg(bond)
    local lo = math.max(1, math.floor(c.straining))
    local hi = math.max(lo + 1, math.floor(c.failing))
    return lo, math.min(hi, self.MAX - 1)
end

-- 1 fresh, 2 straining, 3 failing, 4 spent
function Weights:Tier(tired, bond)
    local lo, hi = self:Tiers(bond)
    tired = tonumber(tired) or 0
    if tired >= self.MAX then return 4 end
    if tired >= hi then return 3 end
    if tired >= lo then return 2 end
    return 1
end

-- The master is holding their tiredness where it stands.
function Weights:Frozen(bond) return (bond and bond.wtFrozen) and true or false end

-- Tiredness now, from a { tired, at, w } record (fades once the weight is
-- down, unless it's frozen). s.fz is whether the record was frozen when last
-- read: the moment that changes, what's left becomes the new starting point,
-- so freezing doesn't bring back what had faded and unfreezing doesn't fade
-- all the frozen time at once.
function Weights:Now(s, bond)
    if not s then return 0 end
    local fz = self:Frozen(bond)
    if fz ~= (s.fz or false) then
        if fz then s.tired = self:Faded(s, bond) end
        s.at = GetTime()
        s.fz = fz or nil
    end
    if fz then return s.tired or 0 end
    return self:Faded(s, bond)
end

function Weights:Faded(s, bond)
    if s.w then return s.tired or 0 end
    local c = self:Cfg(bond)
    local idle = GetTime() - (s.at or 0) - c.fadeAfter
    if idle <= 0 then return s.tired or 0 end
    return math.max(0, (s.tired or 0) - idle * c.fadeRate)
end

-- A place's words: name, phrase (its tokens not yet filled), arm, arms, hand.
function Weights:PlaceWords(bond, place)
    local n = self:Names(bond)
    if not self.PLACE[place or ""] then place = "out" end
    local k = "place" .. place
    if place == "out" then
        return { id = place, placename = n[k], phrase = n[k .. "Phrase"], arm = n.arm, arms = n.arms, hand = n.hand }
    end
    return { id = place, placename = n[k], phrase = n[k .. "Phrase"], arm = n[k .. "Arm"], arms = n[k .. "Arms"], hand = n[k .. "Hand"] }
end

-- Extra tiredness a second from what the slave carries in their TRP3 bags
-- (WoW Forever with TRP3 Extended; the master turns it on).
function Weights:Encumbrance(c)
    if not c or (c.encumber or 0) <= 0 then return 0 end
    local kg = ns.WeightsTRP3 and ns.WeightsTRP3:CarriedKg()
    if not kg then return 0 end
    return math.max(0, kg - (c.encumberFree or 0)) / 10 * c.encumber
end

-- Tiredness in words, the way both sides see it (no numbers outside Options):
-- Rested (none), then Steady, Straining, Failing and Spent by tier.
function Weights:Word(t, bond)
    t = tonumber(t) or 0
    local n = self:Names(bond)
    if t <= 0 then return n[TIER_WORDS[1]] end
    return n[TIER_WORDS[self:Tier(t, bond) + 1]]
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
        w = s.w, p = s.w and s.p or nil, r = reaction, line = type(line) == "string" and line or nil }
end

-- Token values for emotes and scripts: {weight} {weights} {tiredness}
-- {weightsize} (the size's flavor, "a heavy weight"), {weightname} (its
-- label, "Large") and {tier} (the tier word, lowercase).
function Weights:Tokens(bond, ctx)
    local n = self:Names(bond)
    local s = bond and (bond.role == "slave" and self.mine[bond.id] or self.seen[bond.id]) or nil
    local w = s and s.w
    -- where it's held: {arm} {arms} {hand} become that place's words
    local pw = self:PlaceWords(bond, ctx.placeid or (s and s.p))
    for _, k in ipairs({ "arm", "arms", "hand", "placename" }) do
        if ctx[k] == nil then ctx[k] = pw[k] end
    end
    if ctx.place == nil then ctx.place = ns.Tokens:Render(pw.phrase, ctx) end
    for k in pairs(self.NAMES) do
        local lk = string.lower(k)
        if ctx[lk] == nil then ctx[lk] = n[k] end
    end
    if ctx.weightsize == nil then ctx.weightsize = w and n[w .. "Flavor"] or ("a " .. n.weight) end
    if ctx.weightname == nil then ctx.weightname = w and n[w] or Cap(n.weight) end
    if ctx.tier == nil then ctx.tier = string.lower(self:Word(self:Now(s, bond), bond)) end
end

---------------------------------------------------------------------------
-- Slave
---------------------------------------------------------------------------
-- [bond id] = { w, p, tired, at, tier, sent, saved, since } - kept in the
-- character's saved variables, so a /reload doesn't drop what they hold.
Weights.mine = {}

ns:Listen("DB_READY", function()
    ns.db.wtHold = ns.db.wtHold or {}
    Weights.mine = ns.db.wtHold
    local now, clock = GetTime(), time()
    for id, s in pairs(Weights.mine) do
        local bond = ns.db.bonds[id]
        if type(s) ~= "table" or not bond then
            Weights.mine[id] = nil
        else
            local away = math.max(0, clock - (tonumber(s.saved) or 0))
            if s.w and away <= Weights.RELOAD then
                s.at, s.sent, s.since = now, 0, now   -- still holding it
            else
                -- away too long: it was set down when they left, and has faded since
                if s.w then local n = Weights:Names(bond); ns.Bonds:Log(bond, Cap(n.weight) .. " " .. n.setdownpast .. " (logged out)") end
                local was, c = s.tired or 0, Weights:Cfg(bond)
                s.w = nil
                s.tired = Weights:Frozen(bond) and was or math.max(0, was - math.max(0, away - c.fadeAfter) * c.fadeRate)
                s.fz = Weights:Frozen(bond) or nil
                s.at = now - c.fadeAfter
                if s.tired <= 0 then Weights.mine[id] = nil end
            end
        end
    end
    ns:Fire("TIRED_CHANGED")
end)

-- Something happened while they're holding (a jump, a blow taken, sitting,
-- running): the master's weight script for it at their tier, if one hasn't
-- gone out too recently.
Weights.lastEv = {}      -- [bond id] = when the last event emote went out
function Weights:Event(bond, s, ev)
    if not bond or not s or not s.w or not ns.Scripts then return end
    local now = GetTime()
    if self.lastEv[bond.id] and now - self.lastEv[bond.id] < self:Cfg(bond).eventGap then return end
    local trigger = "WT_" .. string.upper(ev)
    local line = ns.Scripts:RunFor(bond, trigger, self.TIERS[self:Tier(s.tired or 0, bond)])
    if line then
        self.lastEv[bond.id] = now
        ns.Bonds:Send(bond, self:Report(s, trigger, line))
    end
end

-- Stops holding: set down on the master's word, dropped at the give-up
-- point, or let go because the bond can't go on (the collar's off, the
-- master's gone). emote: what the slave's Collared posts (nil for none).
local SCRIPT_FOR = { wtsetdown = "WT_SETDOWN", wtdrop = "WT_DROP", wtletgo = "WT_LETGO" }
function Weights:Release(bond, s, emote, logLine)
    -- the master's script for it (or Collared's own emote), while what was
    -- held still fills {weightsize}
    local line
    if bond and emote then
        local trig = SCRIPT_FOR[emote]
        line = trig and ns.Scripts and ns.Scripts:RunFor(bond, trig, self.TIERS[self:Tier(s.tired or 0, bond)], nil, true)
        line = line or ns.Emotes:Send(bond, emote)
    end
    s.w = nil
    s.at = GetTime()
    if bond then
        if self.timerAt then self.timerAt[bond.id] = nil end
        ns.Bonds:Send(bond, self:Report(s, emote, line))
        if logLine then ns.Bonds:Log(bond, logLine) end
        if ns.WeightsTRP3 then ns.WeightsTRP3:Released(bond, s) end
    end
    ns:Fire("TIRED_CHANGED")
end

ns.Bonds:OnPartner("WT", "slave", function(bond, msg, key)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "weight", why) return end
    local s = Weights.mine[bond.id] or {}
    Weights.mine[bond.id] = s
    local w = type(msg.w) == "string" and Weights.BY_ID[msg.w] or nil
    local p = Weights.PLACE[tostring(msg.p)] and msg.p or "out"
    local n = Weights:Names(bond)
    if w then
        -- a new size, or the same one held somewhere else: taken up again
        if s.w ~= w.id or s.p ~= p then
            s.tired = Weights:Now(s, bond)   -- what's left of the last hold, if it hasn't faded
            s.w = w.id
            s.p = p
            s.at, s.since = GetTime(), GetTime()
            s.sent = 0
            s.tier = Weights:Tier(s.tired, bond)
            s.saved = time()
            Weights.nextRun[bond.id] = GetTime() + Weights:Cfg(bond).runEvery * (0.75 + math.random() * 0.5)
            Weights.timerAt[bond.id] = nil
            -- the master's script for taking it up, or Collared's own emote
            local line = ns.Scripts and ns.Scripts:RunFor(bond, "WT_TAKE", Weights.TIERS[s.tier], nil, true)
            line = line or ns.Emotes:Send(bond, "wttake")
            ns.Bonds:Send(bond, Weights:Report(s, "wttake", line))
            ns.Bonds:Log(bond, "Made to " .. n.hold .. " " .. n[w.id .. "Flavor"] .. " (" .. string.lower(Weights:PlaceWords(bond, p).placename) .. ") - " .. string.lower(Weights:Word(s.tired, bond)))
            if ns.WeightsTRP3 then ns.WeightsTRP3:Taken(bond, s) end
        end
    elseif s.w then
        Weights:Release(bond, s, "wtsetdown", Cap(n.weight) .. " " .. n.setdownpast)
    end
    ns:Fire("TIRED_CHANGED")
end)

-- The master set the tiredness by hand. No tier script for it: nothing
-- happened to them, the number just moved.
ns.Bonds:OnPartner("WTS", "slave", function(bond, msg)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "weight", why) return end
    local t = tonumber(msg.t)
    if not t then return end
    local s = Weights.mine[bond.id] or {}
    Weights.mine[bond.id] = s
    Weights:Now(s, bond)   -- (settles s.fz first)
    s.tired = math.max(0, math.min(Weights:Cfg(bond).cap, t))
    s.at = GetTime()
    s.saved = time()
    s.tier = Weights:Tier(s.tired, bond)
    if s.w and ns.WeightsTRP3 then ns.WeightsTRP3:TierChanged(bond, s) end
    ns.Bonds:Send(bond, Weights:Report(s))
    ns:Fire("TIRED_CHANGED")
end)

-- The highest tiredness from any bond (for the slave's meter), and its bond.
function Weights:MyTired()
    local best, bestBond = 0, nil
    for id, s in pairs(self.mine) do
        local t = self:Now(s, ns.db.bonds[id])
        if t > best then best, bestBond = t, ns.db.bonds[id] end
    end
    return best, bestBond
end

---------------------------------------------------------------------------
-- Master
---------------------------------------------------------------------------
Weights.seen = {}        -- [bond id] = { tired, at, w, r, line } as the slave reported it

function Weights:Order(bond, weight, place)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    local n = self:Names(bond)
    if not self.BY_ID[weight] then return false, "no such " .. n.weight end
    if self:Cfg(bond).sizes[weight].off then return false, string.lower(n[weight]) .. " isn't offered" end
    if not self.PLACE[place or ""] then place = "out" end
    ns.Emotes:Send(bond, "wt" .. weight, { weightsize = n[weight .. "Flavor"], weightname = n[weight], placeid = place })
    ns.Bonds:Send(bond, { op = "WT", w = weight, p = place })
    return true
end

function Weights:SetDown(bond)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    ns.Bonds:Send(bond, { op = "WT" })
    return true
end

function Weights:Freeze(bond, on)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    self:Now(self.seen[bond.id], bond)   -- what's left as of now is what freezes
    local n = self:Names(bond)
    ns.Bonds:Update(bond, { wtFrozen = on and true or false }, nil, Cap(n.tiredness) .. " " .. (on and n.frozen or n.unfrozen))
    ns:Fire("TIRED_CHANGED", bond.id)
    return true
end

function Weights:SetTired(bond, t)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    t = tonumber(t)
    if not t then return false, "enter a number" end
    ns.Bonds:Send(bond, { op = "WTS", t = math.max(0, math.min(self:Cfg(bond).cap, t)) })
    return true
end

ns.Bonds:OnPartner("WTR", "master", function(bond, msg, key)
    local prev = Weights.seen[bond.id]
    local w = type(msg.w) == "string" and Weights.BY_ID[msg.w] and msg.w or nil
    local line = type(msg.line) == "string" and msg.line or nil
    local r = type(msg.r) == "string" and msg.r or nil
    -- the once-a-second reports carry no reaction: the last one stays shown
    if not line and prev then line, r = prev.line, prev.r end
    Weights.seen[bond.id] = { tired = math.min(Weights:Cfg(bond).cap, tonumber(msg.over) or tonumber(msg.tired) or 0), at = GetTime(),
        w = w, p = w and Weights.PLACE[tostring(msg.p)] and msg.p or nil, r = r, line = line,
        fz = Weights:Frozen(bond) or nil }
    local n = Weights:Names(bond)
    if w and not (prev and prev.w) then
        ns.Bonds:Log(bond, Cap(n.weight) .. " " .. n.takenup)
    elseif not w and prev and prev.w then
        local word = string.lower(Weights:Word(Weights.seen[bond.id].tired, bond))
        if msg.r == "wtdrop" then ns.Bonds:Log(bond, Cap(n.dropped) .. " the " .. n.weight .. " - " .. word)
        elseif msg.r == "wtletgo" then ns.Bonds:Log(bond, Cap(n.weight) .. " " .. n.setdownpast .. " " .. n.withoutleave .. " - " .. word)
        else ns.Bonds:Log(bond, Cap(n.weight) .. " " .. n.setdownpast .. " - " .. word) end
    end
    ns:Fire("TIRED_CHANGED", bond.id)
end)

local SEEN_WAIT = 90     -- seconds after taking it up (or a reload) to hear from the master at all

-- A slave who logs out or leaves the group has let go of it, as far as the
-- master can tell.
local function Gone(key, why)
    for _, b in pairs(ns.db.bonds) do
        local s = Weights.seen[b.id]
        if b.partner == key and b.role == "master" and s and s.w then
            s.w, s.at = nil, GetTime()
            local n = Weights:Names(b)
            ns.Bonds:Log(b, Cap(n.weight) .. " " .. n.setdownpast .. " (" .. why .. ")")
            ns:Fire("TIRED_CHANGED", b.id)
        end
    end
end
ns.Net:On("BYE", function(msg, key) Gone(key, "they logged out") end)
ns:Listen("PLAYER_LEFT", function(key)
    Gone(key, "they left your group")
    -- what I hold for them goes down now, without waiting to hear from them
    for id, s in pairs(Weights.mine) do
        local b = BondById(id)
        if b and b.partner == key then s.since = -SEEN_WAIT end
    end
end)

---------------------------------------------------------------------------
-- Holding: the tiredness build-up, the give-up, and what the game does
-- around it (jumping, blows taken, sitting, running)
---------------------------------------------------------------------------
Weights.nextRun = {}     -- [bond id] = when the next "while running" emote may go out
Weights.timerAt = {}     -- [bond id] = { [script index] = when that "every so often" script runs next }

-- "Holding: every so often" scripts: each on its own clock, min to max
-- seconds apart, at its tier, while it's held.
function Weights:Timers(bond, s, now)
    local clocks = self.timerAt[bond.id]
    if not clocks then clocks = {}; self.timerAt[bond.id] = clocks end
    for i, sc in ipairs(bond.scripts or {}) do
        if sc.trigger == "WT_TIMER" and not sc.off and sc.text and sc.text ~= "" then
            local lo = math.max(5, math.floor(tonumber(sc.min) or 20))
            local hi = math.max(lo, math.floor(tonumber(sc.max) or lo))
            if not clocks[i] then
                clocks[i] = now + math.random(lo, hi)
            elseif now >= clocks[i] then
                clocks[i] = now + math.random(lo, hi)
                local tier = self.TIERS[self:Tier(s.tired or 0, bond)]
                if (not sc.tier or sc.tier == "any" or sc.tier == tier) and math.random(1, 100) <= (tonumber(sc.chance) or 100) then
                    local line = ns.Emotes:SendText(bond, sc.text, nil, "script" .. i)
                    if line then ns.Bonds:Send(bond, self:Report(s, "WT_TIMER", line)) end
                end
            end
        end
    end
end
local holdLast = {}      -- where they were last tick (1.12 has no IsPlayerMoving)

-- Why a hold can't go on, or nil: the collar's off, or the master's gone.
local function CantHold(bond, s, now)
    if not ns.Bonds:Active(bond) then return "the collar is off" end
    if ns.TestMode and ns.TestMode:IsFake(bond.partner) then return nil end
    local e = ns.Net:Seen(bond.partner)
    if e and e.seen == 0 then return "they logged out" end
    if e and not ns.Net:Online(bond.partner) then return "they went offline" end
    if not e and now - (s.since or now) > SEEN_WAIT then
        return ns.Net:InGroup(bond.partner) and "they went offline" or "they left your group"
    end
    return nil
end

ns:Every(0.25, function()
    if not ns.db then return end
    local now = GetTime()
    local any = false
    for id, s in pairs(Weights.mine) do
        local bond = BondById(id)
        if not bond then
            Weights.mine[id] = nil
        else
            -- just frozen or unfrozen: the master hears where it stands
            local was = s.fz
            Weights:Now(s, bond)
            if s.fz ~= was then ns.Bonds:Send(bond, Weights:Report(s)) end
        end
        if bond and s.w then
            local w = Weights.BY_ID[s.w]
            local n = Weights:Names(bond)
            local cant = CantHold(bond, s, now)
            if cant or not w then
                Weights:Release(bond, s, nil, Cap(n.weight) .. " " .. n.setdownpast .. " (" .. (cant or "unknown size") .. ")")
            else
                any = true
                local c = Weights:Cfg(bond)
                local frozen = Weights:Frozen(bond)
                if not frozen then
                    s.tired = math.min(c.cap, (s.tired or 0) + (c.sizes[s.w].rate + Weights:Encumbrance(c)) * 0.25)
                end
                s.at = now
                s.saved = time()
                -- a new tier: the master's script for it
                local tier = Weights:Tier(s.tired, bond)
                if tier > (s.tier or 1) then
                    s.tier = tier
                    local line = ns.Scripts and ns.Scripts:RunFor(bond, "WT_TIER", Weights.TIERS[tier], nil, true)
                    if line then ns.Bonds:Send(bond, Weights:Report(s, "WT_TIER", line)) end
                    if ns.WeightsTRP3 then ns.WeightsTRP3:TierChanged(bond, s) end
                end
                -- the master's "every so often" scripts
                Weights:Timers(bond, s, now)
                -- the master's panel follows along while it's held
                if not s.sent or now - s.sent >= 1 then
                    s.sent = now
                    ns.Bonds:Send(bond, Weights:Report(s))
                end
                -- given up: the weight drops on its own
                if not frozen and s.tired >= c.giveUp then
                    Weights:Release(bond, s, "wtdrop", Cap(n.gaveup) .. " - " .. string.lower(Weights:Word(s.tired, bond)))
                end
            end
        elseif bond and Weights:Now(s, bond) <= 0 then
            Weights.mine[id] = nil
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
    local function Every(id) return Weights:Cfg(BondById(id)).runEvery * (0.75 + math.random() * 0.5) end
    if not moving or idle then
        -- the stumble timer waits until they're really on the move
        for id in pairs(Weights.mine) do
            Weights.nextRun[id] = now + Every(id)
        end
        return
    end
    -- running: a stumble now and then
    for id, s in pairs(Weights.mine) do
        if s.w and now >= (Weights.nextRun[id] or 0) then
            Weights.nextRun[id] = now + Every(id)
            Weights:Event(BondById(id), s, "run")
        end
    end
end)

local function EachHeld(fn)
    for id, s in pairs(Weights.mine) do
        if s.w then local b = BondById(id); if b then fn(b, s) end end
    end
end

-- jumping: the landing, as Collared's scripts see it (Scripts.lua)
ns:Listen("LANDED", function() EachHeld(function(b, s) Weights:Event(b, s, "jump") end) end)

-- sitting down: the sit key, /sit, and Collared's own Sit command
local lastSit = 0
local function Sat()
    local now = GetTime()
    if now - lastSit < 1 then return end
    lastSit = now
    EachHeld(function(b, s) Weights:Event(b, s, "sit") end)
end
ns.HookGlobal("SitStandOrDescendStart", Sat)   -- Forever's sit key
ns.HookGlobal("SitOrStand", Sat)               -- 1.12's sit key
ns.HookGlobal("DoEmote", function(token)
    if type(token) == "string" and string.upper(token) == "SIT" then Sat() end
end)

-- a blow taken in combat
local lastHp
ns:On("PLAYER_LOGIN", function() lastHp = UnitHealth and ns.Plain(UnitHealth("player")) end)
ns:On("UNIT_HEALTH", function(unit)
    if unit ~= "player" or not ns.db then return end
    local hp = UnitHealth and ns.Plain(UnitHealth("player"))
    if not hp then return end
    if lastHp and hp < lastHp and UnitAffectingCombat and UnitAffectingCombat("player") then
        EachHeld(function(b, s) Weights:Event(b, s, "hurt") end)
    end
    lastHp = hp
end)

-- death ends the hold without a word about it
ns:On("PLAYER_DEAD", function()
    EachHeld(function(b, s) local n = Weights:Names(b); Weights:Release(b, s, nil, Cap(n.weight) .. " " .. n.dropped .. " (died)") end)
end)
