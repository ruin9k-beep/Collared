-- Collared: Options.

local ns = Collared
local UI = ns.UI
local C = UI.C
local O = {}
ns.Options = O

local f

-- The Weights tabs. "Weights": the master's settings for how holding works
-- for their slaves (sizes, rates, TRP3 items, tiers, fading, TRP3 rules)
-- and the slave's own meter. "Words": every noun, verb and text the game
-- uses. "Scripts": the default weight scripts new bonds get. The master's
-- settings and words go to every slave of theirs.
local NUMBERS = {
    { "straining", "Straining starts at", "They start straining at this much tiredness (1-98)." },
    { "failing", "Failing starts at", "They start failing at this much tiredness (2-99)." },
    { "giveUp", "Gives up at", "They drop the weight at this much tiredness (5 up to the cap). If you set it above 100, they keep holding for a while after they're spent." },
    { "cap", "Tiredness cap", "The most tiredness they can build up (100-1000). The meter is full at 100. Anything above that isn't shown, but it takes longer to fade." },
    { "fadeAfter", "Fades after (s)", "How many seconds after they set the weight down before tiredness starts to fade." },
    { "fadeRate", "Fades per second", "How much tiredness fades each second." },
    { "eventGap", "Script gap (s)", "The shortest time between two weight scripts on the same slave, in seconds." },
    { "runEvery", "Running gap (s)", 'The average time between "Holding: while running" scripts, in seconds (5-600).' },
}

local function ItemWeight(class)
    local api = TRP3_API
    local c = api and api.extended and api.extended.classExists and api.extended.classExists(class) and api.extended.getClass(class)
    local g = c and c.BA and tonumber(c.BA.WE)
    if not g then return "" end
    if g >= 1000 then return string.format("%.1f kg", g / 1000) end
    return g .. " g"
end

