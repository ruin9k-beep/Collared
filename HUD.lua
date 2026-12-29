-- Collared: on-screen pieces: the Obey button and what it will do, the tug
-- banner, the leash lines, the gag badge and the screen-edge flash.

local ns = Collared
local UI = ns.UI
local HUD = {}
ns.HUD = HUD

local C = UI.C

---------------------------------------------------------------------------
-- Obey button (the secure button from Obey.lua, dressed up)
---------------------------------------------------------------------------
local obey = ns.Obey.button
if BackdropTemplateMixin then Mixin(obey, BackdropTemplateMixin) end
-- shift-drag to move (a plain click is Obey)
UI:Movable(obey, { key = "obey", point = { "BOTTOMRIGHT", "BOTTOMRIGHT", -260, 200 },
    canDrag = function() return IsShiftKeyDown() and not ns.InCombatLockdown() end })
if obey.SetBackdrop then
    obey:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 2 })
    obey:SetBackdropColor(0.30, 0.21, 0.10, 0.95)
    obey:SetBackdropBorderColor(0.91, 0.78, 0.42, 1)
end
local obeyText = UI:Text(obey, 20, { 0.96, 0.86, 0.59 }, "CENTER", "Fonts\\MORPHEUS.TTF")
obeyText:SetPoint("CENTER")
obeyText:SetText("OBEY")

local obeyInfo = UI:Frame(UIParent, 220, 40, false)
obeyInfo:SetPoint("TOP", obey, "BOTTOM", 0, -4)
local nextLine = UI:Text(obeyInfo, 11, C.text, "CENTER")
nextLine:SetPoint("TOP")
nextLine:SetWidth(220)
local queuedLine = UI:Text(obeyInfo, 10, C.muted, "CENTER")
queuedLine:SetPoint("TOP", nextLine, "BOTTOM", 0, -2)
queuedLine:SetWidth(220)

local function HasSlaveBonds()
    for _, b in pairs(ns.db.bonds) do if b.role == "slave" and b.status == "active" then return true end end
    return ns.Obey:Top() ~= nil
end

function HUD:UpdateObey()
    if not ns.db then return end
    local want = ns.db.options.obeyButton ~= false and HasSlaveBonds() and not ns.suspended
    if not ns.InCombatLockdown() then
        obey:Place()
        if want then obey:Show() else obey:Hide() end
    end
    local top = ns.Obey:Top()
    local key = ns.Obey:Key()
    if top then
        obey:SetAlpha(1)
        nextLine:SetText("Next: " .. (top.label or top.kind) .. (key and (" (key: " .. key .. ")") or ""))
    elseif ns.Obey.idle then
        obey:SetAlpha(0.8)
        nextLine:SetText("Follow " .. ns.Tokens:Name(ns.Obey.idle.partner) .. (key and (" (key: " .. key .. ")") or ""))
    else
        obey:SetAlpha(0.55)
        nextLine:SetText("Nothing to obey" .. (key and (" (key: " .. key .. ")") or ""))
    end
    local n = ns.len(ns.Obey.queue) - 1
    if n > 0 then
        local q = ns.Obey.queue[2]
        queuedLine:SetText("Queued: " .. (q.label or q.kind) .. (n > 1 and (" (+" .. (n - 1) .. ")") or ""))
    else
        queuedLine:SetText("")
    end
    obeyInfo:SetShown(obey:IsShown())
end
ns:Listen("OBEY_CHANGED", function() HUD:UpdateObey() end)
ns:Listen("BOND_CHANGED", function() HUD:UpdateObey(); HUD:UpdateGag() end)
ns:On("PLAYER_REGEN_ENABLED", function() HUD:UpdateObey() end)
ns:Listen("LOGIN", function() HUD:UpdateObey(); HUD:UpdateGag() end)
ns:Listen("SUSPEND_CHANGED", function()
    HUD:UpdateObey(); HUD:UpdateGag(); HUD:UpdateLeashLines(); HUD:UpdateSting(); HUD:UpdateTired()
    if ns.suspended then HUD:HideBanner() end
end)

