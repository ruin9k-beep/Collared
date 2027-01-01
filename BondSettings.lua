-- Collared: a master's settings for one bond. Edits a copy; Save sends it to
-- the slave (privately, with a note of what changed). In a mutual bond the
-- slave can open it too: Save then goes through the master (Mutual:EditWorn).

local ns = Collared
local UI = ns.UI
local C = UI.C
local S = {}
ns.BondSettings = S

local f, bond, work, opened
local saving   -- the work that's waiting for the master's answer (the collar I wear)

local COLORS = { "8a5a2b", "1c1c1c", "7a1f2a", "c0c4c8", "2b4a7a", "5a2b6a" }

local function Changed(a, b) return ns.Serialize(a) ~= ns.Serialize(b) end

-- The partner's role in the bond shown.
function S.Other() return bond.role == "master" and "slave" or "master" end

-- Which game a script (or trigger) belongs to: "collar", "spank",
-- "weights", "ambient" or "rules".
function S.GameOf(trigger)
    local trig = ns.Scripts.BY_ID[trigger or ""] or {}
    if trig.spank then return "spank" end
    if trig.weight then return "weights" end
    if trig.ambient then return "ambient" end
    if trig.rules then return "rules" end
    return "collar"
end
S.GAMES = { "collar", "spank", "weights", "ambient", "rules" }
-- The scripts of one game, in their order in the list.
function S.ForGame(list, game)
    if not game then return list end
    local out = {}
    for _, sc in ipairs(list or {}) do if S.GameOf(sc.trigger) == game then table.insert(out, sc) end end
    return out
end

