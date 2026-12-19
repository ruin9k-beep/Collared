-- Collared: the master's Spank panel. Their portrait, four powers, how
-- much it stings as their Collared last reported it (fading as it does on
-- their side), how they took the last spank, and pants down / back up.

local ns = Collared
local UI = ns.UI
local C = UI.C
local S = {}
ns.SpankWindow = S

local f, bond

-- Roleplay first: no numbers here. A word and the bar's red say how much it
-- stings, the line under it is how they took the last one, and their
-- portrait reacts.
local REACTION = { 1, 0.5, 0.25 }     -- (emote color)

local function Build()
    f = UI:Window("CollaredSpank", 320, 352, "Spank")
    f.portrait = ns.Portraits:Create(f, 44, 44)
    f.portrait:SetPoint("TOPLEFT", 14, -46)
    f.who = UI:Text(f, 13, C.text); f.who:SetPoint("TOPLEFT", 68, -52); f.who:SetWidth(238); f.who:SetWordWrap(false)
    f.state = UI:Text(f, 11, C.muted); f.state:SetPoint("TOPLEFT", 68, -70); f.state:SetWidth(238); f.state:SetWordWrap(false)

    f.meter = UI:Frame(f, 292, 22, { 0.08, 0.06, 0.05, 1 }, C.panelBorder)
    f.meter:SetPoint("TOPLEFT", 14, -100)
    if f.meter.SetClipsChildren then f.meter:SetClipsChildren(true) end   -- the fill never shows past the bar
    f.fill = f.meter:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT", 1, -1); f.fill:SetPoint("BOTTOMLEFT", 1, 1)
    f.fill:SetColorTexture(1, 1, 1, 1)
    f.meterText = UI:Text(f.meter, 12, C.text, "CENTER"); f.meterText:SetPoint("CENTER")
    -- how they took the last one
    f.reaction = UI:Text(f, 11, REACTION); f.reaction:SetPoint("TOPLEFT", 14, -130); f.reaction:SetWidth(292)
    f.reaction:SetJustifyH("LEFT")

    f.powers = {}
    for i, p in ipairs(ns.Spank.POWERS) do local p = p
        local b = UI:Button(f, p.label, 141, 42, function()
            if bond then ns.MasterActions.Try(ns.Spank:Order(bond, p.id)) end
        end, i >= 3 and "bad" or nil)
        b:SetPoint("TOPLEFT", 14 + ns.mod(i - 1, 2) * 151, -168 - math.floor((i - 1) / 2) * 50)
        b.label:ClearAllPoints(); b.label:SetPoint("CENTER", 0, 7)
        b.sub = UI:Text(b, 10, i >= 3 and { 0.90, 0.72, 0.68 } or C.muted, "CENTER")
        b.sub:SetPoint("CENTER", 0, -8); b.sub:SetWidth(133); b.sub:SetWordWrap(false)
        b.sub:SetText(p.flavor)
        f.powers[i] = b
    end
    f.pants = UI:Button(f, "Pull their pants down", 292, 30, function()
        if bond then ns.MasterActions.Try(ns.Strip:Pants(bond, not ns.Strip.pants[bond.id])) end
    end)
    f.pants:SetPoint("TOPLEFT", 14, -272)
    f.pants.tip = "Their leg armor comes off into their bags (if there's room), and the same piece goes back on."
    f.note = UI:Label(f, "The sting fades soon after you stop.", 10)
    f.note:SetPoint("BOTTOMLEFT", 14, 16); f.note:SetWidth(292)

    local acc = 0
    f:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.1 then return end
        acc = 0
        S:Refresh()
    end)
end

function S:Open(b)
    if not b or b.role ~= "master" then return end
    if not f then Build() end
    bond = b
    f:Show()
    S:Refresh()
end

function S:Refresh()
    if not f or not f:IsShown() then return end
    if not (bond and ns.Bonds:Get(bond.id)) then f:Hide() return end
    local down = ns.Strip.pants[bond.id]
    f.who:SetText(ns.Tokens:Name(bond.partner))
    f.state:SetText(ns.Bonds:TitleLine(bond) .. " - " .. (down and "pants down" or "dressed"))
    f.portrait:SetKey(bond.partner)
    local seen = ns.Spank.seen[bond.id]
    local st = ns.Spank:Now(seen)
    if st > 0 then
        f.fill:SetWidth(math.max(1, (f.meter:GetWidth() - 2) * math.min(st, ns.Spank.MAX) / ns.Spank.MAX))
        f.fill:SetVertexColor(ns.Spank:Color(st))
        f.fill:Show()
        f.reaction:SetTextColor(unpack(REACTION))
        f.reaction:SetText(seen.line and ns.Tokens:Names(seen.line) or "")
    else
        f.fill:Hide()
        f.reaction:SetTextColor(unpack(C.muted))
        f.reaction:SetText(seen and "The sting has faded." or "They're waiting to see what you'll do.")
    end
    f.meterText:SetText(ns.Spank:Word(st))
    local active = ns.Bonds:Active(bond)
    for _, b in ipairs(f.powers) do if active then b:Enable() else b:Disable() end end
    local pr = ns.Tokens:PronounsOf(bond.partner)
    f.pants:SetLabel(down and ("Let " .. pr.him .. " pull " .. pr.his .. " pants up") or ("Pull " .. pr.his .. " pants down"))
    if active then f.pants:Enable() else f.pants:Disable() end
end

ns:Listen("STING_CHANGED", function() S:Refresh() end)
ns:Listen("BOND_CHANGED", function() S:Refresh() end)
