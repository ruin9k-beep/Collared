-- Collared: a slave's gold, bags and TRP3 inventory, and Take.

local ns = Collared
local UI = ns.UI
local C = UI.C
local I = {}
ns.InspectWindow = I

local f, bond, view = nil, nil, "bags"
local marked, markedT3 = {}, {}

local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 0.8, 0.8, 0.8 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
    [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 } }

local function Icon(id, fallback)
    if fallback then return fallback end
    local icon = ns.ItemIcon(id)
    if icon then return icon end
    if GetItemIcon then return GetItemIcon(id) end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function Data() return bond and ns.Control.inspect[bond.id] end

local function MarkedCount()
    local n = 0
    for _ in pairs(marked) do n = n + 1 end
    local t = 0
    for _ in pairs(markedT3) do t = t + 1 end
    return n, t
end

local function Build()
    f = UI:Window("CollaredInspect", 620, 600, "Inspect")
    f.tabs = {}
    for i, v in ipairs({ { "bags", "Bags" }, { "trp3", "TRP3 inventory" } }) do local v = v
        local b = UI:Button(f, v[2], 130, 26, function() view = v[1]; I:Refresh() end, "tab")
        b:SetPoint("TOPLEFT", 14 + (i - 1) * 136, -46)
        f.tabs[v[1]] = b
    end
    f.ask = UI:Button(f, "Ask again", 90, 24, function() if bond then ns.MasterActions.Try(ns.Control:Inspect(bond)) end end)
    f.ask:SetPoint("TOPRIGHT", -14, -46)
    f.updated = UI:Label(f, "", 11); f.updated:SetPoint("RIGHT", f.ask, "LEFT", -10, 0)

    local gold = UI:Section(f)
    gold:SetPoint("TOPLEFT", 14, -80); gold:SetPoint("TOPRIGHT", -14, -80); gold:SetHeight(40)
    UI:Label(gold, "Gold", 12):SetPoint("LEFT", 12, 0)
    f.gold = UI:Text(gold, 15, C.text); f.gold:SetPoint("LEFT", 52, 0)
    f.takeGold = UI:Edit(gold, 60, 22, nil, true); f.takeGold:SetPoint("RIGHT", -24, 0)
    UI:Label(gold, "g", 12):SetPoint("LEFT", f.takeGold, "RIGHT", 4, 0)
    UI:Label(gold, "Take", 12):SetPoint("RIGHT", f.takeGold, "LEFT", -6, 0)
    f.takeGold:SetScript("OnTextChanged", function() I:Summary() end)
    -- how they're doing: tiredness from holding a weight, the sting of a spanking
    f.state = UI:Text(gold, 12, C.text); f.state:SetPoint("LEFT", 200, 0); f.state:SetWidth(220)
    f.state:SetJustifyH("LEFT")

    -- bag grid
    f.grid = ns.CreateFrame("Frame", nil, f)
    f.grid:SetPoint("TOPLEFT", 14, -132); f.grid:SetSize(592, 370)
    f.slots = {}
    f.gridScroll = 0
    f.grid:EnableMouseWheel(true)
    f.grid:SetScript("OnMouseWheel", function(_, d)
        local d0 = Data()
        local rows = math.ceil(ns.len(d0 and d0.bags or {}) / 8)
        f.gridScroll = math.max(0, math.min(rows - 5, f.gridScroll - d))
        I:Refresh()
    end)
    for i = 1, 40 do
        local b = ns.CreateFrame("Button", nil, f.grid, "BackdropTemplate")
        b:SetSize(66, 66)
        b:SetPoint("TOPLEFT", ns.mod(i - 1, 8) * 74, -math.floor((i - 1) / 8) * 74)
        UI:Backdrop(b, C.field, C.panelBorder, 2)
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 6, -6); b.icon:SetPoint("BOTTOMRIGHT", -6, 6)
        b.count = UI:Text(b, 12, { 1, 1, 1 }, "RIGHT"); b.count:SetPoint("BOTTOMRIGHT", -4, 4)
        b.bound = UI:Text(b, 9, { 0.95, 0.77, 0.73 }); b.bound:SetPoint("TOPLEFT", 4, -3); b.bound:SetText("bound")
        b.check = UI:Text(b, 14, { 0.54, 0.88, 0.44 }, "RIGHT"); b.check:SetPoint("TOPRIGHT", -3, -2); b.check:SetText(UI.ICON.check)
        b:SetScript("OnEnter", function(self)
            if self.item and self.item.id then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                ns.TooltipItem(GameTooltip, self.item.id)
                GameTooltip:Show()
            end
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function(self)
            local it = self.item
            if not it or not it.id or it.bd then return end
            local k = it.b .. ":" .. it.s
            marked[k] = (not marked[k]) and it or nil
            I:Refresh()
        end)
        f.slots[i] = b
    end

    f.t3 = UI:List(f, 30, function(list)
        local r = ns.CreateFrame("Button", nil, list, "BackdropTemplate"); r:SetHeight(28)
        UI:Backdrop(r, C.panel, C.panelBorder)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 4, 0)
        r.name = UI:Text(r, 12, C.text); r.name:SetPoint("LEFT", 32, 0); r.name:SetWidth(440); r.name:SetWordWrap(false)
        r.mark = UI:Text(r, 13, { 0.54, 0.88, 0.44 }, "RIGHT"); r.mark:SetPoint("RIGHT", -8, 0)
        return r
    end, function(r, it)
        r.icon:SetTexture("Interface\\Icons\\" .. (it.i or "INV_Misc_QuestionMark"))
        r.name:SetText((it.n or "?") .. ((it.c or 1) > 1 and ("  x" .. it.c) or "") .. (it.collar and "  |cffa89f8d(collar)|r" or ""))
        r.mark:SetText(markedT3[it.k] and (UI.ICON.check .. " take") or "")
        r:SetScript("OnClick", function()
            if it.collar then return end
            markedT3[it.k] = (not markedT3[it.k]) and true or nil
            I:Refresh()
        end)
    end)
    f.t3:SetPoint("TOPLEFT", 14, -132); f.t3:SetSize(592, 360)
    f.t3empty = UI:Text(f, 12, C.muted, "CENTER"); f.t3empty:SetPoint("TOP", f.t3, "TOP", 0, -40); f.t3empty:SetWidth(560)

    f.summary = UI:Text(f, 12, { 0.72, 0.68, 0.60 }); f.summary:SetPoint("BOTTOMLEFT", 14, 40); f.summary:SetWidth(460)
    f.sub = UI:Label(f, "Items and gold: a trade opens (stand close); it finishes when your slave presses Obey (6 items per trade). TRP3 items come straight across.", 10)
    f.sub:SetPoint("BOTTOMLEFT", 14, 10); f.sub:SetWidth(470)
    f.take = UI:Button(f, "Take", 100, 30, function() I:DoTake() end, "good")
    f.take:SetPoint("BOTTOMRIGHT", -14, 12)
    f.Refresh = function() I:Refresh() end
