-- Collared emotes.
--
-- WoW Forever won't let an addon post /e by itself, so Collared's emotes go
-- to other Collared users as hidden messages and show in their chat like
-- emotes, marked with a small collar icon. Anyone who wants to see them has
-- Collared.
--   Emotes:Send(bond, event, extra)  the event's text, as this character
--   Emotes:SendText(bond, text, extra) a script's own text
-- Who sees it: Collared users in the sender's party or raid, within the
-- sender's range (60 yards unless changed) when both positions are known,
-- and the sender's partners in the group wherever they are.
-- The master sets the emotes of a bond, their own and the slave's: for that
-- bond (bond.ownEmotes, kept on the master's side), or else for all of them
-- (Options > Words). What that makes of the slave's emotes is sent with the
-- bond (bond.emotes).
-- Players can mute emotes from collars they're not part of (Options).

local ns = Collared
local Emotes = {}
ns.Emotes = Emotes

-- Every event: who sends it (the actor) and the default text.
Emotes.EVENTS = {
    { id = "accept",     actor = "slave",  label = "Collar accepted",  text = "kneels as {master} fastens a collar around {slavehis} neck." },
    { id = "equip",      actor = "slave",  label = "Collar put on",    text = "fastens the collar around {slavehis} neck." },
    { id = "remove",     actor = "slave",  label = "Collar taken off", text = "slips the collar off." },
    { id = "release",    actor = "slave",  label = "Collar removed for good", text = "unfastens {slavehis} collar and sets it aside." },
    { id = "unbond",     actor = "master", label = "Bond ended",       text = "unfastens {slave}'s collar." },
    { id = "mutual",     actor = "slave",  label = "Mutual bond made", text = "and {master} now wear each other's collars." },
    { id = "mutualend",  actor = "master", label = "Mutual bond ended (both sides)", text = "unfastens {slave}'s collar and {masterhis} own." },
    { id = "leashon",    actor = "master", label = "Leash clipped",    text = "clips a leash to {slave}'s collar." },
    { id = "leashoff",   actor = "master", label = "Leash unclipped",  text = "unclips the leash from {slave}'s collar." },
    { id = "tug",        actor = "master", label = "Tug",              text = "tugs on {slave}'s leash." },
    { id = "tugtaut",    actor = "master", label = "Tug (taut)",       text = "yanks the taut leash, pulling {slave} back." },
    { id = "follow",     actor = "slave",  label = "Follows",          text = "follows {slavehis} {mastertitle} obediently." },
    { id = "taut",       actor = "slave",  label = "Leash goes taut",  text = "is pulled up short as the leash goes taut." },
    { id = "command",    actor = "master", label = "Command",          text = "commands {slave}: \"{command}!\"" },
    { id = "obey",       actor = "slave",  label = "Obeys",            text = "obeys {slavehis} {mastertitle}." },
    { id = "gagon",      actor = "master", label = "Gagged",           text = "fits a gag over {slave}'s mouth." },
    { id = "gagoff",     actor = "master", label = "Ungagged",         text = "removes {slave}'s gag." },
    { id = "gagmumble",  actor = "slave",  label = "Mumbles (gag)",    text = "mumbles something through the gag." },
    { id = "striporder", actor = "master", label = "Strip order",      text = "orders {slave} out of {slavehis} {gear}." },
    { id = "strip",      actor = "slave",  label = "Strips",           text = "strips off {slavehis} {gear}." },
    { id = "dressorder", actor = "master", label = "Dress order",      text = "orders {slave} to put {slavehis} {gear} on." },
    { id = "dress",      actor = "slave",  label = "Dresses",          text = "puts {slavehis} {gear} on." },
    -- walking, running and buffs (Orders.lua)
    { id = "paceorderwalk", actor = "master", label = "Order to walk",  text = "orders {slave} to walk." },
    { id = "paceorderrun",  actor = "master", label = "Order to run",   text = "orders {slave} to run." },
    { id = "paceorderfree", actor = "master", label = "Lets them choose their pace", text = "lets {slave} choose {slavehis} own pace again." },
    { id = "pacewalks",  actor = "slave",  label = "Starts to walk",   text = "slows to an obedient walk." },
    { id = "paceruns",   actor = "slave",  label = "Starts to run",    text = "picks up {slavehis} feet and runs." },
    { id = "bufforder",  actor = "master", label = "Order to dismiss a buff", text = "orders {slave} to give up {buff}." },
    { id = "buffdrop",   actor = "slave",  label = "Dismisses a buff", text = "lets {buff} fade from {slavehim}." },
    -- spanking: the master's four spanks, and the slave's reactions (three a power, picked at random)
    { id = "spanklight",  actor = "master", label = "Light spank",   text = "gives {slave} a playful swat on the {rear}." },
    { id = "spankmedium", actor = "master", label = "Medium spank",  text = "lands a firm smack on {slave}'s {backside}." },
    { id = "spankhard",   actor = "master", label = "Hard spank",    text = "brings a hard, stinging {spank} down on {slave}'s {rear}." },
    { id = "spankbrutal", actor = "master", label = "Brutal spank",  text = "winds up and lands a brutal {spank} across {slave}'s {backside}." },
    { id = "ouchlight1",  actor = "slave",  label = "Light spank reaction 1",  text = "giggles and gives {slavehis} hips a little wiggle." },
    { id = "ouchlight2",  actor = "slave",  label = "Light spank reaction 2",  text = "lets out a startled squeak." },
    { id = "ouchlight3",  actor = "slave",  label = "Light spank reaction 3",  text = "blushes and glances back at {slavehis} {mastertitle}." },
    { id = "ouchmedium1", actor = "slave",  label = "Medium spank reaction 1", text = "yelps, a hand flying back to rub the {sting}." },
    { id = "ouchmedium2", actor = "slave",  label = "Medium spank reaction 2", text = "jumps with a sharp gasp." },
    { id = "ouchmedium3", actor = "slave",  label = "Medium spank reaction 3", text = "bites {slavehis} lip and whimpers softly." },
    { id = "ouchhard1",   actor = "slave",  label = "Hard spank reaction 1",   text = "cries out as the {sting} blooms across {slavehis} {rear}." },
    { id = "ouchhard2",   actor = "slave",  label = "Hard spank reaction 2",   text = "stumbles forward with a pained yelp." },
    { id = "ouchhard3",   actor = "slave",  label = "Hard spank reaction 3",   text = "squeezes {slavehis} eyes shut, trembling." },
    { id = "ouchbrutal1", actor = "slave",  label = "Brutal spank reaction 1", text = "lets out a ragged cry, {slavehis} knees buckling." },
    { id = "ouchbrutal2", actor = "slave",  label = "Brutal spank reaction 2", text = "sobs, clutching at {slavehis} burning skin." },
    { id = "ouchbrutal3", actor = "slave",  label = "Brutal spank reaction 3", text = "howls and nearly drops to the floor." },
    { id = "pantsdown",   actor = "master", label = "Pants down",   text = "tugs {slave}'s {pants} down, baring {slavehis} {backside}." },
    { id = "pantsup",     actor = "master", label = "Pants back up",     text = "lets {slave} pull {slavehis} {pants} back up." },
    { id = "bared",       actor = "slave",  label = "Pants down (bared)", text = "blushes furiously, {slavehis} {backside} bared." },
    { id = "covered",     actor = "slave",  label = "Pants covered again",     text = "hurriedly pulls {slavehis} {pants} back up." },
    { id = "ouchmax",     actor = "slave",  label = "Overwhelmed", text = "can't take any more and sinks to {slavehis} knees, red-faced and trembling." },
    -- weights: the master's four orders and the slave's take / set-down / drop
    -- (what happens while holding is the master's weight scripts, Weights.lua)
    { id = "wtlight",   actor = "master", label = "Small weights",     text = "makes {slave} {hold} {weightsize} {place}." },
    { id = "wtmedium",  actor = "master", label = "Medium weights",    text = "gives {slave} {weightsize} to {hold} {place}, and watches {slavehis} {arm} take the strain." },
    { id = "wtheavy",   actor = "master", label = "Large weights",     text = "orders {slave} to {hold} {weightsize} {place}, and not to let it drop." },
    { id = "wtmassive", actor = "master", label = "Oversized weights", text = "loads {slave} with {weightsize} {place}; far too much for one {arm}." },
    { id = "wttake",    actor = "slave",  label = "Taking up the weights",  text = "{takesup} the {weight} {place}, {slavehis} {arm} already tense." },
    { id = "wtsetdown", actor = "slave",  label = "Setting the weights down",  text = "{setsdown} the {weight}, {slavehis} {arm} finally free of it." },
    { id = "wtdrop",    actor = "slave",  label = "Dropping the weights",   text = "can't {hold} on any longer; the {weight} thuds to the {ground}." },
    { id = "wtletgo",   actor = "slave",  label = "Weights: let go without leave", text = "{setsdown} the {weight} {withoutleave}." },
    -- rules: the slave breaks one (unless a "breaks a rule" script says it instead), the master's praise and scolding
    { id = "ruleslip",  actor = "slave",  label = "Rules: said a forbidden word", text = "freezes, realizing too late that {slavehe} just said \"{ruleword}\"." },
    { id = "rulehonor", actor = "slave",  label = "Rules: forgot an honorific",  text = "winces - {slavehe} forgot to address {slavehis} {mastertitle} properly." },
    { id = "praise",    actor = "master", label = "Rules: praise",  text = "praises {slave}, clearly pleased with {slavehim}." },
    { id = "scold",     actor = "master", label = "Rules: scold",   text = "scolds {slave} sharply for {slavehis} behavior." },
}
Emotes.BY_ID = {}
for _, e in ipairs(Emotes.EVENTS) do Emotes.BY_ID[e.id] = e end

-- WoW Forever: a little collar picture. 1.12 text can't hold pictures, so
-- there it's a gold "~".
local MARKER = ns.IS112 and "|cffe8c66a~|r " or "|TInterface\\Icons\\INV_Jewelry_Necklace_07:12:12:0:0:64:64:5:59:5:59|t "
Emotes.MARKER = MARKER

-- An emote's text, and whether it's on. As the master of a bond: what I set
-- for it, or else my own defaults. As its slave, what I send is the
-- master's to set (a master on an older Collared sends nothing: my
-- defaults count then).
function Emotes:Setting(id, bond)
    local def = self.BY_ID[id]
    local from, own = ns.db.options.emotes, nil
    if bond and bond.role == "slave" and bond.emotes and def and def.actor == "slave" then from = bond.emotes end
    if bond and bond.role == "master" and bond.ownEmotes then own = bond.ownEmotes[id] end
    local s = from[id]
    local text = (own and own.text and own.text ~= "") and own.text
        or (s and s.text and s.text ~= "") and s.text or (def and def.text) or ""
    local on = not (s and s.off)
    if own and own.off ~= nil then on = not own.off end
    return text, on
end

---------------------------------------------------------------------------
-- The slave's emotes, as the master set them
---------------------------------------------------------------------------
-- Well-formed changes only: { [id] = { text, off } }. off false turns an
-- emote on for a bond though it's off by default.
function Emotes.Clean(t)
    if type(t) ~= "table" then return nil end
    local out = {}
    for _, e in ipairs(Emotes.EVENTS) do
        local s = t[e.id]
        if type(s) == "table" then
            local text = type(s.text) == "string" and string.sub(string.gsub(s.text, "[|\r\n]", ""), 1, 255) or ""
            if text == "" then text = nil end
            local off
            if type(s.off) == "boolean" then off = s.off end
            if text or off ~= nil then out[e.id] = { text = text, off = off } end
        end
    end
    return out
end

-- The slave's emotes on a bond with these changes of its own: what differs
-- from Collared's defaults.
function Emotes:ForSlave(own)
    local as, out = { role = "master", ownEmotes = own }, {}
    for _, e in ipairs(self.EVENTS) do
        if e.actor == "slave" then
            local text, on = self:Setting(e.id, as)
            out[e.id] = { text = text ~= e.text and text or nil, off = not on or nil }
        end
    end
    return self.Clean(out)
end

function Emotes:NewBondSettings(s) s.emotes = self:ForSlave(nil) end

-- bonds from before the master's emotes were sent: mine, once
ns:Listen("DB_READY", function()
    for _, b in pairs(ns.db.bonds) do
        if b.role == "master" and b.status == "active" and not b.test and not b.emotes then
            b.emotes = Emotes:ForSlave(b.ownEmotes)
            b.rev = (b.rev or 1) + 1
        end
    end
end)

-- My emotes changed (Options, or an imported pack): every slave of mine gets
-- them, except where their bond has its own.
local due
function Emotes:SettingsChanged()
    if due then return end
    due = true
    ns:After(1.5, function()
        due = nil
        for _, b in pairs(ns.db.bonds) do
            if b.role == "master" and b.status == "active" then
                local now = Emotes:ForSlave(b.ownEmotes)
                if ns.Serialize(b.emotes or {}) ~= ns.Serialize(now) then ns.Bonds:Update(b, { emotes = now }) end
            end
        end
    end)
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local lastSent = {}

function Emotes:Send(bond, id, extra)
    local text, on = self:Setting(id, bond)
    if not on or text == "" then return false end
    return self:SendText(bond, text, extra, id)
end

function Emotes:SendText(bond, template, extra, id)
    local now = GetTime()
    local k = (bond and bond.id or "") .. (id or template)
    if lastSent[k] and now - lastSent[k] < 0.8 then return false end
    lastSent[k] = now
    local ctx = bond and ns.Tokens:Context(bond, extra) or (extra or {})
    local line = ns.Tokens:Line(ns:Me(), ns.Tokens:Render(template, ctx))
    local msg = Emotes:New(line)
    msg.m, msg.s = ctx.master, ctx.slave
    self:Spread(msg)
    return line     -- (what went out: true to callers that only ask if it did)
end

-- A Collared emote of this line, from here.
function Emotes:New(line)
    local map, x, y = ns.Net:MyPosition()
    return { op = "E", id = ns.NewID(), line = line, map = map,
        x = x and math.floor(x), y = y and math.floor(y), r = ns.db.options.range or 60 }
end

-- Shows it here and sends it to my party or raid.
function Emotes:Spread(msg)
    self:Show(msg)
    ns.Net:Group(msg)
end

-- /ce: an emote in my own words, sent through Collared's hidden addon chat
-- (players without Collared never see it): to Collared users in my party
-- or raid.
-- Tokens are filled in from CustomBond; {other} is my target.
Emotes.CUSTOM_MAX = 255

-- The bond a /ce is about: the partner I'm targeting (in a mutual bond, with
-- me as the master), else the slave on my
-- control bar, else a master (one whose collar is on, if any).
function Emotes:CustomBond()
    local target = ns.Net:KeyForUnit("target") or ns.UnitFullName("target")
    if target then
        for _, b in ipairs(ns.Bonds:List()) do
            if b.status == "active" and ns.SameName(b.partner, target) then return ns.Mutual:Main(b), target end
        end
    end
    local bond = ns.ControlBar:Selected()
    if bond and bond.status == "active" then return bond, target end
    local first
    for _, b in ipairs(ns.Bonds:List("slave")) do
        if ns.Bonds:Active(b) then return b, target end
        if not first and b.status == "active" then first = b end
    end
    return first, target
