-- Collared: the 1.12 client (Octo / Turtle WoW). Listed only in Collared.toc;
-- WoW Forever reads Collared_Mainline.toc and loads CompatModern.lua instead.
--
-- The rest of Collared is shared between the two clients. It's written the
-- modern way (script handlers get self and their arguments) and calls the
-- few things that differ through ns: ns.CreateFrame, ns.ItemInfo,
-- ns.AddonSend... This file gives the 1.12 client those, so Collared plays
-- the same on both. It must stay valid Lua 5.0 (the 1.12 client's Lua).
--
-- Client extensions it uses when they're installed:
--   SuperWoW    UnitPosition (where you are, in yards, like on Forever) and
--               GUIDs from UnitExists
--   UnitXP_SP3  exact distances to a unit the game can see
--   TurtleRP    roleplay names, the way TRP3 names show on Forever
-- Nampower changes spell casting only, which Collared never does.
--
-- Talking to other players: 1.12 addon messages only reach the party, raid,
-- guild or battleground, never one player. Collared sends to one player
-- through an addon whisper when the server allows them (it checks once at
-- login), through the group when they're in it, and otherwise through its
-- hidden chat channel, addressed to them. Everyone else's Collared ignores
-- lines that aren't theirs, and nothing shows in chat.

Collared = Collared or {}
local ns = Collared

ns.FLAVOR = "1.12"
ns.IS112 = true
ns.EXT = {}          -- client extensions found (filled in at login)
ns.PIECE = 200       -- addon messages are 254 characters with the prefix; room for an address

---------------------------------------------------------------------------
-- Lua 5.1 pieces the shared code uses
---------------------------------------------------------------------------
function ns.getn(t) return table.getn(t) end
-- string.match: what string.find captures (or the whole match)
function ns.match(s, p, init)
    if not s then return nil end
    local r = { string.find(s, p, init) }
    if not r[1] then return nil end
    if r[3] == nil then return string.sub(s, r[1], r[2]) end
    table.remove(r, 1); table.remove(r, 1)
    return unpack(r)
end
function ns.gmatch(s, p) return string.gfind(s, p) end
-- select("#", ...) and select(n, ...): the shared code passes a table
-- tonumber(value, base): Lua 5.0 takes only one argument and silently
-- ignores the second, so tonumber("7C") returns nil. The shared code
-- (Net.lua's Unescape, BondSettings' color parse) relies on the base
-- argument, so it is provided faithfully here, as in 5.1: leading and
-- trailing space is allowed, an optional sign is accepted, digits are
-- checked against the base, and anything else is nil.
do
    local _tonumber = tonumber
    local digits = "0123456789abcdefghijklmnopqrstuvwxyz"
    tonumber = function(v, base)
        if base == nil then return _tonumber(v) end
        if type(v) ~= "string" then return _tonumber(v) end
        base = _tonumber(base)
        if not base or base < 2 or base > 36 then return nil end
        local s, e = string.find(v, "^%s*(.-)%s*$")
        if not s then return nil end   -- spaces only: nil, as in 5.1
        v = string.lower(string.sub(v, s, e))
        local sign, n, seen = 1, 0, false
        local c = string.sub(v, 1, 1)
        if c == "-" then sign = -1; v = string.sub(v, 2)
        elseif c == "+" then v = string.sub(v, 2) end
        for i = 1, string.len(v) do
            local d = string.find(digits, string.sub(v, i, i), 1, true)
            if not d or d - 1 >= base then return nil end
            n = n * base + d - 1
            seen = true
        end
        if not seen then return nil end
        return sign * n
    end
end

---------------------------------------------------------------------------
-- Frames: modern-style handlers on 1.12 frames
---------------------------------------------------------------------------
-- A 1.12 handler takes no arguments: it reads this, event and arg1...
-- Collared's handlers take (self, ...), so each is wrapped.
local function Wrap(f, script, fn)
    if type(fn) ~= "function" then return fn end
    if script == "OnEvent" then
        return function() return fn(this, event, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9) end
    end
    if script == "OnTextChanged" then
        -- modern: (self, userInput); 1.12 doesn't say, so SetText is watched.
        -- The event may come during SetText or a frame later, so a box that
        -- still holds just what SetText put there wasn't typed in either.
        return function()
            local user = not this.__collaredSetting and this:GetText() ~= this.__collaredSet
            if user then this.__collaredSet = nil end
            return fn(this, user)
        end
    end
    if script == "OnUpdate" then
        -- 1.12 doesn't pass the OnUpdate delta in an argument: it arrives
        -- in the global `elapsed` (SuperWoW also sets arg1). Passing either
        -- keeps Core.lua's tickers and every visual timer alive.
        return function() return fn(this, elapsed or arg1) end
    end
    return function() return fn(this, arg1, arg2, arg3, arg4, arg5) end
end

-- 1.12 has no PreClick / PostClick: a button made with
-- SecureActionButtonTemplate runs them around its click, and its
-- "macro" action (Collared only ever uses /target and /follow).
local function RunMacro(text)
    for line in string.gfind((text or "") .. "\n", "([^\n]*)\n") do
        local cmd, rest = ns.match(line, "^/(%a+)%s*(.-)%s*$")
        if cmd == "target" and rest ~= "" then
            TargetByName(rest, true)
        elseif cmd == "follow" then
            if rest == "" or UnitExists(rest) then FollowUnit(rest == "" and "target" or rest)
            else FollowByName(rest, true) end
        end
    end
end

local Adapt

local function AdaptRegion(r)
    r.SetShown = function(self, v) if v then self:Show() else self:Hide() end end
    r.SetSize = function(self, w, h) self:SetWidth(w); self:SetHeight(h) end
    r.GetSize = function(self) return self:GetWidth(), self:GetHeight() end
    -- SetPoint(point, x, y) and SetPoint(point, frame, x, y) are 2.0+
    local setPoint = r.SetPoint
    r.SetPoint = function(self, p, a, b, c, d)
        if a == nil or type(a) == "number" then
            return setPoint(self, p, self:GetParent() or UIParent, p, a or 0, b or 0)
        end
        if type(b) == "number" then return setPoint(self, p, a, p, b, c or 0) end
        return setPoint(self, p, a, b or p, c or 0, d or 0)
    end
    return r
end

local function AdaptTexture(t)
    AdaptRegion(t)
    t.SetColorTexture = function(self, r, g, b, a) self:SetTexture(r, g, b, a or 1) end
    -- turning a square texture: its corners, moved around the middle
    t.SetRotation = function(self, angle)
        local c, s = math.cos(angle), math.sin(angle)
        local function corner(x, y)
            x, y = x - 0.5, y - 0.5
            return 0.5 + x * c + y * s, 0.5 - x * s + y * c
        end
        local ulx, uly = corner(0, 0)
        local llx, lly = corner(0, 1)
        local urx, ury = corner(1, 0)
        local lrx, lry = corner(1, 1)
        self:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
    end
    return t
end

local function AdaptFontString(fs)
    AdaptRegion(fs)
    -- (2.0+) one line: 1.12 text wraps to its width unless it's one line
    -- high. A line needs well over the font size: text that doesn't fit the
    -- height isn't drawn at all.
    fs.SetWordWrap = function(self, wrap)
        if wrap == false then
            local _, size = self:GetFont()
            self:SetHeight(math.ceil((size or 12) * 1.25) + 2)   -- one line, with room for descenders
        end
    end
    fs.SetMaxLines = function() end
    return fs
end

Adapt = function(f, template)
    f.__collared = {}
    local setScript, getScript = f.SetScript, f.GetScript
    f.SetScript = function(self, script, fn)
        self.__collared[script] = fn
        if script == "PreClick" or script == "PostClick" then return end
        if script == "OnClick" and self.__collaredSecure then return end
        return setScript(self, script, Wrap(self, script, fn))
    end
    f.GetScript = function(self, script) return self.__collared[script] end
    f.HookScript = function(self, script, fn)
        local old = self.__collared[script]
        if not old then return self:SetScript(script, fn) end
        self:SetScript(script, function(s, a1, a2, a3, a4, a5)
            old(s, a1, a2, a3, a4, a5)
            return fn(s, a1, a2, a3, a4, a5)
        end)
    end
    AdaptRegion(f)
    f.SetClipsChildren = function() end
    -- Backdrops are 2.0+; 1.12 has only SetBackground. Emulate the parts
    -- Collared uses: a solid fill, and the border edges as four thin
    -- textures anchored to the frame's own corners (so they follow the
    -- frame when it resizes; each bar is pinned by two same-corner
    -- anchors plus one opposite-corner anchor at the edge thickness).
    if f.SetBackground then
        f.SetBackdrop = function(self, bd) self.__bd = bd end
        f.SetBackdropColor = function(self, r, g, b, a) self:SetBackground(r, g, b, a or 1) end
        f.SetBackdropBorderColor = function(self, r, g, b, a)
            a = a or 1
            local e = (self.__bd and self.__bd.edgeSize) or 1
            local edges = self.__edges
            if not edges then
                edges = {}
                for i = 1, 4 do
                    local x = self:CreateTexture(nil, "BORDER")
                    x:SetTexture("Interface\\Buttons\\WHITE8X8")
                    edges[i] = x
                end
                self.__edges = edges
            end
            for i = 1, 4 do edges[i]:SetVertexColor(r, g, b, a) end
            local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
            top:ClearAllPoints()
            top:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0)
            top:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, 0)
            top:SetPoint("BOTTOMLEFT", self, "TOPLEFT", 0, -e)
            bottom:ClearAllPoints()
            bottom:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, 0)
            bottom:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
            bottom:SetPoint("TOPLEFT", self, "BOTTOMLEFT", 0, e)
            left:ClearAllPoints()
            left:SetPoint("TOPLEFT", self, "TOPLEFT", 0, 0)
            left:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 0, 0)
            left:SetPoint("TOPRIGHT", self, "TOPLEFT", -e, 0)
            right:ClearAllPoints()
            right:SetPoint("TOPRIGHT", self, "TOPRIGHT", 0, 0)
            right:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", 0, 0)
            right:SetPoint("TOPLEFT", self, "TOPRIGHT", -e, 0)
        end
    end
    if f.SetMaxLetters or f.SetValueStep then
        -- 1.12 edit boxes and sliders can't be turned off: they stop taking the mouse
        f.Disable = function(self)
            self.__collaredOff = true
            self:EnableMouse(false)
            if self.ClearFocus then self:ClearFocus() end
        end
        f.Enable = function(self) self.__collaredOff = nil; self:EnableMouse(true) end
        f.IsEnabled = function(self) return not self.__collaredOff end
    end
    f.SetObeyStepOnDrag = function() end
    if f.SetMaxLetters and not f.SetCursorPosition then f.SetCursorPosition = function() end end
    f.SetEnabled = function(self, v) if v then self:Enable() else self:Disable() end end
    if f.SetMinResize then f.SetResizeBounds = function(self, w, h) self:SetMinResize(w, h) end end
    if f.RegisterForClicks then
        local register = f.RegisterForClicks
        -- "AnyUp" (2.0+) means every mouse button going up; going down isn't used
        f.RegisterForClicks = function(self, a, b)
            if a == "AnyUp" or b == "AnyUp" then return register(self, "LeftButtonUp", "RightButtonUp", "MiddleButtonUp") end
            return register(self, a or "LeftButtonUp", b)
        end
    end
    if f.SetText and f.SetMaxLetters then
        local setText = f.SetText
        f.SetText = function(self, t)
            self.__collaredSetting = true
            setText(self, t)
            self.__collaredSetting = nil
            self.__collaredSet = self:GetText()
        end
    end
    if f.SetUnit then
        -- portraits: no zoom or animations on 1.12 models
        f.SetPortraitZoom = function() end
        f.SetCamDistanceScale = function() end
        f.SetAnimation = function() end
    end
    if f.CreateTexture then
        local create = f.CreateTexture
        f.CreateTexture = function(self, a, b, c) return AdaptTexture(create(self, a, b, c)) end
    end
    if f.CreateFontString then
        local create = f.CreateFontString
        f.CreateFontString = function(self, a, b, c) return AdaptFontString(create(self, a, b, c)) end
    end
    if template == "SecureActionButtonTemplate" then
        f.__collaredSecure = true
        f.__collaredAttr = {}
        f.SetAttribute = function(self, k, v) self.__collaredAttr[k] = v end
        f.GetAttribute = function(self, k) return self.__collaredAttr[k] end
        setScript(f, "OnClick", function()
            local self, button = this, arg1
            local s = self.__collared
            if s.PreClick then s.PreClick(self, button, false) end
            if self.__collaredAttr.type == "macro" then RunMacro(self.__collaredAttr.macrotext) end
            if s.PostClick then s.PostClick(self, button, false) end
            if s.OnClick then s.OnClick(self, button, false) end
        end)
    end
    return f
