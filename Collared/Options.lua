-- Collared: Options.

local ns = Collared
local UI = ns.UI
local C = UI.C
local O = {}
ns.Options = O

local f

-- The Weights tab: everything about the holding-weights minigame.
local function BuildHolding(f, o)
    local wg = f.pages.weights
    local w = o.weights

    local tw = UI:Section(wg, "Holding weights")
    tw:SetPoint("TOPLEFT", 12, -48); tw:SetSize(380, 176)
    UI:Label(tw, "Tiredness builds while they hold a weight, and fades soon", 10):SetPoint("TOPLEFT", 10, -26)
    UI:Label(tw, "after it is set down. At the give-up point they drop it on", 10):SetPoint("TOPLEFT", 10, -38)
    UI:Label(tw, "their own. The tiredness meter works like the sting meter.", 10):SetPoint("TOPLEFT", 10, -50)

    UI:Label(tw, "Straining starts at", 11):SetPoint("TOPLEFT", 10, -82)
    f.wtStrain = UI:Edit(tw, 50, 22, function(v) w.straining = math.max(1, math.min(99, math.floor(tonumber(v) or 40))) end, true)
    f.wtStrain:SetPoint("TOPLEFT", 150, -78)
    f.wtStrain.tip = "Tiredness from here counts as straining (one of the four emote tiers)"

    UI:Label(tw, "Failing starts at", 11):SetPoint("TOPLEFT", 210, -82)
    f.wtFailing = UI:Edit(tw, 50, 22, function(v) w.failing = math.max(1, math.min(99, math.floor(tonumber(v) or 75))) end, true)
    f.wtFailing:SetPoint("TOPLEFT", 330, -78)
    f.wtFailing.tip = "Tiredness from here counts as failing"

    UI:Label(tw, "Give up at", 11):SetPoint("TOPLEFT", 10, -114)
    f.wtGiveUp = UI:Edit(tw, 50, 22, function(v) w.giveUp = math.max(5, math.min(200, math.floor(tonumber(v) or 100))) end, true)
    f.wtGiveUp:SetPoint("TOPLEFT", 150, -110)
    f.wtGiveUp.tip = "Tiredness at which they drop the weight on their own (5-200)"

    UI:Label(tw, "Running emote every", 11):SetPoint("TOPLEFT", 210, -114)
    f.wtRunEvery = UI:Edit(tw, 50, 22, function(v) w.runEvery = math.max(5, math.min(600, math.floor(tonumber(v) or 30))) end, true)
    f.wtRunEvery:SetPoint("TOPLEFT", 330, -110)
    f.wtRunEvery.tip = 'Seconds between "while running" emotes, on average'

    local wtReset = UI:Button(tw, "Reset to defaults", 130, 20, function()
        for k, v in pairs(ns.Holding.DEF) do w[k] = v end
        w.rates = ns.Copy(ns.Holding.DEF_RATES)
        ns.Holding:PushRates()
        O:Refresh()
    end)
    wtReset:SetPoint("BOTTOMLEFT", 10, 8)

    local we = UI:Section(wg, "Emotes while holding")
    we:SetPoint("TOPLEFT", 404, -48); we:SetSize(384, 176)
    UI:Label(we, "When one of these happens, the slave's Collared posts the", 10):SetPoint("TOPLEFT", 10, -26)
    UI:Label(we, "reaction that fits how tired they are (the tiers at left).", 10):SetPoint("TOPLEFT", 10, -38)
    f.wtJump = UI:Check(we, "Jumping or falling", function() return w.jump ~= false end, function(v) w.jump = v end)
    f.wtJump:SetPoint("TOPLEFT", 8, -56)
    f.wtHurt = UI:Check(we, "Taking damage in combat", function() return w.hurt ~= false end, function(v) w.hurt = v end)
    f.wtHurt:SetPoint("TOPLEFT", 8, -80)
    f.wtSit = UI:Check(we, "Sitting down or resting", function() return w.sit ~= false end, function(v) w.sit = v end)
    f.wtSit:SetPoint("TOPLEFT", 8, -104)
    f.wtRun = UI:Check(we, "Now and then while running", function() return w.run ~= false end, function(v) w.run = v end)
    f.wtRun:SetPoint("TOPLEFT", 8, -128)
    UI:Label(we, "At most one every few seconds, whatever happens.", 10):SetPoint("TOPLEFT", 10, -152)

    local tm = UI:Section(wg, "Tiredness meter")
    tm:SetPoint("TOPLEFT", 12, -236); tm:SetSize(776, 60)
    f.wtMeter = UI:Check(tm, "Show the tiredness meter (drag it to move)", function() return o.tiredMeter ~= false end,
        function(v) o.tiredMeter = v; ns.HUD:UpdateTired() end)
    f.wtMeter:SetPoint("TOPLEFT", 8, -26)
    f.wtMeter.tip = "Shows how tired a held weight is making them, and fades with it."
    local resetTired = UI:Button(tm, "Reset", 50, 20, function() ns.HUD.tiredMeter:ResetPlace() end)
    resetTired:SetPoint("LEFT", f.wtMeter.text, "RIGHT", 6, 0)

    if f.wtStrain.SetText then
        f.wtStrain:SetText(tostring(w.straining)); f.wtFailing:SetText(tostring(w.failing))
        f.wtGiveUp:SetText(tostring(w.giveUp)); f.wtRunEvery:SetText(tostring(w.runEvery))
    end

    -- The words: the nouns and verbs every part of this game is written
    -- with. A master's words are sent to their slaves and used there; a
    -- slave's side always shows what the master chose (Bonds.SHARED).
    local br = UI:Section(wg, "Build-up rates")
    br:SetPoint("TOPLEFT", 12, -308); br:SetSize(776, 96)
    UI:Label(br, "How fast tiredness builds with each weight while it is held, and how fast it recovers once it is set down.", 10):SetPoint("TOPLEFT", 10, -26)
    UI:Label(br, "The master's rates are sent to their slaves and used there; a blank field falls back to the default.", 10):SetPoint("TOPLEFT", 10, -38)
    f.wtRates = {}
    local rateDefs = { { "light", "Small" }, { "medium", "Medium" }, { "heavy", "Large" }, { "massive", "Oversized" }, { "recover", "Recovery" } }
    for i, r in ipairs(rateDefs) do
        local x = 10 + (i - 1) * 152
        UI:Label(br, r[2] .. " rate", 11):SetPoint("TOPLEFT", x, -52)
        f.wtRates[r[1]] = UI:Edit(br, 100, 20, function(v)
            w.rates[r[1]] = math.max(0, math.min(100, tonumber(v) or ns.Holding.DEF_RATES[r[1]]))
            ns.Holding:PushRates()
        end)
        f.wtRates[r[1]]:SetPoint("TOPLEFT", x, -68)
        f.wtRates[r[1]].tip = r[1] == "recover"
            and "Tiredness per second that comes back after the weight is set down (0-100)"
            or ("Tiredness per second while the " .. string.lower(r[2]) .. " weight is held (0-100)")
    end

    local wsec = UI:Section(wg, "Weight words")
    wsec:SetPoint("TOPLEFT", 12, -416); wsec:SetSize(776, 252)
    UI:Label(wsec, "The words both sides see for this game. A master's words are sent to their slaves and used there;", 10):SetPoint("TOPLEFT", 10, -26)
    UI:Label(wsec, "on a slave's side the master's words win. A blank field falls back to the default.", 10):SetPoint("TOPLEFT", 10, -38)
    w.terms = ns.Defaults(type(w.terms) == "table" and w.terms or {}, ns.Copy(ns.Holding.DEF_TERMS))
    w.rates = ns.Defaults(type(w.rates) == "table" and w.rates or {}, ns.Copy(ns.Holding.DEF_RATES))
    f.wtTerms = {}
    local function NoteText()
        local k = w.terms
        return "The meter shows words, not numbers - " .. k.rest .. ", " .. k.steady .. ", " .. k.strain .. ", " .. k.fail .. ", " .. k.spent .. "."
    end
    f.wtNote = UI:Label(wsec, NoteText(), 10)
    f.wtNote:SetPoint("TOPLEFT", 10, -52)
    local function SetTerm(k, v)
        w.terms[k] = (v ~= "" and v) or ns.Holding.DEF_TERMS[k]
        ns.Holding:PushTerms()
        if f.wtNote then f.wtNote:SetText(NoteText()) end
        if ns.HUD and ns.HUD.UpdateTired then ns.HUD:UpdateTired() end
    end
    local function TermEdit(x, y, key, wdt)
        UI:Label(wsec, ns.Holding.TERMLABELS[key], 10):SetPoint("TOPLEFT", x, y)
        local e = UI:Edit(wsec, wdt or 150, 22, function(v) SetTerm(key, v) end)
        if e.SetMaxLetters then e:SetMaxLetters(24) end
        e:SetPoint("TOPLEFT", x, y - 12)
        e.tip = ns.Holding.TERTIPS[key]
        f.wtTerms[key] = e
        return e
    end
    TermEdit(10, -84, "object")
    TermEdit(200, -84, "tired")
    TermEdit(10, -136, "hold")
    TermEdit(200, -136, "setdown")
    TermEdit(390, -136, "drop")
    for i, k in ipairs({ "rest", "steady", "strain", "fail", "spent" }) do
        TermEdit(10 + (i - 1) * 152, -188, k, 140)
    end
    if f.wtTerms.object and f.wtTerms.object.SetText then
        for _, k in ipairs(ns.Holding.TERM_KEYS) do f.wtTerms[k]:SetText(w.terms[k] or "") end
    for _, k in ipairs(ns.Holding.RATE_KEYS) do f.wtRates[k]:SetText(tostring(w.rates[k])) end
    end
    local wtReset = UI:Button(wsec, "Reset to defaults", 130, 20, function()
        w.terms = ns.Copy(ns.Holding.DEF_TERMS)
        ns.Holding:PushTerms()
        if f.wtTerms.object and f.wtTerms.object.SetText then
            for _, k in ipairs(ns.Holding.TERM_KEYS) do f.wtTerms[k]:SetText(w.terms[k]) end
        end
        if f.wtNote then f.wtNote:SetText(NoteText()) end
    end)
    wtReset:SetPoint("BOTTOMLEFT", 10, 8)
    wtReset.tip = "Every word goes back to its Collared default"
