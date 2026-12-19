-- Collared emotes.
--
-- WoW Forever won't let an addon post /e by itself, so Collared's emotes go
-- to other Collared users as hidden messages and show in their chat like
-- emotes, marked with a small collar icon. Anyone who wants to see them has
-- Collared.
--   Emotes:Send(bond, event, extra)  the event's text, as this character
--   Emotes:SendText(bond, text, extra) a script's own text
-- Who sees it: Collared users within the sender's range (60 yards unless
-- changed) on the same map, and always both people in the bond. In
-- dungeons and raids, where positions may not be known, the party or raid.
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
    -- spanking: the master's four spanks, and the slave's reactions (three a power, picked at random)
    { id = "spanklight",  actor = "master", label = "Spank: light",   text = "gives {slave} a playful swat on the rear." },
    { id = "spankmedium", actor = "master", label = "Spank: medium",  text = "lands a firm smack on {slave}'s backside." },
    { id = "spankhard",   actor = "master", label = "Spank: hard",    text = "brings a hard, stinging spank down on {slave}'s rear." },
    { id = "spankbrutal", actor = "master", label = "Spank: brutal",  text = "winds up and lands a brutal spank across {slave}'s backside." },
    { id = "ouchlight1",  actor = "slave",  label = "Spanked: light 1",  text = "giggles and gives {slavehis} hips a little wiggle." },
    { id = "ouchlight2",  actor = "slave",  label = "Spanked: light 2",  text = "lets out a startled squeak." },
    { id = "ouchlight3",  actor = "slave",  label = "Spanked: light 3",  text = "blushes and glances back at {slavehis} {mastertitle}." },
    { id = "ouchmedium1", actor = "slave",  label = "Spanked: medium 1", text = "yelps, a hand flying back to rub the sting." },
    { id = "ouchmedium2", actor = "slave",  label = "Spanked: medium 2", text = "jumps with a sharp gasp." },
    { id = "ouchmedium3", actor = "slave",  label = "Spanked: medium 3", text = "bites {slavehis} lip and whimpers softly." },
    { id = "ouchhard1",   actor = "slave",  label = "Spanked: hard 1",   text = "cries out as the sting blooms across {slavehis} rear." },
    { id = "ouchhard2",   actor = "slave",  label = "Spanked: hard 2",   text = "stumbles forward with a pained yelp." },
    { id = "ouchhard3",   actor = "slave",  label = "Spanked: hard 3",   text = "squeezes {slavehis} eyes shut, trembling." },
    { id = "ouchbrutal1", actor = "slave",  label = "Spanked: brutal 1", text = "lets out a ragged cry, {slavehis} knees buckling." },
    { id = "ouchbrutal2", actor = "slave",  label = "Spanked: brutal 2", text = "sobs, clutching at {slavehis} burning backside." },
    { id = "ouchbrutal3", actor = "slave",  label = "Spanked: brutal 3", text = "howls and nearly drops to the floor." },
    { id = "pantsdown",   actor = "master", label = "Pants down",   text = "tugs {slave}'s pants down, baring {slavehis} backside." },
    { id = "pantsup",     actor = "master", label = "Pants up",     text = "lets {slave} pull {slavehis} pants back up." },
    { id = "bared",       actor = "slave",  label = "Pants pulled down", text = "blushes furiously, {slavehis} backside bared." },
    { id = "covered",     actor = "slave",  label = "Pants back up",     text = "hurriedly pulls {slavehis} pants back up." },
    { id = "ouchmax",     actor = "slave",  label = "Spanked: overwhelmed", text = "can't take any more and sinks to {slavehis} knees, red-faced and trembling." },
    -- weights: the master's four orders, the slave's take / set-down / drop, and
    -- what the slave does while holding - four events (jump, hurt, sit, run) in
    -- each of four tiredness tiers (the tiers' ranges are set in Options)
    { id = "wtlight",   actor = "master", label = "Weights: small",     text = "makes {slave} {hold} a small {object} out at {slavehis} side." },
    { id = "wtmedium",  actor = "master", label = "Weights: medium",    text = "presses a medium {object} into {slave}'s hand and closes {slavehis} fingers around it." },
    { id = "wtheavy",   actor = "master", label = "Weights: large",     text = "orders {slave} to {hold} a large, heavy {object} out, arm straight." },
    { id = "wtmassive", actor = "master", label = "Weights: oversized", text = "places an oversized {object} in {slave}'s hand - far too much for one arm." },
    { id = "wttake",    actor = "slave",  label = "Weights: taken up",  text = "takes the {object}, {slavehis} arm going out straight." },
    { id = "wtsetdown", actor = "slave",  label = "Weights: set down",  text = "sets the {object} down and lets {slavehis} arm fall to {slavehis} side." },
    { id = "wtdrop",    actor = "slave",  label = "Weights: dropped",   text = "can't hold on any longer - the {object} thuds to the ground." },
    { id = "wtfreshjump",     actor = "slave", label = "Holding: fresh - jump",     text = "jumps with the {object}, {slavehis} arm never wavering." },
    { id = "wtstrainingjump", actor = "slave", label = "Holding: straining - jump", text = "jumps, {slavehis} held arm jinking with the effort." },
    { id = "wtfailingjump",   actor = "slave", label = "Holding: failing - jump",   text = "lands heavy from a jump, {slavehis} tired arm buckling for a moment." },
    { id = "wtspenthurt",     actor = "slave", label = "Holding: spent - hurt",     text = "can barely stand under the next blow, the {object} dragging {slavehis} arm down." },
    { id = "wtspentjump",     actor = "slave", label = "Holding: spent - jump",     text = "lands and has to brace {slavehis} whole body to keep the {object} up." },
    { id = "wtfreshhurt",     actor = "slave", label = "Holding: fresh - hurt",     text = "takes the blow without flinching, {slavehis} held arm jerking all the same." },
    { id = "wtstraininghurt", actor = "slave", label = "Holding: straining - hurt", text = "grits {slavehis} teeth through the blow; the {object} dips." },
    { id = "wtfailinghurt",   actor = "slave", label = "Holding: failing - hurt",   text = "cries out as the blow rattles straight down {slavehis} tired arm." },
    { id = "wtfreshsit",      actor = "slave", label = "Holding: fresh - sit",      text = "sits down, the {object} still held steady." },
    { id = "wtstrainingsit",  actor = "slave", label = "Holding: straining - sit",  text = "sits down slowly, {slavehis} arm trembling with the change." },
    { id = "wtfailingsit",    actor = "slave", label = "Holding: failing - sit",    text = "sits and instantly regrets it, {slavehis} arm shaking under the {object}." },
    { id = "wtspentsit",      actor = "slave", label = "Holding: spent - sit",      text = "sits, fighting to keep the {object} from dragging {slavehis} arm down." },
    { id = "wtfreshrun",      actor = "slave", label = "Holding: fresh - run",      text = "moves off at a jog, the {object} swinging a little with each step." },
    { id = "wtstrainingrun",  actor = "slave", label = "Holding: straining - run",  text = "runs with {slavehis} arm burning, the {object} bouncing with every stride." },
    { id = "wtfailingrun",    actor = "slave", label = "Holding: failing - run",    text = "stumbles along, half-carried arm threatening to give out." },
    { id = "wtspentrun",     actor = "slave", label = "Holding: spent - run",      text = "scarcely able to keep up, the {object} pulling {slavehis} arm out of true." },
}
Emotes.BY_ID = {}
for _, e in ipairs(Emotes.EVENTS) do Emotes.BY_ID[e.id] = e end

