-- wowmock.lua - a minimal WoW API mock so Collared's Lua can run headless.
-- Just enough of the 1.12-era API for the addon to load, boot and be driven
-- by tests. Unknown frame methods become harmless no-op recorders.

MOCK = {
    clock = 0,
    frames = {},          -- every created frame
    chat = {},            -- DEFAULT_CHAT_FRAME messages
    sent = {},            -- { text=..., type=..., args={...} } from SendChatMessage
    addon = {},           -- { prefix=..., msg=..., type=..., target=... }
    prefixes = {},        -- registered addon prefixes
    slashes = {},         -- slash command registrations
    filters = {},         -- chat filters
    modern = false,       -- set by the driver for the mainline run
}

function MOCK.Now(t) MOCK.clock = t end

function MOCK.Advance(dt)
    MOCK.clock = MOCK.clock + dt
    for _, f in ipairs(MOCK.frames) do
        local s = f._scripts and f._scripts.OnUpdate
        if s then pcall(s, f, dt) end
    end
end

-- Dispatch a WoW event to every frame that registered it (like the real client).
-- The 1.12 client also sets the `this`/`event`/`arg1`-`arg9` globals for the
-- duration of the handler, and Compat112's script wrapper reads them, so set
-- them here too.
function MOCK.Fire(event, ...)
    local args = { ... }
    for _, f in ipairs(MOCK.frames) do
        if f._events and f._events[event] then
            _G.this = f
            _G.event = event
            for i = 1, 9 do _G["arg" .. i] = args[i] end
            local s = f._scripts and f._scripts.OnEvent
            if s then pcall(s, f, event, unpack(args)) end
        end
    end
    _G.this, _G.event = nil, nil
end

function MOCK.Text(f) return f and f._text end

function MOCK.Whispers()
    local out = {}
    for _, s in ipairs(MOCK.sent) do
        if s.type == "WHISPER" then table.insert(out, s) end
    end
    return out
end

function MOCK.ClearSent() MOCK.sent = {}; MOCK.addon = {}; MOCK.chat = {} end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------
local methods = {}
local FrameMT = { __index = methods }

