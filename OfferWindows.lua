-- Collared: offering a collar (master) and the offer popup (slave).

local ns = Collared
local UI = ns.UI
local C = UI.C

---------------------------------------------------------------------------
-- The master's offer form
---------------------------------------------------------------------------
local Composer = {}
ns.OfferComposer = Composer
local cf, settings, chosen

local function Targets()
    local out = {}
    for key, on in pairs(chosen) do
        if on then
            local e = ns.Net:Seen(key)
            local addr = (e and e.addr) or (ns.TestMode:IsFake(key) and key)
            if addr then table.insert(out, { key = key, addr = addr }) end
        end
    end
    return out
end

local function BuildComposer()
    cf = UI:Window("CollaredOfferComposer", 560, 640, "Offer a Collar")
    local who = UI:Section(cf, "Who")
    who:SetPoint("TOPLEFT", 12, -48); who:SetPoint("TOPRIGHT", -12, -48); who:SetHeight(170)
    cf.hint = UI:Label(who, "Collared players near you. Tick everyone who should be offered this collar.", 11)
    cf.hint:SetPoint("TOPLEFT", 10, -26); cf.hint:SetWidth(500)
    cf.people = UI:List(who, 24, function(list)
        local r = ns.CreateFrame("Frame", nil, list)
        r:SetHeight(24)
        r.check = UI:Check(r, "")
        r.check:SetPoint("LEFT", 2, 0)
        return r
    end, function(r, item)
        r.check.text:SetText(ns.Tokens:Name(item.key) .. (item.dist and ("  |cffa89f8d" .. ns.Leash:Nearness(item.dist) .. "|r") or ""))
        r.check:SetChecked(chosen[item.key] and true or false)
        r.check:SetScript("OnClick", function(self) chosen[item.key] = self:GetChecked() and true or nil; Composer:UpdateSend() end)
    end)
    cf.people:SetPoint("TOPLEFT", 8, -44)
    cf.people:SetSize(520, 96)
    cf.addTarget = UI:Button(who, "Add my target", 120, 22, function()
        local key = ns.Net:KeyForUnit("target")
        if not key then ns:Print("Your target doesn't have Collared (or hasn't been seen yet).") return end
        if ns:IsMe(key) then ns:Print("That's you.") return end
        chosen[key] = true
        Composer:Refresh()
    end)
    cf.addTarget:SetPoint("BOTTOMLEFT", 10, 8)
    cf.rescan = UI:Button(who, "Refresh", 80, 22, function() ns.Net:Beacon(); Composer:Refresh() end)
    cf.rescan:SetPoint("LEFT", cf.addTarget, "RIGHT", 8, 0)

    local titles = UI:Section(cf, "Titles")
    titles:SetPoint("TOPLEFT", who, "BOTTOMLEFT", 0, -10); titles:SetPoint("TOPRIGHT", who, "BOTTOMRIGHT", 0, -10)
    titles:SetHeight(66)
    local l1 = UI:Label(titles, "Your title", 11); l1:SetPoint("TOPLEFT", 10, -26)
    cf.myTitle = UI:Edit(titles, 230, 22, function(t) settings.titles.master = t end)
    cf.myTitle:SetMaxLetters(24)
    cf.myTitle:SetPoint("TOPLEFT", 10, -38)
    local l2 = UI:Label(titles, "Their title", 11); l2:SetPoint("TOPLEFT", 270, -26)
    cf.theirTitle = UI:Edit(titles, 230, 22, function(t) settings.titles.slave = t end)
    cf.theirTitle:SetMaxLetters(24)
    cf.theirTitle:SetPoint("TOPLEFT", 270, -38)

    local collar = UI:Section(cf, "Collar")
    collar:SetPoint("TOPLEFT", titles, "BOTTOMLEFT", 0, -10); collar:SetPoint("TOPRIGHT", titles, "BOTTOMRIGHT", 0, -10)
    collar:SetHeight(126)
    cf.mode = UI:Radios(collar, ns.Bonds.MODES,
        function() return settings.mode end, function(v) settings.mode = v; Composer:Refresh() end)
    cf.mode:SetPoint("TOPLEFT", 10, -26)
    cf.item = UI:Button(collar, "", 230, 22, function(self)
        UI:CollarItemMenu(self, function(item) settings.item = item; Composer:Refresh() end)
    end)
    cf.item:SetPoint("TOPLEFT", 270, -24)
    local tl = UI:Label(collar, "Tag text", 11); tl:SetPoint("TOPLEFT", 10, -52)
    cf.tag = UI:Edit(collar, 490, 22, function(t) settings.tag = t end)
    cf.tag:SetMaxLetters(60)
    cf.tag:SetPoint("TOPLEFT", 10, -64)
    local wl = UI:Label(collar, "Works when:", 11); wl:SetPoint("TOPLEFT", 10, -98)
    cf.worn = UI:Radios(collar, ns.Bonds.WORN_RULES,
        function() return settings.wornRule end, function(v) settings.wornRule = v end)
    cf.worn:SetPoint("LEFT", wl, "RIGHT", 10, 0)

    local all = UI:Label(cf, "Once accepted, the collar lets you do everything Collared can: leash and tug, commands, forced emotes, gag, inspect, take, strip and collar scripts.", 11)
    all:SetPoint("TOPLEFT", collar, "BOTTOMLEFT", 4, -12); all:SetWidth(520)

    cf.send = UI:Button(cf, "Offer collar", 160, 30, function()
        local targets = Targets()
        if not targets[1] then return end
        ns.Bonds:Offer(targets, settings)
        ns:Print("Collar offered to " .. ns.len(targets) .. (ns.len(targets) == 1 and " player." or " players."))
        cf:Hide()
    end, "good")
    cf.send:SetPoint("BOTTOMRIGHT", -12, 12)
    local cancel = UI:Button(cf, "Cancel", 100, 30, function() cf:Hide() end)
    cancel:SetPoint("RIGHT", cf.send, "LEFT", -8, 0)
    cf.Refresh = function() Composer:Refresh() end
