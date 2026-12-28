-- Collared: the master's Message window. Write a message that pops up on
-- the slave's screen, with or without the Obey prompt, and keep the ones
-- used often (Popups.lua; /cpop sends them from a macro).

local ns = Collared
local UI = ns.UI
local C = UI.C
local P = {}
ns.PopupWindow = P

local f, bond
local obey = true

local function SendIt(text, asks)
    if bond then ns.MasterActions.Try(ns.Popups:Send(bond, text, asks)) end
end

local function Preview()
    local text = f.text:GetText() or ""
    if text == "" or not string.find(text, "{", 1, true) then f.preview:SetText("") return end
    text = string.gsub(text, "|", "")
    f.preview:SetText("They will see: " .. ns.Tokens:Names(ns.Popups:Fill(bond, text)))
end

local function Build()
    f = UI:Window("CollaredMessage", 460, 500, "")
    UI:Label(f, "The message can use tokens, such as {slave}.", 11):SetPoint("TOPLEFT", 14, -50)
    f.text = UI:Edit(f, 432, 24, Preview)
    f.text:SetPoint("TOPLEFT", 14, -68)
    f.text:SetMaxLetters(ns.Popups.TEXT_MAX)
    f.text:SetScript("OnEnterPressed", function(self) SendIt(self:GetText(), obey); self:ClearFocus() end)
    f.preview = UI:Label(f, "", 10)
    f.preview:SetPoint("TOPLEFT", 14, -98); f.preview:SetWidth(432); f.preview:SetHeight(26)

    f.obey = UI:Check(f, "Ask them to press Obey", function() return obey end, function(v) obey = v end)
    f.obey:SetPoint("TOPLEFT", 10, -126)
    f.obey.tip = "You are told whether they obeyed or ignored the message."
    f.send = UI:Button(f, "Send", 120, 26, function() SendIt(f.text:GetText(), obey) end, "good")
    f.send:SetPoint("TOPRIGHT", -14, -124)

    UI:Label(f, "Name", 11):SetPoint("TOPLEFT", 14, -166)
    f.name = UI:Edit(f, 256, 24)
    f.name:SetPoint("TOPLEFT", 56, -160)
    f.name:SetMaxLetters(ns.Popups.NAME_LEN)
    f.name.tip = "A macro can send a saved message by its name: /cpop followed by the name."
    f.save = UI:Button(f, "Save message", 120, 26, function()
        local ok = ns.MasterActions.Try(ns.Popups:Save(f.name:GetText(), f.text:GetText(), obey))
        if ok then f.name:SetText(""); P:Refresh() end
    end)
    f.save:SetPoint("TOPRIGHT", -14, -159)

    local s = UI:Section(f, "Saved messages")
    s:SetPoint("TOPLEFT", 14, -198); s:SetSize(432, 210)
    f.list = UI:List(s, 28, function(list)
        local r = ns.CreateFrame("Frame", nil, list)
        r:SetHeight(28)
        r.pick = UI:Button(r, "", 300, 24, nil, "chip")
        r.pick:SetPoint("LEFT", 0, 0)
        r.pick.label:SetJustifyH("LEFT")
        r.send = UI:Button(r, "Send", 56, 24, nil, "good")
        r.send:SetPoint("LEFT", r.pick, "RIGHT", 4, 0)
        r.del = UI:Button(r, "X", 24, 24, nil, "bad")
        r.del:SetPoint("LEFT", r.send, "RIGHT", 4, 0)
        r.del.tip = "Delete this message."
        return r
    end, function(r, m)
        r.pick:SetLabel(m.name)
        r.pick.tip = "\"" .. m.text .. "\"\n" .. (m.obey and "Asks them to press Obey." or "Doesn't ask them to press Obey.") .. "\nClick to edit it."
        r.pick:SetScript("OnClick", function()
            obey = m.obey
            f.text:SetText(m.text); f.name:SetText(m.name)
            f.obey:Refresh(); Preview()
        end)
        r.send:SetScript("OnClick", function() SendIt(m.text, m.obey) end)
        if bond and ns.Bonds:Active(bond) then r.send:Enable() else r.send:Disable() end
        r.del:SetScript("OnClick", function() ns.Popups:Delete(m); P:Refresh() end)
    end, { bar = true })
    f.list:SetPoint("TOPLEFT", 10, -26); f.list:SetPoint("BOTTOMRIGHT", -8, 8)
    f.empty = UI:Text(s, 12, C.muted, "CENTER")
    f.empty:SetPoint("TOP", s, "TOP", 0, -80); f.empty:SetWidth(380)
    f.empty:SetText("You have no saved messages.")

    f.nums = {}
    for i, n in ipairs({
        { "show", "Seconds a message stays on their screen", "Enter 1 to 60 seconds." },
        { "wait", "Seconds they have to press Obey", "Enter 5 to 600 seconds. After that, the message counts as ignored." },
    }) do local n = n
        local y = -418 - (i - 1) * 30
        UI:Label(f, n[2], 11):SetPoint("TOPLEFT", 14, y - 6)
        local e = UI:Edit(f, 54, 22, function(v)
            if tonumber(v) then ns.db.options.popups.cfg[n[1]] = tonumber(v) end
        end)
        e:SetPoint("TOPLEFT", 300, y)
        e.tip = n[3]
        f.nums[n[1]] = e
    end
end

function P:Open(b)
    if not b or b.role ~= "master" then return end
    if not f then Build() end
    bond = b
    local o = ns.db.options.popups
    o.cfg = ns.Popups.CleanCfg(o.cfg)
    for k, e in pairs(f.nums) do e:SetText(tostring(o.cfg[k])) end
    f:Show()
    self:Refresh()
end

function P:Refresh()
    if not f or not f:IsShown() then return end
    if not (bond and ns.Bonds:Get(bond.id)) then f:Hide() return end
    f.title:SetText(ns.Popups:Names().popup .. " - " .. ns.Tokens:Name(bond.partner))
    if ns.Bonds:Active(bond) then f.send:Enable() else f.send:Disable() end
    f.obey:Refresh()
    Preview()
    local saved = ns.Popups:Saved()
    f.list:SetItems(saved)
    f.empty:SetShown(not saved[1])
end

ns:Listen("BOND_CHANGED", function() P:Refresh() end)
ns:Listen("SUSPEND_CHANGED", function(why) if why and f and f:IsShown() then f:Hide() end end)
