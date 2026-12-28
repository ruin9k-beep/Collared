-- Collared: UI building blocks in the mockups' look (dark leather, gold).

local ns = Collared
local UI = {}
ns.UI = UI

local WHITE = "Interface\\Buttons\\WHITE8X8"
UI.C = {
    bg = { 0.09, 0.075, 0.06, 0.97 }, bar = { 0.13, 0.10, 0.07, 1 }, border = { 0.42, 0.34, 0.21, 1 },
    panel = { 0.115, 0.095, 0.075, 1 }, panelBorder = { 0.23, 0.18, 0.125, 1 }, field = { 0.063, 0.05, 0.04, 1 },
    gold = { 0.91, 0.78, 0.42 }, text = { 0.925, 0.90, 0.84 }, muted = { 0.66, 0.62, 0.55 },
    btn = { 0.23, 0.165, 0.10, 1 }, btnBorder = { 0.54, 0.42, 0.23, 1 }, btnHi = { 0.30, 0.22, 0.13, 1 },
    good = { 0.18, 0.29, 0.165, 1 }, goodBorder = { 0.365, 0.54, 0.29, 1 },
    bad = { 0.29, 0.14, 0.14, 1 }, badBorder = { 0.60, 0.29, 0.23, 1 },
    sel = { 0.18, 0.14, 0.094, 1 }, selBorder = { 0.79, 0.635, 0.31, 1 },
}
local C = UI.C

function UI:Backdrop(f, bg, border, edge)
    if not f.SetBackdrop then
        if BackdropTemplateMixin then Mixin(f, BackdropTemplateMixin) else return end
    end
    f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = edge or 1 })
    f:SetBackdropColor(unpack(bg or C.panel))
    f:SetBackdropBorderColor(unpack(border or C.panelBorder))
end

function UI:Frame(parent, w, h, bg, border)
    local f = ns.CreateFrame("Frame", nil, parent, "BackdropTemplate")
    if w then f:SetWidth(w) end
    if h then f:SetHeight(h) end
    if bg ~= false then self:Backdrop(f, bg, border) end
    return f
end

function UI:Text(parent, size, color, justify, font)
    -- 1.12 draws nothing unless the text starts out with a font: the game's
    -- normal one, then Collared's (with no outline flag, which 1.12 refuses)
    local fs = parent:CreateFontString(nil, "OVERLAY", ns.IS112 and "GameFontNormal" or nil)
    if ns.IS112 then
        fs:SetFont(font or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 12)
        fs:SetShadowOffset(0, 0)
    else
        fs:SetFont(font or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size or 12, "")
    end
    local c = color or C.text
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("TOP")
    fs:SetWordWrap(true)
    return fs
end

function UI:Title(parent, text, size)
    local fs = self:Text(parent, size or 16, C.gold, "LEFT", "Fonts\\MORPHEUS.TTF")
    fs:SetText(text or "")
    return fs
end

---------------------------------------------------------------------------
-- Windows
---------------------------------------------------------------------------
-- Makes a frame movable by dragging it (or its handle), with its spot kept
-- in options.windows[key]. o: key, point ({ point, relativePoint, x, y };
-- where it starts), handle, canDrag (a check before each drag), tip (a
-- tooltip title), and for frames that can be hidden: hide (the option a
-- right-click turns off) and hidden (what to tell the player then).
--   f:Place()       puts it where it was left (once; call when shown)
--   f:ResetPlace()  back to where it starts
function UI:Movable(f, o)
    local h = o.handle or f
    local point = o.point or { "CENTER", "CENTER", 0, 0 }
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart", function() if not o.canDrag or o.canDrag() then f:StartMoving() end end)
    h:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local p, _, rp, x, y = f:GetPoint()
        ns.db.options.windows[o.key] = { p, rp, x, y }
    end)
    if o.hide then
        h:SetScript("OnMouseUp", function(_, button)
            if button ~= "RightButton" then return end
            ns.db.options[o.hide] = false
            f:Hide()
            if o.hidden then ns:Print(o.hidden) end
            if ns.Options then ns.Options:Refresh() end
        end)
    end
    if o.tip then
        h:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(o.tip, 0.91, 0.78, 0.42)
            GameTooltip:AddLine(o.hide and "Drag to move. Right-click to hide." or "Drag to move.", 1, 1, 1)
            GameTooltip:Show()
        end)
        h:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local function Put(p)
        f:ClearAllPoints()
        f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    end
    function f:Place()
        if self.placed or not ns.db then return end
        self.placed = true
        local pos = ns.db.options.windows[o.key]
        if pos then Put(pos) end
    end
    function f:ResetPlace()
        if ns.db then ns.db.options.windows[o.key] = nil end
        self.placed = true
        Put(point)
    end
    Put(point)
    return f
