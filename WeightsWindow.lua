-- Collared: the master's Weights panel. Their portrait, the four weights, how
-- tired the hold is making them as their Collared last reported it (it
-- follows along while the weight is held and fades once it's set down), and
-- how they took the last thing that happened while holding.

local ns = Collared
local UI = ns.UI
local C = UI.C
local S = {}
ns.WeightsWindow = S

local f
local STALE = 10   -- seconds without a report before the hold is assumed over

local function Build()
    f = UI:GamePanel("CollaredWeights", "Weights", 478, { 0.09, 0.07, 0.04, 1 }, function() S:Refresh() end)

    -- where it's held (the master's place words, Options > Words)
    f.placeLabel = UI:Label(f, "Held", 11); f.placeLabel:SetPoint("TOPLEFT", 14, -166)
    f.place = UI:Button(f, "", 240, 22, function(self)
        local bond = f.bond
        if not bond then return end
        local items = {}
        for _, p in ipairs(ns.Weights.PLACES) do local p = p
            table.insert(items, { label = ns.Weights:PlaceWords(bond, p).placename, fn = function()
                bond.wtplace = p
                -- already holding: move it there
                local seen = ns.Weights.seen[bond.id]
                if seen and seen.w and GetTime() - (seen.at or 0) < STALE and seen.p ~= p then
                    ns.MasterActions.Try(ns.Weights:Order(bond, seen.w, p))
                end
                S:Refresh()
            end })
        end
        UI:Menu(self, items)
    end, "chip")
    f.place:SetPoint("TOPLEFT", 66, -162)
    f.place.tip = "Where they hold it. Picking a new place while they hold moves it there."

    local list = {}
    for _, w in ipairs(ns.Weights.WEIGHTS) do table.insert(list, { w.id, w.label }) end
    f.weights = f:Choices(list, -194, function(bond, id) ns.MasterActions.Try(ns.Weights:Order(bond, id, bond.wtplace)) end)
    f.down = UI:Button(f, "", 292, 30, function()
        if f.bond then ns.MasterActions.Try(ns.Weights:SetDown(f.bond)) end
    end)
    f.down:SetPoint("TOPLEFT", 14, -298)

    f.freeze = UI:Button(f, "", 292, 24, function()
        if f.bond then ns.MasterActions.Try(ns.Weights:Freeze(f.bond, not ns.Weights:Frozen(f.bond))) end
    end, "chip")
    f.freeze:SetPoint("TOPLEFT", 14, -336)
    f.setLabel = UI:Label(f, "", 11); f.setLabel:SetPoint("TOPLEFT", 14, -374)
    f.setTo = UI:Button(f, "Set", 60, 22, function()
        if f.bond then ns.MasterActions.Try(ns.Weights:SetTired(f.bond, f.setEdit:GetText())) end
        f.setEdit:ClearFocus()
    end)
    f.setTo:SetPoint("TOPRIGHT", -14, -369)
    f.setEdit = UI:Edit(f, 60, 22, nil, true)
    f.setEdit:SetPoint("RIGHT", f.setTo, "LEFT", -6, 0)
end

function S:Open(b)
    if not f then Build() end
    f:Open(b)
end

function S:Refresh()
    if not f or not f:IsShown() then return end
    local bond = f.bond
    if not (bond and ns.Bonds:Get(bond.id)) then f:Hide() return end
    local seen = ns.Weights.seen[bond.id]
    local holding = seen and seen.w and (GetTime() - (seen.at or 0) < STALE)
    local n = ns.Weights:Names(bond)
    local Cap = ns.Weights.Cap
    f:Header(Cap(n.weights), holding
        and (n.holding .. " " .. n[seen.w .. "Flavor"] .. " " .. ns.Tokens:Names(ns.Tokens:Render("{place}", ns.Tokens:Context(bond))))
        or ("not " .. n.holding .. " anything"))
    f.place:SetLabel(ns.Weights:PlaceWords(bond, bond.wtplace).placename .. " " .. UI.ICON.down)
    local cfg = ns.Weights:Cfg(bond)
    for _, b in ipairs(f.weights) do
        b:SetLabel(n[b.id]); b.sub:SetText(n[b.id .. "Flavor"])
        local sz = cfg.sizes[b.id]
        b:SetAlpha(sz.off and 0.35 or 1)
        b.tip = sz.off and "This size is turned off in Options > Weights." or (sz.item and ("TRP3 item: " .. sz.item.name) or nil)
    end
    f.down:SetLabel("Let them " .. n.setdown .. " the " .. n.weight)
    f.down.tip = Cap(n.tiredness) .. " fades soon after the " .. n.weight .. " is " .. n.setdownpast .. "."
    local frozen = ns.Weights:Frozen(bond)
    f.freeze:SetLabel(Cap(frozen and n.unfreeze or n.freeze) .. " " .. n.tiredness)
    f.setLabel:SetText("Set " .. n.tiredness .. " to")
    f.setEdit.tip = "Enter a number from 0 to " .. cfg.cap .. ". " .. n.straining .. " starts at " .. cfg.straining .. " and " .. n.failing .. " starts at " .. cfg.failing .. ". They " .. n.giveup .. " at " .. cfg.giveUp .. "."
    f.note:SetText(frozen and (Cap(n.tiredness) .. " is " .. n.frozen .. ".") or Cap(n.tiredness) .. " builds while they " .. n.hold .. " the " .. n.weight .. " and fades after they stop.")
    local t = ns.Weights:Now(seen, bond)
    local r, g, b = ns.Weights:Color(t)
    f:SetMeter(t, ns.Weights.MAX, ns.Weights:Word(t, bond), r, g, b)
    f:SetReaction(seen and seen.line or nil, ns.Weights:Say(bond, holding and "panelholding" or (seen and "panelfaded" or "panelwaiting")))
    local active = ns.Bonds:Active(bond)
    for _, b in ipairs(f.weights) do if active and not cfg.sizes[b.id].off then b:Enable() else b:Disable() end end
    for _, b in ipairs({ f.freeze, f.setTo }) do if active then b:Enable() else b:Disable() end end
    if holding then f.down:Enable() else f.down:Disable() end
end

ns:Listen("TIRED_CHANGED", function() S:Refresh() end)
ns:Listen("BOND_CHANGED", function() S:Refresh() end)
