-- Collared: the main window (My Slaves / My Masters / Mutual bonds /
-- Command log).

local ns = Collared
local UI = ns.UI
local C = UI.C
local A = ns.MasterActions
local W = {}
ns.MainWindow = W

local f
local tab = "slaves"
local selected = {}   -- [tab] = bond id (mutual: the half where I'm the master)
local side = "master" -- which half of a mutual bond is shown: my role in it
local wornHalf        -- the other half of the mutual bond selected

StaticPopupDialogs["COLLARED_CONFIRM"] = {
    text = "%s", button1 = YES or "Yes", button2 = NO or "No",
    -- Forever calls OnAccept(self, data); 1.12 calls OnAccept(data)
    OnAccept = function(a, b)
        local data = (type(b) == "table" and b) or (type(a) == "table" and a.fn and a) or nil
        if data and data.fn then data.fn() end
    end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
}
function ns:Confirm(text, fn)
    StaticPopup_Show("COLLARED_CONFIRM", text, nil, { fn = fn })
end

local function Place(bond)
    if ns.TestMode:IsFake(bond.partner) then return "Test player" end
    if not ns.Net:Online(bond.partner) then return ns.Net:InGroup(bond.partner) and "Offline" or "Not in your group" end
    local d = ns.Leash:Distance(bond)
    local e = ns.Net:Seen(bond.partner)
    local zone = e and e.zone
    if d then return ns.Leash:Nearness(d) .. (zone and (" - " .. zone) or "") end
    return "Not nearby" .. (zone and (" - " .. zone) or "")
end

-- Where they are, and a note if their Collared is older than mine.
local function Where(bond)
    local text = Place(bond)
    local old = ns.Bonds:OldVersionNote(bond.partner)
    if old then text = text .. " - |cfff2a898" .. old .. "|r" end
    return text
end

local function CollarState(bond)
    if bond.status ~= "active" then return "Offered", UI.CHIP.off end
    if ns.Bonds:Active(bond) then return "Collar on", UI.CHIP.on end
    return "Collar off", UI.CHIP.off
end

---------------------------------------------------------------------------
-- Building
---------------------------------------------------------------------------
local function MakeRow(list)
    local r = ns.CreateFrame("Button", nil, list, "BackdropTemplate")
    r:SetHeight(64)
    UI:Backdrop(r, { 0.114, 0.094, 0.075, 1 }, C.panelBorder)
    r.portrait = ns.Portraits:Create(r, 44, 44)
    r.portrait:SetPoint("LEFT", 6, 0)
    r.name = UI:Text(r, 13, C.text)
    r.name:SetPoint("TOPLEFT", r, "TOPLEFT", 58, -5)
    r.name:SetWidth(186); r.name:SetWordWrap(false)
    r.line = UI:Text(r, 11, { 0.72, 0.68, 0.60 })
    r.line:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -1)
    r.line:SetWidth(180); r.line:SetWordWrap(false)
    r.where = UI:Text(r, 10, C.muted)
    r.where:SetPoint("TOPLEFT", r.line, "BOTTOMLEFT", 0, -1)
    r.where:SetWidth(180); r.where:SetWordWrap(false)
    r.c1 = UI:Chip(r, "", UI.CHIP.on); r.c1:SetPoint("TOPRIGHT", -6, -2)
    r.c2 = UI:Chip(r, "", UI.CHIP.leash); r.c2:SetPoint("TOPRIGHT", r.c1, "BOTTOMRIGHT", 0, -1)
    r.c3 = UI:Chip(r, "", UI.CHIP.gag); r.c3:SetPoint("TOPRIGHT", r.c2, "BOTTOMRIGHT", 0, -1)
    r.c4 = UI:Chip(r, "", UI.CHIP.leash); r.c4:SetPoint("TOPRIGHT", r.c3, "BOTTOMRIGHT", 0, -1)
    for _, c in ipairs({ r.c1, r.c2, r.c3, r.c4 }) do c:SetHeight(14) end
    -- the log tab lists every bond, and picks the log to show
    r:SetScript("OnClick", function(self)
        selected[tab] = self.bond.id
        W:Refresh()
    end)
    return r
end