end

local KNOWN_TEMPLATES = { UICheckButtonTemplate = true, UIRadioButtonTemplate = true, GameTooltipTemplate = true }
function ns.CreateFrame(kind, name, parent, template)
    -- 1.12 frames have backdrops built in and no secure templates
    local t = KNOWN_TEMPLATES[template or ""] and template or nil
    return Adapt(CreateFrame(kind, name, parent, t), template)
end

---------------------------------------------------------------------------
-- Timers, hooks and chat filters
---------------------------------------------------------------------------
ns.USE_C_TIMER = false   -- Collared's own timers (an extension's C_Timer may differ)

-- Runs fn after the game's function name has run (hooksecurefunc).
function ns.HookGlobal(name, fn)
    local orig = getglobal(name)
    if type(orig) ~= "function" then return end
    setglobal(name, function(a1, a2, a3, a4, a5, a6, a7, a8, a9)
        local r1, r2, r3, r4 = orig(a1, a2, a3, a4, a5, a6, a7, a8, a9)
        if not ns.suspended then fn(a1, a2, a3, a4, a5, a6, a7, a8, a9) end   -- (off here: nothing runs)
        return r1, r2, r3, r4
    end)
end

-- Chat filters: fn(frame, event, arg1, ...) returns true to hide a line.
-- 1.12 has no ChatFrame_AddMessageEventFilter, so ChatFrame_OnEvent is
-- wrapped (once everything has loaded, so Collared's check runs first).
local filters = {}
function ns.AddChatFilter(ev, fn)
    filters[ev] = filters[ev] or {}
    table.insert(filters[ev], fn)
end
local function Hidden(ev)
    local list = filters[ev]
    if not list or ns.suspended then return false end
    for i = 1, table.getn(list) do
        local ok, hide = pcall(list[i], this, ev, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9)
        if ok and hide then return true end
    end
    return false
end
local chatHooked = false
function ns.HookChatFrames()
    if chatHooked or not ChatFrame_OnEvent then return end
    chatHooked = true
    local orig = ChatFrame_OnEvent
    ChatFrame_OnEvent = function(ev)
        if Hidden(ev) then return end
        return orig(ev)
    end
end

---------------------------------------------------------------------------
-- Groups, friends, units
---------------------------------------------------------------------------
function ns.InRaid() return (GetNumRaidMembers() or 0) > 0 end
function ns.InGroup() return ns.InRaid() or (GetNumPartyMembers() or 0) > 0 end
function ns.InCombatLockdown() return UnitAffectingCombat("player") and true or false end
-- GetCVarBool is 2.0+; without it Obey's keybind can't see the setting and
-- always acts on key-up. "1"/"0" is how 1.12 stores boolean CVars.
if not GetCVarBool then
    GetCVarBool = function(cvar) return GetCVar(cvar) == "1" end
end
-- SuperWoW: UnitExists also gives the GUID
function ns.UnitGUID(unit)
    if not unit then return nil end
    local exists, guid = UnitExists(unit)
    if exists and type(guid) == "string" and guid ~= "" then return guid end
    return nil
end
function ns.GroupRosterEvents() return { "PARTY_MEMBERS_CHANGED", "RAID_ROSTER_UPDATE" } end

function ns.IsFriend(key)
    for i = 1, GetNumFriends() or 0 do
        local name = GetFriendInfo(i)
        if name and ns.SameName(name, key) then return true end
    end
    return false
end

-- Plays an emote the way Forever's PerformEmote does.
function ns.Emote(token, unit)
    DoEmote(token, unit)
    return true
end

function ns.AddonVersion() return GetAddOnMetadata("Collared", "Version") end

function ns.SetBindingClick(key, button, mouse)
    return SetBinding(key, "CLICK " .. button .. ":" .. (mouse or "LeftButton"))
end

function ns.CanDualWield() return true end   -- 1.12 doesn't say; the game refuses if not

---------------------------------------------------------------------------
-- Items, bags and gear
---------------------------------------------------------------------------
local function LinkID(link) return link and tonumber(ns.match(link, "item:(%d+)")) or nil end
ns.LinkID = LinkID

-- name, quality, equip location, icon (nil until the game has the item)
function ns.ItemInfo(id)
    if not id then return nil end
    -- 1.12 order: name, link, quality, iLevel, reqLevel, class, subclass,
    -- maxStack, equipLoc, icon  (equipLoc is the NINTH return, not the eighth;
    -- the eighth is maxStack -- an off-by-one here made every fits check fail)
    local name, _, quality, _, _, _, _, _, equipLoc, icon = GetItemInfo(id)
    return name, quality, equipLoc, icon
end
function ns.ItemName(id) return (ns.ItemInfo(id)) end
function ns.ItemIcon(id)
    local _, _, _, icon = ns.ItemInfo(id)
    return icon
end
function ns.TooltipItem(tip, id) tip:SetHyperlink("item:" .. id .. ":0:0:0") end

function ns.BagSlots(bag) return GetContainerNumSlots(bag) or 0 end
function ns.BagLink(bag, slot) return GetContainerItemLink(bag, slot) end
function ns.PickupBag(bag, slot) PickupContainerItem(bag, slot) end

-- Soulbound or a quest item, read off the item's tooltip (1.12 can't ask).
local scan
local function BoundOrQuest(bag, slot)
    if not scan then
        scan = CreateFrame("GameTooltip", "CollaredScanTip", nil, "GameTooltipTemplate")
        scan:SetOwner(WorldFrame, "ANCHOR_NONE")
    end
    scan:ClearLines()
    scan:SetBagItem(bag, slot)
    for i = 2, math.min(scan:NumLines() or 0, 5) do
        local line = getglobal("CollaredScanTipTextLeft" .. i)
        local t = line and line:GetText()
        if t and (t == ITEM_SOULBOUND or t == ITEM_BIND_QUEST or t == "Quest Item") then return true end
    end
    return false
