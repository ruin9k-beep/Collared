-- Collared: the master's Weights panel. Their portrait, the four weights, how
-- tired the hold is making them as their Collared last reported it (it
-- follows along while the weight is held and fades once it's set down), and
-- how they took the last thing that happened while holding.

local ns = Collared
local UI = ns.UI
local C = UI.C
local S = {}
ns.HoldingWindow = S

local f, bond
local STALE = 10   -- seconds without a report before the hold is assumed over

local REACTION = { 1, 0.5, 0.25 }     -- (emote color)

local function Build()
    f = UI:Window("CollaredHolding", 320, 470, "Weights")
    f.portrait = ns.Portraits:Create(f, 44, 44)
    f.portrait:SetPoint("TOPLEFT", 14, -46)
    f.who = UI:Text(f, 13, C.text); f.who:SetPoint("TOPLEFT", 68, -52); f.who:SetWidth(238); f.who:SetWordWrap(false)
    f.state = UI:Text(f, 11, C.muted); f.state:SetPoint("TOPLEFT", 68, -70); f.state:SetWidth(238); f.state:SetWordWrap(false)

    f.meter = UI:Frame(f, 292, 22, { 0.09, 0.07, 0.04, 1 }, C.panelBorder)
    f.meter:SetPoint("TOPLEFT", 14, -100)
    if f.meter.SetClipsChildren then f.meter:SetClipsChildren(true) end   -- the fill never shows past the bar
    f.fill = f.meter:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT", 1, -1); f.fill:SetPoint("BOTTOMLEFT", 1, 1)
    f.fill:SetColorTexture(1, 1, 1, 1)
    f.meterText = UI:Text(f.meter, 12, C.text, "CENTER"); f.meterText:SetPoint("CENTER")
    -- how they took the last thing that happened
    f.reaction = UI:Text(f, 11, REACTION); f.reaction:SetPoint("TOPLEFT", 14, -130); f.reaction:SetWidth(292)
    f.reaction:SetJustifyH("LEFT")

    f.weights = {}
    for i, w in ipairs(ns.Holding.WEIGHTS) do local w = w
        local b = UI:Button(f, w.label, 141, 42, function()
            if bond then ns.MasterActions.Try(ns.Holding:Order(bond, w.id)) end
        end, i >= 3 and "bad" or nil)
        b:SetPoint("TOPLEFT", 14 + ns.mod(i - 1, 2) * 151, -168 - math.floor((i - 1) / 2) * 50)
        b.label:ClearAllPoints(); b.label:SetPoint("CENTER", 0, 7)
        b.sub = UI:Text(b, 10, i >= 3 and { 0.90, 0.72, 0.68 } or C.muted, "CENTER")
        b.sub:SetPoint("CENTER", 0, -8); b.sub:SetWidth(133); b.sub:SetWordWrap(false)
        b.w = w
        f.weights[i] = b
    end
    f.down = UI:Button(f, "Let them set it down", 292, 30, function()
        if bond then ns.MasterActions.Try(ns.Holding:SetDown(bond)) end
    end)
    f.down:SetPoint("TOPLEFT", 14, -272)
    f.down.tip = "The tiredness fades soon after the weight is set down."
    -- what they're holding: a TRP3 Extended item, the way the collar can be one
    f.item = UI:Button(f, "", 292, 26, function(self)
        if not bond then return end
        local items = { { label = "Generic - just the " .. ns.Holding:Terms(bond).object,
            fn = function() S:PickItem(nil) end } }
        for _, it in ipairs(ns.Collar:MyItems()) do local it = it
            table.insert(items, { label = it.name, fn = function() S:PickItem(it) end })
        end
        UI:Menu(self, items)
    end)
    f.item:SetPoint("TOPLEFT", 14, -308)

    -- the master's roleplay tools: freeze the value where it stands, or set
    -- it by hand. Both live on the bond, so the slave's side follows at once.
    f.freeze = UI:Button(f, "Freeze tiredness", 143, 26, function()
        if not (bond and ns.Bonds:Get(bond.id)) then return end
        local on = not bond.wtFrozen
        ns.Bonds:Update(bond, { wtFrozen = on }, nil,
            on and "Tiredness is frozen where it stands" or "Tiredness runs again")
        S:UpdateFreeze()
        S:Refresh()
    end)
    f.freeze:SetPoint("TOPLEFT", 14, -344)
    f.freeze.tip = "Hold their tiredness exactly where it is - no build-up, no recovery - until unfrozen"

    f.setRow = UI:Frame(f, 292, 26, { 0.09, 0.07, 0.04, 1 }, C.panelBorder)
    f.setRow:SetPoint("TOPLEFT", 14, -376)
    UI:Label(f.setRow, "Set tiredness to", 10):SetPoint("TOPLEFT", 8, -8)
    f.setEdit = UI:Edit(f.setRow, 46, 20, function(v)
        if not (bond and ns.Bonds:Get(bond.id)) then return end
        ns.Holding:SetTired(bond, v)
        S:Refresh()
    end)
    f.setEdit:SetPoint("TOPLEFT", 104, -3)
    f.setEdit.tip = "0-100, for the sake of the story - their tiredness jumps to it at once"
    f.setGo = UI:Button(f.setRow, "Set", 60, 20, function()
        if not (bond and ns.Bonds:Get(bond.id)) then return end
        ns.Holding:SetTired(bond, f.setEdit:GetText())
        S:Refresh()
    end)
    f.setGo:SetPoint("TOPLEFT", 158, -3)
    f.item.tip = "The TRP3 Extended item they hold, the way a collar can be one. Both sides see its name."
    f.note = UI:Label(f, "Tiredness builds while they hold; it fades soon after.", 10)
    f.note:SetPoint("BOTTOMLEFT", 14, 16); f.note:SetWidth(292)

    local acc = 0
    f:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.1 then return end
        acc = 0
        S:Refresh()
        S:UpdateFreeze()
    end)
