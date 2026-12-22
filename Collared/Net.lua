-- Collared: hidden addon messages.
--
-- Every message is a table, serialized (Serialize.lua), made safe for the
-- game's addon channel, and split into pieces when it's longer than one
-- addon message can be. Three ways out:
--   Net:Whisper(addr, msg)   to one player (bond partners)
--   Net:Broadcast(msg)       to every Collared user on the hidden channel
--                            (emotes and the "I'm here" beacon)
--   Net:Group(msg)           to the party or raid (a fallback where the
--                            channel can't be used, e.g. in instances)
-- Net:On(op, fn) gets fn(msg, key, addr, how) for every message whose
-- msg.op is op: key is the sender's "First Last", addr what to whisper back.
--
-- The modern client gives each addon prefix 10 messages that come back at
-- one a second and drops anything over that, so messages go out over a pool
-- of prefixes and wait in a queue while every prefix is spent (the same
-- scheme as CowCasino).
--
-- Directory: every Collared user broadcasts a beacon every 20 seconds (and
-- when something changes): their GUID, where they are (map and position, so
-- emotes can be kept to people nearby), their pronouns, and whose collars
-- they wear. Net.dir[key] keeps the latest of each.

local ns = Collared
local Net = { dir = {}, handlers = {}, stats = { sent = 0, got = 0, queued = 0, dropped = 0 } }
ns.Net = Net

local PREFIX = "Collared"
local POOL_SIZE = 8
local ALLOWANCE, REGAIN, RESERVE = 10, 1, 1
local PIECE = ns.PIECE or 230     -- characters of message per addon message
local CHANNEL_NAME = ns.CHANNEL_NAME
local BEACON_EVERY = 20
local ONLINE_FOR = 75             -- seconds a beacon counts as "online"

local pool, inPool = {}, {}
for i = 1, POOL_SIZE do
    local p = (i == 1) and PREFIX or (PREFIX .. i)
    pool[i] = { prefix = p, left = ALLOWANCE, at = 0 }
    inPool[p] = true
    ns.RegisterPrefix(p)
end

---------------------------------------------------------------------------
-- Safe text: the game won't carry "|" sequences or line breaks reliably
---------------------------------------------------------------------------
local function Escape(s)
    s = string.gsub(s, "%%", "%%25")
    s = string.gsub(s, "|", "%%7C")
    s = string.gsub(s, "%c", function(c) return string.format("%%%02X", string.byte(c)) end)
    return s
end
local function Unescape(s)
    return (string.gsub(s, "%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end
Net.Escape, Net.Unescape = Escape, Unescape

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------
local queue = {}
local seq = 0

local function Refill(b)
    local now = GetTime()
    b.left = math.min(ALLOWANCE, b.left + (now - b.at) * REGAIN)
    b.at = now
end

local function RawSend(text, chatType, target)
    local best
    for _, b in ipairs(pool) do
        Refill(b)
        if b.left >= 1 + RESERVE and (not best or b.left > best.left) then best = b end
    end
    if not best then return false end
    local ok, went = pcall(ns.AddonSend, best.prefix, text, chatType, target)
    if not ok then
        -- the game refused it outright: drop it rather than count it as sent
        ns:Debug("send failed: " .. tostring(went))
        Net.stats.dropped = Net.stats.dropped + 1
        return true
    end
    if not went then
        best.left = 0
        return false
    end
    best.left = best.left - 1
    Net.stats.sent = Net.stats.sent + 1
    return true
end

local function Drain()
    while queue[1] do
        local q = queue[1]
        if not RawSend(q.text, q.chatType, q.target) then return end
        table.remove(queue, 1)
    end
end

local function Enqueue(text, chatType, target, front)
    if ns.len(queue) > 2000 then
        Net.stats.dropped = Net.stats.dropped + 1
        return
    end
    local item = { text = text, chatType = chatType, target = target }
    if front then table.insert(queue, 1, item) else table.insert(queue, item) end
    Net.stats.queued = Net.stats.queued + 1
    Drain()
end

-- Splits a serialized message into addon messages.
local function Pieces(body)
    local text = Escape(body)
    if ns.len(text) <= PIECE then return { "!" .. text } end
    seq = ns.mod(seq, 46655) + 1
    local id = string.format("%x", seq)
    local out = {}
    local n = math.ceil(ns.len(text) / PIECE)
    for i = 1, n do
        table.insert(out, string.sub(text, (i - 1) * PIECE + 1, i * PIECE))
    end
    -- never split a %XX escape: a piece ending inside one hands it on
    for i = 1, ns.len(out) - 1 do
        local p = out[i]
        local tail = ns.match(p, "%%%x?$")
        if tail then
            out[i] = string.sub(p, 1, ns.len(p) - ns.len(tail))
            out[i + 1] = tail .. out[i + 1]
        end
    end
    n = ns.len(out)
    for i = 1, n do out[i] = "#" .. id .. "," .. i .. "," .. n .. ";" .. out[i] end
    return out
end

local function Send(msg, chatType, target, front)
    if ns.suspended then return end   -- off here (battleground / raid)
    msg.v = ns.PROTOCOL
    msg.cv = ns.VERSION
    local body = ns.Serialize(msg)
    for _, piece in ipairs(Pieces(body)) do Enqueue(piece, chatType, target, front) end
end

-- Recently whispered names, so "No player named X is currently playing"
-- system messages for them can be hidden.
local whispered = {}

function Net:Whisper(addr, msg)
    if not addr or addr == "" then return end
    if ns.TestMode and ns.TestMode:Intercept(addr, msg) then return end
    whispered[ns.ShortKey(addr)] = GetTime()
    whispered[ns.FirstName(ns.ShortKey(addr))] = GetTime()
    Send(msg, "WHISPER", addr)
end

function Net:ChannelIndex()
    if not GetChannelName then return nil end
    local id = GetChannelName(CHANNEL_NAME)
    if id and id > 0 then return id end
    return nil
end

function Net:Broadcast(msg)
    local id = self:ChannelIndex()
    if id then
        Send(msg, "CHANNEL", id)
        return true
    end
    return false
end

function Net:GroupChannel()
    if ns.InRaid() then return "RAID" end
    if ns.InGroup() then return "PARTY" end
    return nil
end

function Net:Group(msg)
    local ch = self:GroupChannel()
    if ch then Send(msg, ch) return true end
    return false
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------
local partial = {}   -- [sender .. id] = { n, got, parts }

function Net:On(op, fn)
    self.handlers[op] = self.handlers[op] or {}
    table.insert(self.handlers[op], fn)
end

function Net:Dispatch(body, sender, how)
    local msg = ns.Deserialize(body)
    if type(msg) ~= "table" or type(msg.op) ~= "string" then return end
    Net.stats.got = Net.stats.got + 1
    local key = ns.ShortKey(sender)
    if type(msg.cv) == "string" then ns:Fire("PEER_VERSION", key, msg.cv) end
    for _, fn in ipairs(self.handlers[msg.op] or {}) do
        local ok, err = pcall(fn, msg, key, sender, how)
        if not ok then ns:Debug("handler " .. msg.op .. ": " .. tostring(err)) end
    end
end

function Net:Receive(prefix, text, chatType, sender)
    if ns.suspended or not inPool[prefix] or not text or not sender then return end
    local c = string.sub(text, 1, 1)
    if c == "!" then
        self:Dispatch(Unescape(string.sub(text, 2)), sender, chatType)
    elseif c == "#" then
        local id, i, n, rest = ns.match(text, "^#(%x+),(%d+),(%d+);(.*)$")
        i, n = tonumber(i), tonumber(n)
        if not id or not i or not n or n > 600 then return end
        local k = sender .. "#" .. id
        local p = partial[k]
        if not p or p.n ~= n then
            p = { n = n, got = 0, parts = {}, at = GetTime() }
            partial[k] = p
        end
        p.at = GetTime()
        if not p.parts[i] then
            p.parts[i] = rest
            p.got = p.got + 1
        end
        if p.got == p.n then
            partial[k] = nil
            self:Dispatch(Unescape(table.concat(p.parts)), sender, chatType)
        end
    end
end

ns:On("CHAT_MSG_ADDON", function(prefix, text, chatType, sender)
    Net:Receive(prefix, text, chatType, sender)
end)

ns:Every(0.2, function()
    Drain()
end)
ns:Every(30, function()
    local now = GetTime()
    for k, p in pairs(partial) do if now - p.at > 180 then partial[k] = nil end end
end)

---------------------------------------------------------------------------
-- Where am I? x grows to the east, y to the south, in yards (each client's
-- way is in its Compat file).
---------------------------------------------------------------------------
local Plain = ns.Plain
function Net:MyPosition() return ns.MyPosition() end

-- What the leash needs to know about me: on a flight path, dead, in a
-- dungeon or raid.
function Net:MyState()
    local taxi = UnitOnTaxi and Plain(UnitOnTaxi("player")) or false
    local dead = UnitIsDeadOrGhost and Plain(UnitIsDeadOrGhost("player")) or false
    local inst
    if IsInInstance then
        local inside, kind = IsInInstance()
        if inside and (kind == "party" or kind == "raid" or kind == "scenario") then inst = kind end
    end
    return taxi and true or false, dead and true or false, inst
end

function Net.Distance(m1, x1, y1, m2, x2, y2)
    if not (m1 and m2 and x1 and x2 and y1 and y2) then return nil end
    if tostring(m1) ~= tostring(m2) then return nil end
    local dx, dy = x1 - x2, y1 - y2
    return math.sqrt(dx * dx + dy * dy)
end

---------------------------------------------------------------------------
-- The hidden channel and beacons
---------------------------------------------------------------------------
local function HideChannel()
    for i = 1, (NUM_CHAT_WINDOWS or 10) do
        local frame = _G["ChatFrame" .. i]
        if frame then
            if ChatFrame_RemoveChannel then pcall(ChatFrame_RemoveChannel, frame, CHANNEL_NAME) end
            if ChatFrameUtil and ChatFrameUtil.RemoveChannel then pcall(ChatFrameUtil.RemoveChannel, frame, CHANNEL_NAME) end
        end
    end
end

function Net:JoinChannel()
    if ns.JoinHiddenChannel() then HideChannel() return end
    ns:After(1, HideChannel)
end

function Net:Beacon(to)
    if ns.Bonds and ns.Bonds.leaving then return end   -- logging out: partners were told
    local map, x, y = self:MyPosition()
    local msg = {
        op = "B", guid = ns.UnitGUID("player"), map = map,
        x = x and math.floor(x * 10) / 10, y = y and math.floor(y * 10) / 10,
        ver = ns.VERSION, pr = ns.Tokens and ns.Tokens:MyPronouns() or nil,
        cb = ns.Bonds and ns.Bonds:WornMasters() or nil,
        z = GetRealZoneText and GetRealZoneText() or nil,
    }
    msg.taxi, msg.dead, msg.inst = self:MyState()
    if to then self:Whisper(to, msg) else
        if not self:Broadcast(msg) then self:Group(msg) end
    end
end

Net:On("B", function(msg, key, addr, how)
    local e = Net.dir[key] or {}
    Net.dir[key] = e
    e.addr, e.guid, e.map, e.x, e.y = addr, msg.guid, msg.map, msg.x, msg.y
    -- partner data: keep only well-formed pronouns and a list of name strings
    local cb
    if type(msg.cb) == "table" then
        cb = {}
        for _, m in ipairs(msg.cb) do if type(m) == "string" then cb[ns.getn(cb) + 1] = m end end
    end
    e.ver, e.pr, e.cb, e.zone, e.seen = msg.ver, ns.Tokens and ns.Tokens.Clean(msg.pr), cb, msg.z, GetTime()
    e.taxi, e.dead, e.inst = msg.taxi, msg.dead, msg.inst
    -- our own beacon tells us the name others know us by
    if msg.guid and msg.guid == ns.UnitGUID("player") then
        ns.db.me.key, ns.db.me.addr = key, addr
        return
    end
    ns:Fire("PLAYER_SEEN", key, e, how)
end)

function Net:Online(key)
    local e = key and self.dir[key]
    return e and e.seen and (GetTime() - e.seen) < ONLINE_FOR or false
end

function Net:Seen(key) return key and self.dir[key] end

-- A unit token for a player we know by key (target, group, nameplates...),
-- for portraits, following and trading.
function Net:UnitFor(key, guid)
    if not key and not guid then return nil end
    local e = key and self.dir[key]
    guid = guid or (e and e.guid)
    local function match(u)
        if not UnitExists or not UnitExists(u) then return false end
        if guid and ns.UnitGUID(u) == guid then return true end
        if not guid and key and UnitIsPlayer(u) and ns.SameName(ns.UnitFullName(u), key) then return true end
        return false
    end
    for _, u in ipairs({ "target", "mouseover", "focus" }) do if match(u) then return u end end
    if ns.InRaid() then
        for i = 1, 40 do if match("raid" .. i) then return "raid" .. i end end
    else
        for i = 1, 4 do if match("party" .. i) then return "party" .. i end end
    end
    for i = 1, 40 do if match("nameplate" .. i) then return "nameplate" .. i end end
    return nil
end

-- The Collared users the game can see near us (for offers), closest first.
function Net:Nearby(range)
    local map, x, y = self:MyPosition()
    local out = {}
    for key, e in pairs(self.dir) do
        if not ns:IsMe(key) and self:Online(key) then
            local d = self.Distance(map, x, y, e.map, e.x, e.y)
            if d and d <= (range or 60) then table.insert(out, { key = key, dist = d, e = e }) end
        end
    end
    table.sort(out, function(a, b) return a.dist < b.dist end)
    return out
end

-- Who is this unit, as Collared knows them? (by GUID)
function Net:KeyForUnit(unit)
    local guid = ns.UnitGUID(unit)
    if guid then
        for key, e in pairs(self.dir) do if e.guid == guid then return key, e end end
    end
    -- no GUIDs (1.12 without SuperWoW): by name
    local name = ns.UnitFullName(unit)
    if not name then return nil end
    for key, e in pairs(self.dir) do
        if ns.SameName(key, name) then return key, e end
    end
    return nil
end

ns:Listen("LOGIN", function()
    ns:After(3, function() Net:JoinChannel() end)
    ns:After(5, function() Net:Beacon() end)
    ns:After(12, function() Net:JoinChannel(); Net:Beacon() end)
end)
ns:Every(BEACON_EVERY, function() Net:Beacon() end)
-- off in a battleground / raid: nothing queued goes out later; back on: say so
ns:Listen("SUSPEND_CHANGED", function(why)
    if why then
        queue = {}
        partial = {}
    else
        ns:After(2, function() Net:JoinChannel(); Net:Beacon() end)
    end
end)
ns:On("CHANNEL_UI_UPDATE", function() if Net:ChannelIndex() then HideChannel() end end)

-- Hide "No player named X is currently playing" for whispers we just sent.
local notFound
local function Filter(_, _, text)
    if not text or not ERR_CHAT_PLAYER_NOT_FOUND_S then return false end
    if not notFound then
        local p = string.gsub(ERR_CHAT_PLAYER_NOT_FOUND_S, "([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
        p = string.gsub(p, "%%s", "(.+)")
        notFound = "^" .. p .. "$"
    end
    local who = ns.match(text, notFound)
    if not who then return false end
    local t = whispered[ns.ShortKey(who)] or whispered[ns.FirstName(who)]
    return t and (GetTime() - t) < 10 or false
end
-- Hide everything about the hidden channel (joined / left notices).
local function ChannelFilter(_, _, a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12)
    local args = { a1, a2, a3, a4, a5, a6, a7, a8, a9, a10, a11, a12 }
    for i = 1, 12 do
        local v = args[i]
        if type(v) == "string" and string.find(v, CHANNEL_NAME, 1, true) then return true end
    end
    return false
end
ns.AddChatFilter("CHAT_MSG_SYSTEM", Filter)
ns.AddChatFilter("CHAT_MSG_CHANNEL_NOTICE", ChannelFilter)
ns.AddChatFilter("CHAT_MSG_CHANNEL_NOTICE_USER", ChannelFilter)
ns.AddChatFilter("CHAT_MSG_CHANNEL", ChannelFilter)

function Net:Report()
    local left = {}
    for _, b in ipairs(pool) do Refill(b); table.insert(left, math.floor(b.left)) end
    local n = 0
    for _ in pairs(self.dir) do n = n + 1 end
    ns:Print(string.format("channel %s, %d known users, sent %d, got %d, queue %d, dropped %d, allowance %s",
        tostring(self:ChannelIndex() or "not joined"), n, self.stats.sent, self.stats.got, ns.len(queue),
        self.stats.dropped, table.concat(left, " ")))
end