end

local function Build()
    f = UI:Window("CollaredOptions", 800, 814, "Collared Options")
    -- Tabs. The tabs sit below the title bar; the pages start just under them,
    -- so every section below keeps
    -- its anchors; General holds everything that was always here, Weights
    -- is the holding-weights minigame.
    f.tabs, f.pages = {}, {}
    local function ShowTab(which)
        for k, page in pairs(f.pages) do page:SetShown(k == which) end
        for k, b in pairs(f.tabs) do UI:StyleButton(b, k == which and "tabOn" or "tab") end
    end
    for i, tab in ipairs({ { "general", "General" }, { "weights", "Weights" } }) do
        local b = UI:Button(f, tab[2], 96, 22, function() ShowTab(tab[1]) end, i == 1 and "tabOn" or "tab")
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 100, -44)
        f.tabs[i] = b
        local page = UI:Frame(f, 1, 1)
        page:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -34)
        page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
        f.pages[tab[1]] = page
    end
    f.pages.weights:Hide()
    local o = ns.db.options
    o.weights = ns.Defaults(o.weights or {}, ns.Copy(ns.Holding.DEF))
    BuildHolding(f, o)

    -- Pronouns
    local p = UI:Section(f.pages.general, "My pronouns")
    p:SetPoint("TOPLEFT", 12, -48); p:SetSize(380, 126)
    f.pro = UI:Radios(p, { { "he", "he/him" }, { "she", "she/her" }, { "they", "they/them" }, { "custom", "Custom" } },
        function() return ns.db.pronouns.preset end,
        function(v)
            local pr = ns.db.pronouns
            if v == "custom" and pr.preset ~= "custom" then
                local base = ns.Tokens.PRESETS[pr.preset] or ns.Tokens.PRESETS.they
                for _, form in ipairs(ns.Tokens.FORMS) do pr[form] = base[form] end
            end
            pr.preset = v
            O:Refresh()
            ns.Bonds:PronounsChanged()
        end)
    f.pro:SetPoint("TOPLEFT", 10, -28)
    f.proEdits = {}
    for i, form in ipairs({ "he", "him", "his", "hers", "himself" }) do local form = form
        local l = UI:Label(p, form, 10)
        l:SetPoint("TOPLEFT", 10 + (i - 1) * 72, -52)
        local e = UI:Edit(p, 66, 22, function(v) ns.db.pronouns[form] = v; ns.Bonds:PronounsChanged() end)
        e:SetPoint("TOPLEFT", 10 + (i - 1) * 72, -64)
        f.proEdits[form] = e
    end
    f.proNote = UI:Label(p, "", 10)
    f.proNote:SetPoint("TOPLEFT", 10, -94); f.proNote:SetWidth(360)

    -- Default titles
    local t = UI:Section(f.pages.general, "Default titles")
    t:SetPoint("TOPLEFT", 404, -48); t:SetSize(384, 126)
    f.titles = {}
    for i, k in ipairs({ { "master", "Master" }, { "masters", "Masters" }, { "slave", "Slave" }, { "slaves", "Slaves" } }) do local k = k
        local x = 10 + ns.mod(i - 1, 2) * 186
        local y = -26 - math.floor((i - 1) / 2) * 40
        UI:Label(t, k[2] .. (ns.mod(i, 2) == 0 and " (plural)" or ""), 10):SetPoint("TOPLEFT", x, y)
        local e = UI:Edit(t, 176, 22, function(v) ns.db.titles[k[1]] = (v ~= "" and v) or k[2]; ns.MainWindow:Refresh() end)
        e:SetMaxLetters(24)
        e:SetPoint("TOPLEFT", x, y - 12)
        f.titles[k[1]] = e
    end
    local reset = UI:Button(t, "Reset to defaults", 130, 20, function()
        ns.db.titles = { master = "Master", masters = "Masters", slave = "Slave", slaves = "Slaves" }
        O:Refresh(); ns.MainWindow:Refresh()
    end)
    reset:SetPoint("BOTTOMLEFT", 10, 8)

    -- Offers
    local of = UI:Section(f.pages.general, "Offers")
    of:SetPoint("TOPLEFT", 12, -184); of:SetSize(380, 132)
    f.strangers = UI:Check(of, "Auto-decline offers from strangers", function() return o.autoDeclineStrangers end, function(v) o.autoDeclineStrangers = v end)
    f.strangers:SetPoint("TOPLEFT", 8, -24)
    f.friends = UI:Check(of, "Allow guild and friends (party always allowed)", function() return o.allowFriends end, function(v) o.allowFriends = v end)
    f.friends:SetPoint("TOPLEFT", 8, -48)
    UI:Label(of, "Block list", 11):SetPoint("TOPLEFT", 10, -80)
    f.block = UI:Text(of, 11, C.text); f.block:SetPoint("TOPLEFT", 70, -80); f.block:SetWidth(300)
    local addBlock = UI:Button(of, "+ Block target", 110, 20, function()
        if not UnitExists("target") or not UnitIsPlayer("target") then return end
        local key = ns.Net:KeyForUnit("target") or ns.UnitFullName("target")
        for _, b in ipairs(o.block) do if b == key then return end end
        table.insert(o.block, key)
        O:Refresh()
    end)
    addBlock:SetPoint("BOTTOMLEFT", 10, 8)
    local clear = UI:Button(of, "Clear list", 90, 20, function() o.block = {}; O:Refresh() end)
    clear:SetPoint("LEFT", addBlock, "RIGHT", 6, 0)

    -- Obey and log
    local ob = UI:Section(f.pages.general, "Obey and log")
    ob:SetPoint("TOPLEFT", 404, -184); ob:SetSize(384, 132)
    UI:Label(ob, "Obey keybind", 11):SetPoint("TOPLEFT", 10, -30)
    f.key = UI:Button(ob, "", 110, 22, function(self)
        self:SetLabel("press a key...")
        self:EnableKeyboard(true)
        self:SetScript("OnKeyDown", function(btn, key)
            btn:EnableKeyboard(false); btn:SetScript("OnKeyDown", nil)
            if key == "ESCAPE" then O:Refresh() return end
            if key == "LSHIFT" or key == "RSHIFT" or key == "LCTRL" or key == "RCTRL" or key == "LALT" or key == "RALT" then O:Refresh() return end
            local mods = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
            ns.Obey:SetKey(mods .. key)
            O:Refresh()
        end)
    end)
    f.key:SetPoint("LEFT", ob, "TOPLEFT", 100, -34)
    local unbind = UI:Button(ob, "Clear", 60, 22, function() ns.Obey:SetKey(nil); O:Refresh() end)
    unbind:SetPoint("LEFT", f.key, "RIGHT", 6, 0)
    f.showObey = UI:Check(ob, "Show the on-screen Obey button (shift-drag to move)", function() return o.obeyButton ~= false end,
        function(v) o.obeyButton = v; ns.HUD:UpdateObey() end)
    f.showObey:SetPoint("TOPLEFT", 8, -50)
    f.flash = UI:Check(ob, "Flash the screen edge on a tug or command", function() return o.flash ~= false end, function(v) o.flash = v end)
    f.flash:SetPoint("TOPLEFT", 8, -74)
    UI:Label(ob, "Log size", 11):SetPoint("TOPLEFT", 10, -106)
    f.logCap = UI:Edit(ob, 60, 22, function(v) o.logCap = math.max(50, tonumber(v) or 5000) end, true)
    f.logCap:SetPoint("TOPLEFT", 64, -102)
    f.logCap.tip = "Log entries kept per bond"

    -- Collared emotes
    local ce = UI:Section(f.pages.general, "Collared emotes")
    ce:SetPoint("TOPLEFT", 12, -326); ce:SetSize(776, 110)
    UI:Label(ce, "Range (yards)", 11):SetPoint("TOPLEFT", 10, -30)
    f.range = UI:Edit(ce, 50, 22, function(v) o.range = math.max(5, math.min(200, tonumber(v) or 60)) end, true)
    f.range:SetPoint("TOPLEFT", 100, -26)
    f.mute = UI:Check(ce, "Mute emotes from other people's collars", function() return o.muteOthers end, function(v) o.muteOthers = v end)
    f.mute:SetPoint("TOPLEFT", 170, -26)
    f.marker = UI:Check(ce, "Show the collar marker", function() return o.marker ~= false end, function(v) o.marker = v end)
    f.marker:SetPoint("TOPLEFT", 470, -26)
    f.rp = UI:Check(ce, ns.IS112 and "Use TurtleRP roleplay names" or "Use TRP3 roleplay names", function() return o.rpNames ~= false end, function(v) o.rpNames = v end)
    f.rp:SetPoint("TOPLEFT", 230, -52)
    f.controlBar = UI:Check(ce, "Master control bar", function() return o.controlBar ~= false end,
        function(v) o.controlBar = v; ns.ControlBar:Refresh() end)
    f.controlBar:SetPoint("TOPLEFT", 8, -52)
    f.controlBar.tip = "A small bar to control your slave without opening Collared. Drag its grip to move it."
    local resetBar = UI:Button(ce, "Reset", 50, 20, function() ns.ControlBar:Reset() end)
    resetBar:SetPoint("LEFT", f.controlBar.text, "RIGHT", 6, 0)
    resetBar.tip = "Put the control bar back above the action bars."
    UI:Label(ce, "Only players with Collared see these emotes.", 10):SetPoint("TOPRIGHT", -10, -10)
    f.gagBadge = UI:Check(ce, "Show the gag badge (drag it to move)", function() return o.gagBadge ~= false end,
        function(v) o.gagBadge = v; ns.HUD:UpdateGag() end)
    f.gagBadge:SetPoint("TOPLEFT", 400, -78)
    f.stingMeter = UI:Check(ce, "Show the sting meter", function() return o.stingMeter ~= false end,
        function(v) o.stingMeter = v; ns.HUD:UpdateSting() end)
    f.stingMeter:SetPoint("TOPLEFT", 470, -52)
    local resetSting = UI:Button(ce, "Reset", 50, 20, function() ns.HUD.stingMeter:ResetPlace() end)
    resetSting:SetPoint("LEFT", f.stingMeter.text, "RIGHT", 6, 0)
    local resetGag = UI:Button(ce, "Reset", 50, 20, function() ns.HUD.gagBadge:ResetPlace() end)
    resetGag:SetPoint("LEFT", f.gagBadge.text, "RIGHT", 6, 0)
    resetGag.tip = "Put the gag badge back at the top of the screen."
    f.leashLines = UI:Check(ce, "Show leash lines (drag to move)", function() return o.leashLines ~= false end,
        function(v) o.leashLines = v; ns.HUD:UpdateLeashLines() end)
    f.leashLines:SetPoint("TOPLEFT", 8, -78)
    local resetLeash = UI:Button(ce, "Reset", 50, 20, function() ns.HUD.leashLines:ResetPlace() end)
    resetLeash:SetPoint("LEFT", f.leashLines.text, "RIGHT", 6, 0)
    resetLeash.tip = "Put the leash lines back at the top of the screen."

    -- Emote text
    local et = UI:Section(f.pages.general, "Emote text")
    et:SetPoint("TOPLEFT", 12, -446); et:SetSize(776, 284)
    UI:Label(et, "Follows your name. {master} {slave} {mastertitle} {slavetitle} {slavehe} {slavehis} {slaves} {command} ...", 10):SetPoint("TOPLEFT", 186, -10)
    f.emotes = UI:List(et, 30, function(list)
        local r = ns.CreateFrame("Frame", nil, list); r:SetHeight(30)
        r.on = UI:Check(r, ""); r.on:SetPoint("LEFT", 2, 0)
        r.label = UI:Text(r, 11, { 0.72, 0.68, 0.60 }); r.label:SetPoint("LEFT", 28, 0); r.label:SetWidth(186); r.label:SetWordWrap(false)
        r.edit = UI:Edit(r, 520, 24); r.edit:SetPoint("LEFT", 218, 0); r.edit:SetPoint("RIGHT", -30, 0)
        r.edit:SetTextColor(1, 0.6, 0.38)
        r.reset = UI:Button(r, UI.ICON.undo, 24, 24); r.reset:SetPoint("RIGHT", 0, 0); r.reset.tip = "Back to the default text"
        return r
    end, function(r, ev)
        local text, on = ns.Emotes:Setting(ev.id)
        r.on:SetChecked(on)
        r.on:SetScript("OnClick", function(self)
            o.emotes[ev.id] = o.emotes[ev.id] or {}
            o.emotes[ev.id].off = not self:GetChecked() or nil
        end)
        r.label:SetText(ev.label .. " |cff8a8070(" .. ev.actor .. ")|r")
        r.edit:SetText(text)
        r.edit:SetCursorPosition(0)
        r.edit:SetScript("OnTextChanged", function(self, user)
            if not user then return end
            o.emotes[ev.id] = o.emotes[ev.id] or {}
            o.emotes[ev.id].text = self:GetText()
        end)
        r.reset:SetScript("OnClick", function()
            if o.emotes[ev.id] then o.emotes[ev.id].text = nil end
            O:Refresh()
        end)
    end)
    f.emotes:SetPoint("TOPLEFT", 8, -28); f.emotes:SetSize(760, 274)

    local test = UI:Button(f, "Test mode", 100, 26, function() ns.TestMode:Toggle() end)
    test:SetPoint("BOTTOMLEFT", 12, 12)
    test.tip = "Adds a pretend slave and a pretend master, and a Test panel that plays both, so everything can be tried alone."
    f.testPanel = UI:Button(f, "Test panel", 90, 26, function() ns.TestMode:Panel() end)
    f.testPanel:SetPoint("LEFT", test, "RIGHT", 6, 0)
    f.testLabel = UI:Label(f, "", 11); f.testLabel:SetPoint("LEFT", f.testPanel, "RIGHT", 10, 0)
    local helpBtn = UI:Button(f, "Token help", 96, 26, function() ns.Help:Open() end)
    -- in the tab row, at the far right: clear of the title bar's close X
    helpBtn:SetPoint("TOPRIGHT", -12, -43)
    helpBtn.tip = "Every emote token: what it means, what it stands for right now, and which strings use it."
    f.version = UI:Label(f, "Collared " .. ns.VERSION, 10); f.version:SetPoint("BOTTOMRIGHT", -14, 18)
    f.Refresh = function() O:Refresh() end