end

function UI:Window(name, w, h, title)
    local f = ns.CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(w, h)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:EnableMouse(true)
    self:Backdrop(f, C.bg, C.border, 2)
    local bar = self:Frame(f, nil, 36, C.bar, C.border)
    bar:SetPoint("TOPLEFT", 2, -2)
    bar:SetPoint("TOPRIGHT", -2, -2)
    self:Movable(f, { key = name, handle = bar })
    f.bar = bar
    f.title = self:Title(bar, title, 16)
    f.title:SetPoint("LEFT", 12, 0)
    local close = self:Button(bar, "X", 24, 24, function() f:Hide() end)
    close:SetPoint("RIGHT", -6, 0)
    f.close = close
    f:Hide()
    if name then tinsert(UISpecialFrames, name) end
    f:SetScript("OnShow", function()
        f:Place()
        if f.Refresh then f:Refresh() end
    end)
    return f
end

---------------------------------------------------------------------------
-- Buttons
---------------------------------------------------------------------------
local STYLES = {
    normal = { C.btn, C.btnBorder, C.text },
    good = { C.good, C.goodBorder, { 0.89, 0.94, 0.85 } },
    bad = { C.bad, C.badBorder, { 0.96, 0.84, 0.81 } },
    chip = { { 0.14, 0.11, 0.08, 1 }, C.border, C.text },
    tab = { { 0, 0, 0, 0 }, { 0.29, 0.235, 0.157, 1 }, C.muted },
    tabOn = { C.btn, C.btnBorder, C.gold },
}

function UI:StyleButton(b, style)
    local s = STYLES[style or "normal"] or STYLES.normal
    b.style = style
    self:Backdrop(b, s[1], s[2])
    if b.label then b.label:SetTextColor(s[3][1], s[3][2], s[3][3]) end
end

function UI:Button(parent, text, w, h, onClick, style)
    local b = ns.CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(w or 100, h or 26)
    self:Backdrop(b)     -- (the backdrop first, then the label over it)
    b.label = self:Text(b, 12, C.text, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(text or "")
    b.label:SetWordWrap(false)
    -- the label stays inside the button (a longer one ends in "...")
    b.label:SetWidth(math.max(1, (w or 100) - 8))
    -- (the button's own width: 1.12 doesn't pass it reliably)
    b:HookScript("OnSizeChanged", function(self)
        local width = self:GetWidth()
        if width and width > 8 then self.label:SetWidth(width - 8) end
    end)
    self:StyleButton(b, style)
    b:SetScript("OnEnter", function(self)
        local on = self:IsEnabled()     -- (1.12 may say 0, which counts as true)
        if on and on ~= 0 and self.style ~= "tabOn" then self:SetBackdropBorderColor(unpack(C.selBorder)) end
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        UI:StyleButton(self, self.style)
        if self.tip then GameTooltip:Hide() end
    end)
    b:SetScript("OnClick", function(self, button) if onClick then onClick(self, button) end end)
    b.SetLabel = function(self, t) self.label:SetText(t) end
    local disable, enable = b.Disable, b.Enable
    b.Disable = function(self) disable(self); self:SetAlpha(0.45) end
    b.Enable = function(self) enable(self); self:SetAlpha(1) end
    return b
end

function UI:Check(parent, label, get, set)
    local c = ns.CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(22, 22)
    c.text = self:Text(c, 12, C.text)
    c.text:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c.text:SetText(label or "")
    c.text:SetWordWrap(false)
    c:SetScript("OnClick", function(self) if set then set(self:GetChecked() and true or false) end end)
    c:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function(self) if self.tip then GameTooltip:Hide() end end)
    c.Refresh = function(self) if get then self:SetChecked(get() and true or false) end end
    pcall(c.Refresh, c)
    return c
