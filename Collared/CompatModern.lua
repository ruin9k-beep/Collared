-- Collared: WoW Forever (the modern client). Listed only in
-- Collared_Mainline.toc; the 1.12 client reads Collared.toc and loads
-- Compat112.lua instead. The shared files call what differs between the two
-- clients through ns; on Forever these are the game's own functions, used
-- exactly as Collared always has.

Collared = Collared or {}
local ns = Collared

ns.FLAVOR = "WoW Forever"
ns.IS112 = false
ns.EXT = {}

---------------------------------------------------------------------------
-- Lua
---------------------------------------------------------------------------
function ns.getn(t) return #t end
ns.match = string.match
ns.gmatch = string.gmatch

---------------------------------------------------------------------------
-- Frames, timers, hooks, chat filters
---------------------------------------------------------------------------
function ns.CreateFrame(kind, name, parent, template) return CreateFrame(kind, name, parent, template) end
ns.USE_C_TIMER = true

-- Both stand down while Collared is off (battlegrounds, and raids if set):
-- nothing of Collared's runs on chat or on the game's functions there.
function ns.HookGlobal(name, fn)
    if _G[name] then hooksecurefunc(name, function(...) if not ns.suspended then return fn(...) end end) end
end

function ns.AddChatFilter(ev, fn)
    if ChatFrame_AddMessageEventFilter then
        ChatFrame_AddMessageEventFilter(ev, function(...) if ns.suspended then return false end return fn(...) end)
    end
end
function ns.HookChatFrames() end

---------------------------------------------------------------------------
-- Groups, friends, units
---------------------------------------------------------------------------
function ns.InRaid() return IsInRaid and IsInRaid() or false end
function ns.InGroup() return IsInGroup and IsInGroup() or false end
function ns.InCombatLockdown() return InCombatLockdown and InCombatLockdown() or false end
function ns.UnitGUID(unit) return unit and UnitGUID and UnitGUID(unit) or nil end
function ns.GroupRosterEvents() return { "GROUP_ROSTER_UPDATE" } end

function ns.IsFriend(key, guid)
    if guid then
        if C_FriendList and C_FriendList.IsFriend and C_FriendList.IsFriend(guid) then return true end
        if C_BattleNet and C_BattleNet.GetGameAccountInfoByGUID and C_BattleNet.GetGameAccountInfoByGUID(guid) then return true end
    end
    if C_FriendList and C_FriendList.GetNumFriends and C_FriendList.GetFriendInfoByIndex then
        for i = 1, C_FriendList.GetNumFriends() or 0 do
            local info = C_FriendList.GetFriendInfoByIndex(i)
            if info and (info.guid == guid and guid or ns.SameName(info.name, key)) then return true end
        end
    end
    return false
end

function ns.Emote(token, target)
    if C_ChatInfo and C_ChatInfo.PerformEmote then return pcall(C_ChatInfo.PerformEmote, token, target) end
    if DoEmote then return pcall(DoEmote, token, target) end
    return false, "no emote function"
end

function ns.AddonVersion()
    return (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("Collared", "Version"))
        or (GetAddOnMetadata and GetAddOnMetadata("Collared", "Version"))
end

function ns.SetBindingClick(key, button, mouse)
    if SetBindingClick then return SetBindingClick(key, button, mouse) end
end

function ns.CanDualWield()
    if CanDualWield then return CanDualWield() end
    return true
end

---------------------------------------------------------------------------
-- Items, bags and gear
---------------------------------------------------------------------------
function ns.LinkID(link) return link and tonumber(string.match(link, "item:(%d+)")) or nil end

-- name, quality, equip location, icon
function ns.ItemInfo(id)
    if not id then return nil end
    local name, _, quality, _, _, _, _, _, equipLoc, icon
    if GetItemInfo then name, _, quality, _, _, _, _, _, equipLoc, icon = GetItemInfo(id) end
    if (not equipLoc or equipLoc == "") and GetItemInfoInstant then equipLoc = select(4, GetItemInfoInstant(id)) end
    return name, quality, equipLoc, icon
end
function ns.ItemName(id)
    return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id)) or nil
end
function ns.ItemIcon(id)
    if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
    if GetItemIcon then return GetItemIcon(id) end
    return nil
end
function ns.TooltipItem(tip, id) tip:SetItemByID(id) end

