-- Collared: the word editor (Options > Words). Every string a master can
-- change in one place, one per row: emote texts, the weights game's words
-- and places, the spanking game's words.
--
--   +-----------------+  [ search...      ]  [Only show changed]  [Reset group]
--   | Groups          |  +--------------------------------------------------+
--   |  Emotes: collar |  | Label                      {token}   [changed] ↺ |
--   |  Weights: names |  | [ edit box                                     ] |
--   |  ...            |  | Default: "..."  /  preview of the line           |
--   +-----------------+  +--------------------------------------------------+
--
-- A word left blank uses the default. Every word is also a {token}; the
-- preview shows a text the way it would read in chat (with you as the
-- master, your slave title as the slave, and nothing held).
--
-- Bond settings > Emotes is the same editor with only the emotes, changed for
-- that bond: a blank one uses the text from Options > Words.

local ns = Collared
local UI = ns.UI
local C = UI.C
local WE = {}
ns.WordsEditor = WE

local ROW = 66
local Trim = function(s) return ns.Trim(s or "") end
local function Lower(s) return string.lower(tostring(s or "")) end
local function Has(hay, needle) return string.find(Lower(hay), needle, 1, true) ~= nil end
-- text shown in a font string as written (a | would start an escape)
local function Plain(s) return (string.gsub(tostring(s or ""), "|", "||")) end

---------------------------------------------------------------------------
-- The entries
---------------------------------------------------------------------------
-- An entry: { group, label, hint, token, default, Get(), Set(v), Reset(),
--             changed(), emote = event, IsOn(), SetOn(on), preview = "text"/"line" }

-- Emote events by what they're about (the id says).
local EMOTE_GROUPS = {
    { "collar", "Collar: emotes", { accept = 1, equip = 1, remove = 1, release = 1, unbond = 1, mutual = 1, mutualend = 1 } },
    { "leash", "Collar: leash emotes", { leashon = 1, leashoff = 1, tug = 1, tugtaut = 1, follow = 1, taut = 1 } },
    { "orders", "Collar: commands, gag", { command = 1, obey = 1, gagon = 1, gagoff = 1, gagmumble = 1 } },
    { "dress", "Collar: strip, dress", { striporder = 1, strip = 1, dressorder = 1, dress = 1, pantsdown = 1, pantsup = 1, bared = 1, covered = 1 } },
}
local function EmoteGroup(id)
    for _, g in ipairs(EMOTE_GROUPS) do if g[3][id] then return g[1] end end
    if string.find(id, "^wt") then return "wtemotes" end
    if string.find(id, "^spank") or string.find(id, "^ouch") then return "spemotes" end
    if string.find(id, "^rule") or id == "praise" or id == "scold" then return "ruemotes" end
    if string.find(id, "^pace") or string.find(id, "^buff") then return "oremotes" end
    return "collar"
end