end

-- Radio group: options { {value, label}, ... }, laid out in a row.
function UI:Radios(parent, options, get, set, spacing)
    local group = { buttons = {} }
    local prev
    for _, o in ipairs(options) do local o = o
        local r = ns.CreateFrame("CheckButton", nil, parent, "UIRadioButtonTemplate")
        r:SetSize(16, 16)
        r.text = self:Text(r, 12, C.text)
        r.text:SetPoint("LEFT", r, "RIGHT", 3, 0)
        r.text:SetText(o[2])
        r.text:SetWordWrap(false)
        r.value = o[1]
        r:SetScript("OnClick", function() set(o[1]); group:Refresh() end)
        if prev then r:SetPoint("LEFT", prev.text, "RIGHT", spacing or 14, 0) end
        table.insert(group.buttons, r)
        prev = r
    end
    function group:Refresh()
        local v = get()
        for _, r in ipairs(self.buttons) do r:SetChecked(r.value == v) end
    end
    function group:SetPoint(a, b, c, d, e) self.buttons[1]:SetPoint(a, b, c, d, e) end
    pcall(group.Refresh, group)
    return group
end

function UI:Edit(parent, w, h, onChange, numeric)
    local e = ns.CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    e:SetSize(w or 120, h or 24)
    e:SetAutoFocus(false)
    e:SetFontObject(ChatFontNormal or GameFontHighlight)
    e:SetTextInsets(6, 6, 0, 0)
    if numeric then e:SetNumeric(true) end
    self:Backdrop(e, C.field, C.border)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e:SetScript("OnTextChanged", function(self, user) if user and onChange then onChange(self:GetText()) end end)
    -- e.tip: shown on hover, as on buttons and checks
    e:SetScript("OnEnter", function(self)
        if not self.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    e:SetScript("OnLeave", function(self) if self.tip then GameTooltip:Hide() end end)
    return e
end

function UI:Label(parent, text, size, color)
    local fs = self:Text(parent, size or 11, color or C.muted)
    fs:SetText(text or "")
    return fs
end

function UI:Section(parent, title)
    local f = self:Frame(parent, nil, nil, C.panel, C.panelBorder)
    if title then
        f.head = self:Text(f, 11, C.gold)
        f.head:SetPoint("TOPLEFT", 10, -9)
        f.head:SetText(string.upper(title))
    end
    return f
end

-- How wide a text would be on one line. Measured on a text with no width
-- of its own: a text given a width (every button's label) reports that
-- width on 1.12, so sizing a frame by its own label grows it every time.
local ruler
function UI:TextWidth(fs)
    if not ruler then
        local f = ns.CreateFrame("Frame", nil, UIParent)
        f:SetSize(1, 1)
        f:SetPoint("TOPLEFT")
        f:SetAlpha(0)
        ruler = self:Text(f, 12)
        ruler:SetPoint("TOPLEFT")
        ruler:SetWordWrap(false)
    end
    local font, size, flags = fs:GetFont()
    if font and ns.IS112 then ruler:SetFont(font, size)
    elseif font then ruler:SetFont(font, size, flags or "") end
    ruler:SetText(fs:GetText() or "")
    return ruler:GetStringWidth() or 0
end

-- A small popup list of choices under a button. It closes on a choice, on a
-- click anywhere else (the button that opened it too), on Escape, and when
-- that button goes away.
local menu, catcher
function UI:Menu(anchor, items)
    if not menu then
        -- an unseen sheet over the whole screen, just under the menu
        catcher = ns.CreateFrame("Frame", nil, UIParent)
        catcher:SetFrameStrata("DIALOG")
        catcher:SetAllPoints(UIParent)
        catcher:EnableMouse(true)
        catcher:SetScript("OnMouseDown", function() menu:Hide() end)
        catcher:Hide()
        menu = ns.CreateFrame("Frame", "CollaredMenu", UIParent, "BackdropTemplate")
        menu:SetFrameStrata("FULLSCREEN_DIALOG")
        menu:SetScript("OnHide", function() catcher:Hide() end)
        menu:SetScript("OnUpdate", function(self)
            if self.anchor and not self.anchor:IsVisible() then self:Hide() end
        end)
        menu:SetClampedToScreen(true)
        self:Backdrop(menu, C.bg, C.border, 1)
        menu.rows = {}
        menu:EnableMouse(true)
        tinsert(UISpecialFrames, "CollaredMenu")
    end
    for _, r in ipairs(menu.rows) do r:Hide() end
    local w = 160
    for i, it in ipairs(items) do local it = it
        local r = menu.rows[i]
        if not r then
            r = self:Button(menu, "", w - 8, 22, nil, "chip")
            r.label:SetJustifyH("LEFT")
            r.label:ClearAllPoints()
            r.label:SetPoint("LEFT", 8, 0)
            menu.rows[i] = r
        end
        r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 23)
        r:SetLabel(it.label)
        w = math.max(w, self:TextWidth(r.label) + 32)
        r:SetScript("OnClick", function() if it.note then return end menu:Hide(); if it.fn then it.fn() end end)   -- (note: a line to read, not to pick)
        r:Show()
    end
    for i = 1, ns.len(items) do menu.rows[i]:SetWidth(w - 8) end
    menu:SetSize(w, ns.len(items) * 23 + 8)
    menu:ClearAllPoints()
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    menu.anchor, menu.items = anchor, items
    catcher:Show()
    menu:Show()
    return menu
end

function UI:Slider(parent, w, min, max, step, get, set)
    local s = ns.CreateFrame("Slider", nil, parent, "BackdropTemplate")
    s:SetOrientation("HORIZONTAL")
    s:SetSize(w or 160, 14)
    self:Backdrop(s, C.field, C.border)
    s:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    s:SetMinMaxValues(min, max)
    s:SetValueStep(step or 1)
    s:SetObeyStepOnDrag(true)
    pcall(function() s:SetValue(get()) end)
    -- 1.12 may not pass a userInAction argument, so also track the drag ourselves:
    -- a programmatic SetValue (Refresh) never fires OnMouseDown, so it can't set the flag.
    s:SetScript("OnMouseDown", function() s.__user = true end)
    s:SetScript("OnValueChanged", function(self, v, user) if user or s.__user then set(math.floor(v + 0.5)) end end)
    s.Refresh = function(self) self:SetValue(get()) end
    return s
end

-- Scrolling list of rows made by makeRow(parent) and filled by fill(row, item).
-- A list of rows that scrolls with the mouse wheel. o.bar: a scroll bar
-- at the right when there's more than fits (logs). SetItems(items, follow):
-- with follow, a list scrolled to the end stays at the end as items come in.
function UI:List(parent, rowHeight, makeRow, fill, o)
    o = o or {}
    local f = ns.CreateFrame("Frame", nil, parent)
    f.rows, f.items, f.offset = {}, {}, 0
    local function Visible() return math.max(1, math.floor(f:GetHeight() / rowHeight)) end
    local function Last() return math.max(0, ns.len(f.items) - Visible()) end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(self, delta)
        self.offset = math.max(0, math.min(Last(), self.offset - (delta or 0) * 2))
        self:Draw()
    end)
    if o.bar then
        local bar = ns.CreateFrame("Slider", nil, f, "BackdropTemplate")
        bar:SetOrientation("VERTICAL")
        bar:SetWidth(10)
        bar:SetPoint("TOPRIGHT", 0, 0); bar:SetPoint("BOTTOMRIGHT", 0, 0)
        self:Backdrop(bar, C.field, C.border)
        bar:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
        bar:SetValueStep(1)
        bar:SetMinMaxValues(0, 0)
        bar:SetScript("OnValueChanged", function(_, v)
            if f.drawing then return end
            f.offset = math.max(0, math.min(Last(), math.floor((v or 0) + 0.5)))
            f:Draw()
        end)
        bar:EnableMouseWheel(true)
        bar:SetScript("OnMouseWheel", function(_, delta) f:GetScript("OnMouseWheel")(f, delta) end)
        f.bar = bar
    end
    function f:SetItems(items, follow)
        -- (a log is the same list, grown: compare with how long it was last time)
        local wasAtEnd = self.offset >= math.max(0, (self.count or 0) - Visible())
        self.items = items or {}
        if follow and wasAtEnd then self.offset = Last() end
        self.offset = math.max(0, math.min(self.offset, Last()))
        self:Draw()
    end
    function f:ScrollToEnd()
        self.offset = Last()
        self:Draw()
    end
    function f:Draw()
        local visible = Visible()
        local scrolls = self.bar and ns.len(self.items) > visible
        for i = 1, visible do
            local row = self.rows[i]
            if not row then
                row = makeRow(self)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
                row:SetPoint("RIGHT", self, "RIGHT", self.bar and -14 or 0, 0)
                self.rows[i] = row
            end
            local item = self.items[i + self.offset]
            if item then fill(row, item, i + self.offset); row:Show() else row:Hide() end
        end
        for i = visible + 1, ns.len(self.rows) do self.rows[i]:Hide() end
        self.count = ns.len(self.items)
        if self.bar then
            self.drawing = true
            self.bar:SetMinMaxValues(0, Last())
            self.bar:SetValue(self.offset)
            self.drawing = nil
            if scrolls then self.bar:Show() else self.bar:Hide() end
        end
    end
    f:SetScript("OnSizeChanged", function(self) self:Draw() end)
    return f