---------------------------------------------------------------------------
-- Banner and notices
---------------------------------------------------------------------------
local banner = UI:Frame(UIParent, 360, 46, { 0.09, 0.075, 0.06, 0.94 }, C.selBorder)
banner:SetPoint("TOP", UIParent, "TOP", 0, -120)
banner:SetFrameStrata("HIGH")
banner.title = UI:Text(banner, 14, C.gold, "CENTER")
banner.title:SetPoint("TOP", 0, -8)
banner.sub = UI:Text(banner, 11, C.muted, "CENTER")
banner.sub:SetPoint("TOP", banner.title, "BOTTOM", 0, -3)
banner:Hide()

-- seconds: how long it stays (6 unless said). Long texts wrap.
local BANNER_MAX = 520
function HUD:Banner(title, sub, seconds)
    banner.title:SetText(title or "")
    banner.sub:SetText(sub or "")
    local tw, sw = UI:TextWidth(banner.title), UI:TextWidth(banner.sub)
    local w = math.max(260, math.min(BANNER_MAX, math.max(tw, sw) + 44))
    local inner = w - 36
    banner.title:SetWidth(inner)
    banner.sub:SetWidth(inner)
    -- (lines break at words, so a wrapped line isn't quite full; 1.12 can't
    -- say how tall a wrapped text is)
    local function Extra(width) return width <= inner and 0 or math.ceil(width / (inner * 0.9)) - 1 end
    banner:SetSize(w, 46 + Extra(tw) * 16 + Extra(sw) * 13)
    banner:Show()
    banner.until_ = GetTime() + (seconds or 6)
end
-- Takes the banner down early, if it still shows this title (nil: whatever it shows).
function HUD:HideBanner(title)
    if banner:IsShown() and (not title or banner.title:GetText() == title) then banner:Hide() end
end
ns:Every(0.5, function() if banner:IsShown() and GetTime() > (banner.until_ or 0) then banner:Hide() end end)

function HUD:Notice(text)
    if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(text, 0.91, 0.78, 0.42, 1) end
end

---------------------------------------------------------------------------
-- Screen-edge flash
---------------------------------------------------------------------------
local flash = ns.CreateFrame("Frame", nil, UIParent)
flash:SetAllPoints()
flash:SetFrameStrata("BACKGROUND")
local edges = {}
for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 40 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 40 },
    { "TOPLEFT", "BOTTOMLEFT", 40, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 40, nil } }) do
    local t = flash:CreateTexture(nil, "BACKGROUND")
    t:SetColorTexture(0.91, 0.70, 0.30, 0.35)
    t:SetPoint(spec[1]); t:SetPoint(spec[2])
    if spec[3] then t:SetWidth(spec[3]) end
    if spec[4] then t:SetHeight(spec[4]) end
    edges[i] = t
end
flash:Hide()
flash:SetScript("OnUpdate", function(self, el)
    self.left = (self.left or 0) - el
    self:SetAlpha(math.max(0, self.left / 0.8))
    if self.left <= 0 then self:Hide() end
end)

function HUD:Flash()
    if ns.db.options.flash == false then return end
    flash.left = 0.8
    flash:SetAlpha(1)
    flash:Show()
end

---------------------------------------------------------------------------
-- Leash lines: one per leash, for masters and slaves alike. Two people who
-- hold each other's leash share one line.
--   [arrow] Vexa Morrow - leash slack      (or taut / in flight / offline / ...)
-- The arrow is BloomRoute's: it turns toward the other person, green when
-- they're ahead and red when they're behind. Drag to move; right-click to
-- hide (Options turns it back on).
---------------------------------------------------------------------------
local ARROW = "Interface\\AddOns\\Collared\\media\\arrow"
local lines = ns.CreateFrame("Frame", "CollaredLeashLines", UIParent)
lines:SetSize(240, 24)
lines:SetFrameStrata("MEDIUM")
lines.rows = {}
UI:Movable(lines, { key = "leash", point = { "TOP", "TOP", 0, -92 }, tip = "Leash",
    hide = "leashLines", hidden = "Leash lines hidden. Turn them back on in Options." })
lines:Hide()
HUD.leashLines = lines

