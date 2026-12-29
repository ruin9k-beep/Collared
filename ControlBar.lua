-- Collared: the master's control bar. A small movable bar to control a
-- slave without opening the main window:
--   [grip] [Lirien Ashby - leash slack v] [Tug] [Leash] [Command v] [Message] [gear] [Collared]
--   [grip] [Emote v] [Gag] [Strip v] [Buffs v] [Spank] [Weights] [Rules: Favored v] [Inspect] [Take]
-- The name button picks which slave (when there are several). Drag the
-- grip (::) to move the bar; right-click the grip to hide it (Options turns
-- it back on). Shown only while you have a slave.

local ns = Collared
local UI = ns.UI
local C = UI.C
local A = ns.MasterActions
local Bar = {}
ns.ControlBar = Bar

local f, current

-- the two rows. The name button stretches to make the first as wide as the second.
local ROWS = {
    { "who", "tug", "leash", "command", "message", "settings", "main" },
    { "emote", "gag", "strip", "buffs", "spank", "weights", "rules", "inspect", "take" },
}
local LEFT, GAP, WHO_MIN = 22, 4, 180

local function Slaves() return ns.Bonds:List("master") end

local function Selected()
    local list = Slaves()
    local b = ns.Bonds:Get(current or (ns.db and ns.db.options.controlBarSlave))
    if b and b.role == "master" and b.status == "active" then return b end
    return list[1]
end
function Bar:Selected() return Selected() end

local function Build()
    f = ns.CreateFrame("Frame", "CollaredControlBar", UIParent, "BackdropTemplate")
    f:SetSize(600, 64)
    f:SetFrameStrata("MEDIUM")
    UI:Backdrop(f, { 0.09, 0.075, 0.06, 0.92 }, C.border, 1)

    local grip = ns.CreateFrame("Frame", nil, f)
    grip:SetSize(16, 30)
    grip:SetPoint("TOPLEFT", 2, -2)
    grip.tex = grip:CreateTexture(nil, "ARTWORK")
    grip.tex:SetTexture("Interface\\Cursor\\UI-Cursor-Move")
    grip.tex:SetSize(14, 14)
    grip.tex:SetPoint("CENTER")
    grip.tex:SetVertexColor(0.8, 0.7, 0.55)
    f.grip = grip
    UI:Movable(f, { key = "controlBar", point = { "BOTTOM", "BOTTOM", 0, 150 }, handle = grip,
        tip = "Collared control bar", hide = "controlBar", hidden = "Control bar hidden. Turn it back on in Options." })

    f.buttons = {}
    local prev = grip
    local function Add(key, label, w, fn, tip)
        local b = UI:Button(f, label, w, 26, fn)
        b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
        b.tip = tip
        f.buttons[key] = b
        prev = b
        return b
    end

    Add("who", "", 220, function(self)
        local items = {}
        for _, b in ipairs(Slaves()) do local b = b
            table.insert(items, { label = ns.Tokens:Name(b.partner), fn = function()
                current = b.id
                ns.db.options.controlBarSlave = b.id
                Bar:Refresh()
            end })
        end
        if items[1] then UI:Menu(self, items) end
    end, "Pick which slave this bar controls.")
    -- each acts on the slave the bar shows
    local function On(fn) return function(self) local b = Selected(); if b then fn(b, self) end end end
    Add("tug", "Tug", 46, On(A.Tug))
    Add("leash", "Leash", 56, On(A.ToggleLeash))
    Add("command", "Command " .. UI.ICON.down, 94, On(function(b, self) A.CommandMenu(self, b) end))
    Add("message", "Message", 64, On(A.Message), "Show a message on their screen.")
    Add("emote", "Emote " .. UI.ICON.down, 70, On(function(b, self) A.EmoteMenu(self, b) end), "Force an emote. " .. A.EMOTE_TIP)
    Add("gag", "Gag", 50, On(A.ToggleGag))
    Add("strip", "Strip " .. UI.ICON.down, 64, On(function(b, self) A.StripMenu(self, b) end), "Take off one piece or everything visible, or dress them again.")
    Add("buffs", "Buffs", 64, On(function(b, self) A.BuffMenu(self, b) end), "Make them dismiss one buff or all of them.")
    Add("spank", "Spank", 56, On(A.Spank))
    Add("weights", "Weights", 64, On(A.Weights), "Make them hold something heavy")
    Add("rules", "Rules", 64, On(function(b, self) A.RulesMenu(self, b) end))
    Add("inspect", "Inspect", 62, On(A.Inspect))
    Add("take", "Take", 46, On(A.Take))
    Add("settings", UI.ICON.gear, 28, On(A.Settings), "Bond settings")
    Add("main", UI.ICON.main, 28, function()
        local b = Selected()
        if b then ns.MainWindow:Select(b.id) else ns.MainWindow:Open() end
    end, "Open Collared")
    f:Hide()
