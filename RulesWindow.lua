-- Collared: the master's Rules panel for one slave (UI:GamePanel, like
-- Spank and Weights). Their favor (a meter from the middle, in words: no
-- numbers but the log's), Praise and Scold, the standing rules (forbidden
-- words, honorifics, whether a broken rule stops the message) and what
-- changed their favor lately. The control bar's Rules button gives Praise
-- and Scold without opening it.
-- The rules are a copy until Save, which sends them to the slave.

local ns = Collared
local UI = ns.UI
local C = UI.C
local RW = {}
ns.RulesWindow = RW

local f, work

local function Build()
    f = UI:GamePanel("CollaredRules", "Rules", 650, { 0.08, 0.06, 0.05, 1 }, function() RW:Refresh() end)
    -- favor: a mark at neutral; the fill runs from it (Refresh)
    local mid = f.meter:CreateTexture(nil, "OVERLAY")
    mid:SetColorTexture(0.6, 0.55, 0.45, 0.8)
    mid:SetPoint("TOP", f.meter, "TOP", 0, -1); mid:SetPoint("BOTTOM", f.meter, "BOTTOM", 0, 1); mid:SetWidth(1)

    f.choices = f:Choices({ { "praise", "Praise" }, { "scold", "Scold" } }, -160, function(bond, id)
        ns.MasterActions.Try(ns.Rules:Praise(bond, id == "scold"))
    end)
    UI:StyleButton(f.choices[2], "bad")
    f.choices[2].sub:SetTextColor(0.90, 0.72, 0.68)

    local line = f:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(C.border[1], C.border[2], C.border[3], 0.6)
    line:SetPoint("TOPLEFT", 14, -214); line:SetSize(292, 1)

    -- the rules
    f.on = UI:Check(f, "", function() return work and work.on end, function(v) work.on = v; RW:Refresh() end)
    f.on:SetPoint("TOPLEFT", 12, -222)
    f.on.tip = "Collared checks what they say and tells you when they break a rule. When this is off, only praising and scolding change their favor."
    UI:Label(f, "Forbidden words (damn* also covers damned)", 10):SetPoint("TOPLEFT", 14, -250)
    f.forbidden = UI:Edit(f, 292, 22, function(v) work.forbidden = v end)
    f.forbidden:SetPoint("TOPLEFT", 14, -262)
    f.forbidden:SetMaxLetters(ns.Rules.TEXT_MAX)
    f.forbidden.tip = "Separate words or phrases with commas, like \"no, never, damn*\". Capital letters don't matter. To make them speak in the third person, forbid \"I, me, my, mine\"."
    f.emotes = UI:Check(f, "Check their emotes (/e) too", function() return work and work.emotes end, function(v) work.emotes = v end)
    f.emotes:SetPoint("TOPLEFT", 12, -288)
    UI:Label(f, "Honorifics (they must use at least one of these)", 10):SetPoint("TOPLEFT", 14, -316)
    f.honorifics = UI:Edit(f, 292, 22, function(v) work.honorifics = v end)
    f.honorifics:SetPoint("TOPLEFT", 14, -328)
    f.honorifics:SetMaxLetters(200)
    f.honorifics.tip = "Separate them with commas, like \"{mastertitle}, ma'am, my lady\". {mastertitle} is your title in this bond. Leave this blank if you don't want to require any."
    f.honorWhisper = UI:Check(f, "When they whisper to you", function() return work and work.honorWhisper end, function(v) work.honorWhisper = v end)
    f.honorWhisper:SetPoint("TOPLEFT", 12, -354)
    f.honorName = UI:Check(f, "When they say your name", function() return work and work.honorName end, function(v) work.honorName = v end)
    f.honorName:SetPoint("TOPLEFT", 12, -378)
    f.block = UI:Check(f, "Don't send messages that break a rule", function() return work and work.block end, function(v) work.block = v end)
    f.block:SetPoint("TOPLEFT", 12, -402)
    f.block.tip = "You're told about broken rules whether this is on or off."
    f.save = UI:Button(f, "Save rules", 110, 24, function() RW:Save() end, "good")
    f.save:SetPoint("TOPLEFT", 14, -432)
    f.unsaved = UI:Label(f, "", 10, C.gold)
    f.unsaved:SetPoint("LEFT", f.save, "RIGHT", 10, 0)

    local line2 = f:CreateTexture(nil, "ARTWORK")
    line2:SetColorTexture(C.border[1], C.border[2], C.border[3], 0.6)
    line2:SetPoint("TOPLEFT", 14, -466); line2:SetSize(292, 1)

    -- what moved their favor lately
    f.lately = UI:Label(f, "RECENT CHANGES", 10, C.gold)
    f.lately:SetPoint("TOPLEFT", 14, -474)
    f.log = UI:List(f, 16, function(list)
        local l = ns.CreateFrame("Frame", nil, list)
        l:SetHeight(16)
        l.t = UI:Text(l, 11, { 0.72, 0.68, 0.60 }); l.t:SetPoint("LEFT", 0, 0); l.t:SetPoint("RIGHT", 0, 0)
        l.t:SetWordWrap(false)
        return l
    end, function(l, e)
        local d = tonumber(e.d) or 0
        local col = d >= 0 and "|cff9fd98a+" or "|cfff2a898"
        l.t:SetText("|cffa89f8d" .. date("%H:%M", e.t) .. "|r  " .. col .. string.format("%.0f", d) .. "|r  " .. tostring(e.s))
    end, { bar = true })
    f.log:SetPoint("TOPLEFT", 14, -488); f.log:SetPoint("BOTTOMRIGHT", -12, 64)

    local reset = UI:Button(f, "Reset favor", 120, 22, function()
        local b = f.bond
        if b then ns:Confirm("Set " .. ns.Tokens:Name(b.partner) .. "'s favor back to neutral and clear the list of changes?", function() ns.Rules:Reset(b) end) end
    end)
    reset:SetPoint("BOTTOMRIGHT", -14, 34)
    reset.tip = "Sets their favor back to neutral and clears the list above."
    f.note:SetPoint("BOTTOMLEFT", 14, 12)
    f.Refresh = function() RW:Refresh() end