local function FillRow(r, bond)
    r.bond = bond
    r.portrait:SetKey(bond.partner)
    r.name:SetText(ns.Tokens:Name(bond.partner))
    -- on the Mutual tab one row stands for both halves
    local other = tab == "mutual" and ns.Mutual:Pair(bond) or nil
    r.line:SetText(ns.Bonds:TitleLine(bond) .. (other and (" and " .. ns.Bonds:TitleLine(other)) or ""))
    r.where:SetText(bond.status == "offered" and "Waiting for an answer" or Where(bond))
    local label, color = CollarState(bond)
    if other then
        local a, b = ns.Bonds:Active(bond), ns.Bonds:Active(other)
        label = a and b and "Collars on" or (a or b) and "One collar on" or "Collars off"
        color = a and b and UI.CHIP.on or UI.CHIP.off
    end
    r.c1:SetLabel(label)
    r.c1:SetBackdropColor(color[1], color[2], color[3], 1)
    local chips = {}
    -- what's on them, on me, or on both
    local function Who(a, b, both, them, me) return a and b and both or a and them or b and me end
    local leashed, meLeashed = bond.leash and bond.leash.on, other and other.leash and other.leash.on
    if other and (leashed or meLeashed) then
        local taut = ns.Leash.taut[bond.id] or ns.Leash.taut[other.id]
        local paused = ns.Leash:Paused(leashed and bond or other)
        table.insert(chips, { Who(leashed, meLeashed, "Both leashed", "They're leashed", "You're leashed"),
            taut and UI.CHIP.taut or paused and UI.CHIP.off or UI.CHIP.leash })
    elseif leashed then
        local paused = ns.Leash:Paused(bond)
        local label = paused and "Leash paused" or (ns.Leash.taut[bond.id] and "Taut" or "Leashed")
        table.insert(chips, { label, ns.Leash.taut[bond.id] and UI.CHIP.taut or (paused and UI.CHIP.off or UI.CHIP.leash) })
    end
    local gagged, meGagged = bond.gag and bond.gag.on, other and other.gag and other.gag.on
    if gagged or meGagged then
        table.insert(chips, { other and Who(gagged, meGagged, "Both gagged", "They're gagged", "You're gagged") or "Gagged", UI.CHIP.gag })
    end
    -- the pace ordered: gray until it's obeyed, red while it's broken
    local mode = ns.Orders:InForce(bond)
    if mode then
        local state = ns.Orders:PaceShown(bond)
        table.insert(chips, { ns.Orders.Cap(ns.Orders:Names(bond)[mode == "walk" and "walking" or "running"]),
            state == "broke" and UI.CHIP.bad or (state == "wait" or state == "over" or state == "paused") and UI.CHIP.off or UI.CHIP.leash })
    end
    for i, c in ipairs({ r.c2, r.c3, r.c4 }) do
        if chips[i] then c:SetLabel(chips[i][1]); c:SetBackdropColor(chips[i][2][1], chips[i][2][2], chips[i][2][3], 1); c:Show() else c:Hide() end
    end
    local sel = selected[tab] == bond.id
    UI:Backdrop(r, sel and C.sel or { 0.114, 0.094, 0.075, 1 }, sel and C.selBorder or C.panelBorder)
end