-- The game's word groups, titled with the master's own words.
local function Groups(emotesOnly)
    local wn = ns.Weights and ns.Weights:Names(nil)
    local sn = ns.Spank and ns.Spank:Names(nil)
    local W = wn and ns.Weights.Cap(wn.weights) or "Weights"
    local S = sn and ns.Spank.Cap(sn.spanking) or "Spanking"
    local out = {}
    for _, g in ipairs(EMOTE_GROUPS) do table.insert(out, { id = g[1], title = g[2] }) end
    -- each game's emotes first, then its words
    table.insert(out, { id = "spemotes", title = S .. ": emotes" })
    if sn then
        table.insert(out, { id = "sp.words", title = S .. ": words" })
        table.insert(out, { id = "sp.powers", title = S .. ": powers" })
        table.insert(out, { id = "sp.sting", title = S .. ": sting levels" })
        table.insert(out, { id = "sp.texts", title = S .. ": panel texts" })
    end
    table.insert(out, { id = "wtemotes", title = W .. ": emotes" })
    if wn then
        table.insert(out, { id = "wt.names", title = W .. ": names and tiers" })
        table.insert(out, { id = "wt.verbs", title = W .. ": body and verbs" })
        table.insert(out, { id = "wt.places", title = W .. ": where it's held" })
        table.insert(out, { id = "wt.texts", title = W .. ": TRP3 and panel" })
    end
    local rn = ns.Rules and ns.Rules:Names(nil)
    local R = rn and ns.Rules.Cap(rn.rules) or "Rules"
    table.insert(out, { id = "ruemotes", title = R .. ": emotes" })
    if rn then
        table.insert(out, { id = "ru.words", title = R .. ": words" })
        table.insert(out, { id = "ru.favor", title = R .. ": " .. rn.favor .. " levels" })
        table.insert(out, { id = "ru.texts", title = R .. ": messages" })
    end
    table.insert(out, { id = "oremotes", title = "Pace and buffs: emotes" })
    table.insert(out, { id = "or.words", title = "Pace and buffs: words" })
    if ns.Mutual then table.insert(out, { id = "mu.words", title = ns.Mutual.Cap(ns.Mutual:Names().mutuals) .. ": words" }) end
    table.insert(out, { id = "pu.words", title = "Pop-up messages: words" })
    if emotesOnly then
        local has, list = {}, {}
        for _, ev in ipairs(ns.Emotes.EVENTS) do has[EmoteGroup(ev.id)] = true end
        for _, g in ipairs(out) do if has[g.id] then table.insert(list, g) end end
        return list
    end
    return out
end

-- One game's words (Weights, Spank, Rules, Orders, Mutual or Popups), from its NAME_ROWS.
local OPT = { wt = "weights", sp = "spank", ru = "rules", ["or"] = "orders", mu = "mutual", pu = "popups" }
local function GameEntries(out, game, prefix, lowerToken)
    local o = ns.db.options[OPT[prefix]]
    if not (o and game and game.NAME_ROWS) then return end
    o.names = o.names or {}
    local last
    for _, row in ipairs(game.NAME_ROWS) do
        local label = Trim(row[1])
        -- "  in a phrase" belongs to the row above it
        if string.find(row[1], "^%s") and last then label = last .. ", " .. label else last = label end
        local count = 0
        for j = 2, 6 do if row[j] then count = count + 1 end end
        for j = 2, 6 do local key = row[j]
            if key then
                local def = game.NAMES[key]
                local hint
                if row.sub then hint = row.sub[j - 1]
                elseif count > 1 then hint = def end
                local isText = row.wide or string.find(def, "{", 1, true) ~= nil
                table.insert(out, {
                    group = prefix .. "." .. (row.g or "words"),
                    label = label, hint = hint,
                    token = lowerToken and string.lower(key) or key,
                    default = def, max = game.NAME_MAX,
                    preview = isText and "text" or nil,
                    Get = function() return o.names[key] or "" end,
                    Set = function(v)
                        v = Trim(string.gsub(v or "", "[|\r\n]", ""))
                        o.names[key] = (v ~= "" and v ~= def) and v or nil
                        game:NamesChanged()
                    end,
                    Reset = function() o.names[key] = nil; game:NamesChanged() end,
                    changed = function() return o.names[key] ~= nil end,
                })
            end
        end
    end
end