-- WoW Forever: a little collar picture. 1.12 text can't hold pictures, so
-- there it's a gold "~".
local MARKER = ns.IS112 and "|cffe8c66a~|r " or "|TInterface\\Icons\\INV_Jewelry_Necklace_07:12:12:0:0:64:64:5:59:5:59|t "
Emotes.MARKER = MARKER

-- Text saved by older versions still spelled the weight words out literally.
-- A saved text identical to what the current default renders to under the
-- default words counts as "not customized", so the couple's own words apply.
local LEGACY_TERMS = { object = "weight", tired = "tiredness", hold = "hold",
    setdown = "set down", drop = "drop" }
function Emotes:Legacy(text)
    return (string.gsub(text or "", "{(%w+)}", function(t) return LEGACY_TERMS[t] end))
end

function Emotes:Setting(id)
    local s = ns.db.options.emotes[id]
    local def = self.BY_ID[id]
    local text = (s and s.text and s.text ~= "") and s.text or (def and def.text) or ""
    if def and s and s.text and text == s.text and text == self:Legacy(def.text) then
        text = def.text
    end
    local on = not (s and s.off)
    return text, on
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local lastSent = {}

function Emotes:Send(bond, id, extra)
    local text, on = self:Setting(id)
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
    self:Spread(msg, bond and bond.partnerAddr and { bond.partnerAddr } or nil)
    return line     -- (what went out: true to callers that only ask if it did)
