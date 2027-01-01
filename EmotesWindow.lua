-- Collared: the emotes of one bond, for either partner. Both can reword them
-- or turn them on or off, whoever sends them, and each sees what the other
-- changes (Emotes.lua). The editor is the one from Options > Words.
-- In a mutual bond, two buttons switch between its two collars.

local ns = Collared
local UI = ns.UI
local EW = {}
ns.EmotesWindow = EW

local f, bond

local function Build()
    f = UI:Window("CollaredEmotes", 800, 740, "Emotes")
    f.editor = ns.WordsEditor:Create(f, function() return bond end)
    f.editor:SetPoint("TOPLEFT", 12, -48); f.editor:SetSize(776, 680)
    f.sides = {}
    for _, role in ipairs({ "slave", "master" }) do local role = role
        local b = UI:Button(f.bar, "", 160, 24, function()
            if bond.role ~= role then EW:Open(ns.Mutual:Pair(bond)) end
        end, "tab")
        b:SetPoint("RIGHT", role == "slave" and f.close or f.sides.slave, "LEFT", role == "slave" and -10 or -4, 0)
        f.sides[role] = b
    end
    f.Refresh = function() EW:Refresh() end
end

function EW:Refresh()
    if not f or not f:IsShown() then return end
    if not bond or ns.Bonds:Get(bond.id) ~= bond then f:Hide() return end
    local name = ns.Tokens:Name(bond.partner)
    f.title:SetText("Emotes - " .. name)
    local words, mutual = ns.Mutual:Names(), ns.Mutual:Pair(bond) ~= nil
    for role, b in pairs(f.sides) do
        b:SetShown(mutual)
        b:SetLabel(role == "master" and words.mutualgiven or words.mutualworn)
        UI:StyleButton(b, bond.role == role and "tabOn" or "tab")
    end
    local old = ns.Bonds:TooOld(bond.partner, ns.Emotes.SINCE)
    f.editor.help:SetText(old and ("|cfff2a898These won't sync: " .. old .. ".|r")
        or ("You and " .. name .. " can both change these. Leave a box blank to use the default."))
    f.editor:Refresh()
end

function EW:Open(b)
    if not b or b.status ~= "active" then return end
    if not f then Build() end
    bond = b
    f:Show()
    self:Refresh()
end

-- The partner's changes, new defaults, or the bond ending
ns:Listen("EMOTES_CHANGED", function(id) if bond and id == bond.id then EW:Refresh() end end)
ns:Listen("BOND_CHANGED", function() EW:Refresh() end)