-- for (Create): the bond whose emotes these are, or nil for the defaults
local function Entries(for_)
    local out = {}
    local o = ns.db.options
    o.emotes = o.emotes or {}
    local function Store() return for_ and for_.own() or o.emotes end
    local function Touched() if not for_ then ns.Emotes:SettingsChanged() end end
    for _, ev in ipairs(ns.Emotes.EVENTS) do local ev = ev
        -- what a blank one uses
        local text, on = ev.text, true
        if for_ then text, on = ns.Emotes:Setting(ev.id) end
        local function Mine() return Store()[ev.id] end
        local function Edit()
            local t = Store()
            t[ev.id] = t[ev.id] or {}
            return t[ev.id]
        end
        table.insert(out, {
            group = EmoteGroup(ev.id),
            label = ev.label, hint = ev.actor == "master" and "sent by you as the master" or "sent by your slave",
            emote = ev, default = text, preview = "line",
            Get = function() local s = Mine(); return (s and s.text) or "" end,
            Set = function(v)
                v = string.gsub(v or "", "[\r\n]", "")
                Edit().text = (v ~= "" and v ~= text) and v or nil
                Touched()
            end,
            IsOn = function()
                local s = Mine()
                if s and s.off ~= nil then return not s.off end
                return on
            end,
            SetOn = function(v)
                v = v and true or false
                if v == on then Edit().off = nil else Edit().off = not v end
                Touched()
            end,
            Reset = function() Store()[ev.id] = nil; Touched() end,
            changed = function() local s = Mine(); return (s and ((s.text and s.text ~= "") or s.off ~= nil)) and true or false end,
        })
    end
    if for_ then return out end
    GameEntries(out, ns.Spank, "sp", false)
    GameEntries(out, ns.Weights, "wt", true)
    GameEntries(out, ns.Rules, "ru", true)
    GameEntries(out, ns.Orders, "or", false)
    GameEntries(out, ns.Mutual, "mu", false)
    GameEntries(out, ns.Popups, "pu", false)
    return out
end

---------------------------------------------------------------------------
-- Preview: the text as it would read
---------------------------------------------------------------------------
local SLAVE = "@SLAVE@"
local function Context(bond)
    if bond then
        return ns.Tokens:Context(bond, { command = "Kneel", gear = "boots", emote = "bows", ruleword = "no", buff = "Arcane Intellect" })
    end
    local t = ns.db.titles or {}
    local ctx = { master = ns:Me(), slave = SLAVE, mastertitle = t.master, slavetitle = t.slave,
        masterPr = ns.Tokens:MyPronouns(), slavePr = ns.Tokens.PRESETS.they,
        command = "Kneel", gear = "boots", emote = "bows", ruleword = "no", buff = "Arcane Intellect", popuptext = "Kneel." }
    if ns.Weights then ns.Weights:Tokens(nil, ctx) end
    if ns.Spank and ns.Spank.Tokens then ns.Spank:Tokens(nil, ctx) end
    if ns.Rules then ns.Rules:Tokens(nil, ctx) end
    if ns.Orders then ns.Orders:Tokens(nil, ctx) end
    if ns.Mutual then ns.Mutual:Tokens(nil, ctx) end
    if ns.Popups then ns.Popups:Tokens(nil, ctx) end
    return ctx
end

local function Preview(e, text, bond)
    if text == "" then text = e.default end
    if not string.find(text, "{", 1, true) and e.preview ~= "line" then return nil end
    local ctx = Context(bond)
    local out = ns.Tokens:Render(text, ctx)
    if e.preview == "line" then
        local actor = (e.emote and e.emote.actor == "slave") and ctx.slave or ctx.master
        out = ns.Tokens:Line(actor, out)
    end
    out = string.gsub(Plain(out), "@%[" .. SLAVE .. "%]", ns.Tokens:Mark(ctx.slavetitle or "Slave"))
    return ns.Tokens:Names(out)
end

