-- Collared: mutual bonds. Two players who wear each other's collars.
--
-- A mutual bond is two ordinary bonds between the same two players, one each
-- way, each with its own settings. Nothing marks them: a pair is found by
-- looking (Mutual:Pair), so two people who collared each other one at a time
-- have one too, whatever version made their bonds.
--
-- Making one in a single step:
--   master -> slave  OF { ..., mu = true }   a collar, and I'll wear yours
--   slave -> master  OA { ..., mu = true }   accepted; mine comes next
--   slave -> master  OF { ..., re = id }     the collar asked for along with
--                                            offer id: put on without asking
-- From a bond that goes one way:
--   master -> slave  MQ {}                   offer me yours too?
--   slave -> master  OF { ..., re = id } or  MD {} (no)
-- Either of them can change the settings of both collars. The master's copy is
-- the one that counts, so a change to the collar I wear goes through them:
--   slave -> master  BE { n, s = changes }   change these settings
--   master -> slave  SET (Bonds.lua), then BK { n, why }  done, or why not
-- bond.askBack (on the master's side) is set while the master is waiting
-- for a collar in return: only then is an offer with re put on unasked.

local ns = Collared
local Mutual = {}
ns.Mutual = Mutual

Mutual.SINCE = "0.8.2"   -- older versions don't know mu, re and MQ
Mutual.EDIT_SINCE = "0.8.7"   -- or BE

---------------------------------------------------------------------------
-- Words: my own (Options > Words), each a token too. Each player sees their
-- own words for it: nobody is the only master here.
---------------------------------------------------------------------------
Mutual.NAMES = {
    mutual = "mutual bond", mutuals = "mutual bonds",
    mutualgiven = "The collar you gave", mutualworn = "The collar you wear",
    mutualmake = "Make mutual",
    mutualoffer = "Offer a {mutual}",
    mutualofferhint = "They put their collar on you at the same time. Either of you can change the settings of both collars.",
    mutualoffered = "A {mutual} is offered",
    mutualaccept = "Accepting also puts your collar on {master}, so you can do all of this to {masterhim} too.",
    mutualask = "{other} asks to wear your collar too, which makes this a {mutual}. Give {otherhim} your collar?",
    mutualasked = "You asked {other} for {otherhis} collar.",
    mutualno = "{other} doesn't want a {mutual} right now.",
    mutualstart = "You and {other} now have a {mutual}.",
    mutualhalf = "Your {mutual} with {other} is over, but the other collar stays on.",
    mutualover = "Your {mutual} with {other} is over. Both collars are off.",
    mutualendgiven = "Take back only the collar you gave",
    mutualendworn = "Take off only the collar you wear",
    mutualendboth = "End the {mutual} (both collars)",
}
Mutual.NAME_ROWS = {
    { "Name of the relationship", "mutual", "mutuals", g = "words", sub = { "one", "several" } },
    { "Which collar is shown", "mutualgiven", "mutualworn", g = "words" },
    { "Button on a one-way bond", "mutualmake", g = "words" },
    { "Offer form: checkbox", "mutualoffer", wide = true, g = "words" },
    { "Offer form: line under the checkbox", "mutualofferhint", wide = true, g = "words" },
    { "Offer received: title", "mutualoffered", wide = true, g = "words" },
    { "Offer received: what accepting does", "mutualaccept", wide = true, g = "words" },
    { "Question when your master asks for your collar", "mutualask", wide = true, g = "words" },
    { "You asked for their collar", "mutualasked", wide = true, g = "words" },
    { "They said no", "mutualno", wide = true, g = "words" },
    { "Mutual bond made", "mutualstart", wide = true, g = "words" },
    { "One side ended", "mutualhalf", wide = true, g = "words" },
    { "Both sides ended", "mutualover", wide = true, g = "words" },
    { "Ending menu: the collar you gave", "mutualendgiven", wide = true, g = "words" },
    { "Ending menu: the collar you wear", "mutualendworn", wide = true, g = "words" },
    { "Ending menu: both", "mutualendboth", wide = true, g = "words" },
}
Mutual.NAME_MAX = 160
Mutual.TOKEN = {}
for k in pairs(Mutual.NAMES) do Mutual.TOKEN[k] = true end

ns.GameKit.Mixin(Mutual, { opt = "mutual", field = "munames", inner = { "mutual", "mutuals" }, prefix = "MU_", word = "mutual" })
local NamesOf = Mutual.Names
function Mutual:Names() return NamesOf(self, nil) end

function Mutual:Tokens(bond, ctx)
    local n = self:Names()
    for k in pairs(self.NAMES) do if ctx[k] == nil then ctx[k] = n[k] end end
end

-- One of the texts about this partner ({other}).
function Mutual:Text(key, partner)
    local pr = ns.Tokens:PronounsOf(partner)
    local ctx = ns.Tokens:Context(nil, { other = partner, otherPr = pr, slave = partner, slavePr = pr })
    return self.Cap(ns.Tokens:Names(ns.Tokens:Render(self:Names()[key], ctx)))
end

-- What accepting a mutual offer from this player does.
function Mutual:Offered(from, pr)
    local ctx = ns.Tokens:Context(nil, { master = from, masterPr = pr, slave = ns:Me(), slavePr = ns.Tokens:MyPronouns() })
    return self.Cap(ns.Tokens:Names(ns.Tokens:Render(self:Names().mutualaccept, ctx)))
end

---------------------------------------------------------------------------
-- Finding pairs
---------------------------------------------------------------------------
-- My oldest bond with this player where I'm this role. anyStatus: an offer
-- still open counts.
function Mutual:With(key, role, anyStatus)
    local best
    for _, b in pairs(ns.db.bonds) do
        if b.partner == key and b.role == role and (anyStatus or b.status == "active")
            and (not best or (b.created or 0) < (best.created or 0)
                or ((b.created or 0) == (best.created or 0) and b.id < best.id)) then best = b end
    end
    return best
end

-- The other half of a mutual bond, or nil. (Of several collars one way,
-- the oldest is the one that pairs.)
function Mutual:Pair(bond)
    if not bond or bond.status ~= "active" then return nil end
    if self:With(bond.partner, bond.role) ~= bond then return nil end
    return self:With(bond.partner, bond.role == "master" and "slave" or "master")
end

-- The half where I'm the master, for a bond that has a pair; else the bond.
function Mutual:Main(bond)
    if bond and bond.role == "slave" then return self:Pair(bond) or bond end
    return bond
end

-- Every mutual bond, as the half where I'm the master.
function Mutual:List()
    local out = {}
    for _, b in ipairs(ns.Bonds:List("master")) do
        if self:Pair(b) then table.insert(out, b) end
    end
    return out
end

-- My bonds of one role that aren't half of a mutual bond.
function Mutual:OneWay(role)
    local out = {}
    for _, b in ipairs(ns.Bonds:List(role)) do
        if not self:Pair(b) then table.insert(out, b) end
    end
    return out
end

---------------------------------------------------------------------------
-- Making one
---------------------------------------------------------------------------
-- (Bonds.lua: a bond of mine just became active.) mine: I put the last
-- collar on, so the emote is mine to send.
function Mutual:Formed(bond, mine)
    if not self:Pair(bond) then return end
    ns.Bonds:Notice(self:Text("mutualstart", bond.partner))
    if mine then ns.Emotes:Send(bond, "mutual") end
end

-- Offers my collar to someone who asked for it along with bond (or offer) id.
function Mutual:GiveBack(key, addr, id)
    if self:With(key, "master", true) then return end   -- they have it, or an offer of it
    ns.Bonds:Offer({ { key = key, addr = addr } }, ns.Bonds:NewSettings(), { re = id })
end

-- Is this offer the collar I asked for?
function Mutual:Asked(msg, key)
    local b = type(msg.re) == "string" and ns.Bonds:Get(msg.re)
    return b and b.role == "master" and b.partner == key and b.askBack and b or nil
end

-- Master of a one-way bond: asks the slave for their collar.
function Mutual:Ask(bond)
    if bond.role ~= "master" or bond.status ~= "active" or self:Pair(bond) then return true end
    local name = ns.Tokens:Name(bond.partner)
    if not (ns.Net:InGroup(bond.partner) and ns.Net:Online(bond.partner)) then return false, name .. " isn't online in your party or raid" end
    local old = ns.Bonds:TooOld(bond.partner, self.SINCE)
    if old then return false, old end
    bond.askBack = true
    ns.Bonds:Send(bond, { op = "MQ" })
    ns.Bonds:Notice(self:Text("mutualasked", bond.partner))
    return true
end

-- Makes a one-way bond mutual: a master asks for their slave's collar, a
-- slave offers their own.
function Mutual:Make(bond)
    if bond.role == "master" then return self:Ask(bond) end
    ns.OfferComposer:Open(bond.partner)
    return true
end

-- (Forever calls these with the dialog first; 1.12 with the data first)
local function Data(a, b)
    return (type(b) == "table" and b.yes and b) or (type(a) == "table" and a.yes and a) or nil
end
StaticPopupDialogs["COLLARED_MUTUAL"] = {
    text = "%s", button1 = YES or "Yes", button2 = NO or "No",
    OnAccept = function(a, b) local d = Data(a, b); if d then d.yes() end end,
    OnCancel = function(a, b) local d = Data(a, b); if d then d.no() end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}

-- Masters asking for my collar, one question at a time: the game answers a
-- question with "no" when the same one is shown again.
local asks = {}   -- { id = bond id, key, addr }
local function ShowAsk()
    if StaticPopup_Visible("COLLARED_MUTUAL") then return end
    -- (the bond has ended, or is mutual already)
    while asks[1] and (not ns.Bonds:Get(asks[1].id) or Mutual:Pair(ns.Bonds:Get(asks[1].id))) do table.remove(asks, 1) end
    local ask = asks[1]
    if not ask then return end
    local function Answer(fn)
        return function()
            for i, a in ipairs(asks) do if a == ask then table.remove(asks, i) break end end
            local bond = ns.Bonds:Get(ask.id)
            if bond then fn(bond) end
            ns:After(0.5, ShowAsk)   -- (once this one has closed)
        end
    end
    StaticPopup_Show("COLLARED_MUTUAL", Mutual:Text("mutualask", ask.key), nil, {
        yes = Answer(function() Mutual:GiveBack(ask.key, ask.addr, ask.id) end),
        no = Answer(function(bond) ns.Bonds:Send(bond, { op = "MD" }) end),
    })
end
ns:Listen("SUSPEND_CHANGED", function(why) if not why then ns:After(1, ShowAsk) end end)

ns.Bonds:OnPartner("MQ", "slave", function(bond, msg, key, addr)
    if Mutual:Pair(bond) then return end
    local known = false
    for _, a in ipairs(asks) do if a.id == bond.id then known = true end end
    if not known then table.insert(asks, { id = bond.id, key = key, addr = addr }) end
    ShowAsk()
end)

ns.Bonds:OnPartner("MD", "master", function(bond, msg, key)
    if not bond.askBack then return end
    bond.askBack = nil
    ns.Bonds:Notice(Mutual:Text("mutualno", key))
end)

---------------------------------------------------------------------------
-- Changing the collar I wear
---------------------------------------------------------------------------
-- What its wearer can change: all that Bond settings shows.
Mutual.EDITABLE = { "titles", "mode", "item", "wornRule", "tag", "color", "style", "leash", "gag",
    "scripts", "commands", "ambient", "rules" }
local EDIT_WAIT = 45   -- seconds for an answer (long scripts take a while to send)
local edits = {}       -- [n] = { id = bond id, done = fn(ok, why) }

-- Why I can't change this collar right now, or nil when I can.
function Mutual:WhyNotEdit(bond)
    local name = ns.Tokens:Name(bond.partner)
    if not self:Pair(bond) then return "you don't have a " .. self:Names().mutual .. " with " .. name end
    if not (ns.Net:InGroup(bond.partner) and ns.Net:Online(bond.partner)) then return name .. " isn't online in your party or raid" end
    return ns.Bonds:TooOld(bond.partner, self.EDIT_SINCE)
end

-- Sends changes to the settings of the collar I wear. done(ok, why) is called
-- once they're saved on both sides, or weren't.
function Mutual:EditWorn(bond, changes, done)
    local why = self:WhyNotEdit(bond)
    if why then return done(false, why) end
    local n = ns.NewID()
    edits[n] = { id = bond.id, done = done }
    ns.Bonds:Send(bond, { op = "BE", n = n, s = changes })
    ns:After(EDIT_WAIT, function()
        if not edits[n] then return end
        edits[n] = nil
        done(false, ns.Tokens:Name(bond.partner) .. "'s Collared didn't answer")
    end)
end

ns.Bonds:OnPartner("BE", "master", function(bond, msg, key)
    if not Mutual:Pair(bond) then
        ns.Bonds:Send(bond, { op = "BK", n = msg.n, why = "your bond isn't mutual" })
        return
    end
    local clean = ns.Bonds.CleanSettings(msg.s) or {}
    local changes = {}
    for _, k in ipairs(Mutual.EDITABLE) do
        if type(msg.s) == "table" and msg.s[k] ~= nil then changes[k] = clean[k] end
    end
    -- clipping the leash and fitting the gag are orders, not settings
    for _, k in ipairs({ "leash", "gag" }) do
        if changes[k] then changes[k].on = bond[k] and bond[k].on or false end
    end
    if next(changes) then
        local text = ns.Tokens:Name(key) .. " changed the settings of the collar you gave them."
        ns.Bonds:Update(bond, changes, nil, text)
        ns.Bonds:Notice(text)
    end
    ns.Bonds:Send(bond, { op = "BK", n = msg.n })
end)

ns.Bonds:OnPartner("BK", "slave", function(bond, msg)
    local e = msg.n and edits[msg.n]
    if not e or e.id ~= bond.id then return end
    edits[msg.n] = nil
    if not msg.why then ns.Bonds:Log(bond, "You changed the settings of the collar you wear.") end
    e.done(not msg.why, msg.why and tostring(msg.why))
end)

---------------------------------------------------------------------------
-- Ending
---------------------------------------------------------------------------
-- Ends both halves. The partner is told once (pair: the other half's id;
-- the second REL is for versions that don't read it).
function Mutual:EndBoth(bond)
    local other = self:Pair(bond)
    if not other then return ns.Bonds:End(bond) end
    ns.Emotes:Send(self:Main(bond), "mutualend")
    ns.Bonds:End(bond, true, other.id)
    ns.Bonds:End(other, true)
    ns.Bonds:Notice(self:Text("mutualover", bond.partner))
end

-- Asks before ending a bond; for a mutual one, asks which side first.
-- text: the question for this bond alone. done(): after it ended.
function Mutual:EndMenu(anchor, bond, text, done)
    local function One()
        ns:Confirm(text, function()
            if ns.Bonds:Get(bond.id) then ns.Bonds:End(bond) end
            if done then done() end
        end)
    end
    if not self:Pair(bond) then return One() end
    ns.UI:Menu(anchor, {
        { label = self:Text(bond.role == "master" and "mutualendgiven" or "mutualendworn", bond.partner), fn = One },
        { label = "|cfff2a898" .. self:Text("mutualendboth", bond.partner) .. "|r", fn = function()
            ns:Confirm("End your " .. self:Names().mutual .. " with " .. ns.Tokens:Name(bond.partner) .. "? Both collars come off.", function()
                if ns.Bonds:Get(bond.id) then self:EndBoth(bond) end
                if done then done() end
            end)
        end },
    })
end

---------------------------------------------------------------------------
-- Saved words
---------------------------------------------------------------------------
ns:Listen("DB_READY", function()
    local o = ns.db.options
    o.mutual = o.mutual or {}
    o.mutual.names = o.mutual.names or {}
end)

function Mutual:NamesChanged() ns.MainWindow:Refresh() end