end

-- id, count, quality, bound, quest item, icon
function ns.BagItem(bag, slot)
    local link = GetContainerItemLink(bag, slot)
    local id = LinkID(link)
    if not id then return nil end
    local icon, count, _, quality = GetContainerItemInfo(bag, slot)
    if not quality or quality < 0 then
        local _, q = ns.ItemInfo(id)
        quality = q or 1
    end
    return id, count or 1, quality, BoundOrQuest(bag, slot), false, icon
end

-- How many free slots, and whether it's an ordinary bag (family 0).
function ns.BagFree(bag)
    local free = 0
    for slot = 1, ns.BagSlots(bag) do
        if not GetContainerItemLink(bag, slot) then free = free + 1 end
    end
    -- 1.12's GetItemInfo: name, link, quality, level, type, subtype, ...
    -- A plain bag is a "Container" of subtype "Bag"; herb, enchanting and
    -- soul bags, quivers and ammo pouches only take their own kind.
    local family = 0
    if bag > 0 then
        local id = LinkID(GetInventoryItemLink("player", ContainerIDToInventoryID(bag)))
        local _, _, _, _, kind, sub = GetItemInfo(id or 0)
        if kind == "Quiver" or (kind == "Container" and sub and sub ~= "Bag") then family = 1 end
    end
    return free, family