end

function Composer:UpdateSend()
    local n = ns.len(Targets())
    cf.send:SetLabel(n > 1 and ("Offer to " .. n .. " players") or "Offer collar")
    if n > 0 then cf.send:Enable() else cf.send:Disable() end
end

function Composer:Refresh()
    if not cf then return end
    local near = ns.Net:Nearby(ns.db.options.range or 60)
    local items, have = {}, {}
    for _, n in ipairs(near) do table.insert(items, n); have[n.key] = true end
    for key in pairs(chosen) do if not have[key] then table.insert(items, { key = key }) end end
    for _, k in ipairs(ns.TestMode:FakeKeys()) do if not have[k] and not chosen[k] then table.insert(items, { key = k }) end end
    cf.people:SetItems(items)
    cf.hint:SetText(items[1] and "Collared players near you. Tick everyone who should be offered this collar."
        or "No Collared players seen near you yet. Target someone with Collared and press \"Add my target\".")
    cf.myTitle:SetText(settings.titles.master or "")
    cf.theirTitle:SetText(settings.titles.slave or "")
    cf.tag:SetText(settings.tag or "")
    cf.mode:Refresh(); cf.worn:Refresh()
    cf.item:SetLabel(UI:CollarItemName(settings.item) .. " " .. UI.ICON.down)
    if settings.mode == "item" then cf.item:Enable() else cf.item:Disable() end
    self:UpdateSend()
end

function Composer:Open()
    settings = ns.Bonds:NewSettings()
    chosen = {}
    if not cf then BuildComposer() end
    local key = UnitExists("target") and ns.Net:KeyForUnit("target")
    if key and not ns:IsMe(key) then chosen[key] = true end
    cf:Show()
    self:Refresh()
end

---------------------------------------------------------------------------
-- The slave's offer popup
---------------------------------------------------------------------------
local Popup = {}
ns.OfferPopup = Popup
local pf

-- Accepting gives the master all of it.
local COLLAR_CAN = { "Leash and tug you", "Give you commands", "Force emotes", "Gag your speech",
    "See your gold and bags", "Take your items and gold", "Make you strip your gear", "Run collar scripts",
    "Log everything" }

