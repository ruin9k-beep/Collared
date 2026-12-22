-- Collared: 3D portraits of players. The game only has a model for players
-- it can see (nearby, or in your group); anyone else gets a silhouette and
-- "not nearby". Every shown portrait checks again every two seconds.
--   local p = ns.Portraits:Create(parent, w, h, body)
--   p:SetKey("First Last")  (or ns:Me())

local ns = Collared
local Portraits = { all = {} }
ns.Portraits = Portraits

local SILHOUETTE = "Interface\\CharacterFrame\\TempPortrait"

local function Frame(m, body)
    if body then
        if m.SetPortraitZoom then m:SetPortraitZoom(0) end
        if m.SetCamDistanceScale then m:SetCamDistanceScale(1) end
    else
        if m.SetPortraitZoom then m:SetPortraitZoom(1) else m:SetCamera(0) end
    end
end

local function UnitOf(key)
    if not key then return nil end
    if ns:IsMe(key) then return "player" end
    return ns.Net:UnitFor(key)
end

local function Update(p, force)
    local unit = UnitOf(p.key)
    -- if the client can't tell, just show it -- SetUnit on an unloaded
    -- model is harmless.
    local seen = not UnitIsVisible or (UnitIsVisible(unit) and (not UnitIsConnected or UnitIsConnected(unit)))
    local visible = unit and seen
    if visible then
        if force or p.unit ~= unit or not p.model:IsShown() then
            p.model:Show()
            p.model:SetUnit(unit)
            Frame(p.model, p.body)
            p.settle = 1.5
        end
        p.sil:Hide(); p.far:Hide()
    else
        p.model:Hide()
        p.sil:Show(); p.far:Show()
    end
    p.unit = visible and unit or nil
end

function Portraits:Create(parent, w, h, body)
    local p = ns.UI:Frame(parent, w, h, { 0.13, 0.105, 0.08, 1 }, ns.UI.C.border)
    p.body = body
    p.model = ns.CreateFrame("PlayerModel", nil, p)
    p.model:SetPoint("TOPLEFT", 2, -2)
    p.model:SetPoint("BOTTOMRIGHT", -2, 2)
    p.model:Hide()
    p.sil = p:CreateTexture(nil, "ARTWORK")
    p.sil:SetTexture(SILHOUETTE)
    p.sil:SetPoint("CENTER", 0, 4)
    p.sil:SetSize(math.min(w, h) * 0.7, math.min(w, h) * 0.7)
    p.sil:SetVertexColor(0.45, 0.38, 0.28)
    if p.sil.SetDesaturated then p.sil:SetDesaturated(true) end   -- (some 1.12 builds lack it: the tint alone then)
    p.far = ns.UI:Text(p, 9, ns.UI.C.muted, "CENTER")
    p.far:SetPoint("BOTTOM", 0, 3)
    p.far:SetText(w >= 60 and "not nearby" or "far")   -- (the list's small portraits)
    p.model:SetScript("OnUpdate", function(m, el)
        if p.settle then
            p.settle = p.settle - el
            Frame(m, p.body)
            if p.settle <= 0 then p.settle = nil end
        end
    end)
    p:SetScript("OnShow", function() Update(p, true) end)
    p.SetKey = function(self, key)
        -- windows call this on every refresh: only a new key does anything
        -- (the two-second check follows the player coming and going)
        if self.key == key then return end
        self.key = key
        Update(self, true)
    end
    table.insert(self.all, p)
    return p
end

ns:Every(2, function()
    for _, p in ipairs(Portraits.all) do if p:IsVisible() and p.key then Update(p) end end
end)

-- A slave's game emote (a command obeyed, a forced emote) played on their
-- portraits, by the emote's name the slave's Collared sends ("KNEEL").
local ANIM = { KNEEL = 75, BOW = 66, WAVE = 67, CHEER = 68, DANCE = 69, LAUGH = 70, CRY = 77, BEG = 79, SALUTE = 113 }
function Portraits:Play(key, token)
    local id = ANIM[string.upper(tostring(token or ""))]
    if not id then return end
    for _, p in ipairs(self.all) do local p = p
        if p.key == key and p.model:IsShown() and p:IsVisible() and p.model.SetAnimation then
            p.model:SetAnimation(id)
            ns:After(3, function() if p.model.SetAnimation then p.model:SetAnimation(0) end end)
        end
    end
end
