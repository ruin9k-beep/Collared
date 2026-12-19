-- Collared: a master's settings for one bond. Edits a copy; Save sends it to
-- the slave (privately, with a note of what changed).

local ns = Collared
local UI = ns.UI
local C = UI.C
local S = {}
ns.BondSettings = S

local f, bond, work

local COLORS = { "8a5a2b", "1c1c1c", "7a1f2a", "c0c4c8", "2b4a7a", "5a2b6a" }

local function Changed(a, b) return ns.Serialize(a) ~= ns.Serialize(b) end

local function Build()
    f = UI:Window("CollaredBondSettings", 900, 780, "Bond Settings")
    local left = ns.CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", 12, -48); left:SetSize(430, 680)
    local right = ns.CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", 456, -48); right:SetSize(430, 680)

    -- Titles
    local t = UI:Section(left, "Titles")
    t:SetPoint("TOPLEFT"); t:SetPoint("RIGHT", left, "RIGHT"); t:SetHeight(70)
    local l1 = UI:Label(t, "Your title", 11); l1:SetPoint("TOPLEFT", 10, -26)
    f.myTitle = UI:Edit(t, 195, 22, function(v) work.titles.master = v end); f.myTitle:SetPoint("TOPLEFT", 10, -38)
    f.myTitle:SetMaxLetters(24)
    local l2 = UI:Label(t, "Their title", 11); l2:SetPoint("TOPLEFT", 220, -26)
    f.theirTitle = UI:Edit(t, 195, 22, function(v) work.titles.slave = v end); f.theirTitle:SetPoint("TOPLEFT", 220, -38)
    f.theirTitle:SetMaxLetters(24)

    -- Collar
    local c = UI:Section(left, "Collar")
    c:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -10); c:SetPoint("RIGHT", left, "RIGHT"); c:SetHeight(208)
    f.mode = UI:Radios(c, ns.Bonds.MODES,
        function() return work.mode end, function(v) work.mode = v; S:Refresh() end)
    f.mode:SetPoint("TOPLEFT", 10, -26)
    local il = UI:Label(c, "Item", 11); il:SetPoint("TOPLEFT", 10, -50)
    f.item = UI:Button(c, "", 405, 22, function(self)
        UI:CollarItemMenu(self, function(item) work.item = item; S:Refresh() end)
    end)
    f.item:SetPoint("TOPLEFT", 10, -62)
    local tl = UI:Label(c, "Tag text", 11); tl:SetPoint("TOPLEFT", 10, -90)
    f.tag = UI:Edit(c, 405, 22, function(v) work.tag = v end); f.tag:SetPoint("TOPLEFT", 10, -102)
    f.tag:SetMaxLetters(60)
    local sl = UI:Label(c, "Style", 11); sl:SetPoint("TOPLEFT", 10, -130)
    f.style = UI:Edit(c, 230, 22, function(v) work.style = v end); f.style:SetPoint("TOPLEFT", 10, -142)
    local cl = UI:Label(c, "Color", 11); cl:SetPoint("TOPLEFT", 252, -130)
    f.swatches = {}
    for i, hex in ipairs(COLORS) do local hex = hex
        local b = ns.CreateFrame("Button", nil, c, "BackdropTemplate")
        b:SetSize(24, 24)
        b:SetPoint("TOPLEFT", 252 + (i - 1) * 28, -142)
        local r, g, bl = tonumber(string.sub(hex, 1, 2), 16) / 255, tonumber(string.sub(hex, 3, 4), 16) / 255, tonumber(string.sub(hex, 5, 6), 16) / 255
        UI:Backdrop(b, { r, g, bl, 1 }, C.border, 1)
        b:SetScript("OnClick", function() work.color = hex; S:Refresh() end)
        b.hex = hex
        f.swatches[i] = b
    end
    local wl = UI:Label(c, "Works when:", 11); wl:SetPoint("TOPLEFT", 10, -180)
    f.worn = UI:Radios(c, ns.Bonds.WORN_RULES,
        function() return work.wornRule end, function(v) work.wornRule = v end)
    f.worn:SetPoint("LEFT", wl, "RIGHT", 10, 0)

    -- Leash
    local p = UI:Section(left, "Leash")
    p:SetPoint("TOPLEFT", c, "BOTTOMLEFT", 0, -10); p:SetPoint("RIGHT", left, "RIGHT"); p:SetHeight(84)
    local ll = UI:Label(p, "Leash length", 11); ll:SetPoint("TOPLEFT", 10, -32)
    f.length = UI:Slider(p, 240, 3, 60, 1, function() return work.leash.length or 15 end,
        function(v) work.leash.length = v; f.lengthText:SetText(v .. " yd") end)
    f.length:SetPoint("LEFT", ll, "RIGHT", 10, 0)
    f.lengthText = UI:Text(p, 12, C.text); f.lengthText:SetPoint("LEFT", f.length, "RIGHT", 8, 0)
    f.pauseInst = UI:Check(p, "Pause leash in dungeons/raids", function() return work.leash.pauseInstances ~= false end,
        function(v) work.leash.pauseInstances = v end)
    f.pauseInst:SetPoint("TOPLEFT", 8, -54)

    -- Custom commands
    local cc = UI:Section(left, "Your own commands")
    cc:SetPoint("TOPLEFT", p, "BOTTOMLEFT", 0, -10); cc:SetPoint("RIGHT", left, "RIGHT"); cc:SetHeight(258)
    f.cmdList = UI:List(cc, 26, function(list)
        local r = ns.CreateFrame("Frame", nil, list); r:SetHeight(26)
        r.name = UI:Edit(r, 170, 22); r.name:SetPoint("LEFT", 0, 0)
        r.emote = UI:Button(r, "", 120, 22, nil, "chip"); r.emote:SetPoint("LEFT", r.name, "RIGHT", 6, 0)
        r.del = UI:Button(r, "X", 24, 22); r.del:SetPoint("LEFT", r.emote, "RIGHT", 6, 0)
        return r
    end, function(r, cmd, i)
        r.name:SetText(cmd.name or "")
        r.name:SetScript("OnTextChanged", function(self, user) if user then cmd.name = self:GetText() end end)
        r.emote:SetLabel((cmd.follow and "follows" or (cmd.emote and ("/" .. string.lower(cmd.emote)) or "no action")) .. " " .. UI.ICON.down)
        r.emote:SetScript("OnClick", function(self)
            local items = { { label = "No action", fn = function() cmd.emote, cmd.follow = nil, nil; S:Refresh() end },
                { label = "Follow me", fn = function() cmd.emote, cmd.follow = nil, true; S:Refresh() end } }
            for _, e in ipairs(ns.Control.EMOTES) do local e = e
                table.insert(items, { label = "/" .. string.lower(e[1]), fn = function() cmd.emote, cmd.follow = e[1], nil; S:Refresh() end })
            end
            UI:Menu(self, items)
        end)
        r.del:SetScript("OnClick", function() table.remove(work.commands, i); S:Refresh() end)
    end)
    f.cmdList:SetPoint("TOPLEFT", 10, -26); f.cmdList:SetSize(400, 196)
    local addCmd = UI:Button(cc, "+ Add command", 120, 22, function()
        table.insert(work.commands, { name = "Fetch my drink" }); S:Refresh()
    end, "good")
    addCmd:SetPoint("BOTTOMLEFT", 10, 10)

    -- Gag
    local g = UI:Section(right, "Gag")
    g:SetPoint("TOPLEFT"); g:SetPoint("RIGHT", right, "RIGHT"); g:SetHeight(200)
    UI:Label(g, "Channels it garbles", 11):SetPoint("TOPLEFT", 10, -26)
    f.gagChannels = {}
    for i, ch in ipairs(ns.Gag.CHANNELS) do local ch = ch
        local cb = UI:Check(g, ch.label, function() return work.gag.channels[ch.id] end, function(v) work.gag.channels[ch.id] = v or nil end)
        cb:SetPoint("TOPLEFT", 10 + ns.mod(i - 1, 4) * 100, -40 - math.floor((i - 1) / 4) * 24)
        f.gagChannels[i] = cb
    end
    UI:Label(g, "Style", 11):SetPoint("TOPLEFT", 10, -96)
    f.gagStyle = {}
    for i, st in ipairs(ns.Gag.STYLES) do
        local grp = UI:Radios(g, { { st.id, st.label .. "  |cffa89f8d\"" .. st.sample .. "\"|r" } },
            function() return work.gag.style end, function(v) work.gag.style = v; S:Refresh() end)
        grp:SetPoint("TOPLEFT", 12, -112 - (i - 1) * 20)
        f.gagStyle[i] = grp
    end
    UI:Label(g, "((, )), (( )) and OOC: always pass through.", 11):SetPoint("TOPLEFT", 10, -178)

    -- Scripts
    local sc = UI:Section(right, "Collar scripts")
    sc:SetPoint("TOPLEFT", g, "BOTTOMLEFT", 0, -10); sc:SetPoint("RIGHT", right, "RIGHT"); sc:SetHeight(470)
    UI:Label(sc, "Follows the slave's name. Tokens like {slave} {master} {other} {slavehis}", 10):SetPoint("TOPLEFT", 10, -26)
    f.scriptList = UI:List(sc, 56, function(list)
        local r = ns.CreateFrame("Frame", nil, list); r:SetHeight(56)
        r.trigger = UI:Button(r, "", 180, 22, nil, "chip"); r.trigger:SetPoint("TOPLEFT", 0, 0)
        r.chanceL = UI:Label(r, "%", 11)
        r.chance = UI:Edit(r, 40, 22, nil, true); r.chance:SetPoint("LEFT", r.trigger, "RIGHT", 6, 0)
        r.chanceL:SetPoint("LEFT", r.chance, "RIGHT", 2, 0)
        r.cool = UI:Edit(r, 56, 22); r.cool:SetPoint("LEFT", r.chanceL, "RIGHT", 8, 0)
        r.coolL = UI:Label(r, "s", 11); r.coolL:SetPoint("LEFT", r.cool, "RIGHT", 2, 0)
        r.del = UI:Button(r, "X", 22, 22); r.del:SetPoint("TOPRIGHT", 0, 0)
        r.text = UI:Edit(r, 400, 22); r.text:SetPoint("TOPLEFT", 0, -26); r.text:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.text:SetTextColor(1, 0.6, 0.38)
        return r
    end, function(r, s, i)
        local trig = ns.Scripts.BY_ID[s.trigger] or {}
        r.trigger:SetLabel((trig.label or s.trigger) .. " " .. UI.ICON.down)
        r.trigger:SetScript("OnClick", function(self)
            local items = {}
            for _, tr in ipairs(ns.Scripts.TRIGGERS) do local tr = tr
                table.insert(items, { label = tr.label, fn = function() s.trigger = tr.id; S:Refresh() end })
            end
            UI:Menu(self, items)
        end)
        r.chance:SetText(tostring(s.chance or 100))
        r.chance:SetScript("OnTextChanged", function(self, user) if user then s.chance = tonumber(self:GetText()) or 0 end end)
        if s.trigger == "TIMER" then
            r.cool:SetText((s.min or 10) .. "-" .. (s.max or 20)); r.coolL:SetText("min")
            r.cool:SetScript("OnTextChanged", function(self, user)
                if not user then return end
                local a, b = ns.match(self:GetText(), "(%d+)%s*%-%s*(%d+)")
                a = tonumber(a) or tonumber(self:GetText())
                s.min, s.max = a, tonumber(b) or a
            end)
        else
            r.cool:SetText(tostring(s.cooldown or 0)); r.coolL:SetText("s")
            r.cool:SetScript("OnTextChanged", function(self, user) if user then s.cooldown = tonumber(self:GetText()) or 0 end end)
        end
        r.text:SetText(s.text or "")
        r.text:SetScript("OnTextChanged", function(self, user) if user then s.text = self:GetText() end end)
        r.del:SetScript("OnClick", function() table.remove(work.scripts, i); S:Refresh() end)
    end)
    f.scriptList:SetPoint("TOPLEFT", 10, -46); f.scriptList:SetSize(410, 380)
    local addScript = UI:Button(sc, "+ Add script", 110, 22, function()
        table.insert(work.scripts, { trigger = "LAND", chance = 25, cooldown = 60, text = "'s collar bell jingles." })
        S:Refresh()
        f.scriptList:ScrollToEnd()
    end, "good")
    addScript:SetPoint("BOTTOMLEFT", 10, 10)
    local defaults = UI:Button(sc, "Default bell set", 120, 22, function()
        for _, d in ipairs(ns.Bonds.DEFAULT_SCRIPTS) do table.insert(work.scripts, ns.Copy(d)) end
        S:Refresh()
    end)
    defaults:SetPoint("LEFT", addScript, "RIGHT", 8, 0)

    -- footer
    f.endBond = UI:Button(f, "End bond", 110, 28, function()
        local b = bond
        ns:Confirm("End your bond with " .. ns.Tokens:Name(b.partner) .. " and take back the collar?", function()
            ns.Bonds:End(b); f:Hide()
        end)
    end, "bad")
    f.endBond:SetPoint("BOTTOMLEFT", 12, 12)
    f.save = UI:Button(f, "Save", 110, 28, function() S:Save() end, "good")
    f.save:SetPoint("BOTTOMRIGHT", -12, 12)
    local cancel = UI:Button(f, "Cancel", 100, 28, function() f:Hide() end)
    cancel:SetPoint("RIGHT", f.save, "LEFT", -8, 0)
    f.Refresh = function() S:Refresh() end