-- A list of scripts to edit in place: Bond settings edits a bond's (one
-- game at a time), Options > Scripts edits the defaults. list() gives the
-- table being edited; refresh() redraws after a change; game(), if given,
-- says which game's triggers the trigger menu offers. Show it with
-- l:SetItems(S.ForGame(list, game)).
function S.ScriptList(parent, list, refresh, game)
    local l = UI:List(parent, 56, function(lf)
        local r = ns.CreateFrame("Frame", nil, lf); r:SetHeight(56)
        r.trigger = UI:Button(r, "", 180, 22, nil, "chip"); r.trigger:SetPoint("TOPLEFT", 0, 0)
        r.chanceL = UI:Label(r, "%", 11)
        r.chance = UI:Edit(r, 40, 22, nil, true); r.chance:SetPoint("LEFT", r.trigger, "RIGHT", 6, 0)
        r.chanceL:SetPoint("LEFT", r.chance, "RIGHT", 2, 0)
        r.cool = UI:Edit(r, 48, 22); r.cool:SetPoint("LEFT", r.chanceL, "RIGHT", 6, 0)
        r.coolL = UI:Label(r, "s", 11); r.coolL:SetPoint("LEFT", r.cool, "RIGHT", 2, 0)
        r.del = UI:Button(r, "X", 22, 22); r.del:SetPoint("TOPRIGHT", 0, 0)
        r.tier = UI:Button(r, "", 76, 22, nil, "chip"); r.tier:SetPoint("RIGHT", r.del, "LEFT", -4, 0)
        r.tier.tip = "Only run at this level of tiredness."
        r.text = UI:Edit(r, 400, 22); r.text:SetPoint("TOPLEFT", 0, -26); r.text:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.text:SetTextColor(1, 0.6, 0.38)
        return r
    end, function(r, s, i)
        local trig = ns.Scripts.BY_ID[s.trigger] or {}
        r.trigger:SetLabel((trig.label or s.trigger) .. " " .. UI.ICON.down)
        r.trigger:SetScript("OnClick", function(self)
            local items = {}
            local only = game and game()
            for _, tr in ipairs(ns.Scripts.TRIGGERS) do local tr = tr
                if not only or S.GameOf(tr.id) == only then table.insert(items, { label = tr.label, fn = function()
                    s.trigger = tr.id
                    -- a level from another filter (or none) means nothing here
                    local _, _, ids = ns.Scripts:FilterFor(tr)
                    local ok = false
                    for _, t in ipairs(ids or {}) do if t == s.tier then ok = true end end
                    if not ok then s.tier = nil end
                    refresh()
                end }) end
            end
            UI:Menu(self, items)
        end)
        local filter, tip = ns.Scripts:FilterFor(trig)
        if filter then
            -- a tier of tiredness, a sting level or a favor level
            local word = filter[1][2]
            for _, t in ipairs(filter) do if t[1] == (s.tier or "any") then word = t[2] end end
            r.tier:SetLabel(word .. " " .. UI.ICON.down)
            r.tier.tip = tip
            r.tier:SetScript("OnClick", function(self)
                local items = {}
                for _, t in ipairs(filter) do local t = t
                    table.insert(items, { label = t[2], fn = function() s.tier = (t[1] ~= "any") and t[1] or nil; refresh() end })
                end
                UI:Menu(self, items)
            end)
            r.tier:Show()
        else
            r.tier:Hide()
        end
        r.chance:SetText(tostring(s.chance or 100))
        r.chance:SetScript("OnTextChanged", function(self, user) if user then s.chance = tonumber(self:GetText()) or 0 end end)
        if trig.timer then
            local lo, hi = 10, 20
            if trig.timer == "s" then lo, hi = 20, 40 end
            r.cool:SetText((s.min or lo) .. "-" .. (s.max or hi)); r.coolL:SetText(trig.timer)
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
        -- (the list shown may be one game's: find it in the whole list)
        r.del:SetScript("OnClick", function()
            local all = list()
            for k, v in ipairs(all) do if v == s then table.remove(all, k) break end end
            refresh()
        end)
    end)
    return l
end

local function Build()
    f = UI:Window("CollaredBondSettings", 900, 780, "Bond Settings")
    local left = ns.CreateFrame("Frame", nil, f)
    left:SetPoint("TOPLEFT", 12, -48); left:SetSize(430, 680)
    local right = ns.CreateFrame("Frame", nil, f)
    right:SetPoint("TOPLEFT", 456, -48); right:SetSize(430, 680)
    local em = UI:Button(f.bar, "Emote text...", 110, 24, function() ns.EmotesWindow:Open(bond) end)
    em:SetPoint("RIGHT", f.close, "LEFT", -10, 0)

    -- Titles
    local t = UI:Section(left, "Titles")
    t:SetPoint("TOPLEFT"); t:SetPoint("RIGHT", left, "RIGHT"); t:SetHeight(70)
    local l1 = UI:Label(t, "Your title", 11); l1:SetPoint("TOPLEFT", 10, -26)
    f.myTitle = UI:Edit(t, 195, 22, function(v) work.titles[bond.role] = v end); f.myTitle:SetPoint("TOPLEFT", 10, -38)
    f.myTitle:SetMaxLetters(24)
    local l2 = UI:Label(t, "Their title", 11); l2:SetPoint("TOPLEFT", 220, -26)
    f.theirTitle = UI:Edit(t, 195, 22, function(v) work.titles[S.Other()] = v end); f.theirTitle:SetPoint("TOPLEFT", 220, -38)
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
    f.cmdHead = cc.head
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
        r.emote:SetLabel((cmd.follow and (bond.role == "slave" and "you follow" or "follows") or (cmd.emote and ("/" .. string.lower(cmd.emote)) or "no action")) .. " " .. UI.ICON.down)
        r.emote:SetScript("OnClick", function(self)
            local items = { { label = "No action", fn = function() cmd.emote, cmd.follow = nil, nil; S:Refresh() end },
                { label = bond.role == "slave" and "Follow them" or "Follow me", fn = function() cmd.emote, cmd.follow = nil, true; S:Refresh() end } }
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
    UI:Label(g, "Garbles speech in", 11):SetPoint("TOPLEFT", 10, -26)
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
    UI:Label(g, "Text with ((, )) or OOC: is never garbled.", 11):SetPoint("TOPLEFT", 10, -178)

    -- Scripts, one game at a time: the collar's, spanking's, the weights',
    -- ambient flavor's, the rules'
    local sc = UI:Section(right, "Scripts")
    f.scriptHead = sc.head
    sc:SetPoint("TOPLEFT", g, "BOTTOMLEFT", 0, -10); sc:SetPoint("RIGHT", right, "RIGHT"); sc:SetHeight(470)
    f.scriptGame = "collar"
    f.scriptTabs = {}
    for i, id in ipairs(S.GAMES) do local id = id
        local b = UI:Button(sc, "", 79, 22, function() f.scriptGame = id; S:Refresh() end, "tab")
        b:SetPoint("TOPLEFT", 10 + (i - 1) * 82, -24)
        f.scriptTabs[id] = b
    end
    f.scriptHint = UI:Label(sc, "The text comes after the slave's name. Options > Tokens lists every {token}.", 10)
    f.scriptHint:SetPoint("TOPLEFT", 10, -52)
    -- ambient: on, and how often (a random wait between the two)
    f.amOn = UI:Check(sc, "Post one every", function() return work.ambient.on end, function(v) work.ambient.on = v end)
    f.amOn:SetPoint("TOPLEFT", 8, -46)
    f.amOn.tip = "The slave posts one of these at random when it fits what's happening, waiting this many minutes in between."
    f.amMin = UI:Edit(sc, 40, 20, function(v) work.ambient.min = tonumber(v) or work.ambient.min end, true)
    f.amMin:SetPoint("TOPLEFT", 180, -46)
    f.amTo = UI:Label(sc, "to", 11); f.amTo:SetPoint("LEFT", f.amMin, "RIGHT", 6, 0)
    f.amMax = UI:Edit(sc, 40, 20, function(v) work.ambient.max = tonumber(v) or work.ambient.max end, true)
    f.amMax:SetPoint("LEFT", f.amTo, "RIGHT", 6, 0)
    f.amMins = UI:Label(sc, "minutes", 11); f.amMins:SetPoint("LEFT", f.amMax, "RIGHT", 6, 0)
    f.amWidgets = { f.amOn, f.amMin, f.amTo, f.amMax, f.amMins }
    f.scriptList = S.ScriptList(sc, function() return work.scripts end, function() S:Refresh() end, function() return f.scriptGame end)
    f.scriptList:SetPoint("TOPLEFT", 10, -70); f.scriptList:SetSize(410, 356)
    -- a new script of the game shown
    local NEW = {
        collar = { trigger = "LAND", chance = 25, cooldown = 60, text = "'s collar bell jingles." },
        spank = { trigger = "SP_HIT", tier = "warm", chance = 100, cooldown = 0, text = "yelps at the {power} {spank}." },
        weights = { trigger = "WT_RUN", chance = 100, cooldown = 0, text = "shifts the {weight} to a better grip." },
        ambient = { trigger = "AM_ANY", chance = 100, cooldown = 600, text = "hums softly to {slavehimself}." },
        rules = { trigger = "RU_PRAISED", chance = 100, cooldown = 0, text = "blushes at the praise." },
    }
    local addScript = UI:Button(sc, "+ Add script", 100, 22, function()
        table.insert(work.scripts, ns.Copy(NEW[f.scriptGame]))
        S:Refresh()
        f.scriptList:ScrollToEnd()
    end, "good")
    addScript:SetPoint("BOTTOMLEFT", 10, 10)
    -- the game's set: Collared's bell scripts, or my default scripts of that kind
    f.addSet = UI:Button(sc, "", 160, 22, function()
        local o = ns.db.options
        local set
        if f.scriptGame == "spank" then set = o.spank.scripts or ns.Spank.DEFAULT_SCRIPTS
        elseif f.scriptGame == "weights" then set = o.weights.scripts or ns.Weights.DEFAULT_SCRIPTS
        elseif f.scriptGame == "ambient" then set = o.ambient.scripts or ns.Ambient.DEFAULT_SCRIPTS
        elseif f.scriptGame == "rules" then set = o.rules.scripts or ns.Rules.DEFAULT_SCRIPTS
        else set = ns.Bonds.DEFAULT_SCRIPTS end
        for _, d in ipairs(set) do table.insert(work.scripts, ns.Copy(d)) end
        S:Refresh()
        f.scriptList:ScrollToEnd()
    end)
    f.addSet:SetPoint("LEFT", addScript, "RIGHT", 8, 0)

    -- footer
    f.endBond = UI:Button(f, "End bond", 110, 28, function(self)
        local name = ns.Tokens:Name(bond.partner)
        ns.Mutual:EndMenu(self, bond, bond.role == "slave" and ("Remove " .. name .. "'s collar? This ends the bond.")
            or ("End your bond with " .. name .. " and take back the collar?"),
            function() f:Hide() end)
    end, "bad")
    f.endBond:SetPoint("BOTTOMLEFT", 12, 12)
    -- scenes: these settings saved under a name, and loaded onto any bond
    f.sceneName = UI:Edit(f, 150, 24)
    f.sceneName:SetPoint("LEFT", f.endBond, "RIGHT", 16, 0)
    f.sceneName:SetMaxLetters(ns.Scenes.NAME_MAX)
    f.sceneName.tip = "A scene saves the gag, leash, scripts, commands, ambient settings, rules and emotes under a name, so you can load them on any bond."
    f.sceneHint = UI:Label(f.sceneName, "Scene name...", 11)
    f.sceneHint:SetPoint("LEFT", 8, 0)
    f.sceneName:HookScript("OnTextChanged", function(self) f.sceneHint:SetShown(self:GetText() == "") end)
    local saveScene = UI:Button(f, "Save as scene", 100, 24, function()
        local name = f.sceneName:GetText()
        local function Do()
            local ok, res = ns.Scenes:Save(name, work)
            if ok then ns:Print("Saved the scene \"" .. res .. "\".") else ns:Print("The scene wasn't saved: " .. res .. ".") end
        end
        if ns.Scenes:Get(ns.Scenes.CleanName(name)) then
            ns:Confirm("Replace the scene \"" .. ns.Scenes.CleanName(name) .. "\"?", Do)
        else Do() end
    end)
    saveScene:SetPoint("LEFT", f.sceneName, "RIGHT", 6, 0)
    f.scenes = UI:Button(f, "Scenes " .. UI.ICON.down, 90, 24, function(self)
        local items = {}
        for _, name in ipairs(ns.Scenes:List()) do local name = name
            table.insert(items, { label = "Load: " .. name, fn = function()
                ns.Scenes:Apply(name, work)
                f.sceneName:SetText(name); f.sceneHint:Hide()
                S:Refresh()
                ns:Print("Loaded \"" .. name .. "\". Click Save to send it to " .. ns.Tokens:Name(bond.partner) .. ".")
            end })
        end
        for _, name in ipairs(ns.Scenes:List()) do local name = name
            table.insert(items, { label = "|cfff2a898Delete: " .. name .. "|r", fn = function()
                ns:Confirm("Delete the scene \"" .. name .. "\"?", function() ns.Scenes:Delete(name) end)
            end })
        end
        table.insert(items, { label = "|cff9fd98aShare or import (packs)...|r", fn = function() ns.Packs:Toggle() end })
        UI:Menu(self, items)
    end, "chip")
    f.scenes:SetPoint("LEFT", saveScene, "RIGHT", 6, 0)
    f.scenes.tip = "Load or delete a saved scene. A loaded scene isn't sent until you click Save."
    f.save = UI:Button(f, "Save", 110, 28, function() S:Save() end, "good")
    f.save:SetPoint("BOTTOMRIGHT", -12, 12)
    local cancel = UI:Button(f, "Cancel", 100, 28, function() f:Hide() end)
    cancel:SetPoint("RIGHT", f.save, "LEFT", -8, 0)
    f.Refresh = function() S:Refresh() end
end

function S:Refresh()
    if not f or not work then return end
    -- (a mutual bond: say which of the two collars this is)
    local words = ns.Mutual:Names()
    f.title:SetText("Bond Settings - " .. ns.Tokens:Name(bond.partner)
        .. (ns.Mutual:Pair(bond) and (": " .. (bond.role == "master" and words.mutualgiven or words.mutualworn)) or ""))
    f.myTitle:SetText(work.titles[bond.role] or ""); f.theirTitle:SetText(work.titles[S.Other()] or "")
    f.cmdHead:SetText(string.upper(bond.role == "slave" and "Commands they can give you" or "Your own commands"))
    f.save:SetLabel(saving == work and "Saving..." or "Save")
    if saving == work then f.save:Disable() else f.save:Enable() end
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
    local n = ns.Weights:Names(bond)
    local sn = ns.Spank:Names(bond)
    local rn = ns.Rules:Names(bond)
    local label = { collar = "Collar", spank = ns.Spank.Cap(sn.spanking), weights = ns.Weights.Cap(n.weights),
        ambient = "Ambient", rules = ns.Rules.Cap(rn.rules) }
    for id, tb in pairs(f.scriptTabs) do
        local count = ns.len(S.ForGame(work.scripts, id))
        tb:SetLabel(label[id] .. " (" .. count .. ")")
        tb.tip = label[id] .. " scripts: " .. count
        UI:StyleButton(tb, id == f.scriptGame and "tabOn" or "tab")
    end
    f.scriptList:SetItems(S.ForGame(work.scripts, f.scriptGame))
    local am = f.scriptGame == "ambient"
    f.scriptHint:SetShown(not am)
    for _, w in ipairs(f.amWidgets) do w:SetShown(am) end
    if am then
        f.amOn:Refresh()
        f.amMin:SetText(tostring(work.ambient.min or 6)); f.amMax:SetText(tostring(work.ambient.max or 14))
    end
    local word = { spank = sn.spank, weights = n.weight, ambient = "ambient", rules = rn.rule }
    if word[f.scriptGame] then
        f.addSet:SetLabel("Add my " .. word[f.scriptGame] .. " scripts")
        f.addSet.tip = "Adds your default " .. word[f.scriptGame] .. " scripts from Options > Scripts."
    else
        f.addSet:SetLabel("Add bell scripts"); f.addSet.tip = "Adds Collared's default collar bell scripts."
    end
end

function S:Save()
    -- the leash and gag may have been switched on or off while this was open
    work.leash.on = bond.leash and bond.leash.on or false
    work.gag.on = bond.gag and bond.gag.on or false
    if opened.leash then opened.leash.on = work.leash.on end
    if opened.gag then opened.gag.on = work.gag.on end
    if Changed(work.ambient, opened.ambient) then work.ambient = ns.Ambient.Clean(work.ambient) end
    -- only what was changed here goes out: anything changed elsewhere while
    -- this was open (the Rules panel, a pack, Options' words) is kept
    local changes, notes = {}, {}
    for _, k in ipairs(ns.Bonds.SHARED) do
        if k ~= "rev" and k ~= "group" and Changed(work[k], opened[k]) and Changed(work[k], bond[k]) then changes[k] = work[k] end
    end
    -- the collar I wear: find out first if its master can be reached
    if bond.role == "slave" and next(changes) then
        local why = ns.Mutual:WhyNotEdit(bond)
        if why then ns:Print("Your changes weren't saved: " .. why .. ".") return end
    end
    -- a scene's emotes: the ones it changed
    for _, e in ipairs(ns.Emotes.EVENTS) do
        local v, was = work.ownEmotes[e.id] or {}, opened.ownEmotes[e.id] or {}
        if Changed(v, was) then ns.Emotes:Edit(bond, e.id, v.text, v.off) end
    end
    ns:Fire("EMOTES_CHANGED", bond.id)
    if not next(changes) then f:Hide() return end
    if bond.role == "slave" then
        -- the window stays open until they're saved, so nothing typed is lost
        local mine = work
        saving = mine
        self:Refresh()
        ns.Mutual:EditWorn(bond, changes, function(ok, why)
            if saving == mine then saving = nil end
            if not ok then ns:Print("Your changes weren't saved: " .. tostring(why) .. ".") end
            if work ~= mine then return end
            if ok then f:Hide() else S:Refresh() end
        end)
        return
    end
    if changes.titles then
        table.insert(notes, "Your titles are now " .. (work.titles.master or "?") .. " and " .. (work.titles.slave or "?") .. ".")
    end
    if changes.item or changes.mode then
        table.insert(notes, work.mode ~= "item" and "Your collar is now plain, with no item."
            or "Your collar is now " .. (work.item and work.item.custom and work.item.name or "the Leather Collar") .. ".")
    end
    local other = false
    for k in pairs(changes) do if k ~= "titles" and k ~= "item" and k ~= "mode" then other = true end end
    if other then table.insert(notes, "Your collar's settings were changed.") end
    ns.Bonds:Update(bond, changes, table.concat(notes, " "), "You changed the bond's settings.")
    f:Hide()
end

function S:Open(b)
    if not b or not (b.role == "master" or ns.Mutual:Pair(b)) then return end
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
    work.ambient = work.ambient or ns.Copy(ns.db.options.ambient.cfg)
    work.rules = work.rules or ns.Rules:New()
    work.ownEmotes = ns.Emotes:Own(b)
    opened = ns.Copy(work)
    f.sceneName:SetText(""); f.sceneHint:Show()
    f:Show()
    self:Refresh()
end