end

-- Little pictures for buttons and lists, from the game's own art (the
-- game's fonts have no symbols like arrows, checks or gears).
UI.ICON = {
    down  = "|TInterface\\Buttons\\Arrow-Down-Up:12:12:0:-2|t",
    check = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t",
    gear  = "|TInterface\\Icons\\INV_Misc_Gear_01:16:16|t",
    main  = "|TInterface\\Icons\\INV_Jewelry_Necklace_07:16:16|t",
    undo  = "|TInterface\\Buttons\\UI-RefreshButton:14:14|t",
}
-- 1.12 text can't hold pictures (|T|t is 2.0+): short words instead
if ns.IS112 then UI.ICON = { down = "v", check = "+", gear = "Set", main = "Col", undo = "<" } end

-- The collar item picker (offer and Bond settings): the default collar and
-- the TRP3 items the master has. pick(item) gets { class, name, icon, custom }.
function UI:CollarItemName(item)
    return item and item.custom and item.name or "Leather Collar (default)"
end

function UI:CollarItemMenu(anchor, pick)
    local items = { { label = self:CollarItemName(nil), fn = function() pick({ name = "Leather Collar", custom = false }) end } }
    for _, it in ipairs(ns.Collar:MyItems()) do local it = it
        table.insert(items, { label = it.name, fn = function() pick({ class = it.class, name = it.name, icon = it.icon, custom = true }) end })
    end
    self:Menu(anchor, items)