end

function ns.GearID(slot) return LinkID(GetInventoryItemLink("player", slot)) end

-- Gold in a trade
function ns.SetTradeMoney(copper)
    if SetTradeMoney then SetTradeMoney(copper) return end
    PickupPlayerMoney(copper)
    AddTradeMoney()
end

---------------------------------------------------------------------------
-- Where am I? x grows to the east, y to the south, in yards.
---------------------------------------------------------------------------
-- The world map is shared with the game and every other addon, and moving
-- it to your zone (SetMapToCurrentZone) makes them all redraw. So Collared
-- does that once after you change zones, never while the map is open, and
-- otherwise leaves the map alone.
local continent, zoneKey, mapSet, lastRetry
local function MapToMyZone()
    if mapSet or not SetMapToCurrentZone then return end
    if WorldMapFrame and WorldMapFrame:IsVisible() then return end
    mapSet = true
    SetMapToCurrentZone()
    continent = GetCurrentMapContinent and GetCurrentMapContinent() or 0
    zoneKey = GetRealZoneText and GetRealZoneText() or "?"
end
function ns.ZoneChanged() mapSet = nil end

function ns.MyPosition()
    MapToMyZone()
    if ns.EXT.superwow and UnitPosition then
        -- SuperWoW: world coordinates (x to the north, y to the west)
        local wx, wy = UnitPosition("player")
        if wx and wy then return "c" .. (continent or 0), -wy, -wx end
    end
    -- without SuperWoW: the spot on the zone map (while the map still shows
    -- your zone), about 1000 yards across
    local u, v = GetPlayerMapPosition("player")
    if not u or (u == 0 and v == 0) then
        -- the map was left on another zone: set it back to mine, at most
        -- every 5 seconds, while it's closed
        local now = GetTime()
        if mapSet and now - (lastRetry or 0) >= 5 and not (WorldMapFrame and WorldMapFrame:IsVisible()) then
            lastRetry = now
            mapSet = nil
            MapToMyZone()
            u, v = GetPlayerMapPosition("player")
        end
        if not u or (u == 0 and v == 0) then return nil end
    end
    return "z" .. (zoneKey or "?"), u * 1000, v * 1000
