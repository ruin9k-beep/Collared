-- Collared: bonds. One bond is one collar between one master and one slave.
-- Both keep a copy; the master's settings are the ones that count, and are
-- sent to the slave whenever they change.
--
-- A bond (ns.db.bonds[id]):
--   id, role ("master" or "slave": this character's side), partner (their
--   "First Last"), partnerAddr (whisper address), partnerPr (pronouns)
--   status "offered" (master, waiting) or "active"
--   worn (slave: is the collar on, by the worn rule; reported to the master)
--   log  { {t = time, s = text}, ... } (each side keeps its own)
--   askBack (master: waiting for the slave's collar in return, Mutual.lua)
--   setBy (slave: the Collared version that saved the master's settings)
-- and the master's settings (Bonds.SHARED):
--   titles {master, slave}, mode "item"/"plain", item {class, name, icon,
--   custom}, wornRule "equipped"/"carried", tag, color, style, leash {on, length},
--   gag {on, channels, style}, scripts {...}, commands {...}, rev, group,
--   wtnames (what the weights feature calls things: Weights.NAMES),
--   wtcfg (how holding works: Weights.CFG), wtFrozen (tiredness stands still)
--   spnames (what the spanking game calls things: Spank.NAMES)
--   spcfg (how spanking works: Spank.CFG)
--   ambient {on, min, max} (idle flavor: Ambient.lua)
--   rules {on, forbidden, honorifics, block, ...} (the slave's rules: Rules.lua)
--   runames, rucfg (the rules game's words and settings: Rules.NAMES, Rules.CFG)
--   pace {mode, at} (the standing order to walk or run: Orders.lua)
--   ornames, orcfg (the words and settings of the pace and buff orders)
--   emotes (the master's default emotes: Emotes.Clean)
-- Both also keep emoteEdits, the emotes either changed for this bond, which
-- syncs on its own (Emotes.lua).

local ns = Collared
local Bonds = {}
ns.Bonds = Bonds

Bonds.SHARED = { "titles", "mode", "item", "wornRule", "tag", "color", "style", "leash",
    "gag", "scripts", "commands", "rev", "group", "wtnames", "wtcfg", "wtFrozen", "spnames", "spcfg",
    "ambient", "rules", "runames", "rucfg", "pace", "ornames", "orcfg",
    "emotes" }
Bonds.SCRIPT_MAX = 120

Bonds.MODES = { { "item", "TRP3 item" }, { "plain", "Plain (no item)" } }
Bonds.WORN_RULES = { { "equipped", "Equipped only" }, { "carried", "Equipped or carried" } }

Bonds.COMMANDS = {
    { name = "Come", follow = true },
    { name = "Sit", emote = "SIT" },
    { name = "Kneel", emote = "KNEEL" },
    { name = "Bow", emote = "BOW" },
    { name = "Sleep", emote = "SLEEP" },
    { name = "Lay down", emote = "LAYDOWN" },
    { name = "Dance", emote = "DANCE" },   -- (past the six quick commands: in the Command menu)
}

Bonds.DEFAULT_SCRIPTS = {
    { trigger = "LAND", chance = 15, cooldown = 60, text = "'s collar bell jingles as {slavehe} land{slaves}." },
    { trigger = "EMOTED_AT", chance = 50, cooldown = 30, text = "'s bell jingles softly at {other}'s attention." },
    { trigger = "TIMER", min = 10, max = 20, chance = 100, cooldown = 0, text = "tugs absently at {slavehis} collar, the tag reading \"{tag}\"." },
    { trigger = "REST", chance = 40, cooldown = 300, text = "kneels by the hearth, waiting for {slavehis} {mastertitle}." },
}

-- Older saved bonds: no powers or script match words any more, and the old
-- "pats" default (which would read wrong for other emotes) gets the new text.
local OLD_PAT = "'s bell jingles softly as {other} pats {slavehim}."
ns:Listen("DB_READY", function()
    for _, b in pairs(ns.db.bonds) do
        b.synced = nil   -- (a GetTime() from an earlier session means nothing now)
        b.asked = nil
        b.powers = nil   -- no powers any more: the collar allows everything
        for _, sc in ipairs(type(b.scripts) == "table" and b.scripts or {}) do
            sc.match = nil
            if sc.trigger == "EMOTED_AT" and sc.text == OLD_PAT then sc.text = Bonds.DEFAULT_SCRIPTS[2].text end
        end
    end
end)

function Bonds:NewSettings()
    local t = ns.db.titles
    local s = {
        titles = { master = t.master or "Master", slave = t.slave or "Slave" },
        -- (1.12 has no TRP3: collars start plain there)
        mode = (ns.IS112 and not (ns.Collar and ns.Collar:Available())) and "plain" or "item",
        item = { class = nil, name = "Leather Collar", custom = false },
        wornRule = "equipped",
        tag = "Property of " .. (ns:Me() or "?"),
        color = "8a5a2b", style = "Worn leather",
        leash = { on = false, length = 15 },
        gag = { on = false, channels = { SAY = true, YELL = true }, style = "mmph" },
        scripts = ns.Copy(self.DEFAULT_SCRIPTS),
        commands = {},
        rev = 1,
    }
    if ns.Weights then ns.Weights:NewBondSettings(s) end
    if ns.Spank and ns.Spank.NewBondSettings then ns.Spank:NewBondSettings(s) end
    if ns.Ambient then ns.Ambient:NewBondSettings(s) end
    if ns.Rules then ns.Rules:NewBondSettings(s) end
    if ns.Orders then ns.Orders:NewBondSettings(s) end
    if ns.Emotes then ns.Emotes:NewBondSettings(s) end
    return s
end

local function Shared(bond)
    local s = {}
    for _, k in ipairs(Bonds.SHARED) do s[k] = ns.Copy(bond[k]) end
    return s
end
Bonds.Shared = Shared

---------------------------------------------------------------------------
-- Settings a partner sends (offer "OF", settings "SET") are not trusted,
-- same policy as Control.CleanGear: a buggy or hostile partner could send
-- wrong types for any shared field, and every consumer assumes the shapes
-- NewSettings builds (Scripts ipairs bond.scripts, Titles indexes
-- bond.titles, Render concatenates bond.tag and the pronoun forms). Keep
-- only well-formed values; a bad field stays unset, so Apply leaves the
-- bond's current value in place.
---------------------------------------------------------------------------
local function str(v) return type(v) == "string" and v or nil end

-- the "also being offered" name list: keep only well-formed name strings
local function CleanOthers(v)
    local out = {}
    if type(v) ~= "table" then return out end
    for _, k in ipairs(v) do
        if ns.getn(out) >= 40 then break end
        if type(k) == "string" and k ~= "" then out[ns.getn(out) + 1] = k end
    end
    return out
end

local function CleanSettings(s)
    if type(s) ~= "table" then return nil end
    local out = {}
    local t = s.titles
    if type(t) == "table" and (str(t.master) or str(t.slave)) then
        out.titles = { master = str(t.master), slave = str(t.slave) }
    end
    if s.mode == "item" or s.mode == "plain" then out.mode = s.mode end
    local it = s.item
    if type(it) == "table" then
        out.item = { class = str(it.class), name = str(it.name) or "Leather Collar",
            icon = str(it.icon), custom = (it.custom and true or false) }
    end
    if s.wornRule == "equipped" or s.wornRule == "carried" then out.wornRule = s.wornRule end
    out.tag, out.style = str(s.tag), str(s.style)
    if str(s.color) and string.find(s.color, "^%x+$") then out.color = s.color end
    local le = s.leash
    if type(le) == "table" then
        out.leash = { on = (le.on and true or false), length = tonumber(le.length) or 15,
            pauseInstances = (le.pauseInstances ~= false) }
    end
    local g = s.gag
    if type(g) == "table" then
        local ch = {}
        if type(g.channels) == "table" and ns.Gag then
            for _, c in ipairs(ns.Gag.CHANNELS) do
                if g.channels[c.id] then ch[c.id] = true end
            end
        end
        out.gag = { on = (g.on and true or false), channels = ch, style = str(g.style) or "mmph" }
    end
    local sc = s.scripts
    if type(sc) == "table" then
        local list = {}
        for _, e in ipairs(sc) do
            if ns.getn(list) >= Bonds.SCRIPT_MAX then break end
            if type(e) == "table" and str(e.trigger) then
                list[ns.getn(list) + 1] = { trigger = e.trigger, chance = tonumber(e.chance),
                    cooldown = tonumber(e.cooldown), min = tonumber(e.min), max = tonumber(e.max),
                    text = str(e.text), off = (e.off and true), tier = str(e.tier) }
            end
        end
        out.scripts = list
    end
    local cm = s.commands
    if type(cm) == "table" then
        local list = {}
        for _, e in ipairs(cm) do
            if ns.getn(list) >= 50 then break end
            if type(e) == "table" and str(e.name) then
                list[ns.getn(list) + 1] = { name = e.name, emote = str(e.emote), follow = (e.follow and true) }
            end
        end
        out.commands = list
    end
    out.rev = tonumber(s.rev)
    out.group = str(s.group)
    if ns.Weights then
        out.wtnames = ns.Weights.CleanNames(s.wtnames)
        if type(s.wtcfg) == "table" then out.wtcfg = ns.Weights.CleanCfg(s.wtcfg) end
        if type(s.wtFrozen) == "boolean" then out.wtFrozen = s.wtFrozen end
    end
    if ns.Spank and ns.Spank.CleanNames then out.spnames = ns.Spank.CleanNames(s.spnames) end
    if ns.Spank and type(s.spcfg) == "table" then out.spcfg = ns.Spank.CleanCfg(s.spcfg) end
    if ns.Ambient then out.ambient = ns.Ambient.Clean(s.ambient) end
    if ns.Rules then
        out.rules = ns.Rules.Clean(s.rules)
        out.runames = ns.Rules.CleanNames(s.runames)
        if type(s.rucfg) == "table" then out.rucfg = ns.Rules.CleanCfg(s.rucfg) end
    end
    if ns.Orders then
        out.pace = ns.Orders.CleanPace(s.pace)
        out.ornames = ns.Orders.CleanNames(s.ornames)
        if type(s.orcfg) == "table" then out.orcfg = ns.Orders.CleanCfg(s.orcfg) end
    end
    if ns.Emotes then out.emotes = ns.Emotes.Clean(s.emotes) end
    return out
end
Bonds.CleanSettings = CleanSettings

local function Apply(bond, s)
    s = CleanSettings(s) or {}
    for _, k in ipairs(Bonds.SHARED) do if s[k] ~= nil then bond[k] = ns.Copy(s[k]) end end
    bond.setBy = ns.VERSION
end

-- The revision of the settings I have. A slave's older Collared didn't keep
-- the settings it didn't know, so after an update they're asked for again.
local function Rev(bond)
    if bond.role == "slave" and bond.setBy ~= ns.VERSION then return 0 end
    return bond.rev
end

---------------------------------------------------------------------------
-- Queries
---------------------------------------------------------------------------
function Bonds:Get(id) return id and ns.db.bonds[id] end

function Bonds:List(role)
    local out = {}
    for _, b in pairs(ns.db.bonds) do
        if (not role or b.role == role) and b.status ~= "offered" then table.insert(out, b) end
    end
    table.sort(out, function(a, b) return (a.created or 0) < (b.created or 0) end)
    return out
end

-- My collar offers still waiting for an answer, oldest first.
function Bonds:Offers()
    local out = {}
    for _, b in pairs(ns.db.bonds) do
        if b.role == "master" and b.status == "offered" then table.insert(out, b) end
    end
    table.sort(out, function(a, b) return (a.created or 0) < (b.created or 0) end)
    return out
end

-- Is the collar working? (active, and worn by the worn rule)
function Bonds:Active(bond)
    if not bond or bond.status ~= "active" then return false end
    if bond.mode ~= "item" then return true end
    return bond.worn and true or false
end


-- Why the master can't act on this bond right now, or nil when they can.
-- Accepting the collar accepts everything the master can order; only a
-- collar that's off, a slave who isn't in the group (or too many actions
-- at once) stops it. way: "out" when
-- the master's Collared sends it, "in" when the slave's gets it (each side
-- counts two actions a second).
function Bonds:Why(bond, way)
    if not self:Active(bond) then return "the collar is off" end
    if way == "out" and not ns.Net:InGroup(bond.partner) then return "they're not in your party or raid" end
    if way and not self:Allow(bond, way) then return "only two actions per second are allowed" end
    return nil
end

-- Slave: tells the master an order was refused, and why.
function Bonds:Refuse(bond, what, why)
    self:Send(bond, { op = "NO", what = what, why = why })
    self:Log(bond, "Refused " .. what .. ": " .. why)
end

function Bonds:Master(bond) return bond.role == "master" and ns:Me() or bond.partner end
function Bonds:Slave(bond) return bond.role == "slave" and ns:Me() or bond.partner end

-- Masters whose collars this character wears right now (for the beacon).
function Bonds:WornMasters()
    local out = {}
    for _, b in pairs(ns.db.bonds) do
        if b.role == "slave" and self:Active(b) then table.insert(out, b.partner) end
    end
    if not out[1] then return nil end
    return out
end

function Bonds:Log(bond, text)
    if not bond then return end
    bond.log = bond.log or {}
    table.insert(bond.log, { t = time(), s = text })
    local cap = tonumber(ns.db.options.logCap) or 5000
    while ns.len(bond.log) > cap do table.remove(bond.log, 1) end
    ns:Fire("LOG_CHANGED", bond.id)
end

function Bonds:Changed(bond)
    ns:Fire("BOND_CHANGED", bond and bond.id)
end

function Bonds:Addr(bond)
    local e = ns.Net:Seen(bond.partner)
    if e and e.addr then bond.partnerAddr = e.addr end
    return bond.partnerAddr
end

function Bonds:Send(bond, msg)
    msg.id = msg.id or bond.id
    local addr = self:Addr(bond)
    if addr then ns.Net:Whisper(addr, msg) end
end

-- A message handler for one bond: it runs only for messages from that bond's
-- partner (and, given a role, only on that side of the bond), as
-- fn(bond, msg, key, addr, how).
function Bonds:OnPartner(op, role, fn)
    ns.Net:On(op, function(msg, key, addr, how)
        local bond = self:Get(msg.id)
        if not bond or bond.partner ~= key or (role and bond.role ~= role) then return end
        fn(bond, msg, key, addr, how)
    end)
end

function Bonds:Title(bond, which) return (bond.titles and bond.titles[which]) or (which == "master" and "Master" or "Slave") end

function Bonds:Notice(text)
    ns:Print(text)
    if ns.HUD then ns.HUD:Notice(text) end
end

---------------------------------------------------------------------------
-- Offers (master)
---------------------------------------------------------------------------
local OFFER_REACH = 30     -- seconds for the slave's Collared to say the offer arrived
local OFFER_OPEN = 180     -- seconds the slave has to answer
local OFFER_LATE = 10      -- seconds past that before the master's side asks what became of it
local OFFER_ASK = 30       -- seconds it waits for that answer before giving the offer up
-- targets: { {key=, addr=}, ... }; settings from NewSettings (edited);
-- o.mutual: ask for their collar in return; o.re: this is the collar they
-- asked for along with that bond or offer (Mutual.lua)
function Bonds:Offer(targets, settings, o)
    o = o or {}
    local group = ns.NewID()
    local keys = {}
    for _, t in ipairs(targets) do table.insert(keys, t.key) end
    for _, t in ipairs(targets) do local t = t
        local bond = ns.Copy(settings)
        bond.id = ns.NewID() .. string.sub(t.key, 1, 2)
        bond.role = "master"
        bond.partner, bond.partnerAddr = t.key, t.addr
        bond.status = "offered"
        bond.group = group
        bond.created = time()
        bond.log = {}
        bond.askBack = o.mutual and true or nil
        ns.db.bonds[bond.id] = bond
        ns.Net:Whisper(t.addr, { op = "OF", id = bond.id, s = Shared(bond), others = keys,
            pr = ns.Tokens:MyPronouns(), guid = ns.UnitGUID("player"),
            mu = o.mutual and true or nil, re = o.re })
        -- the slave's Collared says when the offer arrives (OR), and answers
        -- or lets it lapse itself; this is only for an offer that never got there
        local id = bond.id
        ns:After(OFFER_REACH, function()
            local b = ns.db.bonds[id]
            if b and b.status == "offered" and not b.offerSeen then
                ns.db.bonds[id] = nil
                Bonds:Notice(ns.Tokens:Name(t.key) .. " never got your collar offer. They may be offline or not have Collared.")
                Bonds:Changed(nil)
            end
        end)
    end
    self:Changed(nil)
end

-- Master: takes an open offer back. The slave's popup closes; if they
-- accepted at that very moment, that collar comes off again.
function Bonds:CancelOffer(bond, why)
    if not bond or bond.role ~= "master" or bond.status ~= "offered" then return end
    ns.db.bonds[bond.id] = nil
    self:Send(bond, { op = "OC" })
    local name = ns.Tokens:Name(bond.partner)
    self:Notice(why == "no answer" and (name .. " never answered your collar offer.")
        or ("You took back your collar offer to " .. name .. "."))
    self:Changed(nil)
end

-- An offer that's still open after the slave's time ran out: their answer
-- got lost. Ask their Collared (a slave who accepted answers with the
-- collar's state, which settles it), then give it up.
ns:Every(5, function()
    if not ns.db then return end
    for _, b in ipairs(Bonds:Offers()) do
        if b.asked then
            if GetTime() - b.asked > OFFER_ASK then Bonds:CancelOffer(b, "no answer") end
        elseif time() - (b.created or 0) > OFFER_OPEN + OFFER_LATE then
            b.asked = GetTime()
            Bonds:Send(b, { op = "SY", rev = b.rev, role = b.role, status = b.status })
        end
    end
end)

function Bonds:IsBlocked(key)
    for _, b in ipairs(ns.db.options.block or {}) do if b == key then return true end end
    return false
end

-- pending offers for the slave: id -> { from, addr, s, others, pr, at }
Bonds.pending = {}

ns.Net:On("OF", function(msg, key, addr)
    if type(msg.s) ~= "table" or not msg.id then return end
    if Bonds:IsBlocked(key) then
        ns.Net:Whisper(addr, { op = "OD", id = msg.id, why = "blocked" })
        return
    end
    Bonds.pending[msg.id] = { id = msg.id, from = key, addr = addr, s = msg.s,
        others = CleanOthers(msg.others), pr = ns.Tokens.Clean(msg.pr), at = GetTime(), mu = msg.mu and true or nil }
    ns.Net:Whisper(addr, { op = "OR", id = msg.id })
    -- the collar I asked for in return: I've already said yes
    local asked = ns.Mutual:Asked(msg, key)
    if asked then
        asked.askBack = nil
        Bonds:AcceptOffer(msg.id)
        return
    end
    ns:After(OFFER_OPEN, function()
        if Bonds.pending[msg.id] then Bonds:DeclineOffer(msg.id, "no answer") end
    end)
    ns:Fire("OFFER_RECEIVED", msg.id)
end)

function Bonds:AcceptOffer(id)
    local o = self.pending[id]
    if not o then return end
    self.pending[id] = nil
    local bond = { id = id, role = "slave", partner = o.from, partnerAddr = o.addr, partnerPr = ns.Tokens.Clean(o.pr),
        status = "active", created = time(), log = {} }
    Apply(bond, o.s)
    ns.db.bonds[id] = bond
    if bond.mode == "item" and not (ns.Collar and ns.Collar:Available()) then
        bond.noTRP3 = true
    end
    ns.Net:Whisper(o.addr, { op = "OA", id = id, pr = ns.Tokens:MyPronouns(), trp3 = (ns.Collar and ns.Collar:Available()) or false,
        mu = o.mu })
    self:Log(bond, "You accepted the collar.")
    if ns.Collar then ns.Collar:OnAccepted(bond) end
    ns.Emotes:Send(bond, "accept")
    ns.Mutual:Formed(bond, true)
    self:Changed(bond)
    ns.Net:Beacon()
    if o.mu then ns.Mutual:GiveBack(o.from, o.addr, id) end
end

function Bonds:DeclineOffer(id, why)
    local o = self.pending[id]
    if not o then return end
    self.pending[id] = nil
    ns.Net:Whisper(o.addr, { op = "OD", id = id, why = why or "declined" })
    ns:Fire("OFFER_RECEIVED", nil)
end

-- Master: the slave has the collar. From their answer (OA), or, if that got
-- lost, from the first word their side of the bond sends (SY, ST).
local function Accepted(bond, msg, key)
    if bond.status ~= "offered" then return end
    bond.status = "active"
    bond.asked, bond.offerSeen = nil, nil
    bond.partnerPr = ns.Tokens.Clean(msg.pr) or bond.partnerPr
    bond.partnerTRP3 = msg.trp3
    Bonds:Log(bond, ns.Tokens:Name(key) .. " accepted your collar.")
    Bonds:Notice(ns.Tokens:Name(key) .. " accepted your collar.")
    if ns.Collar and msg.trp3 ~= nil then ns.Collar:OnPartnerAccepted(bond, msg.trp3) end
    ns.Mutual:Formed(bond)
    Bonds:Changed(bond)
end

ns.Net:On("OA", function(msg, key, addr)
    local bond = Bonds:Get(msg.id)
    if bond and bond.partner == key and bond.role == "master" then
        Accepted(bond, msg, key)
        if bond.askBack and not msg.mu then
            bond.askBack = nil
            Bonds:Notice(ns.Tokens:Name(key) .. "'s Collared is too old to give you a collar in return. Ask them to update, or to offer you one.")
        end
    elseif not bond and msg.id then
        ns.Net:Whisper(addr, { op = "UNK", id = msg.id })   -- too late: the offer's gone
    end
end)

-- Slave: the master took the offer back.
ns.Net:On("OC", function(msg, key)
    local o = msg.id and Bonds.pending[msg.id]
    if o and o.from == key then
        Bonds.pending[msg.id] = nil
        ns:Print(ns.Tokens:Name(key) .. " took back the collar offer.")
        ns:Fire("OFFER_RECEIVED", nil)
        return
    end
    -- it crossed with my accepting it
    local bond = Bonds:Get(msg.id)
    if not bond or bond.partner ~= key or bond.role ~= "slave" then return end
    ns.db.bonds[msg.id] = nil
    if ns.Leash then ns.Leash:Forget(msg.id) end
    Bonds:Notice(ns.Tokens:Name(key) .. " took back the collar offer.")
    Bonds:Changed(nil)
    ns.Net:Beacon()
end)

-- the slave's Collared has the offer (it answers, or lets it lapse, itself)
Bonds:OnPartner("OR", "master", function(bond) bond.offerSeen = true end)

Bonds:OnPartner("OD", "master", function(bond, msg, key, addr)
    if bond.status ~= "offered" then return end
    if msg.why == "lapsed" then
        if time() - (bond.created or 0) < 15 then return end   -- (it may still be on its way)
        ns.db.bonds[msg.id] = nil
        Bonds:Notice("Your collar offer to " .. ns.Tokens:Name(key) .. " was lost because one of you reloaded or disconnected. You'll need to offer it again.")
        Bonds:Changed(nil)
        return
    end
    ns.db.bonds[msg.id] = nil
    local why = (msg.why == "blocked" and " (blocked)") or (msg.why == "no answer" and " (no answer in time)")
        or (msg.why == "offline" and " (they went offline)") or ""
    Bonds:Notice(ns.Tokens:Name(key) .. " declined your collar" .. why .. ".")
    Bonds:Changed(nil)
end)

---------------------------------------------------------------------------
-- Settings (master) and their sync
---------------------------------------------------------------------------
-- changes: any of the shared keys. note: what to tell the slave (privately);
-- myNote: the master's own log line (defaults to note)
function Bonds:Update(bond, changes, note, myNote)
    if bond.role ~= "master" then return end
    for k, v in pairs(changes) do bond[k] = ns.Copy(v) end
    bond.rev = (bond.rev or 1) + 1
    self:Send(bond, { op = "SET", s = Shared(bond), note = note })
    if myNote or note then self:Log(bond, myNote or note) end
    self:Changed(bond)
end

Bonds:OnPartner("SET", "slave", function(bond, msg, key, addr)
    if type(msg.s) ~= "table" then return end
    local oldItem = ns.Serialize({ bond.mode, bond.item and bond.item.class or "" })
    Apply(bond, msg.s)
    if ns.Collar and oldItem ~= ns.Serialize({ bond.mode, bond.item and bond.item.class or "" }) then
        ns.Collar:Provide(bond)   -- a new collar item: get it and swap it in
        if bond.mode == "item" and not ns.Collar:Available() then
            Bonds:Send(bond, { op = "CW", why = "they don't have TRP3 Extended, so their collar works without an item" })
        end
    end
    if msg.note then
        Bonds:Log(bond, msg.note)
        Bonds:Notice(ns.Tokens:Name(key) .. ": " .. msg.note)
    end
    if ns.Collar then ns.Collar:Check() end
    Bonds:Changed(bond)
end)

local function HasTRP3() return ns.Collar and ns.Collar:Available() and true or false end

-- Partners check in with each other when they see each other's beacon.
ns:Listen("PLAYER_SEEN", function(key, e)
    for _, b in pairs(ns.db.bonds) do
        if b.partner == key then
            b.partnerAddr = e.addr or b.partnerAddr
            local pr = ns.Tokens.Clean(e.pr)
            if pr then b.partnerPr = pr end
            if not b.synced or GetTime() - b.synced > 120 then
                b.synced = GetTime()
                Bonds:Send(b, { op = "SY", rev = Rev(b), role = b.role, worn = b.role == "slave" and b.worn or nil, status = b.status,
                    trp3 = b.role == "slave" and HasTRP3() or nil, pc = ns.Orders:PaceNews(b),
                    em = ns.Emotes:Sum(b) })
            end
        end
    end
end)

ns.Net:On("SY", function(msg, key, addr)
    local bond = Bonds:Get(msg.id)
    if not bond or bond.partner ~= key then
        if msg.id and msg.status == "active" then ns.Net:Whisper(addr, { op = "UNK", id = msg.id })
        elseif msg.id and msg.status == "offered" and not bond and not Bonds.pending[msg.id] then
            -- an offer I no longer have (a /reload or a disconnect)
            ns.Net:Whisper(addr, { op = "OD", id = msg.id, why = "lapsed" })
        end
        return
    end
    bond.partnerAddr = addr
    bond.synced = GetTime()
    if bond.role == "master" then
        if msg.status == "active" then Accepted(bond, msg, key) end
        if msg.worn ~= nil then bond.worn = msg.worn and true or false end
        ns.Orders:HearPace(bond, msg.pc)
        if (msg.rev or 0) < (bond.rev or 1) then Bonds:Send(bond, { op = "SET", s = Shared(bond) }) end
        Bonds:Changed(bond)
    else
        Bonds:ReportWorn(bond)
    end
    ns.Emotes:Compare(bond, msg.em)
end)

Bonds:OnPartner("EM", nil, function(bond, msg, key) ns.Emotes:Hear(bond, msg, key) end)

Bonds:OnPartner("UNK", nil, function(bond, msg, key, addr)
    if bond.status ~= "active" then return end
    ns.db.bonds[msg.id] = nil
    Bonds:Notice(ns.Tokens:Name(key) .. " no longer has a bond with you, so it was removed here too.")
    Bonds:Changed(nil)
end)

-- Slave -> master: is the collar on?
function Bonds:ReportWorn(bond)
    self:Send(bond, { op = "ST", worn = bond.worn, trp3 = HasTRP3(), pc = ns.Orders:PaceNews(bond) })
end

Bonds:OnPartner("ST", "master", function(bond, msg, key, addr)
    Accepted(bond, msg, key)
    local was = bond.worn
    bond.worn = msg.worn and true or false
    if was ~= bond.worn then
        Bonds:Log(bond, ns.Tokens:Name(key) .. (bond.worn and " put the collar on." or " took the collar off."))
    end
    ns.Orders:HearPace(bond, msg.pc)
    Bonds:Changed(bond)
end)

---------------------------------------------------------------------------
-- Ending a bond
---------------------------------------------------------------------------
-- pair: the id of the other half of a mutual bond that's ending with it
function Bonds:End(bond, silent, pair)
    if not bond then return end
    if not silent then
        ns.Emotes:Send(bond, bond.role == "slave" and "release" or "unbond")
    end
    self:Send(bond, { op = "REL", pair = pair })
    ns.db.bonds[bond.id] = nil
    if ns.Leash then ns.Leash:Forget(bond.id) end
    self:Changed(nil)
    ns.Net:Beacon()
end

Bonds:OnPartner("REL", nil, function(bond, msg, key, addr)
    local other = ns.Mutual:Pair(bond)
    ns.db.bonds[msg.id] = nil
    if ns.Leash then ns.Leash:Forget(msg.id) end
    if other and msg.pair == other.id then
        ns.db.bonds[other.id] = nil
        if ns.Leash then ns.Leash:Forget(other.id) end
        Bonds:Notice(ns.Mutual:Text("mutualover", key))
        Bonds:Changed(nil)
        ns.Net:Beacon()
        return
    end
    if bond.role == "master" then
        Bonds:Notice(ns.Tokens:Name(key) .. " removed your collar.")
    else
        Bonds:Notice(ns.Tokens:Name(key) .. " ended your bond and took back the collar.")
    end
    if other then Bonds:Notice(ns.Mutual:Text("mutualhalf", key)) end
    Bonds:Changed(nil)
    ns.Net:Beacon()
end)

---------------------------------------------------------------------------
-- Coming and going: partners (and anyone with an open offer) are told when
-- this character logs out (BYE), and when it's back or stays after all
-- (HI), instead of waiting for silence. Silence still counts after a
-- disconnect, when nothing can be sent.
---------------------------------------------------------------------------
-- Sends a message to every partner and anyone with an open offer.
function Bonds:Tell(msg)
    if not ns.db then return end
    local to = {}
    for _, b in pairs(ns.db.bonds) do if b.partnerAddr then to[b.partnerAddr] = true end end
    for _, o in pairs(self.pending) do to[o.addr] = true end
    for addr in pairs(to) do ns.Net:Whisper(addr, ns.Copy(msg)) end
end

-- A logout that doesn't happen (moving cancels it on 1.12 without
-- CancelLogout; Forever won't log out in combat) would leave Collared
-- silent: still here well after a logout takes, it says hello again.
local LOGOUT_TAKES = 30
function Bonds:Announce(op)
    self.leaving = op == "BYE"
    self:Tell({ op = op })
    if self.leaving then
        local at = GetTime()
        self.leavingAt = at
        ns:After(LOGOUT_TAKES, function()
            if Bonds.leaving and Bonds.leavingAt == at then Bonds:Announce("HI"); ns.Net:Beacon() end
        end)
    end
end

-- My pronouns changed (Options): partners hear the new ones (once the
-- typing stops), and so does everyone else through the beacon.
local pronounsDue
function Bonds:PronounsChanged()
    if pronounsDue then return end
    pronounsDue = true
    ns:After(1.5, function()
        pronounsDue = nil
        Bonds:Tell({ op = "PR", pr = ns.Tokens:MyPronouns() })
        ns.Net:Beacon()
    end)
end

ns.Net:On("PR", function(msg, key)
    local pr = ns.Tokens.Clean(msg.pr)
    if not pr then return end
    local e = ns.Net:Seen(key)
    if e then e.pr = pr end
    for _, b in pairs(ns.db.bonds) do if b.partner == key then b.partnerPr = pr end end
    Bonds:Changed(nil)
end)
for _, fn in ipairs({ "Logout", "Quit", "ForceQuit" }) do
    ns.HookGlobal(fn, function() Bonds:Announce("BYE") end)
end
ns:On("LOGOUT_CANCEL", function() Bonds:Announce("HI") end)
ns.HookGlobal("CancelLogout", function() Bonds:Announce("HI") end)   -- 1.12 has no LOGOUT_CANCEL
ns:Listen("LOGIN", function() ns:After(6, function() Bonds:Announce("HI") end) end)
ns:Listen("SUSPEND_CHANGED", function(why) if not why then ns:After(3, function() Bonds:Announce("HI") end) end end)

ns.Net:On("BYE", function(msg, key)
    local e = ns.Net:Seen(key)
    if e then e.seen = 0 end
    for id, o in pairs(Bonds.pending) do
        if o.from == key then Bonds.pending[id] = nil; ns:Fire("OFFER_RECEIVED", nil) end
    end
    for id, b in pairs(ns.db.bonds) do
        if b.partner == key then
            if b.status == "offered" then
                ns.db.bonds[id] = nil
                Bonds:Notice(ns.Tokens:Name(key) .. " went offline before answering your collar offer.")
            elseif ns.Leash then
                ns.Leash.pos[id] = nil
            end
        end
    end
    Bonds:Changed(nil)
end)

ns.Net:On("HI", function(msg, key, addr)
    local e = ns.Net.dir[key] or {}
    ns.Net.dir[key] = e
    e.addr, e.seen = addr, GetTime()
    for _, b in pairs(ns.db.bonds) do if b.partner == key then b.synced = nil end end
    ns:Fire("PLAYER_SEEN", key, e, "WHISPER")
    Bonds:Changed(nil)
end)

-- Out of the group is out of reach: open offers between us end, and a bond
-- waits, to be compared again when they're back.
ns:Listen("PLAYER_LEFT", function(key)
    for id, o in pairs(Bonds.pending) do
        if o.from == key then Bonds.pending[id] = nil; ns:Fire("OFFER_RECEIVED", nil) end
    end
    for id, b in pairs(ns.db.bonds) do
        if b.partner == key then
            b.synced = nil
            if ns.Leash then ns.Leash.pos[id] = nil end
            if b.status == "offered" then
                ns.db.bonds[id] = nil
                Bonds:Notice(ns.Tokens:Name(key) .. " left your group before answering your collar offer.")
            end
        end
    end
    Bonds:Changed(nil)
end)

---------------------------------------------------------------------------
-- Titles shown in lists
---------------------------------------------------------------------------
-- For bond lists: what the partner is to you ("your Pet").
function Bonds:TitleLine(bond)
    return "your " .. self:Title(bond, bond.role == "master" and "slave" or "master")
end

---------------------------------------------------------------------------
-- Versions: tell both people when one of them runs an older Collared
---------------------------------------------------------------------------
Bonds.peerVersion = {}
local warned = {}

function Bonds.CompareVersions(a, b)
    local function parts(v)
        local t = {}
        for n in ns.gmatch(tostring(v or ""), "%d+") do t[ns.len(t) + 1] = tonumber(n) end
        return t
    end
    local x, y = parts(a), parts(b)
    for i = 1, math.max(ns.len(x), ns.len(y)) do
        local p, q = x[i] or 0, y[i] or 0
        if p ~= q then return p < q and -1 or 1 end
    end
    return 0
end

local function Involved(key)
    if Bonds.pending then
        for _, o in pairs(Bonds.pending) do if o.from == key then return true end end
    end
    for _, b in pairs(ns.db and ns.db.bonds or {}) do if b.partner == key then return true end end
    return false
end

ns:Listen("PEER_VERSION", function(key, version)
    Bonds.peerVersion[key] = version
    if not Involved(key) or warned[key .. "@" .. version] then return end
    local c = Bonds.CompareVersions(version, ns.VERSION)
    if c == 0 then return end
    warned[key .. "@" .. version] = true
    local name = ns.Tokens:Name(key)
    if c < 0 then
        Bonds:Notice(name .. " has Collared " .. version .. " and you have " .. ns.VERSION ..
            ". Some things won't work between you until they update.")
    else
        Bonds:Notice(name .. " has Collared " .. version .. ", which is newer than yours (" .. ns.VERSION .. "). You should update.")
    end
    Bonds:Changed(nil)
end)

-- Why this partner can't have something their Collared is too old for, or nil.
function Bonds:TooOld(key, since)
    local v = self.peerVersion[key]
    if not v or self.CompareVersions(v, since) >= 0 then return nil end
    return ns.Tokens:Name(key) .. " has Collared " .. v .. ", and this needs " .. since .. " or later"
end

-- "old Collared" for the main window, or nil
function Bonds:OldVersionNote(key)
    local v = self.peerVersion[key]
    if v and self.CompareVersions(v, ns.VERSION) < 0 then return "Collared " .. v .. " (old)" end
    return nil
end

---------------------------------------------------------------------------
-- At most two actions a second per master (commands, forced emotes, tugs,
-- inspects, takes, strips): checked when sending, and again by the slave's Collared.
---------------------------------------------------------------------------
local RATE, BURST = 2, 2
local buckets = {}
function Bonds:Allow(bond, way)
    local k = bond.id .. (way or "in")
    local b = buckets[k]
    local now = GetTime()
    if not b then b = { left = BURST, at = now }; buckets[k] = b end
    b.left = math.min(BURST, b.left + (now - b.at) * RATE)
    b.at = now
    if b.left < 1 then return false end
    b.left = b.left - 1
    return true
end