end

local lastCustom
function Emotes:Custom(text)
    text = ns.Trim(string.gsub(text or "", "[\r\n]+", " "))
    if text == "" then
        ns:Print("Type /ce and some text to send your own Collared emote. For example: /ce kneels at {master}'s feet.")
        return false
    end
    local now = GetTime()
    if lastCustom and now - lastCustom < 1 then ns:Print("You can only use /ce once per second.") return false end
    lastCustom = now
    if string.len(text) > self.CUSTOM_MAX then text = string.sub(text, 1, self.CUSTOM_MAX) end
    if string.find(text, "{%w+}") then
        local bond, target = self:CustomBond()
        text = ns.Tokens:Render(text, ns.Tokens:Context(bond, { other = target }))
    end
    self:Spread(self:New(ns.Tokens:Line(ns:Me(), text)))
    return true
end

SLASH_COLLAREDEMOTE1 = "/ce"
SlashCmdList["COLLAREDEMOTE"] = function(msg) Emotes:Custom(msg) end

---------------------------------------------------------------------------
-- Receiving and showing
---------------------------------------------------------------------------
local seen = {}

function Emotes:Involves(msg, key)
    return msg.m == key or msg.s == key
end

function Emotes:Show(msg)
    if type(msg.line) ~= "string" then return end
    if msg.id then
        if seen[msg.id] then return end
        seen[msg.id] = GetTime()
    end
    -- no hidden escape codes from others; then the names
    local text = ns.Tokens:Names((string.gsub(msg.line, "|", "||")))
    local info = ChatTypeInfo and ChatTypeInfo["EMOTE"]
    local r, g, b = 1, 0.5, 0.25
    if info then r, g, b = info.r, info.g, info.b end
    local out = (ns.db.options.marker ~= false and MARKER or "") .. text
    local shown = false
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local f = _G["ChatFrame" .. i]
        if f and f.AddMessage then
            local wants = true
            if ChatFrame_ContainsMessageGroup then wants = ChatFrame_ContainsMessageGroup(f, "EMOTE") end
            if wants and (i == 1 or (f.IsShown and f:IsShown()) or (f.isDocked)) then
                f:AddMessage(out, r, g, b)
                shown = true
            end
        end
    end
    if not shown and DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage(out, r, g, b) end