end

-- Which way I'm facing (radians, 0 = north, turning left), from the
-- minimap arrow (1.12 has no GetPlayerFacing).
local arrow
function ns.PlayerFacing()
    if GetPlayerFacing then return GetPlayerFacing() end
    if not arrow then
        local kids = { Minimap:GetChildren() }
        for i = 1, table.getn(kids) do
            local k = kids[i]
            local model = k.GetModel and k:GetModel()
            if type(model) == "string" and string.find(string.lower(model), "minimaparrow") then arrow = k end
        end
    end
    return arrow and arrow:GetFacing() or nil
end

-- Exact yards to a unit the game can see (UnitXP_SP3), or nil.
function ns.UnitDistance(unit)
    if not (ns.EXT.unitxp and unit) then return nil end
    local ok, d = pcall(UnitXP, "distanceBetween", "player", unit)
    if ok and type(d) == "number" then return d end
    return nil
end

-- TurtleRP: the roleplay name a player gave themselves.
function ns.RPName(key)
    if not (ns.EXT.turtlerp and TurtleRPCharacters and key) then return nil end
    local c = TurtleRPCharacters[ns.FirstName(key)]
    local n = c and c.full_name
    if type(n) == "string" and n ~= "" then return n end
    return nil
end

---------------------------------------------------------------------------
-- Messages to other players
---------------------------------------------------------------------------
ns.CHANNEL_NAME = "CollaredNet"
-- the game's own SendChatMessage, taken before anything wraps it (Gag.lua
-- garbles a gagged slave's chat; Collared's hidden lines must go out as they are)
local SendChat = SendChatMessage
local MARK = "~C"          -- starts every hidden channel line
local LINE = 230           -- encoded characters of message per line