-- Methods that carry real state:
function methods.Show(self) self._shown = true end
function methods.Hide(self) self._shown = false end
function methods.IsShown(self) return self._shown end
function methods.IsVisible(self) return self._shown end
function methods.SetScript(self, name, fn) self._scripts[name] = fn end
function methods.GetScript(self, name) return self._scripts[name] end
function methods.RegisterEvent(self, ev) self._events[ev] = true end
function methods.UnregisterEvent(self, ev) self._events[ev] = nil end
function methods.IsEventRegistered(self, ev) return self._events[ev] or false end
function methods.SetAttribute(self, k, v) self._attrs[k] = v end
function methods.GetAttribute(self, k) return self._attrs[k] end
function methods.SetText(self, t) self._text = t end
function methods.GetText(self) return self._text end
function methods.GetName(self) return self._name end
function methods.GetType(self) return self._kind end
function methods.SetWidth(self, w) self._w = w end
function methods.SetHeight(self, h) self._h = h end
function methods.GetWidth(self) return self._w or 0 end
function methods.GetHeight(self) return self._h or 0 end
function methods.SetSize(self, w, h) self._w, self._h = w, h end
function methods.GetAlpha(self) return self._alpha == nil and 1 or self._alpha end
function methods.SetAlpha(self, a) self._alpha = a end
-- (icons and color codes don't count as letters: an icon is as wide as two)
function methods.GetStringWidth(self)
    local t = tostring(self._text or "")
    t = string.gsub(t, "|T.-|t", "##")
    t = string.gsub(string.gsub(t, "|c%x%x%x%x%x%x%x%x", ""), "|r", "")
    return string.len(t) * 7
end
function methods.GetStringHeight(self) return 12 end
function methods.CreateTexture(self) return MOCK.NewFrame("Texture") end
function methods.CreateFontString(self) return MOCK.NewFrame("FontString") end
function methods.GetChildren(self) return self._children end

local function NewFrame(kind, name)
    local f = {
        _kind = kind or "Frame", _name = name,
        _shown = true, _attrs = {}, _events = {}, _scripts = {},
        _children = {}, _calls = {},
    }
    table.insert(MOCK.frames, f)
    return setmetatable(f, FrameMT)
end
MOCK.NewFrame = NewFrame  -- exposed for methods defined above this point

-- Anything else: a no-op that records that it was called. NOTE: this makes
-- feature probes like `if frame.SomeModernMethod then` always true on frames;
-- tests must not rely on such probes for branching.
FrameMT.__index = function(self, key)
    -- The real client returns nil for unknown fields; the addon relies on
    -- that (e.g. `self.count or 0` before it is assigned). Fabricating a
    -- function for anything that is not a PascalCase frame method would
    -- break that logic. Underscore/lowercase fields are the addon's own
    -- storage and always resolve to nil here.
    if type(key) ~= "string" then return nil end
    local c = key:sub(1, 1)
    if not c:match("%a") or c ~= c:upper() then return nil end
    local real = methods[key]
    if real ~= nil then return real end
    local fn = function(f, ...)
        f._calls[key] = (f._calls[key] or 0) + 1
        return nil
    end
    rawset(self, key, fn)
    return fn
end

function CreateFrame(kind, name, parent, template)
    local f = NewFrame(kind, name)
    f._parent = parent
    if parent and parent._children then table.insert(parent._children, f) end
    return f
end

---------------------------------------------------------------------------
-- Chat
---------------------------------------------------------------------------
local chatFrame = NewFrame("Frame", "DEFAULT_CHAT_FRAME")
function chatFrame.AddMessage(self, text, ...) self._n = (self._n or 0) + 1 table.insert(MOCK.chat, tostring(text)) end
DEFAULT_CHAT_FRAME = chatFrame
UIParent = NewFrame("Frame", "UIParent")
GameTooltip = NewFrame("Frame", "GameTooltip")
GameTooltipAbsoluteResolution = nil

function SendChatMessage(text, msgType, language, a4, a5)
    table.insert(MOCK.sent, {
        text = tostring(text), type = msgType, lang = language,
        chan = a4, target = a5,
        args = { text, msgType, language, a4, a5 },
    })
end

-- Forever's chat box (Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua): it
-- calls its own ParseText, then tells addons, then sends what it holds.
-- ChatEdit_ParseText is there by its old name, but nothing calls it.
EventRegistry = { callbacks = {} }
function EventRegistry:RegisterCallback(event, fn, owner)
    self.callbacks[event] = self.callbacks[event] or {}
    self.callbacks[event][owner] = fn
end
function EventRegistry:TriggerEvent(event, ...)
    for owner, fn in pairs(self.callbacks[event] or {}) do fn(owner, ...) end
end
local function ParseText(box)
    local _, _, command, rest = string.find(box.text, "^/(%a+)%s+(.*)$")
    local kind = command and ({ s = "SAY", y = "YELL", p = "PARTY", e = "EMOTE" })[command]
    if kind then box.type, box.text = kind, rest end
end
function MOCK.ModernType(text)
    local box = { type = "SAY", text = text }
    function box:GetText() return self.text end
    function box:SetText(t) self.text = t end
    function box:GetAttribute(k) if k == "chatType" then return self.type end end
    ParseText(box)
    EventRegistry:TriggerEvent("ChatFrame.OnEditBoxPreSendText", box)
    if string.find(box.text, "%S") then C_ChatInfo.SendChatMessage(box.text, box.type) end
end
MOCK.ModernParseText = ParseText

---------------------------------------------------------------------------
-- Units
---------------------------------------------------------------------------
MOCK.units = {
    player = { guid = "Player-1234-0000TESTER", name = "Tester" },
}
function UnitGUID(unit) local u = MOCK.units[unit or ""] return u and u.guid end
function UnitName(unit) local u = MOCK.units[unit or ""] return u and u.name end
function UnitIsPlayer(unit) return UnitGUID(unit) ~= nil end
function UnitExists(unit) return UnitGUID(unit) ~= nil end
function UnitIsUnit(a, b) return a == b end
function UnitHealth() return 100 end
function UnitAffectingCombat() return nil end
function UnitFactionGroup() return "Horde" end
function UnitInParty() return nil end
function UnitInRaid() return nil end

---------------------------------------------------------------------------
-- Time / world
---------------------------------------------------------------------------
function GetTime() return MOCK.clock end
function GetTimeFormatted() return "00:00" end
function GetRealmName() return "TestRealm" end
function InCombatLockdown() return false end
function GetAddOnMetadata(name, field) if field == "Version" then return "0.5.8" end end
function GetNumFriends() return 0 end
function GetNumGuildMembers() return 0 end
function GetNumPartyMembers() return 0 end
function GetNumRaidMembers() return 0 end
function GetContainerNumSlots() return 0 end
function GetPlayerMapPosition() return 0.5, 0.5 end
function GetMapInfo() return "Standard", 0 end
function GetMinimapShape() return "ROUND" end
function GetItemInfo() return nil end
function time() return math.floor(MOCK.clock) end
function date(fmt, t) return "" end
function PlaySound() end
function PlaySoundFile() end
function HideUIPanel() end
function ShowUIPanel(f) if f and f.Show then f:Show() end end

---------------------------------------------------------------------------
-- 1.12 string/table helpers (real client has them; Lua 5.1 does not)
---------------------------------------------------------------------------
if not tinsert then
    function tinsert(t, ...) table.insert(t, ...) end
end
if not tRemove then
    function tRemove(t, i) return table.remove(t, i) end
end
if not strsplit then
    function strsplit(sep, str)
        local out = {}
        for part in string.gmatch(str, "([^" .. sep .. "]+)") do table.insert(out, part) end
        if #out == 0 and str == "" then out[1] = "" end
        return unpack(out)
    end
end
if not strtrim then
    function strtrim(s) return (s:gsub("^%s*(.-)%s*$", "%1")) end
end
if not strfind then
    function strfind(s, p, i, j) return string.find(s, p, i, j) end
end
if not strrep then
    function strrep(s, n) return string.rep(s, n) end
end
if not strlower then
    function strlower(s) return string.lower(s) end
end
if not strupper then
    function strupper(s) return string.upper(s) end
end
if not table.getn then
    table.getn = function(t) return #t end
end
if not wipe then
    function wipe(t) for k in pairs(t) do t[k] = nil end end
end

---------------------------------------------------------------------------
-- Addon messaging (both dialects)
---------------------------------------------------------------------------
if not C_ChatInfo then
    C_ChatInfo = {}
end
function C_ChatInfo.RegisterAddonMessagePrefix(prefix)
    MOCK.prefixes[prefix] = true
end
function C_ChatInfo.SendAddonMessage(prefix, msg, chatType, target)
    table.insert(MOCK.addon, { prefix = prefix, msg = msg, type = chatType, target = target })
end
function C_ChatInfo.SendChatMessage(text, msgType, lang, chan, target)
    SendChatMessage(text, msgType, lang, chan, target)
end
function C_ChatInfo.PerformEmote(emoteId, target) end

if not C_Timer then
    C_Timer = {
        After = function(sec, fn) -- run immediately; tests control the clock
            local ok, err = pcall(fn)
            if not ok then error(err) end
        end,
    }
end

-- 1.12 also routes some addon traffic through these:
function ChatFrame_AddMessageEventFilter(event, fn) table.insert(MOCK.filters, { event, fn }) return false end
function ChatFrame_RemoveMessageEventFilter(...) end
function ChatFrame_RemoveChannel() end
function ChatFrame_ContainsMessageGroup() return false end
function ChatFrame_OnEvent() end

-- Slash commands: addons do SlashCmdList["COLLARED"] = fn; tests call it
-- directly after checking the SLASH_COLLAREDn global for the command name.
Minimap = CreateFrame("Button", "Minimap")  -- exists after CreateFrame is defined
StaticPopupDialogs = {}
UISpecialFrames = {}
function StaticPopup_Show(which, ...) return nil end
function StaticPopup_Hide() end
function StaticPopup_Visible() return nil end
SlashCmdList = {}
SLASH_COLLARED1 = "/collared"
SLASH_COLLARED2 = "/col"

-- SavedVariables placeholders (ADDON_LOADED fills them if absent).
CollaredDB = CollaredDB or {}
CollaredCharDB = CollaredCharDB or {}

-- 1.12 global accessors (Compat112 hooks through these)
function getglobal(n) return _G[n] end
function setglobal(n, v) _G[n] = v end

-- Walking and running, and the player's own buffs
MOCK.walking, MOCK.speed, MOCK.buffs, MOCK.sticky, MOCK.override = false, 0, {}, {}, {}
function ToggleRun() MOCK.walking = not MOCK.walking end
function Jump() end
MOCK.Jump, MOCK.ToggleRun = Jump, ToggleRun
function GetUnitSpeed() return MOCK.speed, 7, 7, 4.7 end
local function Cancel(i) if not MOCK.sticky[MOCK.buffs[i]] then table.remove(MOCK.buffs, i) end end
C_UnitAuras = { GetBuffDataByIndex = function(_, i) return MOCK.buffs[i] and { name = MOCK.buffs[i], spellId = i } end }
function CancelUnitBuff(_, i) Cancel(i) end
function GetPlayerBuff(i) return MOCK.buffs[i + 1] and i or -1 end
function CancelPlayerBuff(i) Cancel(i + 1) end
function methods.SetPlayerBuff(self, i) _G[self._name .. "TextLeft1"] = { GetText = function() return MOCK.buffs[i + 1] end } end
function SetOverrideBinding(_, _, key, command) MOCK.override[key] = command end
function ClearOverrideBindings() MOCK.override = {} end
function hooksecurefunc(a, b, c)
    if type(a) ~= "table" then a, b, c = _G, a, b end
    local orig = a[b]
    a[b] = function(...) local r = { orig(...) } c(...) return unpack(r) end
end

-- Test result reporting hook used by the test file.
function MOCK.Report(name, ok, msg)
    if ok then
        print("PASS  " .. name)
    else
        print("FAIL  " .. name .. (msg and ("  -> " .. tostring(msg)) or ""))
        MOCK.failures = (MOCK.failures or 0) + 1
    end
end