end

function I:Summary()
    local n, t = MarkedCount()
    local g = tonumber(f.takeGold:GetText()) or 0
    local parts = {}
    if n > 0 then table.insert(parts, n .. " items") end
    if g > 0 then table.insert(parts, g .. "g") end
    if t > 0 then table.insert(parts, t .. " TRP3 items") end
    f.summary:SetText(parts[1] and (table.concat(parts, " + ") .. " marked for Take") or "Click items to mark them for Take.")
    local can = bond and ns.Bonds:Active(bond)
    -- gold or TRP3 items alone are enough: gold opens a trade, TRP3 comes straight across
    if can and ns.getn(parts) > 0 then f.take:Enable() else f.take:Disable() end
    f.take.tip = (not can) and "The collar is off." or (ns.getn(parts) == 0 and "Mark items, TRP3 items or an amount of gold first." or nil)
end

function I:Refresh()
    if not f or not f:IsShown() or not bond then return end
    f.title:SetText("Inspect - " .. ns.Tokens:Name(bond.partner))
    for id, b in pairs(f.tabs) do UI:StyleButton(b, id == view and "tabOn" or "tab") end
    local d = Data()
    f.updated:SetText(not d and "Asking..." or d.why and ("|cfff2a898Refused: " .. d.why .. "|r") or ("Updated " .. date("%H:%M", d.at)))
    f.gold:SetText(d and d.gold and ns.Money(d.gold) or "...")
    self:State()
    if view == "bags" then
        f.grid:Show(); f.t3:Hide(); f.t3empty:Hide()
        local bags = d and d.bags or {}
        local start = f.gridScroll * 8
        for i, b in ipairs(f.slots) do
            local it = bags[start + i]
            b.item = it
            if it then
                b:Show()
                if it.id then
                    b.icon:SetTexture(Icon(it.id, it.ic)); b.icon:Show()
                    b.count:SetText((it.c or 1) > 1 and it.c or "")
                    b.bound:SetShown(it.bd and true or false)
                    local q = QUALITY[it.q or 1] or QUALITY[1]
                    local k = it.b .. ":" .. it.s
                    b.check:SetShown(marked[k] and true or false)
                    if marked[k] then b:SetBackdropBorderColor(0.54, 0.88, 0.44, 1) else b:SetBackdropBorderColor(q[1], q[2], q[3], 1) end
                    b:SetAlpha(it.bd and 0.55 or 1)
                else
                    b.icon:Hide(); b.count:SetText(""); b.bound:Hide(); b.check:Hide()
                    b:SetBackdropBorderColor(unpack(C.panelBorder)); b:SetAlpha(1)
                end
            else
                b:Hide()
            end
        end
    else
        f.grid:Hide(); f.t3:Show()
        local list = d and d.trp3
        if not list then
            f.t3empty:SetText(d and not d.why and "They don't have TRP3 Extended." or ""); f.t3empty:Show()
            f.t3:SetItems({})
        else
            f.t3empty:SetText(list[1] and "" or "Their TRP3 inventory is empty."); f.t3empty:Show()
            f.t3:SetItems(list)
        end
    end
    self:Summary()