end

-- Is this one of my partners (master or slave)?
local function Partner(key)
    for _, b in pairs(ns.db.bonds) do
        if b.partner == key and b.status ~= "offered" then return true end
    end
    return false
end

-- Is this emote from too far away to see? Positions that aren't known, or
-- can't be compared (1.12 with SuperWoW and without), count as close enough.
local function TooFar(msg)
    local map, x, y = ns.Net:MyPosition()
    if not map or not msg.map then return false end
    if tostring(map) ~= tostring(msg.map) then
        return not (ns.IS112 and string.sub(map, 1, 1) ~= string.sub(tostring(msg.map), 1, 1))
    end
    local d = ns.Net.Distance(map, x, y, msg.map, msg.x, msg.y)
    return d and d > (tonumber(msg.r) or 60) or false
end

function Emotes:ShouldShow(msg, key)
    local me = ns:Me()
    if self:Involves(msg, me) then return true end
    if Partner(key) then return true end
    if ns.db.options.muteOthers then return false end
    return not TooFar(msg)
end

ns.Net:On("E", function(msg, key)
    if ns:IsMe(key) then return end
    if not Emotes:ShouldShow(msg, key) then return end
    Emotes:Show(msg)
end)

ns:Every(60, function()
    local now = GetTime()
    for k, t in pairs(seen) do if now - t > 300 then seen[k] = nil end end
end)