local function Build()
    f = UI:Window("CollaredMainWindow", 900, 600, "Collared")
    -- tabs
    f.tabs = {}
    local function Tab(id, x)
        local b = UI:Button(f, "", 140, 28, function() tab = id; W:Refresh() end, "tab")
        b:SetPoint("TOPLEFT", x, -46)
        f.tabs[id] = b
        return b
    end
    Tab("slaves", 14); Tab("masters", 158); Tab("mutual", 302); Tab("log", 446)
    f.offer = UI:Button(f, "+ Offer a collar", 130, 26, function() ns.OfferComposer:Open() end, "good")
    f.offer:SetPoint("TOPRIGHT", -14, -46)
    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(0.29, 0.235, 0.157, 1)
    line:SetPoint("TOPLEFT", 4, -74); line:SetPoint("TOPRIGHT", -4, -74); line:SetHeight(1)

    -- left list
    f.list = UI:List(f, 67, MakeRow, FillRow)
    f.list:SetPoint("TOPLEFT", 12, -84)
    f.list:SetSize(330, 470)
    f.empty = UI:Text(f, 12, C.muted, "CENTER")
    f.empty:SetPoint("TOP", f.list, "TOP", 0, -60)
    f.empty:SetWidth(300)

    -- right detail
    local d = ns.CreateFrame("Frame", nil, f)
    d:SetPoint("TOPLEFT", 356, -84)
    d:SetPoint("BOTTOMRIGHT", -14, 40)
    f.detail = d
    d.portrait = ns.Portraits:Create(d, 120, 150, true)
    d.portrait:SetPoint("TOPLEFT")
    d.name = UI:Title(d, "", 20); d.name:SetPoint("TOPLEFT", d.portrait, "TOPRIGHT", 14, -2)
    d.l1 = UI:Text(d, 13, C.text); d.l1:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -6)
    d.l2 = UI:Text(d, 12, { 0.72, 0.68, 0.60 }); d.l2:SetPoint("TOPLEFT", d.l1, "BOTTOMLEFT", 0, -5)
    d.l3 = UI:Text(d, 12, { 0.72, 0.68, 0.60 }); d.l3:SetPoint("TOPLEFT", d.l2, "BOTTOMLEFT", 0, -5)
    d.l4 = UI:Text(d, 12, { 0.72, 0.68, 0.60 }); d.l4:SetPoint("TOPLEFT", d.l3, "BOTTOMLEFT", 0, -5)
    d.l5 = UI:Text(d, 12, { 0.72, 0.68, 0.60 }); d.l5:SetPoint("TOPLEFT", d.l4, "BOTTOMLEFT", 0, -5)
    for _, l in ipairs({ d.l1, d.l2, d.l3, d.l4, d.l5 }) do l:SetWidth(380) end

    d.emotes = UI:Button(d, "Emote text", 90, 24, function() local b = W.Bond(); if b then A.EmoteText(b) end end)
    d.emotes:SetPoint("TOPRIGHT", 0, 0)
    d.emotes.tip = "Change the emotes the two of you send. Both of you can edit them."

    -- a mutual bond: which of the two collars is shown
    d.sides = {}
    for i, role in ipairs({ "master", "slave" }) do local role = role
        local b = UI:Button(d, "", 180, 24, function() side = role; W:Refresh() end, "tab")
        b:SetPoint("BOTTOMLEFT", d.portrait, "BOTTOMRIGHT", 14 + (i - 1) * 186, 0)
        d.sides[role] = b
    end

    -- master actions
    local m = ns.CreateFrame("Frame", nil, d)
    m:SetPoint("TOPLEFT", d.portrait, "BOTTOMLEFT", 0, -14)
    m:SetPoint("RIGHT", d, "RIGHT")
    m:SetHeight(160)
    d.master = m
    -- each acts on the selected bond
    local function On(fn) return function(self) local b = W.Bond(); if b then fn(b, self) end end end
    local acts = {
        { "tug", "Tug leash", On(A.Tug) },
        { "clip", "Clip leash", On(A.ToggleLeash) },
        { "command", "Command " .. UI.ICON.down, On(function(b, self) A.CommandMenu(self, b) end) },
        { "message", "Message", On(A.Message), "Show a message on their screen." },
        { "emote", "Force emote " .. UI.ICON.down, On(function(b, self) A.EmoteMenu(self, b) end), A.EMOTE_TIP },
        { "gag", "Gag", On(A.ToggleGag) },
        { "strip", "Strip " .. UI.ICON.down, On(function(b, self) A.StripMenu(self, b) end) },
        { "buffs", "Buffs", On(function(b, self) A.BuffMenu(self, b) end), "Make them dismiss one buff or all of them." },
        { "spank", "Spank", On(A.Spank) },
        { "weights", "Weights", On(A.Weights) },
        { "rules", "Rules", On(A.Rules), "Praise or scold them, and set forbidden words and honorifics." },
        { "inspect", "Inspect", On(A.Inspect) },
        { "take", "Take", On(A.Take) },
        { "settings", "Bond settings", On(A.Settings) },
        { "mutual", "", On(A.MakeMutual), "Ask them to give you their collar too." },
    }
    m.buttons = {}
    local bw = 98
    for i, a in ipairs(acts) do
        local b = UI:Button(m, a[2], bw, 32, a[3])
        local col, row = ns.mod(i - 1, 5), math.floor((i - 1) / 5)
        b:SetPoint("TOPLEFT", col * (bw + 8), -row * 40)
        b.tip = a[4]
        m.buttons[a[1]] = b
    end
    m.quickLabel = UI:Label(m, "Quick commands:", 11)
    m.quickLabel:SetPoint("TOPLEFT", 0, -132)
    m.quick = {}
    local prev = m.quickLabel
    for i = 1, 6 do
        local q = UI:Button(m, "", 60, 22, On(function(b, self) A.Command(b, self.cmd) end), "chip")
        q:SetPoint("LEFT", prev, "RIGHT", 6, 0)
        m.quick[i] = q
        prev = q
    end

    -- slave panel
    local s = ns.CreateFrame("Frame", nil, d)
    s:SetPoint("TOPLEFT", d.portrait, "BOTTOMLEFT", 0, -14)
    s:SetPoint("RIGHT", d, "RIGHT")
    s:SetHeight(140)
    d.slave = s
    s.info = UI:Text(s, 12, C.text)
    s.info:SetPoint("TOPLEFT"); s.info:SetWidth(500)
    s.note = UI:Label(s, "Most commands happen on their own. When the game needs a key press from you, such as to follow, press Obey.", 11)
    s.note:SetWidth(520)
    s.note:SetPoint("TOPLEFT", s.info, "BOTTOMLEFT", 0, -8)
    s.remove = UI:Button(s, "Remove collar...", 150, 28, function(self)
        local b = W.Bond()
        if not b then return end
        ns.Mutual:EndMenu(self, b, "Remove " .. ns.Tokens:Name(b.partner) .. "'s collar? This ends the bond.")
    end, "bad")
    s.remove:SetPoint("TOPLEFT", s.note, "BOTTOMLEFT", 0, -12)
    s.mutual = UI:Button(s, "", 110, 28, On(A.MakeMutual))
    s.mutual:SetPoint("LEFT", s.remove, "RIGHT", 8, 0)
    s.mutual.tip = "Offer them your collar too."
    -- (in the same place: one shows on a one-way bond, the other on a mutual one)
    s.settings = UI:Button(s, "Bond settings", 120, 28, On(A.Settings))
    s.settings:SetPoint("LEFT", s.remove, "RIGHT", 8, 0)
    s.settings.tip = "Change the scripts, gag, leash, commands and other settings of the collar you wear."

    -- an offer still waiting for an answer
    local o = ns.CreateFrame("Frame", nil, d)
    o:SetPoint("TOPLEFT", d.portrait, "BOTTOMLEFT", 0, -14)
    o:SetPoint("RIGHT", d, "RIGHT")
    o:SetHeight(40)
    d.offer = o
    o.cancel = UI:Button(o, "Take back offer", 150, 28, function()
        local b = W.Bond()
        if b then ns.Bonds:CancelOffer(b) end
    end, "bad")
    o.cancel:SetPoint("TOPLEFT")

    -- recent log
    local log = UI:Section(d, "Recent")
    log:SetPoint("BOTTOMLEFT", 0, 0)
    log:SetPoint("BOTTOMRIGHT", 0, 0)
    log:SetHeight(120)
    -- the bond's whole log: the wheel or the bar scrolls back
    log.list = UI:List(log, 15, function(list)
        local l = ns.CreateFrame("Frame", nil, list)
        l:SetHeight(15)
        l.t = UI:Text(l, 11, { 0.72, 0.68, 0.60 }); l.t:SetPoint("LEFT", 0, 0); l.t:SetPoint("RIGHT", 0, 0)
        l.t:SetWordWrap(false)
        return l
    end, function(l, e)
        l.t:SetText("|cffa89f8d" .. date("%H:%M", e.t) .. "|r - " .. e.s)
    end, { bar = true })
    log.list:SetPoint("TOPLEFT", 10, -24)
    log.list:SetPoint("BOTTOMRIGHT", -8, 8)
    d.log = log

    -- full log tab
    f.fullLog = UI:List(f, 18, function(list)
        local r = ns.CreateFrame("Frame", nil, list)
        r:SetHeight(18)
        r.t = UI:Text(r, 11, C.muted); r.t:SetPoint("LEFT", 4, 0); r.t:SetWidth(44)
        r.s = UI:Text(r, 12, C.text); r.s:SetPoint("LEFT", 52, 0); r.s:SetPoint("RIGHT", -4, 0); r.s:SetWordWrap(false)
        return r
    end, function(r, e)
        r.t:SetText(date("%H:%M", e.t))
        r.s:SetText(e.s)
    end, { bar = true })
    f.fullLog:SetPoint("TOPLEFT", 356, -84)
    f.fullLog:SetPoint("BOTTOMRIGHT", -14, 40)

    -- footer
    f.foot = UI:Text(f, 11, C.muted)
    f.foot:SetPoint("BOTTOMLEFT", 14, 14)
    local opt = UI:Button(f, "Options", 90, 22, function() ns.Options:Toggle() end)
    opt:SetPoint("BOTTOMRIGHT", -14, 10)
    f.Refresh = function() W:Refresh() end
