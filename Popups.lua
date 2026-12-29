-- Collared: messages that pop up on the slave's screen, in the master's own
-- words, like the one for a leash tug.
--   Popups:Send(bond, text, obey)   obey: ask for the Obey press
--   Popups:Slash(text, obey)        /cpop and /cnote
--   master -> slave  PUP { n, text, show, hint, label, wait }
--                        (hint, label and wait only with the Obey prompt)
--   slave -> master  PUR { n, ok }        they pressed Obey
--                        { n, why }       they didn't (it took too long...)
--   master -> slave  PUQ { n }            what became of it? (the answer didn't come)
-- The master's Collared fills in the tokens and the words, so nothing here
-- is kept on the bond. Names travel as @[markers] (Tokens.lua).

local ns = Collared
local Popups = {}
ns.Popups = Popups

Popups.SINCE = "0.8.3"   -- older versions don't know PUP
Popups.TEXT_MAX = 255
Popups.NAME_LEN = 40     -- a saved message's name

---------------------------------------------------------------------------
-- The master's settings (the Message window), sent with each message
---------------------------------------------------------------------------
Popups.CFG = {
    show = 6,        -- seconds it stays on their screen
    wait = 60,       -- seconds they have to press Obey
}
Popups.LIMITS = { show = { 1, 60 }, wait = { 5, 600 } }

function Popups.CleanCfg(t)
    t = type(t) == "table" and t or {}
    local out = {}
    for k, def in pairs(Popups.CFG) do
        local l = Popups.LIMITS[k]
        out[k] = math.max(l[1], math.min(l[2], tonumber(t[k]) or def))
    end
    return out
end

---------------------------------------------------------------------------
-- Words: the master's (Options > Words), each a token too
---------------------------------------------------------------------------
Popups.NAMES = {
    popup = "Message",
    popuphint = "Press Obey to obey {master}.",
    popuplabel = "Obey {master}: \"{popuptext}\"",
    popupobeyed = "{slave} obeyed your message: \"{popuptext}\"",
    popupignored = "{slave} ignored your message: \"{popuptext}\"",
    popupnoanswer = "{slave} didn't answer your message: \"{popuptext}\"",
}
Popups.NAME_ROWS = {
    { "Message button", "popup", g = "words" },
    { "Slave: second line of a message that asks for Obey", "popuphint", wide = true, g = "words" },
    { "Slave: message under the Obey button", "popuplabel", wide = true, g = "words" },
    { "Master: message obeyed", "popupobeyed", wide = true, g = "words" },
    { "Master: message ignored", "popupignored", wide = true, g = "words" },
    { "Master: no answer (offline, reloading, or Collared is off there)", "popupnoanswer", wide = true, g = "words" },
}
Popups.NAME_MAX = 160
Popups.TOKEN = { popuptext = true }
for k in pairs(Popups.NAMES) do Popups.TOKEN[k] = true end

ns.GameKit.Mixin(Popups, { opt = "popups", field = "popnames", prefix = "PU_", word = "popup" })
-- (my own words: the slave's side gets its texts ready made)
local NamesOf = Popups.Names
function Popups:Names() return NamesOf(self, nil) end

function Popups:Tokens(bond, ctx)
    local n = self:Names()
    for k in pairs(self.NAMES) do if ctx[k] == nil then ctx[k] = n[k] end end
end

function Popups:NamesChanged() ns:Fire("BOND_CHANGED") end

---------------------------------------------------------------------------
-- Saved messages: { name, text, obey }, in the order they were saved
---------------------------------------------------------------------------
-- Cut to this many bytes, but never in the middle of a letter (UTF-8: every
-- byte of a letter after its first is 128 to 191).
local function Cut(text, max)
    if string.len(text) <= max then return text, false end
    while max > 0 do
        local after = string.byte(text, max + 1)
        if after < 128 or after > 191 then break end
        max = max - 1
    end
    return string.sub(text, 1, max), true
end
local function Line(text) return ns.Trim((string.gsub(tostring(text or ""), "[|\r\n]+", " "))) end

function Popups:Saved() return ns.db.options.popups.saved end

function Popups:Find(name)
    name = string.lower(Line(name))
    for i, m in ipairs(self:Saved()) do
        if string.lower(m.name) == name then return m, i end
    end
end

-- Saves a message; one with that name already is replaced. With no name it
-- goes by the start of its text.
function Popups:Save(name, text, obey)
    text = Cut(Line(text), self.TEXT_MAX)
    if text == "" then return false, "the message is empty" end
    name = Line(name)
    if name == "" then name = text end
    name = ns.Trim((Cut(name, self.NAME_LEN)))
    local m = self:Find(name)
    if not m then
        m = {}
        table.insert(self:Saved(), m)
    end
    m.name, m.text, m.obey = name, text, obey and true or false
    return true
end

function Popups:Delete(m)
    for i, s in ipairs(self:Saved()) do
        if s == m then table.remove(self:Saved(), i) return end
    end
end

---------------------------------------------------------------------------
-- The master's side
---------------------------------------------------------------------------
-- bond.waiting = { [n] = { text, till } }: messages the slave hasn't answered
-- (saved, so a /reload doesn't lose the answer).
local GRACE = 15        -- seconds past their time before the slave's Collared is asked
local ASK = 10          -- seconds it has to answer that

function Popups:Fill(bond, text, extra)
    return self.Cap(ns.Tokens:Render(text, ns.Tokens:Context(bond, extra)))
end

-- word: "popupobeyed", "popupignored" or "popupnoanswer"
local function Outcome(bond, n, word, why)
    local w = bond.waiting and bond.waiting[n]
    if not w then return end
    bond.waiting[n] = nil
    local ok = word == "popupobeyed"
    local said = ns.Tokens:Names(Popups:Fill(bond, Popups:Names()[word], { popuptext = w.text }))
    ns.Bonds:Log(bond, said .. (why and (" (" .. why .. ")") or ""))
    ns.Bonds:Notice(said)
    if ok and ns.Rules:On(bond) then
        ns.Rules:Adjust(bond, ns.Rules:Cfg(bond).obey, "obeyed: " .. string.lower(Popups:Names().popup))
    end
    ns.Bonds:Changed(bond)
end

function Popups:Send(bond, text, obey)
    text = Cut(Line(text), self.TEXT_MAX)
    if text == "" then return false, "the message is empty" end
    if ns.suspended then return false, "Collared is off in this " .. ns.suspended end
    local old = ns.Bonds:TooOld(bond.partner, self.SINCE)
    if old then return false, old end
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    local cfg = self.CleanCfg(ns.db.options.popups.cfg)
    local words = self:Names()
    text = self:Fill(bond, text)
    local msg = { op = "PUP", n = ns.NewID(), text = text, show = cfg.show }
    if obey then
        local extra = { popuptext = text }
        msg.hint, msg.label, msg.wait = self:Fill(bond, words.popuphint, extra), self:Fill(bond, words.popuplabel, extra), cfg.wait
        bond.waiting = bond.waiting or {}
        bond.waiting[msg.n] = { text = text, till = time() + cfg.wait + GRACE }
    end
    ns.Bonds:Send(bond, msg)
    ns.Bonds:Log(bond, words.popup .. ": \"" .. ns.Tokens:Names(text) .. "\"")
    return true
end

ns.Bonds:OnPartner("PUR", "master", function(bond, msg)
    Outcome(bond, tostring(msg.n), msg.ok and "popupobeyed" or "popupignored", msg.why and tostring(msg.why) or nil)
end)

-- An answer can come while I'm reloading or Collared is off here. Once I'm
-- back, and when a message's time is up, the slave's Collared is asked.
local asked = {}        -- [n] = when, for messages whose time is up
local backAt            -- when to ask about everything, after being away
local BACK = 8          -- (the group has settled by then)
ns:Listen("LOGIN", function() backAt = GetTime() + BACK end)
ns:Listen("SUSPEND_CHANGED", function(why) if not why then backAt = GetTime() + BACK end end)
ns:Every(2, function()
    if not ns.db or (backAt and GetTime() < backAt) then return end
    local back = backAt
    backAt = nil
    for _, b in ipairs(ns.Bonds:List("master")) do
        local done = {}
        for n, w in pairs(b.waiting or {}) do
            local late = time() > w.till
            if late and (asked[n] and GetTime() - asked[n] > ASK or not ns.Net:InGroup(b.partner)) then
                table.insert(done, n)
            elseif back or (late and not asked[n]) then
                if late then asked[n] = GetTime() end
                ns.Bonds:Send(b, { op = "PUQ", n = n })
            end
        end
        for _, n in ipairs(done) do asked[n] = nil; Outcome(b, n, "popupnoanswer") end
    end
end)
-- (refused: Control.lua's handler has told the master why)
ns.Bonds:OnPartner("NO", "master", function(bond, msg)
    if msg.what == "message" and msg.n and bond.waiting then bond.waiting[tostring(msg.n)] = nil end
end)

---------------------------------------------------------------------------
-- The slave's side
---------------------------------------------------------------------------
local LABEL_MAX = 90    -- what fits under the Obey button
local answers = {}      -- [n] = what I told the master (PUR), in case it got lost

local function Tell(bond, n, ok, why)
    answers[tostring(n)] = { ok = ok, why = why }
    ns.Bonds:Send(bond, { op = "PUR", n = n, ok = ok, why = why })
end
ns.Bonds:OnPartner("PUQ", "slave", function(bond, msg)
    local a = answers[tostring(msg.n)]
    if a then Tell(bond, msg.n, a.ok, a.why) end
end)

local function Show(text) return ns.Tokens:Names((string.gsub(text, "|", ""))) end

local function Short(text)
    local short, cut = Cut(text, LABEL_MAX)
    return short .. (cut and "..." or "")
end

ns.Bonds:OnPartner("PUP", "slave", function(bond, msg, key)
    if type(msg.text) ~= "string" then return end
    local why = ns.Bonds:Why(bond, "in")
    if why then
        ns.Bonds:Send(bond, { op = "NO", what = "message", why = why, n = msg.n })
        ns.Bonds:Log(bond, "Refused message: " .. why)
        return
    end
    local cfg = Popups.CleanCfg(msg)
    local text = Show(msg.text)
    local from = ns.Tokens:Name(key) .. ": \"" .. text .. "\""
    ns.Bonds:Log(bond, from)
    ns:Print(from)
    local asks = type(msg.label) == "string"
    ns.HUD:Banner(text, type(msg.hint) == "string" and Show(msg.hint) or "", cfg.show)
    ns.HUD:Flash()
    if not asks then return end
    -- first in line, so the press answers the message on screen
    ns.Obey:Push({ kind = "popup", bond = bond, label = Short(Show(msg.label)), expires = GetTime() + cfg.wait,
        run = function()
            ns.HUD:HideBanner(text)
            if not ns.Bonds:Get(bond.id) then return end
            Tell(bond, msg.n, true)
            ns.Bonds:Log(bond, "You obeyed: \"" .. text .. "\"")
        end,
        onDrop = function(reason)
            Tell(bond, msg.n, nil, reason)
            ns.Bonds:Log(bond, "You didn't obey: \"" .. text .. "\" (" .. reason .. ")")
        end }, true)
end)

---------------------------------------------------------------------------
-- /cpop and /cnote, for macros
---------------------------------------------------------------------------
-- Who gets it: the slave I'm targeting, or else the one on my control bar.
function Popups:Target()
    local target = ns.Net:KeyForUnit("target") or ns.UnitFullName("target")
    if target then
        for _, b in ipairs(ns.Bonds:List("master")) do
            if b.status == "active" and ns.SameName(b.partner, target) then return b end
        end
    end
    return ns.ControlBar:Selected()
end

-- text: a message, or the name of a saved one. /cpop asks for Obey, unless
-- the saved message was saved without it; /cnote never does.
function Popups:Slash(text, obey)
    text = Line(text)
    if text == "" then
        ns:Print("Type /cpop and a message, or the name of a saved message, to show it on your slave's screen. For example: /cpop Kneel, {slave}. " ..
            "/cnote does the same without asking them to press Obey.")
        return false
    end
    local bond = self:Target()
    if not bond then ns:Print("You have no slave to send a message to.") return false end
    local saved = self:Find(text)
    if saved then text, obey = saved.text, obey and saved.obey end
    return ns.MasterActions.Try(self:Send(bond, text, obey))
end

SLASH_COLLAREDPOPUP1 = "/cpop"
SlashCmdList["COLLAREDPOPUP"] = function(msg) Popups:Slash(msg, true) end
SLASH_COLLAREDNOTE1 = "/cnote"
SlashCmdList["COLLAREDNOTE"] = function(msg) Popups:Slash(msg, false) end

ns:Listen("DB_READY", function()
    local o = ns.db.options
    o.popups = o.popups or {}
    o.popups.names = o.popups.names or {}
    o.popups.saved = o.popups.saved or {}
    o.popups.cfg = Popups.CleanCfg(o.popups.cfg)
end)