---------------------------------------------------------------------------
-- The editor
---------------------------------------------------------------------------
-- for_: { bond() = the bond, own() = the changes to edit } for one bond's
-- emotes, which whoever made the editor saves; nil for Options > Words.
function WE:Create(parent, for_)
    local noun = for_ and "emote" or "word"
    local ed = UI:Frame(parent, 776, 700)
    ed.group, ed.search, ed.onlyChanged, ed.titles = "collar", "", false, {}
    ed.entries = {}

    -- the groups, down the left
    local side = UI:Section(ed)
    side:SetPoint("TOPLEFT", 0, 0); side:SetPoint("BOTTOMLEFT", 0, 0); side:SetWidth(206)
    ed.groupButtons = {}

    -- search, filter, reset
    ed.find = UI:Edit(ed, 220, 24, function(v) ed.search = Lower(Trim(v)); ed:Draw() end)
    ed.find:SetPoint("TOPLEFT", side, "TOPRIGHT", 12, 0)
    ed.findHint = UI:Label(ed.find, "Search every " .. noun .. "...", 11)
    ed.findHint:SetPoint("LEFT", 8, 0)
    ed.find:HookScript("OnTextChanged", function(self) ed.findHint:SetShown(self:GetText() == "") end)
    ed.changed = UI:Check(ed, "Only show changed", function() return ed.onlyChanged end, function(v) ed.onlyChanged = v; ed:Draw() end)
    ed.changed:SetPoint("LEFT", ed.find, "RIGHT", 12, 0)
    ed.reset = UI:Button(ed, "Reset group", 110, 24, function()
        local list = ed:Shown()
        if not list[1] then return end
        ns:Confirm("Reset every " .. noun .. " shown here to its default?", function()
            for _, e in ipairs(list) do if e.changed() then e.Reset() end end
            ed:Refresh()
        end)
    end)
    ed.reset:SetPoint("TOPRIGHT", 0, 0)
    ed.reset.tip = "Resets every " .. noun .. " shown below to its default."

    ed.count = UI:Label(ed, "", 10)
    ed.count:SetPoint("TOPLEFT", ed.find, "BOTTOMLEFT", 2, -8)

    -- the words
    ed.list = UI:List(ed, ROW, function(list)
        local r = UI:Frame(list, 1, ROW - 6, C.panel, C.panelBorder)
        r:SetHeight(ROW - 6)
        r.on = UI:Check(r, "")
        r.on:SetPoint("TOPLEFT", 6, -4)
        r.on.tip = "Untick this to stop the emote from being sent."
        r.label = UI:Text(r, 12, C.text); r.label:SetPoint("TOPLEFT", 10, -8); r.label:SetWordWrap(false)
        r.hint = UI:Text(r, 10, C.muted); r.hint:SetPoint("LEFT", r.label, "RIGHT", 8, 0); r.hint:SetWordWrap(false)
        r.undo = UI:Button(r, UI.ICON.undo, 22, 20, function(self)
            if r.entry then r.entry.Reset(); ed:Refresh() end
        end)
        r.undo:SetPoint("TOPRIGHT", -6, -4)
        r.undo.tip = "Reset to default"
        r.mark = UI:Text(r, 10, { 0.54, 0.88, 0.44 }, "RIGHT"); r.mark:SetPoint("RIGHT", r.undo, "LEFT", -6, 0)
        r.token = UI:Text(r, 11, C.gold, "RIGHT"); r.token:SetPoint("RIGHT", r.mark, "LEFT", -8, 0)
        r.hint:SetPoint("RIGHT", r.token, "LEFT", -8, 0)   -- (a long hint ends in "...")
        r.edit = UI:Edit(r, 400, 22)
        r.edit:SetPoint("TOPLEFT", 8, -24); r.edit:SetPoint("RIGHT", -8, 0)
        r.edit:SetScript("OnTextChanged", function(self, user)
            if not (user and r.entry) then return end
            r.entry.Set(self:GetText())
            ed:FillRow(r, r.entry, true)
        end)
        r.under = UI:Text(r, 10, C.muted); r.under:SetPoint("TOPLEFT", 10, -48); r.under:SetPoint("RIGHT", -10, 0)
        r.under:SetWordWrap(false)
        return r
    end, function(r, e) ed:FillRow(r, e) end, { bar = true })
    ed.list:SetPoint("TOPLEFT", side, "TOPRIGHT", 12, -48)
    ed.list:SetPoint("BOTTOMRIGHT", 0, 30)

    ed.help = UI:Label(ed, for_ and "Leave a box blank to use the text from Options > Words. Your slave gets your changes when you click Save."
        or "Leave a box blank to use the default. Your words apply to all your slaves. To change the emotes of one bond, open its Bond settings.", 10)
    ed.help:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 12, 8)

    -- one row
    function ed:FillRow(r, e, typing)
        r.entry = e
        local v = e.Get()
        if not typing then
            r.edit:SetText(v)
            r.edit:SetCursorPosition(0)
            if r.edit.SetMaxLetters then r.edit:SetMaxLetters(e.max or 255) end
        end
        if e.emote then
            r.on:Show(); r.on:SetChecked(e.IsOn())
            r.on:SetScript("OnClick", function(self)
                e.SetOn(self:GetChecked())
                ed:FillRow(r, e, true)
            end)
            r.label:SetPoint("TOPLEFT", 32, -8)
        else
            r.on:Hide()
            r.label:SetPoint("TOPLEFT", 10, -8)
        end
        local label = e.label
        if self.search ~= "" then label = (self.titles[e.group] or "") .. " - " .. label end
        r.label:SetText(label)
        r.hint:SetText(e.hint and Plain(e.hint) or "")
        r.token:SetText(e.token and ("{" .. e.token .. "}") or "")
        r.mark:SetText(e.changed() and "changed" or "")
        if e.changed() then r.undo:Enable() else r.undo:Disable() end
        local text = r.edit:GetText()
        local shown = Preview(e, text, for_ and for_.bond())
        if shown then
            r.under:SetText("|cff8a8070Preview:|r " .. shown)
        else
            r.under:SetText("Default: " .. Plain(e.default))
        end
        -- blank shows the default, greyed
        if text == "" then r.edit:SetTextColor(0.55, 0.52, 0.48) else r.edit:SetTextColor(1, 0.6, 0.38) end
    end

    -- what the list shows now
    function ed:Shown()
        local out = {}
        for _, e in ipairs(self.entries) do
            local ok = true
            if self.search ~= "" then
                ok = Has(e.label, self.search) or Has(e.hint, self.search) or Has(e.token, self.search)
                    or Has(e.default, self.search) or Has(e.Get(), self.search) or Has(self.titles[e.group], self.search)
            else
                ok = e.group == self.group
            end
            if ok and self.onlyChanged and not e.changed() then ok = false end
            if ok then table.insert(out, e) end
        end
        return out
    end

    function ed:Draw()
        local list = self:Shown()
        self.list:SetItems(list)
        local n = ns.len(list)
        local where = self.search ~= "" and "found" or "in this group"
        self.count:SetText(n == 1 and ("1 " .. noun .. " " .. where) or (n .. " " .. noun .. "s " .. where))
        for _, b in ipairs(self.groupButtons) do
            UI:StyleButton(b, (self.search == "" and b.id == self.group) and "tabOn" or "tab")
        end
    end

    function ed:Refresh()
        self.entries = Entries(for_)
        local groups = Groups(for_)
        self.titles = {}
        local changed = {}
        for _, e in ipairs(self.entries) do
            if e.changed() then changed[e.group] = (changed[e.group] or 0) + 1 end
        end
        for i, g in ipairs(groups) do local g = g
            self.titles[g.id] = g.title
            local b = self.groupButtons[i]
            if not b then
                b = UI:Button(side, "", 190, 26, function(btn)
                    ed.group = btn.id
                    ed.find:SetText(""); ed.search = ""
                    ed.list.offset = 0
                    ed:Draw()
                end, "tab")
                b:SetPoint("TOPLEFT", 8, -10 - (i - 1) * 30)
                b.label:SetJustifyH("LEFT")
                self.groupButtons[i] = b
            end
            b.id = g.id
            b:SetLabel(g.title .. (changed[g.id] and ("  |cff8ae070" .. changed[g.id] .. "|r") or ""))
            b:Show()
        end
        for i = ns.len(groups) + 1, ns.len(self.groupButtons) do self.groupButtons[i]:Hide() end
        self:Draw()
    end

    return ed
end