end

function S:Refresh()
    if not f or not work then return end
    f.title:SetText("Bond Settings - " .. ns.Tokens:Name(bond.partner))
    f.myTitle:SetText(work.titles.master or ""); f.theirTitle:SetText(work.titles.slave or "")
    f.mode:Refresh(); f.worn:Refresh()
    f.item:SetLabel(UI:CollarItemName(work.item) .. " " .. UI.ICON.down)
    if work.mode == "item" then f.item:Enable() else f.item:Disable() end
    f.tag:SetText(work.tag or ""); f.style:SetText(work.style or "")
    for _, s in ipairs(f.swatches) do s:SetBackdropBorderColor(unpack(s.hex == work.color and C.selBorder or C.border)) end
    f.length:Refresh(); f.lengthText:SetText((work.leash.length or 15) .. " yd")
    f.pauseInst:Refresh()
    for _, cb in ipairs(f.gagChannels) do cb:Refresh() end
    for _, gr in ipairs(f.gagStyle) do gr:Refresh() end
    f.cmdList:SetItems(work.commands)
    f.scriptList:SetItems(work.scripts)
end

function S:Save()
    -- the leash and gag may have been switched on or off while this was open
    work.leash.on = bond.leash and bond.leash.on or false
    work.gag.on = bond.gag and bond.gag.on or false
    local changes, notes = {}, {}
    for _, k in ipairs(ns.Bonds.SHARED) do
        if k ~= "rev" and k ~= "group" and Changed(work[k], bond[k]) then changes[k] = work[k] end
    end
    if not next(changes) then f:Hide() return end
    if changes.titles then
        table.insert(notes, "Your titles are now " .. (work.titles.master or "?") .. " and " .. (work.titles.slave or "?") .. ".")
    end
    local other = false
    for k in pairs(changes) do if k ~= "titles" then other = true end end
    if other then table.insert(notes, "Your collar's settings were changed.") end
    ns.Bonds:Update(bond, changes, table.concat(notes, " "), "You changed the bond's settings.")
    f:Hide()
end

function S:Open(b)
    if not b or b.role ~= "master" then return end
    if not f then Build() end
    bond = b
    work = {}
    for _, k in ipairs(ns.Bonds.SHARED) do work[k] = ns.Copy(b[k]) end
    work.titles = work.titles or {}
    work.leash = work.leash or { on = false, length = 15 }
    work.gag = work.gag or { on = false, channels = {}, style = "mmph" }
    work.gag.channels = work.gag.channels or {}
    work.scripts = work.scripts or {}
    work.commands = work.commands or {}
    f:Show()
    self:Refresh()
end