local function Row(i)
    local r = lines.rows[i]
    if r then return r end
    r = UI:Frame(lines, 240, 24, { 0.09, 0.075, 0.06, 0.88 }, C.border)
    r:SetPoint("TOP", lines, "TOP", 0, -(i - 1) * 26)
    r:EnableMouse(false)
    r.arrow = r:CreateTexture(nil, "ARTWORK")
    r.arrow:SetSize(20, 20)
    r.arrow:SetPoint("LEFT", 4, 0)
    r.arrow:SetTexture(ARROW)
    r.text = UI:Text(r, 11, C.text)
    r.text:SetPoint("LEFT", 28, 0)
    r.text:SetWordWrap(false)
    lines.rows[i] = r
    return r
end

local function BothLeashed(b)
    local other = ns.Mutual:Pair(b)
    return other and other.leash and other.leash.on and other or nil
end
-- Of two people leashed to each other, the leash that isn't shown: the
-- slack one, or else the longer.
function HUD.SharedLine(b)
    local other = BothLeashed(b)
    if not other then return false end
    local t1, t2 = ns.Leash.taut[b.id], ns.Leash.taut[other.id]
    if (t1 and true or false) ~= (t2 and true or false) then return not t1 end
    local l1, l2 = tonumber(b.leash.length) or 15, tonumber(other.leash.length) or 15
    if l1 ~= l2 then return l1 > l2 end
    return b.role == "slave"
end

function HUD:UpdateLeashLines()
    if not ns.db then return end
    lines:Place()
    local list = {}
    if ns.db.options.leashLines ~= false and not ns.suspended then
        for _, b in pairs(ns.db.bonds) do
            if b.status == "active" and b.leash and b.leash.on and not HUD.SharedLine(b) then table.insert(list, b) end
        end
        table.sort(list, function(a, b) return (a.created or 0) < (b.created or 0) end)
    end
    for i, b in ipairs(list) do
        local r = Row(i)
        local status, working = ns.Leash:Status(b)
        local text = ns.Tokens:Name(b.partner) .. " - " .. status .. (BothLeashed(b) and " (both leashed)" or "")
        r.text:SetText(text)
        r:SetWidth(math.max(140, r.text:GetStringWidth() + 40))
        local turn = working and ns.Leash:Turn(b)
        if turn then
            r.arrow:SetRotation(-math.rad(turn))
            local off = turn > 180 and 360 - turn or turn
            local t = off / 180
            r.arrow:SetVertexColor(0.3 + 0.6 * t, 0.85 - 0.55 * t, 0.4 - 0.15 * t)
            r.arrow:Show()
        else
            r.arrow:Hide()
        end
        if ns.Leash.taut[b.id] then r.text:SetTextColor(1, 0.55, 0.45)
        elseif not working then r.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
        else r.text:SetTextColor(C.text[1], C.text[2], C.text[3]) end
        r:Show()
    end
    for j = ns.len(list) + 1, ns.len(lines.rows) do lines.rows[j]:Hide() end
    lines:SetHeight(math.max(24, ns.len(list) * 26))
    lines:SetShown(ns.len(list) > 0)
end
ns:Every(0.1, function() HUD:UpdateLeashLines() end)

---------------------------------------------------------------------------
-- Gag badge
---------------------------------------------------------------------------
-- Drag to move it (the spot is saved); right-click hides it (Options turns
-- it back on). Starts at the top middle of the screen, clear of the buffs.
local gag = UI:Frame(UIParent, 220, 26, { 0.29, 0.14, 0.14, 0.92 }, C.badBorder)
gag:SetFrameStrata("MEDIUM")
gag.text = UI:Text(gag, 11, { 0.96, 0.84, 0.81 }, "CENTER")
gag.text:SetPoint("CENTER")
gag:Hide()
UI:Movable(gag, { key = "gag", point = { "TOP", "TOP", 0, -60 }, tip = "Gagged",
    hide = "gagBadge", hidden = "Gag badge hidden. Turn it back on in Options." })
HUD.gagBadge = gag