end

-- Little status tags (Collar on / Leashed / Gagged)
function UI:Chip(parent, text, color)
    local f = self:Frame(parent, nil, 16, { color[1], color[2], color[3], 1 }, { color[1] * 1.4, color[2] * 1.4, color[3] * 1.4, 1 })
    f.text = self:Text(f, 10, C.text, "CENTER")
    f.text:SetPoint("CENTER")
    f.text:SetWordWrap(false)
    f.SetLabel = function(self, t)
        self.text:SetText(t)
        self:SetWidth(self.text:GetStringWidth() + 12)
    end
    f:SetLabel(text)
    return f
end

UI.CHIP = {
    on = { 0.176, 0.29, 0.165 }, off = { 0.29, 0.235, 0.157 }, leash = { 0.29, 0.227, 0.118 },
    gag = { 0.29, 0.14, 0.14 }, taut = { 0.45, 0.2, 0.12 }, bad = { 0.55, 0.13, 0.11 },
}

---------------------------------------------------------------------------
-- A master's game panel (Spank, Weights): the slave's portrait, name and
-- state line, a meter with a word on it, how they took the last thing, two
-- rows of two big choices, and a note at the bottom. It refreshes itself
-- four times a second while shown (sting and tiredness fade on their own).
--   local p = UI:GamePanel(name, title, height, meterBg, refresh)
--   p:Choices(list, y, onClick)   list: { {id, label}... }; 3rd and 4th are "bad"
--   p:SetMeter(value, max, word, r, g, b)
--   p:SetReaction(line, fallback)
--   p:Open(bond) / p.bond
---------------------------------------------------------------------------
local REACTION = { 1, 0.5, 0.25 }     -- (emote color)