end

---------------------------------------------------------------------------
-- Refreshing
---------------------------------------------------------------------------
function W.Bond()
    if tab == "mutual" then
        local b = ns.Bonds:Get(selected.mutual)
        return side == "slave" and ns.Mutual:Pair(b) or b
    end
    return ns.Bonds:Get(selected[tab ~= "log" and tab or "slaves"])
        or ns.Bonds:Get(selected.slaves) or ns.Bonds:Get(selected.masters)
end

local function RefreshDetail(bond)
    local d = f.detail
    if not bond then d:Hide() return end
    d:Show()
    d.portrait:SetKey(bond.partner)
    d.name:SetText(ns.Tokens:Name(bond.partner))
    local mt, st = ns.Bonds:Title(bond, "master"), ns.Bonds:Title(bond, "slave")
    if bond.role == "master" then
        d.l1:SetText(st .. " to you, " .. ns.Tokens:PronounsOf(bond.partner).his .. " " .. mt)
    else
        d.l1:SetText("You are " .. ns.Tokens:PronounsOf(bond.partner).his .. " " .. st .. "; " ..
            ns.Tokens:PronounsOf(bond.partner).he .. " " .. ns.Tokens:PronounsOf(bond.partner).is .. " your " .. mt)
    end
    local mutual = ns.Mutual:Pair(bond) ~= nil
    local words = ns.Mutual:Names()
    if mutual then d.l1:SetText(ns.Mutual.Cap(words.mutual) .. ": " .. d.l1:GetText()) end
    for role, b in pairs(d.sides) do
        b:SetShown(mutual)
        b:SetLabel(role == "master" and words.mutualgiven or words.mutualworn)
        UI:StyleButton(b, bond.role == role and "tabOn" or "tab")
    end
    d.l2:SetText(Where(bond))
    local item = bond.mode == "item" and ((bond.item and bond.item.name or "Leather Collar") .. (bond.item and bond.item.custom and " (custom)" or " (default)")) or "Plain collar (no item)"
    d.l3:SetText("Collar: |cffece5d6" .. item .. "|r  -  " .. (CollarState(bond)))
    local leashText = "unclipped"
    if bond.leash and bond.leash.on then
        local status = ns.Leash:Status(bond)
        leashText = ns.Leash:LengthWord(bond.leash.length) .. " - " .. status
    end
    local pace = ns.Orders:PaceLine(bond)
    if pace and ns.Orders:PaceShown(bond) == "broke" then pace = "|cfff2a898" .. pace .. "|r" end
    d.l5:SetText(pace and ("Pace: |cffece5d6" .. pace .. "|r") or "")
    local offered = bond.status == "offered"
    d.emotes:SetShown(not offered)
    d.offer:SetShown(offered); d.log:SetShown(not offered)
    if offered then
        d.l1:SetText("Offered as " .. st .. ", with you as " .. mt)
        d.l3:SetText("Collar: |cffece5d6" .. item .. "|r")
        d.l4:SetText("Waiting for an answer.")
        d.master:Hide(); d.slave:Hide()
        return
    end
    d.l4:SetText("Leash: |cffece5d6" .. leashText ..
        "|r  -  Works when: |cffece5d6" .. (bond.wornRule == "carried" and "equipped or carried" or "equipped only") .. "|r")
    if bond.role == "master" then
        d.master:Show(); d.slave:Hide()
        local m = d.master
        local bt = m.buttons
        bt.clip:SetLabel(A.LeashLabel(bond, "Unclip leash", "Clip leash"))
        bt.gag:SetLabel(A.GagLabel(bond))
        local cmds = ns.Control:CommandList(bond)
        for i, q in ipairs(m.quick) do
            local c = cmds[i]
            if c then q.cmd = c.name; q:SetLabel(c.name); q:SetWidth(UI:TextWidth(q.label) + 20); q:Show() else q:Hide() end
        end
        A.UpdateButtons(bond, { bt.clip, bt.command, bt.message, bt.emote, bt.gag, bt.strip, bt.buffs, bt.spank, bt.weights, bt.inspect, bt.take }, bt.tug)
        bt.mutual:SetLabel(words.mutualmake); bt.mutual:SetShown(not mutual)
        bt.weights:SetLabel(ns.Weights.Cap(ns.Weights:Names(bond).weights))
        bt.message:SetLabel(ns.Popups:Names().popup)
        bt.buffs:SetLabel(ns.Orders:Names(bond).buffs .. " " .. UI.ICON.down)
        bt.rules:SetLabel(ns.Rules.Cap(ns.Rules:Names(bond).rules))
    else
        d.master:Hide(); d.slave:Show()
        local s = d.slave
        s.mutual:SetLabel(words.mutualmake); s.mutual:SetShown(not mutual)
        s.settings:SetShown(mutual)
        s.mutual:SetWidth(math.max(110, UI:TextWidth(s.mutual.label) + 24))
        local lines = {}
        if bond.gag and bond.gag.on then table.insert(lines, "|cfff2c4bbYou are gagged.|r") end
        if bond.leash and bond.leash.on then table.insert(lines, "A leash is clipped to your collar: " .. ns.Leash:LengthWord(bond.leash.length) .. ".") end
        local mode = ns.Orders:InForce(bond)
        if mode and not ns.Orders:Paused(bond) then table.insert(lines, ns.Orders:PaceNote(bond, mode)) end
        if bond.mode == "item" and not bond.worn then table.insert(lines, "|cffa89f8dThe collar isn't on. To wear it, " ..
            (bond.wornRule == "carried" and "keep it in your TRP3 inventory." or "put it in a character slot of your TRP3 inventory.") .. "|r") end
        -- the master's rules, and where the slave stands
        local r = bond.rules
        if type(r) == "table" and r.on then
            local R = ns.Rules
            local rn = R:Names(bond)
            local parts = {}
            local terms = {}
            for _, t in ipairs(R.Terms(r.forbidden)) do table.insert(terms, t.text) end
            if terms[1] then table.insert(parts, "never say " .. table.concat(terms, ", ")) end
            local hs = {}
            for _, h in ipairs(R:Honorifics(bond, r)) do table.insert(hs, h.text) end
            if hs[1] and (r.honorWhisper or r.honorName) then table.insert(parts, "address " .. ns.Bonds:Title(bond, "master") .. " as " .. table.concat(hs, " / ")) end
            table.insert(lines, R.Cap(rn.rules) .. ": " .. (parts[1] and table.concat(parts, "; ") or rn.rulesnone) .. (r.block and " |cffa89f8d(messages that break one aren't sent)|r" or ""))
            table.insert(lines, R.Cap(rn.favor) .. ": |cffece5d6" .. R:Word(R:Favor(bond), bond) .. "|r")
        end
        s.info:SetText(table.concat(lines, "\n"))
    end
    -- the newest lines, until they scroll back; a new bond starts at the end
    d.log.list:SetItems(bond.log or {}, true)
    if d.log.shown ~= bond.id then d.log.shown = bond.id; d.log.list:ScrollToEnd() end