function HUD:UpdateGag()
    if not ns.db then return end
    local parts = {}
    for _, b in pairs(ns.db.bonds) do
        if b.role == "slave" and b.gag and b.gag.on and ns.Bonds:Active(b) then
            local ch = {}
            for _, c in ipairs(ns.Gag.CHANNELS) do if b.gag.channels and b.gag.channels[c.id] then table.insert(ch, c.label) end end
            table.insert(parts, "Gagged by " .. ns.Tokens:Name(b.partner) .. " - " .. (ch[1] and table.concat(ch, ", ") or "no channels"))
        end
    end
    gag:Place()
    if parts[1] and ns.db.options.gagBadge ~= false and not ns.suspended then
        gag.text:SetText(table.concat(parts, "\n"))
        gag:SetSize(gag.text:GetStringWidth() + 24, 10 + 14 * ns.len(parts))
        gag:Show()
    else
        gag:Hide()
    end
end

---------------------------------------------------------------------------
-- Pace badge: the order to walk or run I'm under (red while I break it)
---------------------------------------------------------------------------
local pace = UI:Frame(UIParent, 180, 26, { 0.09, 0.075, 0.06, 0.92 }, C.border)
pace:SetFrameStrata("MEDIUM")
pace.text = UI:Text(pace, 11, C.text, "CENTER")
pace.text:SetPoint("CENTER")
pace:Hide()
UI:Movable(pace, { key = "pace", point = { "TOP", "TOP", 210, -60 }, tip = "Pace order",
    hide = "paceBadge", hidden = "Pace badge hidden. Turn it back on in Options (Rules tab)." })
HUD.paceBadge = pace

function HUD:UpdatePace()
    if not ns.db then return end
    local bond = ns.Orders:Standing()
    if not bond or ns.db.options.paceBadge == false or ns.suspended then pace:Hide() return end
    pace:Place()
    pace.text:SetText(ns.Orders:Say(bond, "pacelabel"))
    pace:SetWidth(pace.text:GetStringWidth() + 24)
    pace:SetBackdropBorderColor(unpack(ns.Orders:PaceState(bond) == "broke" and C.badBorder or C.border))
    pace:Show()
end
for _, ev in ipairs({ "BOND_CHANGED", "LOGIN", "SUSPEND_CHANGED" }) do ns:Listen(ev, function() HUD:UpdatePace() end) end

---------------------------------------------------------------------------
-- Sting meter: how much a spanking stings (shown while it does)
---------------------------------------------------------------------------
local sting = UI:Frame(UIParent, 200, 22, { 0.08, 0.06, 0.05, 0.92 }, C.badBorder)
sting:SetFrameStrata("MEDIUM")
if sting.SetClipsChildren then sting:SetClipsChildren(true) end   -- the fill never shows past the bar
sting.fill = sting:CreateTexture(nil, "ARTWORK")
sting.fill:SetPoint("TOPLEFT", 1, -1); sting.fill:SetPoint("BOTTOMLEFT", 1, 1)
sting.fill:SetColorTexture(1, 1, 1, 0.92)    -- (tinted by how much it stings)
sting.text = UI:Text(sting, 12, { 0.96, 0.84, 0.81 }, "CENTER")
sting.text:SetPoint("CENTER")
sting:Hide()
UI:Movable(sting, { key = "sting", point = { "TOP", "TOP", 0, -32 }, tip = "Sting",
    hide = "stingMeter", hidden = "Sting meter hidden. Turn it back on in Options." })
HUD.stingMeter = sting

function HUD:UpdateSting()
    if not ns.db then return end
    local st, bond = ns.Spank:MySting()
    if st <= 0 or ns.db.options.stingMeter == false or ns.suspended then sting:Hide() return end
    sting:Place()
    sting.fill:SetWidth(math.max(1, 198 * math.min(st, ns.Spank.MAX) / ns.Spank.MAX))
    sting.fill:SetVertexColor(ns.Spank:Color(st))
    sting.text:SetText(ns.Spank:Word(st, bond))
    sting:Show()
end
ns:Listen("STING_CHANGED", function() HUD:UpdateSting() end)
ns:Every(0.25, function() if sting:IsShown() then HUD:UpdateSting() end end)