local function BuildWeights(f, o)
    local wg = f.pages.weights
    local w = o.weights
    local function cfg() return w.cfg end
    local function Changed() ns.Weights:SettingsChanged() end

    -- Sizes: offered, rate, TRP3 item
    local sz = UI:Section(wg, "Sizes (your slaves)")
    sz:SetPoint("TOPLEFT", 12, -48); sz:SetSize(776, 172)
    UI:Label(sz, "Offered", 10):SetPoint("TOPLEFT", 120, -24)
    UI:Label(sz, "Tiredness per second", 10):SetPoint("TOPLEFT", 178, -24)
    UI:Label(sz, "TRP3 item", 10):SetPoint("TOPLEFT", 300, -24)
    UI:Label(sz, "TRP3 weight", 10):SetPoint("TOPLEFT", 650, -24)
    f.wtSizes = {}
    for i, wt in ipairs(ns.Weights.WEIGHTS) do local wt, id = wt, wt.id
        local y = -40 - (i - 1) * 26
        local row = {}
        row.name = UI:Text(sz, 12, C.text); row.name:SetPoint("TOPLEFT", 10, y - 4); row.name:SetWidth(104)
        row.name:SetWordWrap(false)
        row.on = UI:Check(sz, "", function() return not cfg().sizes[id].off end,
            function(v) cfg().sizes[id].off = (not v) or nil; Changed() end)
        row.on:SetPoint("TOPLEFT", 126, y)
        row.rate = UI:Edit(sz, 60, 22, function(v)
            local n = tonumber(v)
            if n then cfg().sizes[id].rate = math.max(0, math.min(200, n)); Changed() end
        end)
        row.rate:SetPoint("TOPLEFT", 190, y)
        row.rate.tip = "How much tiredness builds each second while they hold this size (0-200)."
        row.item = UI:Button(sz, "", 340, 22, function(self)
            local items = { { label = "Default (" .. ns.Weights:Names(nil)[id .. "Flavor"] .. ", " .. (wt.grams / 1000) .. " kg)",
                fn = function() cfg().sizes[id].item = nil; Changed(); O:Refresh() end } }
            for _, it in ipairs(ns.Collar and ns.Collar:MyItems() or {}) do local it = it
                table.insert(items, { label = it.name, fn = function()
                    cfg().sizes[id].item = { class = it.class, name = it.name, icon = it.icon }
                    Changed(); O:Refresh()
                end })
            end
            UI:Menu(self, items)
        end, "chip")
        row.item:SetPoint("TOPLEFT", 300, y)
        row.item.tip = "The TRP3 item your slave holds for this size. You both need TRP3 Extended. Items you made are sent to them automatically."
        row.grams = UI:Text(sz, 11, C.muted); row.grams:SetPoint("TOPLEFT", 652, y - 5)
        f.wtSizes[id] = row
    end
    UI:Label(sz, "The TRP3 weight doesn't change how fast they tire. It only shows in their TRP3 inventory.", 10):SetPoint("TOPLEFT", 10, -152)

    -- Holding: tiers, give-up, fading, scripts
    local hd = UI:Section(wg, "Holding (your slaves)")
    hd:SetPoint("TOPLEFT", 12, -232); hd:SetSize(380, 176)
    f.wtNums = {}
    for i, e in ipairs(NUMBERS) do local key = e[1]
        local col, row = ns.mod(i - 1, 2), math.floor((i - 1) / 2)
        local x, y = 10 + col * 186, -30 - row * 28
        UI:Label(hd, e[2], 11):SetPoint("TOPLEFT", x, y - 4)
        local ed = UI:Edit(hd, 54, 22, function(v)
            local n = tonumber(v)
            if n then cfg()[key] = n; Changed() end
        end)
        ed:SetPoint("TOPLEFT", x + 116, y)
        ed.tip = e[3]
        f.wtNums[key] = ed
    end
    local hdReset = UI:Button(hd, "Reset to defaults", 130, 20, function()
        local keepItems = {}
        for id, z in pairs(cfg().sizes) do keepItems[id] = z.item end
        w.cfg = ns.Weights.CleanCfg(nil)
        for id, it in pairs(keepItems) do w.cfg.sizes[id].item = it end
        Changed(); O:Refresh()
    end)
    hdReset:SetPoint("BOTTOMLEFT", 10, 8)
    hdReset.tip = "Resets all of your weight settings except the TRP3 items you picked."

    -- TRP3 rules
    local tr = UI:Section(wg, "TRP3 Extended (your slaves)")
    tr:SetPoint("TOPLEFT", 404, -232); tr:SetSize(384, 184)
    f.wtTRP3 = UI:Check(tr, "Use a TRP3 item for the weight", function() return cfg().trp3 end, function(v) cfg().trp3 = v; Changed() end)
    f.wtTRP3:SetPoint("TOPLEFT", 8, -24)
    f.wtAura = UI:Check(tr, "Show a TRP3 aura while they hold it", function() return cfg().aura end, function(v) cfg().aura = v; Changed() end)
    f.wtAura:SetPoint("TOPLEFT", 8, -46)
    f.wtAura.tip = "Anyone with TRP3 Extended who inspects them sees what they hold and how tired they are."
    UI:Label(tr, "Counts as held", 11):SetPoint("TOPLEFT", 10, -78)
    f.wtSlots = UI:Button(tr, "", 230, 22, function(self)
        local items = {}
        for _, e in ipairs(ns.Weights.SLOTS) do local e = e
            table.insert(items, { label = e[2], fn = function() cfg().slots = e[1]; Changed(); O:Refresh() end })
        end
        UI:Menu(self, items)
    end, "chip")
    f.wtSlots:SetPoint("TOPLEFT", 140, -74)
    UI:Label(tr, "If they move it", 11):SetPoint("TOPLEFT", 10, -104)
    f.wtLetGo = UI:Button(tr, "", 230, 22, function(self)
        local items = {}
        for _, e in ipairs(ns.Weights.LET_GO) do local e = e
            table.insert(items, { label = e[2], fn = function() cfg().letGo = e[1]; Changed(); O:Refresh() end })
        end
        UI:Menu(self, items)
    end, "chip")
    f.wtLetGo:SetPoint("TOPLEFT", 140, -100)
    f.wtKeep = UI:Check(tr, "They keep the item after it's set down", function() return cfg().keepItem end,
        function(v) cfg().keepItem = v; Changed() end)
    f.wtKeep:SetPoint("TOPLEFT", 8, -128)
    -- encumbrance: what's in their TRP3 bags makes holding harder
    UI:Label(tr, "Encumbrance", 11):SetPoint("TOPLEFT", 10, -158)
    local function Num(key, x, tip)
        local e = UI:Edit(tr, 40, 22, function(v)
            local n = tonumber(v)
            if n then cfg()[key] = n; Changed() end
        end)
        e:SetPoint("TOPLEFT", x, -154)
        e.tip = tip
        f.wtNums[key] = e
    end
    Num("encumber", 96, "Extra tiredness per second for each 10 kg in their TRP3 bags above the limit on the right (0-50). Use 0 to turn this off.")
    UI:Label(tr, "per second per 10 kg over", 10):SetPoint("TOPLEFT", 142, -159)
    Num("encumberFree", 276, "How many kilograms they can carry in their TRP3 bags before it adds tiredness (0-1000).")
    UI:Label(tr, "kg", 10):SetPoint("TOPLEFT", 320, -159)

    -- my own meter (as a slave)
    local tm = UI:Section(wg, "Your tiredness meter")
    tm:SetPoint("TOPLEFT", 12, -420); tm:SetSize(776, 56)
    f.wtMeter = UI:Check(tm, "Show the meter while you hold a weight (drag it to move)", function() return o.tiredMeter ~= false end,
        function(v) o.tiredMeter = v; ns.HUD:UpdateTired() end)
    f.wtMeter:SetPoint("TOPLEFT", 8, -24)
    local resetTired = UI:Button(tm, "Reset", 50, 20, function() ns.HUD.tiredMeter:ResetPlace() end)
    resetTired:SetPoint("LEFT", f.wtMeter.text, "RIGHT", 6, 0)
    UI:Label(wg, "Sections marked \"your slaves\" are your settings as a master. They apply to all of your slaves.", 10):SetPoint("TOPLEFT", 14, -488)

    -- Default weight scripts: what a new bond starts with, and what "Send
    -- to my slaves" puts on every bond (their collar scripts stay)
    local ws = UI:Section(f.pages.scripts, "Default weight scripts")
    f.wtScriptsHead = ws.head
    f.scriptSections.weights = ws
    ws:SetPoint("TOPLEFT", 12, -80); ws:SetSize(776, 656)
    UI:Label(ws, "These run while the slave holds a weight. Each bond has its own copy, which you can change in Bond settings.", 10):SetPoint("TOPLEFT", 10, -26)
    f.wtScripts = ns.BondSettings.ScriptList(ws, function() return w.scripts end, function() O:Refresh() end, function() return "weights" end)
    f.wtScripts:SetPoint("TOPLEFT", 10, -44); f.wtScripts:SetSize(756, 574)
    local add = UI:Button(ws, "+ Add script", 100, 22, function()
        table.insert(w.scripts, { trigger = "WT_RUN", chance = 100, cooldown = 0, text = "shifts the {weight} to a better grip." })
        O:Refresh()
        f.wtScripts:ScrollToEnd()
    end, "good")
    add:SetPoint("BOTTOMLEFT", 10, 8)
    local restore = UI:Button(ws, "Restore defaults", 120, 22, function()
        ns:Confirm("Replace your default weight scripts with the ones Collared came with?", function()
            w.scripts = ns.Copy(ns.Weights.DEFAULT_SCRIPTS)
            O:Refresh()
        end)
    end)
    restore:SetPoint("LEFT", add, "RIGHT", 8, 0)
    local send = UI:Button(ws, "Send to my slaves", 140, 22, function()
        ns:Confirm("Replace the weight scripts on all of your slaves with these? Their other scripts won't change.", function()
            local n = ns.Weights:SendScripts()
            ns:Print(n == 1 and "Sent to 1 slave." or ("Sent to " .. n .. " slaves."))
        end)
    end)
    send:SetPoint("BOTTOMRIGHT", -10, 8)