local function BuildPopup()
    pf = UI:Window("CollaredOfferPopup", 520, 640, "A Collar Is Offered")
    pf:SetFrameStrata("DIALOG")
    pf.title:ClearAllPoints(); pf.title:SetPoint("CENTER")
    pf.master = ns.Portraits:Create(pf, 130, 150, true)
    pf.master:SetPoint("TOPLEFT", 16, -52)
    pf.masterName = UI:Text(pf, 13, C.gold, "CENTER")
    pf.masterName:SetPoint("TOP", pf.master, "BOTTOM", 0, -4); pf.masterName:SetWidth(150)
    pf.offering = UI:Label(pf, "offering", 11); pf.offering:SetPoint("TOP", pf.masterName, "BOTTOM", 0, -2)
    pf.alsoLabel = UI:Label(pf, "ALSO BEING OFFERED THIS COLLAR", 10)
    pf.alsoLabel:SetPoint("TOPLEFT", 166, -112)
    pf.others = {}
    for i = 1, 4 do
        local p = ns.Portraits:Create(pf, 64, 78)
        p:SetPoint("TOPLEFT", 166 + (i - 1) * 76, -128)
        p.label = UI:Text(pf, 11, C.text, "CENTER")
        p.label:SetPoint("TOP", p, "BOTTOM", 0, -3); p.label:SetWidth(72); p.label:SetWordWrap(false)
        pf.others[i] = p
    end

    local item = UI:Section(pf)
    item:SetPoint("TOPLEFT", 16, -262); item:SetPoint("TOPRIGHT", -16, -262); item:SetHeight(86)
    pf.icon = item:CreateTexture(nil, "ARTWORK")
    pf.icon:SetSize(44, 44); pf.icon:SetPoint("LEFT", 12, 0)
    pf.itemName = UI:Text(item, 14, { 0.12, 1, 0 }); pf.itemName:SetPoint("TOPLEFT", 66, -12)
    pf.itemDesc = UI:Text(item, 11, { 0.72, 0.68, 0.60 }); pf.itemDesc:SetPoint("TOPLEFT", pf.itemName, "BOTTOMLEFT", 0, -3)
    pf.itemDesc:SetWidth(400); pf.itemDesc:SetMaxLines(2)
    pf.itemNote = UI:Text(item, 10, C.muted); pf.itemNote:SetPoint("TOPLEFT", pf.itemDesc, "BOTTOMLEFT", 0, -3)

    local function TitleBox(x, label)
        local b = UI:Section(pf)
        b:SetPoint("TOPLEFT", x, -358); b:SetSize(236, 56)
        b.label = UI:Label(b, label, 11); b.label:SetPoint("TOPLEFT", 10, -9)
        b.value = UI:Title(b, "", 17); b.value:SetPoint("TOPLEFT", 10, -26)
        return b
    end
    pf.myTitleBox = TitleBox(16, "")
    pf.theirTitleBox = TitleBox(268, "")

    pf.powersLabel = UI:Label(pf, "ACCEPTING LETS THEM", 10)
    pf.powersLabel:SetPoint("TOPLEFT", 16, -426)
    pf.powerLines = {}
    for i = 1, 10 do
        local l = UI:Text(pf, 12, C.text)
        l:SetPoint("TOPLEFT", 16 + ns.mod(i - 1, 2) * 244, -444 - math.floor((i - 1) / 2) * 18)
        l:SetWidth(240)
        pf.powerLines[i] = l
    end
    pf.note = UI:Label(pf, "You can remove the collar at any time from your Collared window.", 11)
    pf.note:SetPoint("TOPLEFT", 16, -546)

    pf.accept = UI:Button(pf, "Accept collar", 236, 38, function()
        local id = pf.offerID
        pf:Hide()
        ns.Bonds:AcceptOffer(id)
        ns.MainWindow:Select(id)
        Popup:Next()
    end, "good")
    pf.accept:SetPoint("BOTTOMLEFT", 16, 16)
    pf.decline = UI:Button(pf, "Decline", 236, 38, function()
        local id = pf.offerID
        pf:Hide()
        ns.Bonds:DeclineOffer(id)
        Popup:Next()
    end)
    pf.decline:SetPoint("BOTTOMRIGHT", -16, 16)
    pf.close:SetScript("OnClick", function() pf:Hide() end)
end

function Popup:Show(id)
    local o = ns.Bonds.pending[id]
    if not o then return end
    if not pf then BuildPopup() end
    pf.offerID = id
    local s = o.s
    local pr = type(o.pr) == "table" and o.pr or ns.Tokens.PRESETS.they
    pf.master:SetKey(o.from)
    pf.masterName:SetText(ns.Tokens:Name(o.from))
    -- the sender (already on the left) and yourself are not "others"
    local n = 0
    for _, key in ipairs(o.others or {}) do
        if key ~= o.from and not ns:IsMe(key) then
            n = n + 1
            local p = pf.others[n]
            if p then
                p:SetKey(key)
                p.label:SetText(ns.Tokens:Name(key))
                p:Show(); p.label:Show()
            end
        end
    end
    for i = n + 1, 4 do pf.others[i]:Hide(); pf.others[i].label:Hide() end
    pf.alsoLabel:SetShown(n > 0)

    local item = s.item or {}
    local name = s.mode == "item" and (item.name or "Leather Collar") or "Collar"
    pf.itemName:SetText(name)
    pf.icon:SetTexture("Interface\\Icons\\" .. (item.icon or "INV_Jewelry_Necklace_07"))
    pf.itemDesc:SetText((item.custom and "" or "A sturdy collar with a small brass bell. ") ..
        (s.tag and s.tag ~= "" and ("The tag reads: \"" .. s.tag .. "\"") or ""))
    pf.itemNote:SetText(s.mode == "item" and ("TRP3 item - " .. (s.wornRule == "carried" and "works while you carry it" or "must be equipped to work"))
        or "No item: the collar is always on")
    pf.myTitleBox.label:SetText((string.gsub(pr.he, "^%l", string.upper)) .. " will be your")
    pf.myTitleBox.value:SetText(s.titles and s.titles.master or "Master")
    pf.theirTitleBox.label:SetText("You will be " .. pr.his)
    pf.theirTitleBox.value:SetText(s.titles and s.titles.slave or "Slave")
    for i, l in ipairs(pf.powerLines) do l:SetText(COLLAR_CAN[i] and (UI.ICON.check .. " " .. COLLAR_CAN[i]) or "") end
    pf:Show()
end

function Popup:Next()
    local first
    for id, o in pairs(ns.Bonds.pending) do
        if not first or o.at < ns.Bonds.pending[first].at then first = id end
    end
    if first then self:Show(first) elseif pf then pf:Hide() end
end

ns:Listen("OFFER_RECEIVED", function(id)
    if id then
        if not pf or not pf:IsShown() then Popup:Show(id) end
        if ns.HUD then ns.HUD:Flash() end
    elseif pf and pf:IsShown() then
        -- the offer on screen just lapsed or was withdrawn: show the next
        -- one, or close (AcceptOffer/DeclineOffer would only no-op anyway)
        Popup:Next()
    end
end)