end

-- The freeze button's label follows the bond's state; the panel's OnUpdate
-- keeps it honest while the window is open.
function S:UpdateFreeze()
    if not (f and f.freeze and bond) then return end
    f.freeze.label:SetText(bond.wtFrozen and "Unfreeze tiredness" or "Freeze tiredness")
end

function S:Open(b)
    if not b or b.role ~= "master" then return end
    if not f then Build() end
    bond = b
    f:Show()
    S:Refresh()
    S:UpdateFreeze()
end

-- The item they hold: a TRP3 Extended one (its name is what both sides see),
-- or none - the weight on its own. Shared like any other bond setting.
function S:PickItem(it)
    if not (bond and ns.Bonds:Get(bond.id)) then return end
    local name = it and it.name
    ns.Bonds:Update(bond, { weightItem = it and { name = name, icon = it.icon } or false }, nil,
        name and ("The weight they hold is now: " .. name) or "The weight they hold is generic again")
    S:Refresh()
end

function S:Refresh()
    if not f or not f:IsShown() then return end
    if not (bond and ns.Bonds:Get(bond.id)) then f:Hide() return end
    local seen = ns.Holding.seen[bond.id]
    local holding = seen and seen.w and (GetTime() - (seen.at or 0) < STALE)
    local terms = ns.Holding:Terms(bond)
    f.who:SetText(ns.Tokens:Name(bond.partner))
    local w = holding and ns.Holding.BY_ID[seen.w]
    local iname = bond.weightItem and bond.weightItem.name
    if iname and #iname > 34 then iname = string.sub(iname, 1, 33) .. ".." end
    f.state:SetText(ns.Bonds:TitleLine(bond) .. " - " ..
        (w and (("the %s is up%s"):format(terms.object, iname and (" - " .. iname) or ""))
            or ("no " .. terms.object)))
    f.item:SetLabel(("The %s: %s"):format(terms.object, bond.weightItem and bond.weightItem.name or "generic"))
    for _, b in ipairs(f.weights) do b.sub:SetText(ns.Holding:Flavor(b.w, bond)) end
    f.down:SetLabel("Let them " .. terms.setdown)
    f.down.tip = terms.tired .. " fades soon after the " .. terms.object .. " is " .. terms.setdown .. "."
    f.note:SetText(terms.tired .. " builds while they hold a " .. terms.object .. "; it fades soon after.")
    f.portrait:SetKey(bond.partner)
    local t = ns.Holding:Now(seen)
    if t > 0 then
        f.fill:SetWidth(math.max(1, (f.meter:GetWidth() - 2) * math.min(t, ns.Holding.MAX) / ns.Holding.MAX))
        f.fill:SetVertexColor(ns.Holding:Color(t))
        f.fill:Show()
    else
        f.fill:Hide()
    end
    f.meterText:SetText(ns.Holding:Word(t, bond))
    if seen and seen.line then
        f.reaction:SetTextColor(unpack(REACTION))
        f.reaction:SetText(ns.Tokens:Names(seen.line))
    else
        f.reaction:SetTextColor(unpack(C.muted))
        f.reaction:SetText(holding and ("The " .. terms.object .. " is up, for now.")
            or (seen and ("The " .. terms.tired .. " has faded.") or "They're waiting to see what you'll do."))
    end
    local active = ns.Bonds:Active(bond)
    for _, b in ipairs(f.weights) do if active then b:Enable() else b:Disable() end end
    if holding then f.down:Enable() else f.down:Disable() end
end

ns:Listen("TIRED_CHANGED", function() S:Refresh() end)
ns:Listen("BOND_CHANGED", function() S:Refresh() end)