end

function O:Refresh()
    if not f or not f:IsShown() then return end
    local o = ns.db.options
    f.pro:Refresh()
    local custom = ns.db.pronouns.preset == "custom"
    local pr = ns.Tokens:MyPronouns()
    for form, e in pairs(f.proEdits) do
        e:SetText(pr[form] or "")
        if custom then e:Enable(); e:SetAlpha(1) else e:Disable(); e:SetAlpha(0.6) end
    end
    f.proNote:SetText("Verbs: " .. pr.is .. " - " .. pr.has .. " - land" .. pr.s .. ". Synced to your bond partners.")
    for k, e in pairs(f.titles) do e:SetText(ns.db.titles[k] or "") end
    for _, c in ipairs({ f.strangers, f.friends, f.showObey, f.flash, f.mute, f.marker, f.rp, f.gagBadge, f.leashLines, f.wtJump, f.wtHurt, f.wtSit, f.wtRun, f.wtMeter, f.controlBar, f.stingMeter }) do c:Refresh() end
    f.block:SetText(o.block[1] and table.concat(o.block, ", ") or "|cffa89f8dnobody|r")
    f.key:SetLabel(ns.Obey:Key() or "not set")
    f.logCap:SetText(tostring(o.logCap or 5000))
    f.range:SetText(tostring(o.range or 60))
    f.emotes:SetItems(ns.Emotes.EVENTS)
    f.testLabel:SetText(ns.TestMode:On() and "|cffa8d89aTest mode is on.|r" or "")
    f.testPanel:SetShown(ns.TestMode:On())
end

function O:Toggle()
    if not f then Build() end
    if f:IsShown() then f:Hide() else f:Show(); self:Refresh() end
end
