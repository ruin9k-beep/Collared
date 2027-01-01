-- Collared: the gag.
--
-- While a master has gagged their slave, what the slave sends in the
-- channels the master picked comes out garbled. Collared changes the text
-- on its way out, inside the slave's own Enter press, so it needs no
-- permission the game wouldn't give.
-- Styles: "muffled" (letters smothered but the shape kept), "mmph" (every
-- word a muffled sound), "blocked" (nothing is sent; a Collared emote says
-- they mumble through the gag).
-- Out-of-character text always gets through: a message with "((", "))" or
-- "OOC:" at its start or end, or wrapped in (( )).

local ns = Collared
local Gag = {}
ns.Gag = Gag

Gag.CHANNELS = {
    { id = "SAY", label = "Say" }, { id = "YELL", label = "Yell" }, { id = "EMOTE", label = "Emote" },
    { id = "WHISPER", label = "Whisper" }, { id = "PARTY", label = "Party" }, { id = "RAID", label = "Raid" },
    { id = "GUILD", label = "Guild" }, { id = "CHANNEL", label = "Channels" },
}
Gag.STYLES = {
    { id = "muffled", label = "Muffled", sample = "Plmmph lemm mm gmm" },
    { id = "mmph", label = "Mmph", sample = "Mmph mmh mmphm" },
    { id = "blocked", label = "Blocked", sample = "mumbles through the gag" },
}
local STRENGTH = { muffled = 1, mmph = 2, blocked = 3 }

-- chat types and the channel setting that covers them
local COVER = {
    SAY = "SAY", YELL = "YELL", EMOTE = "EMOTE", WHISPER = "WHISPER", BN_WHISPER = "WHISPER",
    PARTY = "PARTY", PARTY_LEADER = "PARTY", RAID = "RAID", RAID_LEADER = "RAID", RAID_WARNING = "RAID",
    INSTANCE_CHAT = "RAID", INSTANCE_CHAT_LEADER = "RAID", GUILD = "GUILD", OFFICER = "GUILD", CHANNEL = "CHANNEL",
}

function Gag:IsOOC(msg)
    local m = ns.Trim(msg or "")
    if string.find(m, "^%(%(") or string.find(m, "%)%)$") then return true end
    local lower = string.lower(m)
    if string.find(lower, "^ooc:") or string.find(lower, "ooc:$") then return true end
    return false
end

-- The strongest gag on this chat type, and its bond.
function Gag:Active(chatType)
    local cover = COVER[chatType or ""]
    if not cover then return nil end
    local best, bestBond
    for _, b in pairs(ns.db.bonds) do
        if b.role == "slave" and b.gag and b.gag.on and ns.Bonds:Active(b)
            and b.gag.channels and b.gag.channels[cover] then
            local st = b.gag.style or "mmph"
            if not best or (STRENGTH[st] or 0) > (STRENGTH[best] or 0) then best, bestBond = st, b end
        end
    end
    return best, bestBond
end

-- Muffled: the first letter (two, if they start a cluster like "Pl") and
-- then "m"s, with longer words ending "ph": "Please let me go" ->
-- "Plmmph lmm mm gm".
local function MuffleWord(word)
    local head = string.sub(word, 1, 1)
    local second = string.sub(word, 2, 2)
    if second ~= "" and ns.match(second, "%a") and not string.find("aeiouyAEIOUY", second, 1, true) then
        head = head .. second
    end
    local letters = string.len((string.gsub(word, "[^%a]", "")))
    local rest = letters - ns.len(head)
    if rest <= 0 then
        if letters <= 1 then return word end
        head, rest = string.sub(word, 1, 1), letters - 1
    end
    local body
    if letters >= 5 then body = string.rep("m", math.max(1, rest - 2)) .. "ph" else body = string.rep("m", rest) end
    if ns.match(word, "^%u%u") then body = string.upper(body) end
    local tail = ns.match(word, "[^%a]+$") or ""
    return head .. body .. tail
end

local SOUNDS = { "mm", "mmph", "mmh", "mmmph", "hmmph", "mph", "mmm" }
local function MmphWord(word)
    local letters = string.len((string.gsub(word, "%A", "")))
    local s = SOUNDS[ns.mod(letters + ns.len(word), ns.len(SOUNDS)) + 1]
    if letters <= 2 then s = "mm" end
    if ns.match(word, "^%u") then s = string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2) end
    local tail = ns.match(word, "[%p]+$") or ""
    return s .. tail
end

function Gag:Garble(msg, style)
    if style == "muffled" then
        return (string.gsub(msg, "%a[%a']*[%p]*", MuffleWord))
    end
    local out = string.gsub(msg, "%S+", function(w)
        if ns.match(w, "^|") then return w end
        return MmphWord(w)
    end)
    return out
end