end

-- Tiredness and sting, in words, as the slave's Collared last reported them.
function I:State()
    if not f or not f:IsShown() or not bond then return end
    local W, S = ns.Weights, ns.Spank
    local parts = {}
    if W then
        local s = W.seen and W.seen[bond.id]
        local n = W:Names(bond)
        local word = W:Word(W:Now(s, bond), bond)
        if s and s.w then word = word .. " (" .. n.holding .. ", " .. string.lower(W:PlaceWords(bond, s.p).placename) .. ")" end
        table.insert(parts, W.Cap(n.tiredness) .. ": |cffe8c76b" .. word .. "|r")
    end
    if S then
        local s = S.seen and S.seen[bond.id]
        local n = S:Names(bond)
        table.insert(parts, S.Cap(n.sting) .. ": |cfff2a898" .. S:Word(S:Now(s, bond), bond) .. "|r")
    end
    f.state:SetText(table.concat(parts, "   "))
end

function I:DoTake()
    local items = {}
    for _, it in pairs(marked) do table.insert(items, { b = it.b, s = it.s, id = it.id }) end
    table.sort(items, function(a, b) return a.b * 100 + a.s < b.b * 100 + b.s end)
    local t3 = {}
    for k in pairs(markedT3) do table.insert(t3, k) end
    local gold = (tonumber(f.takeGold:GetText()) or 0) * 10000
    local ok, why = ns.Control:Take(bond, { items = items, gold = gold, trp3 = t3 })
    if not ok then ns:Print("Can't take: " .. tostring(why) .. ".") return end
    marked, markedT3 = {}, {}
    f.takeGold:SetText("")
    self:Refresh()
end

function I:Open(b)
    if not b then return end
    if not f then Build() end
    if bond ~= b then marked, markedT3 = {}, {} end
    bond = b
    f:Show()
    self:Refresh()
end

ns:Listen("INSPECT_RESULT", function(id) if f and bond and bond.id == id then I:Refresh() end end)
ns:Listen("TIRED_CHANGED", function() I:State() end)
ns:Listen("STING_CHANGED", function() I:State() end)
-- (both fade on their own between reports)
ns:Every(1, function() if f and f:IsShown() then I:State() end end)
