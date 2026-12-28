-- Collared: the token reference (Options > Tokens). Lists every {token}
-- that emote text, collar scripts, weight scripts and weight words can use,
-- what each one is for, and what it gives right now for one of your bonds
-- (names, titles, pronouns, the master's weight and spanking words, and
-- what's held or stinging now).
-- Tokens filled in by the event itself ({command}, {emote}, {gear},
-- {other}) show an example.

local ns = Collared
local UI = ns.UI
local C = UI.C
local TW = {}
ns.TokensWindow = TW

local f
local bondID          -- the bond whose values are shown (nil: no bond, your own defaults)
local chosen = false  -- has the player picked "no bond" on purpose?

local FORM_HELP = {
    he = "he / she / they", him = "him / her / them", his = "his / her / their",
    hers = "his / hers / theirs", himself = "himself / herself / themself",
    is = "is / are", has = "has / have",
    s = "a verb's \"s\": land{slaves} gives \"lands\" or \"land\"",
}

-- Every row: a header ({ header = text }) or a token ({ tok, help, sample }).
local function Rows()
    local out = {}
    local function H(text) table.insert(out, { header = text }) end
    local function T(tok, help, sample) table.insert(out, { tok = tok, help = help, sample = sample }) end

    H("Names (roleplay names where TRP3 / TurtleRP knows them)")
    T("master", "The master's name")
    T("slave", "The slave's name")
    T("other", "Whoever the event is about: the player who emoted at the slave. In /ce, your target", "another player")

    H("Titles and the collar")
    T("mastertitle", "The master's title in this bond")
    T("slavetitle", "The slave's title in this bond")
    T("tag", "The words on the collar's tag")

    H("Filled in by the event (an example is shown)")
    T("command", "The command given (Command and Obeys emotes)", "Kneel")
    T("emote", "The emote someone aimed at the slave (\"Someone emotes at them\" scripts)", "hug")
    T("gear", "What Strip takes off or Dress puts on: one piece's word, or \"gear\" for several", "gloves")
    T("buff", "The buff the slave is told to give up, or your word for all of them", "Arcane Intellect")

    for _, who in ipairs({ "master", "slave" }) do
        H((who == "master" and "The master's" or "The slave's") .. " pronouns")
        for _, form in ipairs(ns.Tokens.FORMS) do
            T(who .. form, FORM_HELP[form] or form)
        end
    end

    if ns.Weights then
        local W = ns.Weights
        H("Weights: what's held right now")
        T("weightsize", "The size held, in a phrase (\"a heavy weight\"); \"a weight\" when nothing is held")
        T("weightname", "The size held, by name (\"Large\")")
        T("tier", "How tired they are, as the tier word, lowercase")
        T("place", "Where it's held, in a phrase (\"between her teeth\"); the master's words for the place")
        T("placename", "Where it's held, by name (\"Teeth\")")
        H("Weights: the master's words (Options > Words)")
        for _, row in ipairs(W.NAME_ROWS) do
            for j = 2, 6 do
                local key = row[j]
                if key then
                    T(string.lower(key), ns.Trim(row[1]) .. " - Collared's own: \"" .. tostring(W.NAMES[key]) .. "\"")
                end
            end
        end
    end
    if ns.Spank and ns.Spank.NAMES then
        local S = ns.Spank
        H("Spanking: right now")
        T("power", "The spank's power, lowercase (\"light\"); the last one when none is landing")
        T("stingword", "How much it stings now, as the sting word, lowercase")
        H("Spanking: the master's words (Options > Words)")
        for _, row in ipairs(S.NAME_ROWS) do
            for j = 2, 6 do
                local key = row[j]
                if key then
                    T(key, ns.Trim(row[1]) .. " - Collared's own: \"" .. tostring(S.NAMES[key]) .. "\"")
                end
            end
        end
    end
    if ns.Rules then
        local R = ns.Rules
        H("Rules: right now")
        T("favorword", "The slave's favor level, lowercase (\"in good standing\")")
        T("favorlevel", "The slave's favor level, as written (\"In good standing\")")
        T("ruleword", "The forbidden word that was said, or the honorific that was missing (\"breaks a rule\" scripts and emotes)", "no")
        H("Rules: the master's words (Options > Words)")
        for _, row in ipairs(R.NAME_ROWS) do
            for j = 2, 6 do
                local key = row[j]
                if key then
                    T(key, ns.Trim(row[1]) .. " - Collared's own: \"" .. tostring(R.NAMES[key]) .. "\"")
                end
            end
        end
    end
    if ns.Orders then
        local R = ns.Orders
        H("Walking, running and buffs: right now")
        T("pace", "The pace the slave was ordered to keep, as an order in lowercase (\"walk\")")
        T("paceword", "The same pace as a description (\"walking\"). In the message about a broken order, it is what they do instead")
        T("pacekey", "The key the slave presses to switch between walking and running")
        H("Walking, running and buffs: the master's words (Options > Words)")
        for _, row in ipairs(R.NAME_ROWS) do
            for j = 2, 6 do
                local key = row[j]
                if key then
                    T(key, ns.Trim(row[1]) .. " - The default is \"" .. tostring(R.NAMES[key]) .. "\"")
                end
            end
        end
    end
    return out
end

-- The token context for the chosen bond, or for no bond.
local function Context()
    local bond = bondID and ns.Bonds:Get(bondID)
    return ns.Tokens:Context(bond), bond
end

-- What "{tok}" turns into, as it would show in chat.
local function Value(item, ctx, bond)
    if not bond and (item.tok == "slave") then return "|cff8a8070(the slave's name)|r" end
    local c = ctx
    if item.sample then
        c = {}
        for k, v in pairs(ctx) do c[k] = v end
        c[item.tok] = item.sample
    end
    local raw = ns.Tokens:Render("{" .. item.tok .. "}", c)
    if raw == "{" .. item.tok .. "}" then return "|cff8a8070(left as written)|r" end
    if raw == "" then return "|cff8a8070(empty)|r" end
    local shown = ns.Tokens:Names((string.gsub(raw, "|", "||")))
    if item.sample then return "|cff8a8070e.g.|r " .. shown end
    return shown
end

-- Where a token is written right now: the emotes, my words and default
-- scripts, and the shown bond's scripts. Looked up when a row is hovered.
local USED_MAX = 8
local function UsedIn(tok, bond)
    local out, want = {}, "{" .. tok .. "}"
    local function Look(label, text)
        if type(text) == "string" and string.find(string.lower(text), want, 1, true) then table.insert(out, label) end
    end
    local function LookScripts(label, list)
        for _, sc in ipairs(list or {}) do
            local t = ns.Scripts.BY_ID[sc.trigger]
            Look(label .. ": " .. (t and t.label or tostring(sc.trigger)), sc.text)
        end
    end
    for _, e in ipairs(ns.Emotes.EVENTS) do Look("Emote: " .. e.label, (ns.Emotes:Setting(e.id))) end
    for _, g in ipairs({ ns.Weights, ns.Spank, ns.Rules, ns.Orders }) do
        local mine = g:MyNames() or {}
        for _, row in ipairs(g.NAME_ROWS) do
            for j = 2, 6 do
                local key = row[j]
                if key then
                    local v = mine[key]
                    Look("Word: {" .. string.lower(key) .. "}", v and v ~= "" and v or g.NAMES[key])
                end
            end
        end
    end
    local o = ns.db.options
    for _, k in ipairs({ "weights", "spank", "rules", "ambient" }) do
        LookScripts("Default " .. k .. " script", o[k] and o[k].scripts)
    end
    if bond then LookScripts("Script on " .. ns.Tokens:Name(bond.partner), bond.scripts) end
    return out
end

-- The bonds to pick from, oldest first.
local function Bonds()
    local out = {}
    for _, b in ipairs(ns.Bonds:List()) do
        if b.status == "active" then table.insert(out, b) end
    end
    return out
end

local function BondLabel(b)
    if not b then return "No bond (your own defaults)" end
    return ns.Tokens:Name(b.partner) .. " (" .. ns.Bonds:TitleLine(b) .. ")"
end

local function Build()
    f = UI:Window("CollaredTokens", 760, 640, "Collared Tokens")
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 120, 0)

    UI:Label(f, "Values for", 11):SetPoint("TOPLEFT", 14, -54)
    f.pick = UI:Button(f, "", 320, 22, function(self)
        local items = {}
        for _, b in ipairs(Bonds()) do local b = b
            table.insert(items, { label = BondLabel(b), fn = function() bondID = b.id; chosen = true; TW:Refresh() end })
        end
        table.insert(items, { label = BondLabel(nil), fn = function() bondID = nil; chosen = true; TW:Refresh() end })
        UI:Menu(self, items)
    end, "chip")
    f.pick:SetPoint("TOPLEFT", 80, -50)
    f.pick.tip = "Whose names, titles, pronouns and weight words to show."

    local intro = UI:Label(f, "Write a token in braces in any emote text, script (collar, weights, spanking, ambient, rules), word, rule or /ce: " ..
        "\"tugs on {slave}'s leash.\" Case doesn't matter ({Slave} is {slave}); a sentence that starts with one is capitalized; " ..
        "an unknown token stays as written. Hover a row to read it whole and see where it's used.", 10)
    intro:SetPoint("TOPLEFT", 14, -80)
    intro:SetWidth(730)

    local head = UI:Frame(f, nil, 20, C.bar, C.panelBorder)
    head:SetPoint("TOPLEFT", 12, -114); head:SetPoint("TOPRIGHT", -12, -114)
    local function Head(text, x)
        local t = UI:Text(head, 10, C.gold)
        t:SetPoint("LEFT", x, 0)
        t:SetText(string.upper(text))
        t:SetWordWrap(false)
    end
    Head("Token", 8); Head("Gives now", 190); Head("What it is", 430)

    f.list = UI:List(f, 22, function(list)
        local r = ns.CreateFrame("Frame", nil, list)
        r:SetHeight(22)
        r:EnableMouse(true)
        r.header = UI:Text(r, 11, C.gold)
        r.header:SetPoint("LEFT", 8, -2)
        r.header:SetWordWrap(false)
        r.tok = UI:Text(r, 12, { 1, 0.6, 0.38 })
        r.tok:SetPoint("LEFT", 8, 0); r.tok:SetWidth(176); r.tok:SetWordWrap(false)
        r.value = UI:Text(r, 12, C.text)
        r.value:SetPoint("LEFT", 190, 0); r.value:SetWidth(234); r.value:SetWordWrap(false)
        r.help = UI:Text(r, 10, C.muted)
        r.help:SetPoint("LEFT", 430, 0); r.help:SetPoint("RIGHT", -4, 0); r.help:SetWordWrap(false)
        r:SetScript("OnEnter", function(self)
            local it = self.item
            if not it or it.header then return end
            GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
            GameTooltip:SetText("{" .. it.tok .. "}", 1, 0.6, 0.38)
            GameTooltip:AddLine(it.value or "", 1, 1, 1, true)
            GameTooltip:AddLine(it.help or "", 0.66, 0.62, 0.55, true)
            local used = UsedIn(it.tok, bondID and ns.Bonds:Get(bondID))
            for i = 1, math.min(USED_MAX, ns.len(used)) do GameTooltip:AddLine(used[i], 0.66, 0.85, 0.60) end
            if ns.len(used) > USED_MAX then GameTooltip:AddLine("and " .. (ns.len(used) - USED_MAX) .. " more", 0.66, 0.85, 0.60) end
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return r
    end, function(r, it)
        r.item = it
        if it.header then
            r.header:SetText(string.upper(it.header)); r.header:Show()
            r.tok:Hide(); r.value:Hide(); r.help:Hide()
        else
            r.header:Hide()
            r.tok:SetText("{" .. it.tok .. "}"); r.tok:Show()
            r.value:SetText(it.value or ""); r.value:Show()
            r.help:SetText(it.help or ""); r.help:Show()
        end
    end, { bar = true })
    f.list:SetPoint("TOPLEFT", 12, -138)
    f.list:SetPoint("BOTTOMRIGHT", -12, 14)

    f.Refresh = function() TW:Refresh() end
end

function TW:Refresh()
    if not f or not f:IsShown() or not ns.db then return end
    -- a bond that's gone (or none picked yet): the first one there is
    if bondID and not ns.Bonds:Get(bondID) then bondID = nil; chosen = false end
    if not bondID and not chosen then
        local first = Bonds()[1]
        bondID = first and first.id or nil
    end
    local ctx, bond = Context()
    f.pick:SetLabel(BondLabel(bond) .. " " .. UI.ICON.down)
    local rows = Rows()
    for _, it in ipairs(rows) do
        if not it.header then
            local ok, v = pcall(Value, it, ctx, bond)
            it.value = ok and v or "|cfff2a898(couldn't fill it in)|r"
        end
    end
    f.list:SetItems(rows)
end

function TW:Toggle()
    if not f then Build() end
    if f:IsShown() then f:Hide() else f:Show() end
end

ns:Listen("TIRED_CHANGED", function() TW:Refresh() end)
ns:Listen("BOND_CHANGED", function() TW:Refresh() end)
ns:Listen("STING_CHANGED", function() TW:Refresh() end)
ns:Listen("FAVOR_CHANGED", function() TW:Refresh() end)