function ns.BagSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
function ns.BagLink(bag, slot)
    local getLink = (C_Container and C_Container.GetContainerItemLink) or GetContainerItemLink
    return getLink and getLink(bag, slot) or nil
end
function ns.PickupBag(bag, slot)
    if C_Container and C_Container.PickupContainerItem then C_Container.PickupContainerItem(bag, slot)
    elseif PickupContainerItem then PickupContainerItem(bag, slot) end
end

-- id, count, quality, bound, quest item, icon
function ns.BagItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if not info then return nil end
        local quest = C_Container.GetContainerItemQuestInfo and C_Container.GetContainerItemQuestInfo(bag, slot)
        return info.itemID, info.stackCount or 1, info.quality or 1, info.isBound, quest and quest.isQuestItem, info.iconFileID
    end
    if GetContainerItemInfo then
        local icon, count, _, quality, _, _, _, _, _, itemID, bound = GetContainerItemInfo(bag, slot)
        if not itemID then return nil end
        return itemID, count or 1, quality or 1, bound, false, icon
    end
end

-- How many free slots, and the bag's family (0: an ordinary bag).
function ns.BagFree(bag)
    local getFree = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    local family = 0
    if getFree then family = select(2, getFree(bag)) or 0 end
    local free = 0
    for slot = 1, ns.BagSlots(bag) do
        if not ns.BagItem(bag, slot) then free = free + 1 end
    end
    return free, family
end

function ns.GearID(slot) return GetInventoryItemID and GetInventoryItemID("player", slot) or nil end

function ns.SetTradeMoney(copper) if SetTradeMoney then SetTradeMoney(copper) end end

---------------------------------------------------------------------------
-- Where am I? The same way BloomRoute finds its way on WoW Forever: the map
-- I'm on and my spot on it (0-1), turned into yards with the map's real
-- size. x grows to the east, y to the south.
---------------------------------------------------------------------------
local sizeCache = {}
local function MapSize(map)
    local c = sizeCache[map]
    if c then return c.w, c.h end
    local w, h = 4000, 2666.67
    if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ok, _, p0 = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(0, 0))
        local ok2, _, p1 = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(1, 1))
        if ok and ok2 and p0 and p1 then
            local x0, y0 = p0:GetXY()
            local x1, y1 = p1:GetXY()
            x0, y0, x1, y1 = ns.Plain(x0), ns.Plain(y0), ns.Plain(x1), ns.Plain(y1)
            if x0 and y0 and x1 and y1 and math.abs(y1 - y0) > 1 and math.abs(x1 - x0) > 1 then
                w, h = math.abs(y1 - y0), math.abs(x1 - x0)
            end
        end
    end
    sizeCache[map] = { w = w, h = h }
    return w, h
end
ns.MapSize = MapSize

function ns.MyPosition()
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return nil end
    local map = ns.Plain(C_Map.GetBestMapForUnit("player"))
    if not map then return nil end
    local pos = C_Map.GetPlayerMapPosition(map, "player")
    if not pos then return nil end
    local u, v = pos:GetXY()
    u, v = ns.Plain(u), ns.Plain(v)
    if not u or not v or (u == 0 and v == 0) then return nil end
    local w, h = MapSize(map)
    return map, u * w, v * h
end
function ns.ZoneChanged() end

function ns.PlayerFacing() return GetPlayerFacing and ns.Plain(GetPlayerFacing()) or nil end
function ns.UnitDistance() return nil end
function ns.RPName() return nil end   -- TRP3 names come from Tokens.lua

---------------------------------------------------------------------------
-- Messages to other players
---------------------------------------------------------------------------
ns.CHANNEL_NAME = "CollaredNet"

function ns.RegisterPrefix(p)
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then C_ChatInfo.RegisterAddonMessagePrefix(p) end
end

-- Sends one addon message. True if it went; false if the game is
-- throttling it (Net.lua keeps it and tries again).
function ns.AddonSend(prefix, text, chatType, target)
    local send = C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
    local ok, result = pcall(send, prefix, text, chatType, target)
    local R = Enum and Enum.SendAddonMessageResult or {}
    if ok and (result == R.AddonMessageThrottle or result == R.ChannelThrottle) and result ~= nil then return false end
    return true
end

function ns.JoinHiddenChannel()
    if GetChannelName(ns.CHANNEL_NAME) > 0 then return true end
    local join = JoinTemporaryChannel or JoinChannelByName
    if join then pcall(join, ns.CHANNEL_NAME) end
    return false
end