---------------------------------------------------------------------------
-- Tiredness meter: how tired a held weight is making them (shown while it does)
---------------------------------------------------------------------------
local tired = UI:Frame(UIParent, 200, 22, { 0.09, 0.07, 0.04, 0.92 }, C.panelBorder)
tired:SetFrameStrata("MEDIUM")
if tired.SetClipsChildren then tired:SetClipsChildren(true) end   -- the fill never shows past the bar
tired.fill = tired:CreateTexture(nil, "ARTWORK")
tired.fill:SetPoint("TOPLEFT", 1, -1); tired.fill:SetPoint("BOTTOMLEFT", 1, 1)
tired.fill:SetColorTexture(1, 1, 1, 0.92)    -- (tinted by how tired they are)
tired.text = UI:Text(tired, 12, { 0.96, 0.90, 0.78 }, "CENTER")
tired.text:SetPoint("CENTER")
tired:Hide()
UI:Movable(tired, { key = "tired", point = { "TOP", "TOP", 0, -8 }, tip = "Tiredness",
    hide = "tiredMeter", hidden = "Tiredness meter hidden. Turn it back on in Options." })
HUD.tiredMeter = tired

function HUD:UpdateTired()
    if not ns.db then return end
    local t, bond = ns.Weights:MyTired()
    if t <= 0 or ns.db.options.tiredMeter == false or ns.suspended then tired:Hide() return end
    tired:Place()
    tired.fill:SetWidth(math.max(1, 198 * math.min(t, ns.Weights.MAX) / ns.Weights.MAX))
    tired.fill:SetVertexColor(ns.Weights:Color(t))
    tired.text:SetText(ns.Weights:Word(t, bond))
    tired:Show()
end
ns:Listen("TIRED_CHANGED", function() HUD:UpdateTired() end)
ns:Every(0.25, function() if tired:IsShown() then HUD:UpdateTired() end end)

---------------------------------------------------------------------------
-- Favor meter: where I stand with a master who has rules on (from the
-- middle: right for favor, left for disfavor). Words only, no numbers.
---------------------------------------------------------------------------
local favor = UI:Frame(UIParent, 200, 22, { 0.08, 0.06, 0.05, 0.92 }, C.panelBorder)
favor:SetFrameStrata("MEDIUM")
if favor.SetClipsChildren then favor:SetClipsChildren(true) end
favor.fill = favor:CreateTexture(nil, "ARTWORK")
favor.fill:SetColorTexture(1, 1, 1, 0.92)    -- (tinted by the level)
local favorMid = favor:CreateTexture(nil, "OVERLAY")
favorMid:SetColorTexture(0.6, 0.55, 0.45, 0.8)
favorMid:SetPoint("TOP", favor, "TOP", 0, -1); favorMid:SetPoint("BOTTOM", favor, "BOTTOM", 0, 1); favorMid:SetWidth(1)
favor.text = UI:Text(favor, 12, { 0.96, 0.92, 0.85 }, "CENTER")
favor.text:SetPoint("CENTER")
favor:Hide()
local favorOpts = { key = "favor", point = { "TOP", "TOP", 0, -92 }, tip = "Favor",
    hide = "favorMeter", hidden = "Favor meter hidden. Turn it back on in Options (Rules tab)." }
UI:Movable(favor, favorOpts)
HUD.favorMeter = favor

-- My oldest slave bond whose master has rules on
local function FavorBond()
    local best
    for _, b in pairs(ns.db.bonds) do
        if b.role == "slave" and b.status == "active" and ns.Rules:On(b) and (not best or (b.created or 0) < (best.created or 0)) then best = b end
    end
    return best
end

function HUD:UpdateFavor()
    if not ns.db then return end
    local bond = FavorBond()
    if not bond or ns.db.options.favorMeter == false or ns.suspended then favor:Hide() return end
    favor:Place()
    local R = ns.Rules
    local f = R:Favor(bond)
    ns.RulesWindow.SetFavorMeter(favor, favor.fill, favor.text, f, R:Word(f, bond))
    favorOpts.tip = R.Cap(R:Names(bond).favor) .. " - " .. ns.Tokens:Name(bond.partner)
    favor:Show()
end
ns:Listen("FAVOR_CHANGED", function() HUD:UpdateFavor() end)
ns:Listen("BOND_CHANGED", function() HUD:UpdateFavor() end)
ns:Listen("LOGIN", function() HUD:UpdateFavor() end)
ns:Listen("SUSPEND_CHANGED", function() HUD:UpdateFavor() end)
