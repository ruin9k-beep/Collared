-- Collared: the master's Spank panel (UI:GamePanel). Their portrait, four
-- powers, how much it stings as their Collared last reported it (fading as
-- it does on their side), how they took the last spank, and pants down /
-- back up. Roleplay first: no numbers here.

local ns = Collared
local UI = ns.UI
local S = {}
ns.SpankWindow = S

local f

local function Build()
    f = UI:GamePanel("CollaredSpank", "Spank", 352, { 0.08, 0.06, 0.05, 1 }, function() S:Refresh() end)
    local list = {}
    for _, p in ipairs(ns.Spank.POWERS) do table.insert(list, { p.id, p.label }) end
    f.powers = f:Choices(list, -168, function(bond, id) ns.MasterActions.Try(ns.Spank:Order(bond, id)) end)
    f.pants = UI:Button(f, "", 292, 30, function()
        if f.bond then ns.MasterActions.Try(ns.Strip:Pants(f.bond, not ns.Strip.pants[f.bond.id])) end
    end)
    f.pants:SetPoint("TOPLEFT", 14, -272)
    f.pants.tip = "Their leg armor comes off into their bags (if there's room), and the same piece goes back on."
end

function S:Open(b)
    if not f then Build() end
    f:Open(b)
end

function S:Refresh()
    if not f or not f:IsShown() then return end
    local bond = f.bond
    if not (bond and ns.Bonds:Get(bond.id)) then f:Hide() return end
    -- the master's words for it all (Options > Words)
    local n = ns.Spank:Names(bond)
    local down = ns.Strip.pants[bond.id]
    f:Header(ns.Spank.Cap(n.spank), down and (n.pants .. " down") or "dressed")
    for _, b in ipairs(f.powers) do b:SetLabel(n["power" .. b.id]); b.sub:SetText(n["power" .. b.id .. "flavor"]) end
    f.note:SetText(ns.Spank:Say(bond, "spanknote"))
    local seen = ns.Spank.seen[bond.id]
    local st = ns.Spank:Now(seen, bond)
    local r, g, b = ns.Spank:Color(st)
    f:SetMeter(st, ns.Spank.MAX, ns.Spank:Word(st, bond), r, g, b)
    if st > 0 then f:SetReaction(seen.line or nil, "")
    else f:SetReaction(nil, ns.Spank:Say(bond, seen and "spankfaded" or "spankwaiting")) end
    local active = ns.Bonds:Active(bond)
    for _, p in ipairs(f.powers) do if active then p:Enable() else p:Disable() end end
    local pr = ns.Tokens:PronounsOf(bond.partner)
    f.pants:SetLabel(down and ("Let " .. pr.him .. " pull " .. pr.his .. " " .. n.pants .. " up") or ("Pull " .. pr.his .. " " .. n.pants .. " down"))
    if active then f.pants:Enable() else f.pants:Disable() end
end

ns:Listen("STING_CHANGED", function() S:Refresh() end)
ns:Listen("BOND_CHANGED", function() S:Refresh() end)