end

-- Fills the Weights tabs from the saved settings.
local function RefreshWeights(f, o)
    local w = o.weights
    if not (w and f.wtSizes) then return end
    local c, n = w.cfg, ns.Weights:Names(nil)
    local trp3 = ns.Collar and ns.Collar:Available()
    for _, wt in ipairs(ns.Weights.WEIGHTS) do
        local row, z = f.wtSizes[wt.id], c.sizes[wt.id]
        row.name:SetText(n[wt.id])
        row.on:Refresh()
        row.rate:SetText(tostring(z.rate))
        row.item:SetLabel((z.item and z.item.name or ("Default " .. UI.ICON.down)) .. (z.item and (" " .. UI.ICON.down) or ""))
        row.grams:SetText(z.item and ItemWeight(z.item.class) or ((wt.grams / 1000) .. " kg"))
        if trp3 then row.item:Enable() else row.item:Disable() end
    end
    for key, ed in pairs(f.wtNums) do ed:SetText(tostring(c[key])) end
    for _, ch in ipairs({ f.wtTRP3, f.wtAura, f.wtKeep, f.wtMeter }) do ch:Refresh() end
    for _, e in ipairs(ns.Weights.SLOTS) do if e[1] == c.slots then f.wtSlots:SetLabel(e[2] .. " " .. UI.ICON.down) end end
    for _, e in ipairs(ns.Weights.LET_GO) do if e[1] == c.letGo then f.wtLetGo:SetLabel(e[2] .. " " .. UI.ICON.down) end end
    f.wtScripts:SetItems(w.scripts or {})
    f.wtScriptsHead:SetText(string.upper("Default " .. n.weight .. " scripts"))
    f.scriptTabs.weights:SetLabel(ns.Weights.Cap(n.weight) .. " scripts")
    f.tabs.weights:SetLabel(ns.Weights.Cap(n.weights))
end

-- The Spanking tab: the master's words for spanking (sent to their slaves,
-- tokens for every text) and the default spank scripts.
local function BuildSpank(f, o)
    local pg = f.pages.scripts
    local sp = o.spank

    local ss = UI:Section(pg, "Default spank scripts")
    f.spScriptsHead = ss.head
    f.scriptSections.spank = ss
    ss:SetPoint("TOPLEFT", 12, -80); ss:SetSize(776, 656)
    UI:Label(ss, "These run when the slave's sting is at the level you pick. A \"Spanked: reacts\" script replaces the default reaction. Each bond has its own copy.", 10):SetPoint("TOPLEFT", 10, -26)
    f.spScripts = ns.BondSettings.ScriptList(ss, function() return sp.scripts end, function() O:Refresh() end, function() return "spank" end)
    f.spScripts:SetPoint("TOPLEFT", 10, -44); f.spScripts:SetSize(756, 574)
    local add = UI:Button(ss, "+ Add script", 100, 22, function()
        table.insert(sp.scripts, { trigger = "SP_HIT", tier = "warm", chance = 100, cooldown = 0, text = "yelps at the {power} {spank}." })
        O:Refresh()
        f.spScripts:ScrollToEnd()
    end, "good")
    add:SetPoint("BOTTOMLEFT", 10, 8)
    local restore = UI:Button(ss, "Restore defaults", 120, 22, function()
        ns:Confirm("Replace your default spank scripts with the ones Collared came with?", function()
            sp.scripts = ns.Copy(ns.Spank.DEFAULT_SCRIPTS)
            O:Refresh()
        end)
    end)
    restore:SetPoint("LEFT", add, "RIGHT", 8, 0)
    local send = UI:Button(ss, "Send to my slaves", 140, 22, function()
        ns:Confirm("Replace the spank scripts on all of your slaves with these? Their other scripts won't change.", function()
            local n = ns.Spank:SendScripts()
            ns:Print(n == 1 and "Sent to 1 slave." or ("Sent to " .. n .. " slaves."))
        end)
    end)
    send:SetPoint("BOTTOMRIGHT", -10, 8)
