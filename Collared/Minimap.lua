-- Collared: the minimap button. Left-click: Collared; right-click: Options;
-- drag to move it around the minimap.

local ns = Collared

local b = ns.CreateFrame("Button", "CollaredMinimapButton", Minimap)
b:SetSize(31, 31)
b:SetFrameStrata("MEDIUM")
b:SetFrameLevel(8)
b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
b:RegisterForDrag("LeftButton")
b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
local overlay = b:CreateTexture(nil, "OVERLAY")
overlay:SetSize(53, 53)
overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
overlay:SetPoint("TOPLEFT")
local bg = b:CreateTexture(nil, "BACKGROUND")
bg:SetSize(20, 20)
bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
bg:SetPoint("TOPLEFT", 7, -5)
local icon = b:CreateTexture(nil, "ARTWORK")
icon:SetSize(20, 20)
icon:SetTexture("Interface\\Icons\\INV_Jewelry_Necklace_07")
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
icon:SetPoint("TOPLEFT", 6, -6)

local function Place()
    local a = math.rad(ns.db and ns.db.options.minimap.angle or 215)
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * 80, math.sin(a) * 80)
end

b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local s = Minimap:GetEffectiveScale()
        ns.db.options.minimap.angle = math.deg(math.atan2(cy / s - my, cx / s - mx))
        Place()
    end)
end)
b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
b:SetScript("OnClick", function(_, mouse)
    if mouse == "RightButton" then ns.Options:Toggle() else ns.MainWindow:Toggle() end
end)
b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Collared", 0.91, 0.78, 0.42)
    GameTooltip:AddLine("Left-click: open Collared", 1, 1, 1)
    GameTooltip:AddLine("Right-click: open options", 1, 1, 1)
    GameTooltip:Show()
end)
b:SetScript("OnLeave", function() GameTooltip:Hide() end)

Place()   -- a spot right away; the saved one once the saved data is in
ns:Listen("DB_READY", function()
    Place()
    if ns.db.options.minimap.hide then b:Hide() end
end)
ns:Listen("LOGIN", function() Place() end)

-- Public toggle used by /collared minimap (and any future UI).
function ns.MinimapRefresh()
    if not b then return end
    if ns.db and ns.db.options.minimap.hide then
        b:Hide()
    else
        Place()
        b:Show()
    end
end