end

-- Shows this bond on the tab it belongs to.
local function Show(b)
    local other = ns.Mutual:Pair(b)
    if other then
        tab, side = "mutual", b.role
        selected.mutual = b.role == "master" and b.id or other.id
        wornHalf = b.role == "slave" and b.id or other.id
    else
        tab = b.role == "master" and "slaves" or "masters"
        selected[tab] = b.id
    end
end

-- The bond on screen became half of a mutual bond, or its other half ended:
-- it's on another tab now.
local function Follow()
    if tab == "log" then return end
    local id = selected[tab]
    local b = ns.Bonds:Get(id)
    if tab == "mutual" and id then
        b = b or ns.Bonds:Get(wornHalf)
        if b and ns.Mutual:Pair(b) then return end
    elseif not (b and ns.Mutual:Pair(b)) then return end
    selected[tab] = nil
    if b then Show(b) end
end

function W:Refresh()
    if not f or not f:IsShown() then return end
    Follow()
    local slaves, masters, mutuals = ns.Mutual:OneWay("master"), ns.Mutual:OneWay("slave"), ns.Mutual:List()
    f.tabs.slaves:SetLabel("My " .. ns.db.titles.slaves .. " (" .. ns.len(slaves) .. ")")
    f.tabs.masters:SetLabel("My " .. ns.db.titles.masters .. " (" .. ns.len(masters) .. ")")
    f.tabs.mutual:SetLabel(ns.Mutual.Cap(ns.Mutual:Names().mutuals) .. " (" .. ns.len(mutuals) .. ")")
    f.tabs.log:SetLabel("Command log")
    for id, b in pairs(f.tabs) do UI:StyleButton(b, id == tab and "tabOn" or "tab") end
    f.foot:SetText("Your default titles are " .. ns.db.titles.master .. " and " .. ns.db.titles.slave .. ". Each bond can have its own.")
    if tab == "log" then
        f.list:SetItems(ns.Bonds:List())
        f.empty:SetText("")
        f.detail:Hide()
        local b = ns.Bonds:Get(selected.log) or ns.Bonds:List()[1]
        selected.log = b and b.id
        f.fullLog:Show()
        f.fullLog:SetItems(b and b.log or {}, true)
        if f.fullLog.shown ~= (b and b.id) then f.fullLog.shown = b and b.id; f.fullLog:ScrollToEnd() end
        return
    end
    f.fullLog:Hide()
    local items = tab == "slaves" and slaves or tab == "mutual" and mutuals or masters
    -- offers still open come after the slaves
    if tab == "slaves" then for _, b in ipairs(ns.Bonds:Offers()) do table.insert(items, b) end end
    if not ns.Bonds:Get(selected[tab]) and items[1] then selected[tab] = items[1].id end
    if tab == "mutual" then
        local other = ns.Mutual:Pair(ns.Bonds:Get(selected.mutual))
        wornHalf = other and other.id
    end
    f.list:SetItems(items)
    if not items[1] then
        f.empty:SetText(tab == "mutual" and "You and another player wear each other's collars in a " .. ns.Mutual:Names().mutual .. ".\nTo start one, use \"+ Offer a collar\" and tick \"" .. ns.Mutual.Cap(ns.Mutual:Names().mutualoffer) .. "\"."
            or tab == "slaves" and "No one wears your collar yet.\nUse \"+ Offer a collar\"." or "You wear no one's collar.")
    else
        f.empty:SetText("")
    end
    if tab == "mutual" then RefreshDetail(W.Bond()) else RefreshDetail(ns.Bonds:Get(selected[tab])) end
end

function W:Open(which)
    if ns.suspended then
        ns:Print("Collared is off in this " .. ns.suspended .. ". You can still use /collared options.")
        return
    end
    if not f then Build() end
    if which then tab = which end
    f:Show()
    W:Refresh()
end
function W:Toggle()
    if f and f:IsShown() then f:Hide() else W:Open() end
end
function W:Select(id)
    local b = ns.Bonds:Get(id)
    if not b then return end
    Show(b)
    W:Open()
end

ns:Listen("BOND_CHANGED", function() W:Refresh() end)
ns:Listen("LOG_CHANGED", function() W:Refresh() end)
ns:Listen("FAVOR_CHANGED", function() W:Refresh() end)
ns:Every(2, function() if f and f:IsShown() then W:Refresh() end end)

-- off in a battleground / raid: the window closes (Core.lua)
ns:Listen("SUSPEND_CHANGED", function(why) if why and f and f:IsShown() then f:Hide() end end)