end

function Bar:Refresh()
    if not ns.db then return end
    if not f then Build() end
    f:Place()
    local b = Selected()
    if not b or ns.db.options.controlBar == false or ns.suspended then f:Hide() return end
    current = b.id
    local btn = f.buttons
    local status = (b.leash and b.leash.on) and ns.Leash:Status(b) or (ns.Bonds:Active(b) and "collar on" or "collar off")
    local many = ns.len(Slaves()) > 1
    btn.who:SetLabel(ns.Tokens:Name(b.partner) .. " - " .. status .. (many and " " .. UI.ICON.down or ""))
    local pace = ns.Orders:PaceLine(b)
    btn.who.tip = ns.Tokens:Name(b.partner) .. " - " .. status .. (pace and ("\nPace: " .. pace) or "") .. (many and "\nClick to pick another slave." or "")
    btn.leash:SetLabel(A.LeashLabel(b, "Unleash", "Leash"))
    btn.gag:SetLabel(A.GagLabel(b))
    A.UpdateButtons(b, { btn.leash, btn.command, btn.message, btn.emote, btn.gag, btn.strip, btn.buffs, btn.spank, btn.weights, btn.inspect, btn.take }, btn.tug)
    local n = ns.Weights:Names(b)
    btn.weights:SetLabel(ns.Weights.Cap(n.weights))
    btn.weights:SetWidth(math.max(56, UI:TextWidth(btn.weights.label) + 18))
    btn.message:SetLabel(ns.Popups:Names().popup)
    btn.message:SetWidth(math.max(56, UI:TextWidth(btn.message.label) + 18))
    btn.buffs:SetLabel(ns.Orders:Names(b).buffs .. " " .. UI.ICON.down)
    btn.buffs:SetWidth(math.max(56, UI:TextWidth(btn.buffs.label) + 18))
    btn.rules:SetLabel(A.RulesLabel(b))
    btn.rules:SetWidth(math.max(56, UI:TextWidth(btn.rules.label) + 18))
    local rn = ns.Rules:Names(b)
    btn.rules.tip = ns.Rules.Cap(rn.praise) .. " or " .. string.lower(rn.scold) .. " them, or open their " .. rn.rules .. " (forbidden words, honorifics, " .. rn.favor .. ")"
    btn.weights.tip = "Make them " .. n.hold .. " " .. n.lightFlavor .. ", " .. n.mediumFlavor .. ", " .. n.heavyFlavor .. " or " .. n.massiveFlavor
    local screen = UIParent:GetWidth() or 0
    if screen < 400 then screen = 100000 end
    local function RowWidth(keys)
        local w = LEFT
        for _, k in ipairs(keys) do w = w + btn[k]:GetWidth() + GAP end
        return w
    end
    local others = RowWidth(ROWS[1]) - btn.who:GetWidth()
    btn.who:SetWidth(math.max(WHO_MIN, math.min(RowWidth(ROWS[2]), screen) - others))
    -- width follows the buttons; a row too wide for the screen wraps
    local w, line = LEFT, 0
    for i, keys in ipairs(ROWS) do
        local x = LEFT
        if i > 1 then line = line + 1 end
        for _, k in ipairs(keys) do
            local bw = btn[k]:GetWidth()
            if x > LEFT and x + bw + GAP > screen then x, line = LEFT, line + 1 end
            btn[k]:ClearAllPoints()
            btn[k]:SetPoint("TOPLEFT", f, "TOPLEFT", x, -4 - line * 30)
            x = x + bw + GAP
            w = math.max(w, x)
        end
    end
    f:SetSize(w, 34 + line * 30)
    f.grip:SetHeight(30 + line * 30)
    f:Show()
end

function Bar:Reset()
    if not f then Build() end
    f:ResetPlace()
end

ns:Listen("BOND_CHANGED", function() Bar:Refresh() end)
ns:Listen("LOGIN", function() Bar:Refresh() end)
ns:Listen("SUSPEND_CHANGED", function() Bar:Refresh() end)
ns:Every(1, function() if f and f:IsShown() then Bar:Refresh() end end)
ns:Listen("FAVOR_CHANGED", function() Bar:Refresh() end)
