-- Collared: the master's Dress panel. Put back on everything Collared
-- stripped off the slave, or have them put on any piece of gear from their
-- bags. Rings, trinkets and one-handed weapons ask which slot.

local ns = Collared
local UI = ns.UI
local C = UI.C
local D = {}
ns.DressWindow = D

local f, bond

local QUALITY = { [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee", [5] = "ff8000" }

local function Data() return bond and ns.Strip.wardrobe[bond.id] end

-- What the last Inspect showed them wearing in a slot.
local function WearingIn(slot)
    local seen = bond and ns.Control.inspect[bond.id]
    for _, g in ipairs(seen and seen.gear or {}) do
        if g.s == slot then
            return ns.ItemName(g.id) or "something"
        end
    end
end

local function PutOn(row, it)
    local fits = type(it.f) == "table" and it.f or {}
    if ns.len(fits) == 1 then ns.MasterActions.Try(ns.Strip:Dress(bond, it, fits[1])) return end
    if ns.len(fits) == 0 then return end
    local items = {}
    for _, slot in ipairs(fits) do local slot = slot
        local there = WearingIn(slot)
        table.insert(items, { label = ns.Strip:SlotName(slot) .. (there and ("  |cffa89f8d(over " .. there .. ")|r") or ""),
            fn = function() ns.MasterActions.Try(ns.Strip:Dress(bond, it, slot)) end })
    end
    UI:Menu(row, items)
end

local function Build()
    f = UI:Window("CollaredDress", 440, 470, "Dress")
    f.who = UI:Text(f, 13, C.text); f.who:SetPoint("TOPLEFT", 14, -48); f.who:SetWidth(310); f.who:SetWordWrap(false)
    f.ask = UI:Button(f, "Ask again", 90, 24, function() if bond then ns.MasterActions.Try(ns.Strip:AskWardrobe(bond)) end end)
    f.ask:SetPoint("TOPRIGHT", -14, -44)

    f.all = UI:Button(f, "Put back on what you stripped", 412, 30, function()
        if bond then ns.MasterActions.Try(ns.Strip:Dress(bond)) end
    end, "good")
    f.all:SetPoint("TOPLEFT", 14, -76)
    f.all.tip = "Everything Collared took off them (Strip and Pants down) goes back on, from their bags."

    f.head = UI:Label(f, "Or any gear from their bags:", 11); f.head:SetPoint("TOPLEFT", 14, -118)
    f.list = UI:List(f, 30, function(list)
        local r = ns.CreateFrame("Button", nil, list, "BackdropTemplate"); r:SetHeight(28)
        UI:Backdrop(r, C.panel, C.panelBorder)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(22, 22); r.icon:SetPoint("LEFT", 4, 0)
        r.name = UI:Text(r, 12, C.text); r.name:SetPoint("LEFT", 32, 0); r.name:SetWidth(250); r.name:SetWordWrap(false)
        r.slot = UI:Text(r, 11, C.muted, "RIGHT"); r.slot:SetPoint("RIGHT", -8, 0); r.slot:SetWidth(124); r.slot:SetWordWrap(false)
        r:SetScript("OnEnter", function(self)
            if self.item and self.item.id then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                ns.TooltipItem(GameTooltip, self.item.id)
                GameTooltip:Show()
            end
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return r
    end, function(r, it)
        r.item = it
        r.icon:SetTexture(it.ic or ns.ItemIcon(it.id) or "Interface\\Icons\\INV_Misc_QuestionMark")
        r.name:SetText("|cff" .. (QUALITY[it.q or 1] or "ffffff") .. tostring(it.n or ("Item " .. tostring(it.id))) .. "|r")
        local fits, names = type(it.f) == "table" and it.f or {}, {}
        for _, s in ipairs(fits) do table.insert(names, ns.Strip:SlotName(s)) end
        local where = names[1] or ""
        if ns.len(fits) == 2 then where = fits[1] == 16 and "One hand" or (string.gsub(where, " 1$", "")) end
        r.slot:SetText(where .. (it.st and " (stripped)" or ""))
        r:SetScript("OnClick", function(self) PutOn(self, it) end)
    end)
    f.list:SetPoint("TOPLEFT", 14, -136); f.list:SetSize(412, 270)
    f.empty = UI:Text(f, 12, C.muted, "CENTER"); f.empty:SetPoint("TOP", f.list, "TOP", 0, -40); f.empty:SetWidth(380)

    f.note = UI:Label(f, "Click a piece to have them put it on. Rings, trinkets and one-handed weapons ask which slot.", 10)
    f.note:SetPoint("BOTTOMLEFT", 14, 14); f.note:SetWidth(412)
end

function D:Open(b)
    if not b or b.role ~= "master" then return end
    if not f then Build() end
    bond = b
    f:Show()
    local ok, why = ns.MasterActions.Try(ns.Strip:AskWardrobe(b))
    self:Refresh()
    if not ok then
        -- nothing was asked (collar off, too fast...): don't hang on "Asking..."
        f.list:SetItems({})
        f.empty:SetText("|cfff2a898Not asked: " .. (why or "not now") .. "|r")
        f.empty:Show()
    end
end

function D:Refresh()
    if not f or not f:IsShown() then return end
    if not (bond and ns.Bonds:Get(bond.id)) then f:Hide() return end
    f.who:SetText(ns.Tokens:Name(bond.partner))
    local d = Data()
    local active = ns.Bonds:Active(bond)
    local n = d and d.stripped and ns.len(d.stripped) or 0
    f.all:SetLabel(n > 0 and ("Put back on what you stripped (" .. n .. ")") or "Put back on what you stripped")
    if active and n > 0 then f.all:Enable() else f.all:Disable() end
    if active then f.ask:Enable() else f.ask:Disable() end
    if not d then
        f.list:SetItems({}); f.empty:SetText("Asking..."); f.empty:Show()
    elseif d.why then
        f.list:SetItems({}); f.empty:SetText("|cfff2a898Refused: " .. d.why .. "|r"); f.empty:Show()
    else
        f.list:SetItems(d.items)
        f.empty:SetText(d.items[1] and "" or "There's no gear in their bags.")
        f.empty:SetShown(not d.items[1])
    end
end

ns:Listen("WARDROBE", function(id) if f and bond and bond.id == id then D:Refresh() end end)
ns:Listen("BOND_CHANGED", function() D:Refresh() end)