end

-- The fill runs from the middle: left for disfavor, right for favor.
function RW.SetFavorMeter(meter, fill, text, favor, word)
    local R = ns.Rules
    local w = (meter:GetWidth() - 2) / 2
    local part = math.min(1, math.abs(favor) / R.MAX)
    fill:ClearAllPoints()
    if part > 0.005 then
        if favor >= 0 then
            fill:SetPoint("TOPLEFT", meter, "TOP", 0, -1); fill:SetPoint("BOTTOMLEFT", meter, "BOTTOM", 0, 1)
        else
            fill:SetPoint("TOPRIGHT", meter, "TOP", 0, -1); fill:SetPoint("BOTTOMRIGHT", meter, "BOTTOM", 0, 1)
        end
        fill:SetWidth(math.max(1, w * part))
        fill:SetVertexColor(R:Color(favor))
        fill:Show()
    else
        fill:Hide()
    end
    text:SetText(word)
end

function RW:Refresh()
    if not f or not f:IsShown() then return end
    local bond = f.bond
    if not (bond and ns.Bonds:Get(bond.id)) then f:Hide() return end
    local R = ns.Rules
    local n = R:Names(bond)
    local favor = R:Favor(bond)
    local saved = bond.rules or R:New()
    f:Header(R.Cap(n.rules), R:Say(bond, saved.on and "ruleson" or "rulesoff") .. " - " .. string.lower(R:Word(favor, bond)))
    RW.SetFavorMeter(f.meter, f.fill, f.meterText, favor, R:Word(favor, bond))
    -- the last thing that moved it
    local log = bond.favorLog or {}
    local last = log[ns.len(log)]
    f:SetReaction(nil, last and (tostring(last.s) .. " - " .. date("%H:%M", last.t)) or "")
    for _, b in ipairs(f.choices) do
        b:SetLabel(n[b.id]); b.sub:SetText(n[b.id .. "flavor"])
        if ns.Bonds:Active(bond) then b:Enable() else b:Disable() end
    end
    f.on:Refresh(); f.emotes:Refresh(); f.honorWhisper:Refresh(); f.honorName:Refresh(); f.block:Refresh()
    f.on.text:SetText(R:Say(bond, "ruleson"))
    local terms = R.Terms(work.forbidden)
    f.note:SetText(work.on and (terms[1] or ns.Trim(work.honorifics or "") ~= "") and R:Say(bond, "rulesnote") or R:Say(bond, "rulesnone"))
    local changed = ns.Serialize(R.Clean(work)) ~= ns.Serialize(R.Clean(saved))
    f.unsaved:SetText(changed and "Not saved yet" or "")
    f.lately:SetText(string.upper("Recent changes"))
    if last ~= f.logLast or ns.len(log) ~= f.logCount then
        f.logLast, f.logCount = last, ns.len(log)
        f.log:SetItems(log, true)
        f.log:ScrollToEnd()
    end
end

function RW:Save()
    local bond = f and f.bond
    if not bond then return end
    local r = ns.Rules.Clean(work)
    ns.Bonds:Update(bond, { rules = r }, "Your " .. ns.Rules:Names(bond).rules .. " were changed.", "You changed their " .. ns.Rules:Names(bond).rules .. ".")
    work = ns.Copy(r)
    self:Refresh()
end

function RW:Open(b)
    if not b or b.role ~= "master" then return end
    if not f then Build() end
    work = ns.Copy(b.rules or ns.Rules:New())
    f.forbidden:SetText(work.forbidden or "")
    f.honorifics:SetText(work.honorifics or "")
    f.logLast, f.logCount = nil, nil
    f:Open(b)
end

ns:Listen("FAVOR_CHANGED", function() RW:Refresh() end)
ns:Listen("BOND_CHANGED", function() RW:Refresh() end)