-- Returns the text to send instead, or nil to send nothing. The master's
-- rules (Rules.lua) look at it first, as written; then the gag.
function Gag:Filter(msg, chatType, target)
    if type(msg) ~= "string" or msg == "" then return msg end
    if ns.Rules then
        local ok, out = pcall(ns.Rules.Check, ns.Rules, msg, chatType, target)
        if ok and out == nil then return nil end
        if not ok then ns:Debug("rules: " .. tostring(out)) end
    end
    local style, bond = self:Active(chatType)
    if not style or self:IsOOC(msg) then return msg end
    if string.sub(msg, 1, 1) == "/" then return msg end
    if style == "blocked" then
        ns.Emotes:Send(bond, "gagmumble")
        return nil
    end
    return self:Garble(msg, style)
end

---------------------------------------------------------------------------
-- The hooks on outgoing chat. Two of them, so it works however the game's
-- chat box sends:
--   1. the chat box: once it has worked out the channel ("/y hi" -> Yell,
--      "hi"), its text is garbled before it goes out
--   2. the send function itself (other ways of sending: macros, addons)
-- Text the first one already garbled passes the second untouched.
---------------------------------------------------------------------------
local busy = false
local passThrough

function Gag:FromEditBox(editBox)
    if ns.suspended then return end
    local text = editBox and editBox:GetText()
    if not text or text == "" or string.sub(text, 1, 1) == "/" then return end
    -- 1.12's edit boxes have no attributes: the type is a field there
    local chatType = editBox.GetAttribute and editBox:GetAttribute("chatType") or editBox.chatType
    local target = editBox.GetAttribute and editBox:GetAttribute("tellTarget") or editBox.tellTarget
    local out = self:Filter(text, chatType, target)
    if out == text then return out, chatType end
    if out == nil then
        editBox:SetText("")
    else
        editBox:SetText(out)
        passThrough = out
    end
    return out, chatType
end

-- Something is said out loud (for the "Says something" collar script).
local function Said(chatType)
    if chatType == "SAY" then ns:Fire("SAID") end
end

local function Wrap(orig)
    return function(msg, chatType, a3, a4, a5, a6)
        if busy or ns.suspended then return orig(msg, chatType, a3, a4, a5, a6) end   -- (one send can pass through both wrappers; off here: untouched)
        if passThrough and msg == passThrough then
            passThrough = nil
            Said(chatType)
            return orig(msg, chatType, a3, a4, a5, a6)
        end
        local ok, out = pcall(Gag.Filter, Gag, msg, chatType, chatType == "WHISPER" and a4 or nil)
        if not ok then Said(chatType) return orig(msg, chatType, a3, a4, a5, a6) end
        if out == nil then return end
        if type(out) == "string" and string.sub(out, 1, 1) ~= "/" then Said(chatType) end
        busy = true
        local ok2, r1, r2 = pcall(orig, out, chatType, a3, a4, a5, a6)
        busy = false
        if not ok2 then error(r1, 2) end
        return r1, r2
    end
end

-- On Forever only the chat box is listened to, through the event the game
-- fires for addons to change a message just before it goes out. (Hooking
-- ChatEdit_ParseText does nothing there: it's an old name for the chat box's
-- own ParseText, and the game no longer calls it by that name.) Replacing
-- the send functions would put Collared's code in the path of every chat
-- message, and in a battleground the client refuses chat that comes through
-- an addon. Macros use a private box that fires no event, so they and other
-- addons' own sends aren't checked there.
-- 1.12 has no such restriction, so it wraps the send function as well.
function Gag:Install()
    if self.installed then return end
    self.installed = true
    local wrapped = false
    if ns.IS112 and SendChatMessage then
        SendChatMessage = Wrap(SendChatMessage)
        wrapped = true
    end
    local function Sending(editBox)
        local ok, out, chatType = pcall(Gag.FromEditBox, Gag, editBox)
        if not ok then ns:Debug("gag: " .. tostring(out)) return end
        -- (with the send function wrapped, the wrapper notices it went out)
        if not wrapped and type(out) == "string" and out ~= "" and string.sub(out, 1, 1) ~= "/" then Said(chatType) end
    end
    if not ns.IS112 and EventRegistry then
        EventRegistry:RegisterCallback("ChatFrame.OnEditBoxPreSendText", function(_, editBox) Sending(editBox) end, "Collared")
    elseif ChatEdit_ParseText then
        ns.HookGlobal("ChatEdit_ParseText", function(editBox, send)
            if send == 1 or send == true then Sending(editBox) end
        end)
    end
end

ns:Listen("DB_READY", function() Gag:Install() end)

---------------------------------------------------------------------------
-- Master: gag on / off
---------------------------------------------------------------------------
function Gag:Set(bond, on)
    if bond.role ~= "master" or not ns.Bonds:Active(bond) then return false end
    local g = ns.Copy(bond.gag or {})
    g.on = on and true or false
    ns.Bonds:Update(bond, { gag = g }, on and "You have been gagged." or "Your gag was removed.",
        on and "You gagged them." or "You removed their gag.")
    ns.Emotes:Send(bond, on and "gagon" or "gagoff")
    return true
end