end

-- A Collared emote of this line, from here.
function Emotes:New(line)
    local map, x, y = ns.Net:MyPosition()
    return { op = "E", id = ns.NewID(), line = line, map = map,
        x = x and math.floor(x), y = y and math.floor(y), r = ns.db.options.range or 60 }
end

-- Shows it here and sends it to Collared users in range (my group, in an
-- instance), and to these partners wherever they are.
function Emotes:Spread(msg, partners)
    self:Show(msg)
    local inInstance = IsInInstance and IsInInstance()
    if inInstance or not ns.Net:Broadcast(msg) then ns.Net:Group(msg) end
    for _, addr in ipairs(partners or {}) do ns.Net:Whisper(addr, ns.Copy(msg)) end
end

-- /ce: an emote in my own words, sent through Collared's hidden addon chat
-- (players without Collared never see it): to Collared users in range,
-- and to every partner (masters and slaves) wherever they are.
Emotes.CUSTOM_MAX = 255
local lastCustom
function Emotes:Custom(text)
    text = ns.Trim(string.gsub(text or "", "[\r\n]+", " "))
    if text == "" then
        ns:Print("/ce <text> - a Collared emote in your own words, e.g. /ce kneels at her feet.")
        return false
    end
    local now = GetTime()
    if lastCustom and now - lastCustom < 1 then ns:Print("Can't: one /ce a second.") return false end
    lastCustom = now
    if string.len(text) > self.CUSTOM_MAX then text = string.sub(text, 1, self.CUSTOM_MAX) end
    local partners, to = {}, {}
    for _, b in pairs(ns.db.bonds) do
        if b.status ~= "offered" and b.partnerAddr and not to[b.partnerAddr] then
            to[b.partnerAddr] = true
            table.insert(partners, b.partnerAddr)
        end
    end
    self:Spread(self:New(ns.Tokens:Line(ns:Me(), text)), partners)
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

function Emotes:ShouldShow(msg, key, how)
    local me = ns:Me()
    if self:Involves(msg, me) then return true end
    if how == "WHISPER" and Partner(key) then return true end   -- my partners' emotes reach me anywhere
    if ns.db.options.muteOthers then return false end
    if how == "PARTY" or how == "RAID" or how == "INSTANCE_CHAT" then return true end
    local map, x, y = ns.Net:MyPosition()
    local d = ns.Net.Distance(map, x, y, msg.map, msg.x, msg.y)
    if not d then return false end
    return d <= (tonumber(msg.r) or 60)
end

ns.Net:On("E", function(msg, key, addr, how)
    if ns:IsMe(key) then return end
    if not Emotes:ShouldShow(msg, key, how) then return end
    Emotes:Show(msg)
end)

ns:Every(60, function()
    local now = GetTime()
    for k, t in pairs(seen) do if now - t > 300 then seen[k] = nil end end
end)