function UI:GamePanel(name, title, height, meterBg, refresh)
    local f = self:Window(name, 320, height, title)
    f.portrait = ns.Portraits:Create(f, 44, 44)
    f.portrait:SetPoint("TOPLEFT", 14, -46)
    f.who = self:Text(f, 13, C.text); f.who:SetPoint("TOPLEFT", 68, -52); f.who:SetWidth(238); f.who:SetWordWrap(false)
    f.state = self:Text(f, 11, C.muted); f.state:SetPoint("TOPLEFT", 68, -70); f.state:SetWidth(238); f.state:SetWordWrap(false)

    f.meter = self:Frame(f, 292, 22, meterBg, C.panelBorder)
    f.meter:SetPoint("TOPLEFT", 14, -100)
    if f.meter.SetClipsChildren then f.meter:SetClipsChildren(true) end   -- the fill never shows past the bar
    f.fill = f.meter:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT", 1, -1); f.fill:SetPoint("BOTTOMLEFT", 1, 1)
    f.fill:SetColorTexture(1, 1, 1, 1)
    f.meterText = self:Text(f.meter, 12, C.text, "CENTER"); f.meterText:SetPoint("CENTER")
    -- how they took the last thing that happened
    f.reaction = self:Text(f, 11, REACTION); f.reaction:SetPoint("TOPLEFT", 14, -130); f.reaction:SetWidth(292)
    f.reaction:SetJustifyH("LEFT")
    f.note = self:Label(f, "", 10)
    f.note:SetPoint("BOTTOMLEFT", 14, 16); f.note:SetWidth(292)

    -- big buttons, two to a row, under y; each gets a smaller line (b.sub)
    function f:Choices(list, y, onClick)
        local out = {}
        for i, c in ipairs(list) do local c = c
            local b = UI:Button(self, c[2], 141, 42, function() if self.bond then onClick(self.bond, c[1]) end end, i >= 3 and "bad" or nil)
            b:SetPoint("TOPLEFT", 14 + ns.mod(i - 1, 2) * 151, y - math.floor((i - 1) / 2) * 50)
            b.label:ClearAllPoints(); b.label:SetPoint("CENTER", 0, 7)
            b.sub = UI:Text(b, 10, i >= 3 and { 0.90, 0.72, 0.68 } or C.muted, "CENTER")
            b.sub:SetPoint("CENTER", 0, -8); b.sub:SetWidth(133); b.sub:SetWordWrap(false)
            b.id = c[1]
            out[i] = b
        end
        return out
    end

    function f:SetMeter(value, max, word, r, g, b)
        if value > 0 then
            self.fill:SetWidth(math.max(1, (self.meter:GetWidth() - 2) * math.min(value, max) / max))
            self.fill:SetVertexColor(r, g, b)
            self.fill:Show()
        else
            self.fill:Hide()
        end
        self.meterText:SetText(word)
    end

    -- the line as it showed in chat; else a muted fallback
    function f:SetReaction(line, fallback)
        if line then
            self.reaction:SetTextColor(unpack(REACTION))
            self.reaction:SetText(ns.Tokens:Names(line))
        else
            self.reaction:SetTextColor(unpack(C.muted))
            self.reaction:SetText(fallback or "")
        end
    end

    -- the header every game panel shows
    function f:Header(gameTitle, state)
        local name = ns.Tokens:Name(self.bond.partner)
        self.title:SetText(gameTitle .. " - " .. name)
        self.who:SetText(name)
        self.state:SetText(ns.Bonds:TitleLine(self.bond) .. " - " .. state)
        self.portrait:SetKey(self.bond.partner)
    end

    function f:Open(b)
        if not b or b.role ~= "master" then return end
        self.bond = b
        self:Show()
        refresh()
    end

    local acc = 0
    f:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if acc < 0.25 then return end
        acc = 0
        refresh()
    end)
    return f
end