-- Chat lines only carry plain characters, and a drunk character's "s"
-- turns into "sh". So "s" travels as "`", a space as "_", and anything
-- else that isn't a letter, digit or a few signs as "~" and two hex digits.
local SAFE = {}
do
    local ok = "ABCDEFGHIJKLMNOPQRTUVWXYZabcdefghijklmnopqrtuvwxyz0123456789!#$&()*+,-./:;<=>?@[]{}"
    for i = 1, string.len(ok) do SAFE[string.sub(ok, i, i)] = true end
end
local function Encode(s)
    return (string.gsub(s, "(.)", function(c)
        if SAFE[c] then return c end
        if c == "s" then return "`" end
        if c == " " then return "_" end
        return string.format("~%02x", string.byte(c))
    end))
end
local function Decode(s)
    s = string.gsub(s, "`", "s")
    s = string.gsub(s, "_", " ")
    return (string.gsub(s, "~(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end
ns.EncodeLine, ns.DecodeLine = Encode, Decode

local function ChannelIndex()
    local id = GetChannelName(ns.CHANNEL_NAME)
    if id and id > 0 then return id end
    return nil
end

-- Is this player in my party or raid?
local function GroupHas(name)
    local raid = ns.InRaid()
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if UnitExists(u) and ns.SameName(UnitName(u), name) then return raid and "RAID" or "PARTY" end
    end
    return nil
end

-- Hidden channel lines: a few a second at most, so the server never
-- mutes the character for spam.
local BURST, PER_SECOND = 12, 5
local budget, budgetAt = BURST, 0
local function Spend(n)
    local now = GetTime()
    budget = math.min(BURST, budget + (now - budgetAt) * PER_SECOND)
    budgetAt = now
    if budget < n then return false end
    budget = budget - n
    return true
end

local function ChannelLines(text, to)
    local idx = ChannelIndex()
    if not idx then return false end
    local data = Encode(text)
    local head = MARK .. (to and "1" or "0")
    local addr = to and Encode(ns.FirstName(to) or to) or ""
    -- lines of up to LINE characters, never cutting a ~xx escape in two
    local parts, pos, len = {}, 1, string.len(data)
    while pos <= len do
        local stop = pos + LINE - 1
        if stop < len then
            local t = string.find(string.sub(data, stop - 1, stop), "~", 1, true)
            if t then stop = stop + t - 3 end
        end
        table.insert(parts, string.sub(data, pos, stop))
        pos = stop + 1
    end
    if not parts[1] then parts[1] = "" end
    local lines, n = {}, table.getn(parts)
    for i = 1, n do table.insert(lines, head .. (i < n and "+" or ".") .. addr .. "^" .. parts[i]) end
    if not Spend(table.getn(lines)) then return false end
    for i = 1, table.getn(lines) do SendChat(lines[i], "CHANNEL", nil, idx) end
    return true
end

-- Sends one addon message (Net.lua's pieces). True if it went (or was
-- dropped for good); false to try again a moment later.
function ns.AddonSend(prefix, text, chatType, target)
    if chatType == "WHISPER" then
        if ns.EXT.addonWhisper then
            SendAddonMessage(prefix, text, "WHISPER", target)
            return true
        end
        local group = GroupHas(target)
        if group then
            SendAddonMessage("CollaredTo", Encode(ns.FirstName(target) or target) .. "^" .. text, group)
            return true
        end
        return ChannelLines(text, target)
    elseif chatType == "CHANNEL" then
        return ChannelLines(text, nil)
    end
    SendAddonMessage(prefix, text, chatType)
    return true
end
function ns.RegisterPrefix() end

-- Hidden channel lines in (by sender), put back together. A line that
-- never got its end is let go after 30 seconds.
local partial = {}   -- [sender .. kind] = { data, at }
local function FromChannel(text, sender)
    if not text or string.sub(text, 1, 2) ~= MARK then return end
    -- a drunk character's line ends in " ...hic!"
    if SLURRED_SPEECH then
        local hic = ns.match(SLURRED_SPEECH, "%%s(.+)$")
        if hic then
            local at = string.find(text, hic, 1, true)
            if at then text = string.sub(text, 1, at - 1) end
        end
    end
    local kind, more, addr, data = ns.match(text, "^~C([01])([%+%.])([^%^]*)%^(.*)$")
    if not kind then return end
    if kind == "1" and not ns.SameName(Decode(addr), ns:Me()) then return end
    local k = sender .. kind
    local now = GetTime()
    local p = partial[k]
    if not p or now - p.at > 30 then p = { data = "" }; partial[k] = p end
    p.at = now
    p.data = p.data .. data
    if more == "+" then return end
    local whole = p.data
    partial[k] = nil
    if ns.Net then ns.Net:Receive("Collared", Decode(whole), kind == "1" and "WHISPER" or "CHANNEL", sender) end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("CHAT_MSG_CHANNEL")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
local probeAt
frame:SetScript("OnEvent", function()
    if event == "CHAT_MSG_CHANNEL" then
        if string.lower(arg9 or "") == string.lower(ns.CHANNEL_NAME) then
            FromChannel(arg1, arg2)
        end
    elseif event == "CHAT_MSG_ADDON" then
        if arg1 == "CollaredProbe" and arg3 == "WHISPER" then
            ns.EXT.addonWhisper = true
        elseif arg1 == "CollaredTo" then
            local addr, body = ns.match(arg2 or "", "^([^%^]*)%^(.*)$")
            if addr and ns.SameName(Decode(addr), ns:Me()) and ns.Net then
                ns.Net:Receive("Collared", body, "WHISPER", arg4)
            end
        end
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        mapSet = nil
    elseif event == "PLAYER_ENTERING_WORLD" then
        mapSet = nil
        -- the extensions this client has
        ns.EXT.superwow = (SUPERWOW_VERSION ~= nil or SUPERWOW_STRING ~= nil) and UnitPosition ~= nil
        ns.EXT.unitxp = type(UnitXP) == "function"
        ns.EXT.nampower = type(GetNampowerVersion) == "function"
        ns.EXT.turtlerp = type(TurtleRPCharacters) == "table"
        ns.HookChatFrames()
        -- can this server carry addon whispers? (one try, to myself)
        if not probeAt then
            probeAt = GetTime()
            pcall(SendAddonMessage, "CollaredProbe", "1", "WHISPER", UnitName("player"))
        end
    end
end)

-- Hidden lines never show: the channel's lines and notices, and "CollaredTo"
-- has no chat line to begin with.
local function OurChannel(_, _, a1, a2, a3, a4, a5, a6, a7, a8, a9)
    local name = string.lower(ns.CHANNEL_NAME)
    if a9 and string.lower(a9) == name then return true end
    if a4 and string.find(string.lower(a4), name, 1, true) then return true end
    return false
end
ns.AddChatFilter("CHAT_MSG_CHANNEL", OurChannel)
ns.AddChatFilter("CHAT_MSG_CHANNEL_NOTICE", OurChannel)
ns.AddChatFilter("CHAT_MSG_CHANNEL_NOTICE_USER", OurChannel)
ns.AddChatFilter("CHAT_MSG_CHANNEL_JOIN", OurChannel)
ns.AddChatFilter("CHAT_MSG_CHANNEL_LEAVE", OurChannel)

function ns.JoinHiddenChannel()
    if ChannelIndex() then return true end
    JoinChannelByName(ns.CHANNEL_NAME)
    return false
end