end

-- The Spanking tab: the master's settings for how spanking works for
-- their slaves (sent with every bond; the slave's Collared plays by them).
local SPANK_NUMBERS = {
    { "stinging", "Stinging starts at", "The Stinging level starts at this much sting. Anything lower, but above 0, is Warm." },
    { "burning", "Burning starts at", "The Burning level starts at this much sting." },
    { "sore", "Sore starts at", "The Sore level starts at this much sting. From here on, they react as if each spank were one power harder." },
    { "cap", "Sting cap", "The most sting they can build up (100-1000). The meter is full at 100. Anything above that isn't shown, but it takes longer to fade." },
    { "fadeAfter", "Fades after (s)", "How many seconds after the last spank before sting starts to fade." },
    { "fadeRate", "Fades per second", "How much sting fades each second." },
}
local function BuildSpankCfg(f, o)
    local pg = f.pages.spanking
    local sp = o.spank
    local function cfg() return sp.cfg end
    local function Changed() ns.Spank:SettingsChanged() end
    local function Num(parent, x, y, get, set, tip)
        local e = UI:Edit(parent, 60, 22, function(v) local n = tonumber(v); if n then set(n); Changed() end end)
        e:SetPoint("TOPLEFT", x, y)
        e.tip = tip
        e.get = get
        table.insert(f.spNums, e)
        return e
    end
    f.spNums, f.spPowerLabels = {}, {}

    local pw = UI:Section(pg, "Powers (your slaves)")
    pw:SetPoint("TOPLEFT", 12, -48); pw:SetSize(776, 110)
    UI:Label(pw, "How much sting each spank adds (0-200). They're Overwhelmed at 100.", 10):SetPoint("TOPLEFT", 10, -26)
    for i, p in ipairs(ns.Spank.POWERS) do local id = p.id
        local x = 10 + (i - 1) * 190
        f.spPowerLabels[id] = UI:Text(pw, 12, C.text); f.spPowerLabels[id]:SetPoint("TOPLEFT", x, -52)
        Num(pw, x, -70, function() return cfg().powers[id] end, function(n) cfg().powers[id] = n end,
            "How much sting a " .. string.lower(p.label) .. " spank adds.")
    end

    local lv = UI:Section(pg, "Sting (your slaves)")
    lv:SetPoint("TOPLEFT", 12, -170); lv:SetSize(776, 140)
    for i, e in ipairs(SPANK_NUMBERS) do local key = e[1]
        local col, row = ns.mod(i - 1, 3), math.floor((i - 1) / 3)
        local x, y = 10 + col * 256, -30 - row * 34
        UI:Label(lv, e[2], 11):SetPoint("TOPLEFT", x, y - 4)
        Num(lv, x + 120, y, function() return cfg()[key] end, function(n) cfg()[key] = n end, e[3])
    end
    local reset = UI:Button(lv, "Reset to defaults", 130, 20, function()
        sp.cfg = ns.Spank.CleanCfg(nil); Changed(); O:Refresh()
    end)
    reset:SetPoint("BOTTOMLEFT", 10, 8)
    reset.tip = "This also resets the powers above."
    UI:Label(pg, "You can change spanking words on the Words tab and default spank scripts on the Scripts tab.", 10):SetPoint("TOPLEFT", 14, -322)
end

local function RefreshSpankCfg(f, o)
    if not f.spNums then return end
    local n = ns.Spank:Names(nil)
    for _, e in ipairs(f.spNums) do e:SetText(tostring(e.get())) end
    for id, l in pairs(f.spPowerLabels) do l:SetText(n["power" .. id] .. "  |cff8a8070" .. n["power" .. id .. "flavor"] .. "|r") end
    f.tabs.spanking:SetLabel(ns.Spank.Cap(n.spanking))
end

local function RefreshSpank(f, o)
    local sp = o.spank
    if not (sp and f.spScripts) then return end
    local n = ns.Spank:Names(nil)
    f.spScripts:SetItems(sp.scripts or {})
    f.spScriptsHead:SetText(string.upper("Default " .. n.spank .. " scripts"))
    f.scriptTabs.spank:SetLabel(ns.Spank.Cap(n.spank) .. " scripts")
end

-- A default-scripts page of Options > Scripts, for one kind of script:
-- the list, "+ Add script", "Restore defaults" and "Send to my slaves".
--   o = { key, title, hint, list(), setList(t), new, defaults, send(), top (y of the list) }
local function ScriptPage(f, o)
    local sec = UI:Section(f.pages.scripts, o.title)
    f.scriptSections[o.key] = sec
    sec:SetPoint("TOPLEFT", 12, -80); sec:SetSize(776, 656)
    UI:Label(sec, o.hint, 10):SetPoint("TOPLEFT", 10, -26)
    local top = o.top or -44
    local l = ns.BondSettings.ScriptList(sec, o.list, function() O:Refresh() end, function() return o.key end)
    l:SetPoint("TOPLEFT", 10, top); l:SetSize(756, 618 + top)
    local add = UI:Button(sec, "+ Add script", 100, 22, function()
        table.insert(o.list(), ns.Copy(o.new))
        O:Refresh()
        l:ScrollToEnd()
    end, "good")
    add:SetPoint("BOTTOMLEFT", 10, 8)
    local restore = UI:Button(sec, "Restore defaults", 120, 22, function()
        ns:Confirm("Replace these default scripts with the ones Collared came with?", function()
            o.setList(ns.Copy(o.defaults))
            O:Refresh()
        end)
    end)
    restore:SetPoint("LEFT", add, "RIGHT", 8, 0)
    local send = UI:Button(sec, "Send to my slaves", 140, 22, function()
        ns:Confirm("Replace the scripts of this kind on all of your slaves with these? Their other scripts won't change.", function()
            local n = o.send()
            ns:Print(n == 1 and "Sent to 1 slave." or ("Sent to " .. n .. " slaves."))
        end)
    end)
    send:SetPoint("BOTTOMRIGHT", -10, 8)
    sec.list, sec.o = l, o
    return sec
end

-- Options > Scripts > Ambient: how often new bonds get flavor, and the
-- default ambient scripts.
local function BuildAmbient(f, o)
    local am = o.ambient
    local sec = ScriptPage(f, { key = "ambient", title = "Default ambient scripts",
        hint = "The slave posts one of these at random when it fits what's happening, such as being leashed or gagged. Each bond has its own copy and timing.",
        list = function() return am.scripts end, setList = function(t) am.scripts = t end,
        new = { trigger = "AM_ANY", chance = 100, cooldown = 600, text = "hums softly to {slavehimself}." },
        defaults = ns.Ambient.DEFAULT_SCRIPTS, send = function() return ns.Ambient:SendScripts() end, top = -70 })
    f.amOn = UI:Check(sec, "New bonds post every", function() return am.cfg.on end, function(v) am.cfg.on = v end)
    f.amOn:SetPoint("TOPLEFT", 8, -40)
    f.amOn.tip = "This only affects new bonds. To change an existing bond, open its Bond settings and pick the Ambient scripts tab."
    f.amMin = UI:Edit(sec, 40, 20, function(v) am.cfg.min = tonumber(v) or am.cfg.min; am.cfg = ns.Ambient.Clean(am.cfg) end, true)
    f.amMin:SetPoint("TOPLEFT", 186, -40)
    local to = UI:Label(sec, "to", 11); to:SetPoint("LEFT", f.amMin, "RIGHT", 6, 0)
    f.amMax = UI:Edit(sec, 40, 20, function(v) am.cfg.max = tonumber(v) or am.cfg.max; am.cfg = ns.Ambient.Clean(am.cfg) end, true)
    f.amMax:SetPoint("LEFT", to, "RIGHT", 6, 0)
    UI:Label(sec, "minutes", 11):SetPoint("LEFT", f.amMax, "RIGHT", 6, 0)
    f.amScripts = sec.list
end

local function BuildRuleScripts(f, o)
    local ru = o.rules
    local sec = ScriptPage(f, { key = "rules", title = "Default rule scripts",
        hint = "These run when the slave breaks a rule, is praised or scolded, or reaches a favor level. A \"Rules: breaks a rule\" script replaces the default emote.",
        list = function() return ru.scripts end, setList = function(t) ru.scripts = t end,
        new = { trigger = "RU_PRAISED", chance = 100, cooldown = 0, text = "blushes at the praise." },
        defaults = ns.Rules.DEFAULT_SCRIPTS, send = function() return ns.Rules:SendScripts() end })
    f.ruScripts, f.ruScriptsHead = sec.list, sec.head
end

-- The Rules tab: what favor each thing is worth, where the levels start,
-- and the drift (the master's; sent to their slaves).
local RULE_AMOUNTS = {
    slip = { "Says a forbidden word", "How much favor they lose when they say a forbidden word." },
    honor = { "Forgets an honorific", "How much favor they lose when they forget an honorific." },
    letgo = { "Lets a weight go", "How much favor they lose when they set a weight down without permission." },
    pace = { "Breaks a pace order", "How much favor they lose when they walk or run against your order." },
    obey = { "Obeys a command", "How much favor they earn for each command they obey, including orders to walk, run or dismiss buffs, and messages that ask for Obey." },
    emote = { "Plays a forced emote", "How much favor they earn for each forced emote." },
    praise = { "Praise", "How much favor the Praise button gives." },
    scold = { "Scold", "How much favor the Scold button takes away." },
    drift = { "Fades per hour", "How far favor moves back toward 0 each hour. Use 0 to turn this off." },
}
local function BuildRules(f, o)
    local pg = f.pages.rules
    local ru = o.rules
    local function cfg() return ru.cfg end
    local function Changed() ns.Rules:SettingsChanged() end
    f.ruNums, f.ruLevelLabels = {}, {}
    local function Num(parent, x, y, key, tip)
        local e = UI:Edit(parent, 54, 22, function(v) local n = tonumber(v); if n then cfg()[key] = n; Changed() end end)
        e:SetPoint("TOPLEFT", x, y)
        e.tip = tip
        e.key = key
        table.insert(f.ruNums, e)
        return e
    end
    local am = UI:Section(pg, "Favor (your slaves)")
    am:SetPoint("TOPLEFT", 12, -48); am:SetSize(776, 186)
    UI:Label(am, "Favor starts at 0 and goes from -100 to 100. Each amount can be 0-100. While a slave's rules are off, only praising and scolding change it.", 10):SetPoint("TOPLEFT", 10, -26)
    for i, key in ipairs(ns.Rules.AMOUNTS) do
        local col, row = ns.mod(i - 1, 2), math.floor((i - 1) / 2)
        local x, y = 10 + col * 386, -46 - row * 26
        UI:Label(am, RULE_AMOUNTS[key][1], 11):SetPoint("TOPLEFT", x, y - 4)
        Num(am, x + 170, y, key, RULE_AMOUNTS[key][2])
    end
    local lv = UI:Section(pg, "Favor levels (your slaves)")
    lv:SetPoint("TOPLEFT", 12, -246); lv:SetSize(776, 120)
    UI:Label(lv, "The two lowest levels apply at or below their number. The three highest apply at or above theirs. Anything between is the middle level.", 10):SetPoint("TOPLEFT", 10, -26)
    for i, key in ipairs(ns.Rules.LEVELS) do
        local x = 10 + (i - 1) * 152
        f.ruLevelLabels[key] = UI:Text(lv, 12, C.text); f.ruLevelLabels[key]:SetPoint("TOPLEFT", x, -48)
        f.ruLevelLabels[key]:SetWidth(146); f.ruLevelLabels[key]:SetWordWrap(false)
        Num(lv, x, -66, key, "The favor this level starts at (-99 to 99).")
    end
    -- orders to walk or run (Orders.lua)
    local od = o.orders
    local pc = UI:Section(pg, "Walking and running (your slaves)")
    pc:SetPoint("TOPLEFT", 12, -378); pc:SetSize(776, 82)
    f.orHold = UI:Check(pc, "An order to walk or run stands until you change it", function() return od.cfg.hold end,
        function(v) od.cfg.hold = v; ns.Orders:SettingsChanged() end)
    f.orHold:SetPoint("TOPLEFT", 8, -24)
    f.orHold.tip = "When this is off, they can change their pace again as soon as they have obeyed once."
    UI:Label(pc, "Seconds they can break the order before you are told", 11):SetPoint("TOPLEFT", 10, -56)
    f.orGrace = UI:Edit(pc, 54, 22, function(v)
        local n = tonumber(v)
        if n then od.cfg.grace = n; ns.Orders:SettingsChanged() end
    end)
    f.orGrace:SetPoint("TOPLEFT", 330, -52)
    f.orGrace.tip = "Enter 1 to 600 seconds. This matters on WoW Forever, where they have to press a key to change pace. On 1.12, Collared changes it for them."

    local reset = UI:Button(pg, "Reset to defaults", 130, 22, function()
        ru.cfg = ns.Rules.CleanCfg(nil); Changed()
        od.cfg = ns.Orders.CleanCfg(nil); ns.Orders:SettingsChanged()
        O:Refresh()
    end)
    reset:SetPoint("TOPLEFT", 12, -472)
    UI:Label(pg, "To set a slave's forbidden words and honorifics, use the Rules button on the control bar or in the main Collared window.", 10):SetPoint("TOPLEFT", 14, -506)

    -- my own meter and badge (as a slave)
    local fm = UI:Section(pg, "On your screen (when you wear a collar)")
    fm:SetPoint("TOPLEFT", 12, -530); fm:SetSize(776, 82)
    f.ruMeter = UI:Check(fm, "Show your favor while a master has rules on you (drag it to move)", function() return o.favorMeter ~= false end,
        function(v) o.favorMeter = v; ns.HUD:UpdateFavor() end)
    f.ruMeter:SetPoint("TOPLEFT", 8, -24)
    local resetFavor = UI:Button(fm, "Reset", 50, 20, function() ns.HUD.favorMeter:ResetPlace() end)
    resetFavor:SetPoint("LEFT", f.ruMeter.text, "RIGHT", 6, 0)
    resetFavor.tip = "Put the favor meter back at the top of the screen."
    f.paceBadge = UI:Check(fm, "Show the order to walk or run you are under (drag it to move)", function() return o.paceBadge ~= false end,
        function(v) o.paceBadge = v; ns.HUD:UpdatePace() end)
    f.paceBadge:SetPoint("TOPLEFT", 8, -50)
    local resetPace = UI:Button(fm, "Reset", 50, 20, function() ns.HUD.paceBadge:ResetPlace() end)
    resetPace:SetPoint("LEFT", f.paceBadge.text, "RIGHT", 6, 0)
    resetPace.tip = "Put the pace badge back at the top of the screen."
end

local function RefreshRules(f, o)
    if not f.ruNums then return end
    local n = ns.Rules:Names(nil)
    local c = o.rules.cfg
    for _, e in ipairs(f.ruNums) do e:SetText(tostring(c[e.key])) end
    for key, l in pairs(f.ruLevelLabels) do l:SetText(n["favor" .. key]) end
    f.ruMeter:Refresh()
    f.paceBadge:Refresh()
    f.orHold:Refresh()
    f.orGrace:SetText(tostring(o.orders.cfg.grace))
    f.ruScripts:SetItems(o.rules.scripts or {})
    f.ruScriptsHead:SetText(string.upper("Default " .. n.rule .. " scripts"))
    f.scriptTabs.rules:SetLabel(ns.Rules.Cap(n.rule) .. " scripts")
    f.tabs.rules:SetLabel(ns.Rules.Cap(n.rules))
    f.amOn:Refresh()
    f.amMin:SetText(tostring(o.ambient.cfg.min)); f.amMax:SetText(tostring(o.ambient.cfg.max))
    f.amScripts:SetItems(o.ambient.scripts or {})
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
    -- General: you and your bonds. Weights, Spanking: each game's settings.
    -- Words: every text and word you can change. Scripts: default scripts.
    local TABS = { { "general", "General" }, { "weights", "Weights" }, { "spanking", "Spanking" }, { "rules", "Rules" }, { "words", "Words" }, { "scripts", "Scripts" } }
    -- (the pages first, so the tabs are over them)
    for _, tab in ipairs(TABS) do
        local page = UI:Frame(f, 1, 1)
        page:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -34)
        page:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
        f.pages[tab[1]] = page
    end
    -- (local tab = tab: Lua 5.0 has one loop variable for the whole loop, so
    -- without it every tab's click would see it as it is at the end: nil)
    for i, tab in ipairs(TABS) do local tab = tab
        local b = UI:Button(f, tab[2], 110, 22, function() ShowTab(tab[1]) end, i == 1 and "tabOn" or "tab")
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 114, -44)
        f.tabs[tab[1]] = b
    end
    f.pages.weights:Hide(); f.pages.spanking:Hide(); f.pages.rules:Hide(); f.pages.words:Hide(); f.pages.scripts:Hide()
    f.ShowTab = ShowTab
    local o = ns.db.options

    -- Scripts: one game's default scripts at a time
    f.scriptSections, f.scriptTabs = {}, {}
    local function ShowScripts(which)
        for k, sec in pairs(f.scriptSections) do sec:SetShown(k == which) end
        for k, b in pairs(f.scriptTabs) do UI:StyleButton(b, k == which and "tabOn" or "tab") end
    end
    for i, v in ipairs({ { "weights", "Weight scripts" }, { "spank", "Spank scripts" }, { "ambient", "Ambient scripts" }, { "rules", "Rule scripts" } }) do local v = v
        local b = UI:Button(f.pages.scripts, v[2], 130, 24, function() ShowScripts(v[1]) end, i == 1 and "tabOn" or "tab")
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 136, -48)
        f.scriptTabs[v[1]] = b
    end
    UI:Label(f.pages.scripts, "Collar scripts are in Bond settings.", 10):SetPoint("TOPLEFT", 560, -54)

    BuildWeights(f, o)
    BuildSpankCfg(f, o)
    BuildSpank(f, o)
    BuildAmbient(f, o)
    BuildRuleScripts(f, o)
    BuildRules(f, o)
    ShowScripts("weights")

    -- Words: every text and word in one editor
    f.words = ns.WordsEditor:Create(f.pages.words)
    f.words:SetPoint("TOPLEFT", 12, -48)
    f.words:SetSize(776, 690)
    f.pages.words:HookScript("OnShow", function() f.words:Refresh() end)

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
    -- the five words, then the verb forms: "is", "has" and the "s" of a verb
    for i, form in ipairs(ns.Tokens.FORMS) do local form = form
        local l = UI:Label(p, form == "s" and "-s" or form, 10)
        l:SetPoint("TOPLEFT", 10 + (i - 1) * 46, -52)
        local e = UI:Edit(p, 42, 22, function(v) ns.db.pronouns[form] = v; ns.Bonds:PronounsChanged() end)
        e:SetPoint("TOPLEFT", 10 + (i - 1) * 46, -64)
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
    UI:Label(of, "Block list", 11):SetPoint("TOPLEFT", 10, -30)
    f.block = UI:Text(of, 11, C.text); f.block:SetPoint("TOPLEFT", 70, -30); f.block:SetWidth(300)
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
    local ob = UI:Section(f.pages.general, "Obey, log and raids")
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
    f.showObey = UI:Check(ob, "Show the Obey button (shift-drag to move)", function() return o.obeyButton ~= false end,
        function(v) o.obeyButton = v; ns.HUD:UpdateObey() end)
    f.showObey:SetPoint("TOPLEFT", 8, -50)
    f.flash = UI:Check(ob, "Flash the screen edge on tugs and commands", function() return o.flash ~= false end, function(v) o.flash = v end)
    f.flash:SetPoint("TOPLEFT", 8, -74)
    UI:Label(ob, "Log size", 11):SetPoint("TOPLEFT", 10, -106)
    f.logCap = UI:Edit(ob, 60, 22, function(v) o.logCap = math.max(50, tonumber(v) or 5000) end, true)
    f.logCap:SetPoint("TOPLEFT", 64, -102)
    f.logCap.tip = "How many log entries to keep for each bond."
    f.offInRaids = UI:Check(ob, "Turn Collared off in raids", function() return o.offInRaids end,
        function(v) o.offInRaids = v; ns:CheckSuspended() end)
    f.offInRaids:SetPoint("TOPLEFT", 140, -102)
    f.offInRaids.tip = "Inside a raid, Collared stops working and hides its bars. It turns back on when you leave. In battlegrounds it's always off."

    -- Collared emotes
    local ce = UI:Section(f.pages.general, "Collared emotes")
    ce:SetPoint("TOPLEFT", 12, -326); ce:SetSize(776, 110)
    UI:Label(ce, "Range (yards)", 11):SetPoint("TOPLEFT", 10, -30)
    f.range = UI:Edit(ce, 50, 22, function(v) o.range = math.max(5, math.min(200, tonumber(v) or 60)) end, true)
    f.range:SetPoint("TOPLEFT", 100, -26)
    f.mute = UI:Check(ce, "Mute emotes from other players' collars", function() return o.muteOthers end, function(v) o.muteOthers = v end)
    f.mute:SetPoint("TOPLEFT", 170, -26)
    f.marker = UI:Check(ce, "Show the collar marker", function() return o.marker ~= false end, function(v) o.marker = v end)
    f.marker:SetPoint("TOPLEFT", 470, -26)
    f.rp = UI:Check(ce, ns.IS112 and "Use TurtleRP names" or "Use TRP3 names", function() return o.rpNames ~= false end, function(v) o.rpNames = v end)
    f.rp:SetPoint("TOPLEFT", 230, -52)
    f.controlBar = UI:Check(ce, "Show the control bar", function() return o.controlBar ~= false end,
        function(v) o.controlBar = v; ns.ControlBar:Refresh() end)
    f.controlBar:SetPoint("TOPLEFT", 8, -52)
    f.controlBar.tip = "A small bar for controlling your slave without opening Collared. Drag the grip to move it."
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

    -- where the texts went
    local wd = UI:Section(f.pages.general, "Emote text and words")
    wd:SetPoint("TOPLEFT", 12, -446); wd:SetSize(776, 70)
    UI:Label(wd, "You can change any emote, and most of the words Collared uses, on the Words tab.", 11):SetPoint("TOPLEFT", 10, -28)
    local go = UI:Button(wd, "Open Words", 110, 24, function() f.ShowTab("words") end)
    go:SetPoint("TOPRIGHT", -10, -22)

    local test = UI:Button(f, "Test mode", 100, 26, function() ns.TestMode:Toggle() end)
    test:SetPoint("BOTTOMLEFT", 12, 12)
    test.tip = "Adds a pretend slave and a pretend master so you can try everything alone. The Test panel controls both."
    f.testPanel = UI:Button(f, "Test panel", 90, 26, function() ns.TestMode:Panel() end)
    f.testPanel:SetPoint("LEFT", test, "RIGHT", 6, 0)
    f.testLabel = UI:Label(f, "", 11); f.testLabel:SetPoint("LEFT", f.testPanel, "RIGHT", 10, 0)
    local tokens = UI:Button(f, "Tokens", 90, 26, function() ns.TokensWindow:Toggle() end)
    tokens:SetPoint("BOTTOMRIGHT", -110, 12)
    local packs = UI:Button(f, "Packs", 80, 26, function() ns.Packs:Toggle() end)
    packs:SetPoint("RIGHT", tokens, "LEFT", -6, 0)
    packs.tip = "Share your scripts, words, emote texts and scenes with other players, or import theirs."
    tokens.tip = "Lists every {token} you can use in emotes, scripts and words, with its current value."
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
    f.proNote:SetText("Your verbs are \"" .. pr.is .. "\", \"" .. pr.has .. "\" and \"land" .. pr.s .. "\". Your bond partners get your pronouns automatically.")
    for k, e in pairs(f.titles) do e:SetText(ns.db.titles[k] or "") end
    for _, c in ipairs({ f.showObey, f.flash, f.mute, f.marker, f.rp, f.gagBadge, f.leashLines, f.controlBar, f.stingMeter, f.offInRaids }) do c:Refresh() end
    f.block:SetText(o.block[1] and table.concat(o.block, ", ") or "|cffa89f8dnobody|r")
    f.key:SetLabel(ns.Obey:Key() or "not set")
    f.logCap:SetText(tostring(o.logCap or 5000))
    f.range:SetText(tostring(o.range or 60))
    if f.pages.words:IsShown() then f.words:Refresh() end
    RefreshWeights(f, o)
    RefreshSpank(f, o)
    RefreshSpankCfg(f, o)
    RefreshRules(f, o)
    f.testLabel:SetText(ns.TestMode:On() and "|cffa8d89aTest mode is on.|r" or "")
    f.testPanel:SetShown(ns.TestMode:On())
    if ns.TokensWindow then ns.TokensWindow:Refresh() end   -- (pronouns and titles show there)
end

function O:Toggle()
    if not f then Build() end
    if f:IsShown() then f:Hide() else f:Show(); self:Refresh() end
end
