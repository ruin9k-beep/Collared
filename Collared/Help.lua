-- Collared: the token help window (Options -> "Token help").
--
-- Lists every emote token Collared understands, what it stands for, what it
-- is worth right now, and which saved strings currently use it. The usage
-- list is built live from the options and the bonds every time the window
-- opens, so it always reflects the current texts.

local ns = Collared
local UI = ns.UI
local Help = {}
ns.Help = Help

local GOLD, GRAY, GREEN = "|cffe8c66a", "|cff8a8070", "|cffa8d89a"

local FORM_DESC = {
    he      = "the subject (\"he sits\")",
    him     = "the object (\"... reaches for him\")",
    his     = "the possessive (\"his collar\")",
    hers    = "the possessive pronoun (\"it is hers\")",
    himself = "the reflexive (\"by himself\")",
    is      = "the verb (\"is\" / \"are\")",
    has     = "the verb (\"has\" / \"have\")",
    s       = "the third-person s of a verb (\"lands\")",
}

local STATIC_DESC = {
    master     = "the master's name (a roleplay name where one is known)",
    slave      = "the slave's name (a roleplay name where one is known)",
    other      = "the third person named in the emote",
    mastertitle = "this bond's title for the master",
    slavetitle = "this bond's title for the slave",
    tag        = "the bond's tag, if it has one",
    command    = "the command the actor aimed at the slave",
    emote      = "the emote the actor aimed at the slave",
    gear       = "what Strip took off or Dress put on (\"gear\" for several)",
    object     = "the thing held (Options -> Weights -> Weight words; the master's win)",
    tired      = "what the meter is called (Weight words)",
    hold       = "the hold verb (Weight words)",
    setdown    = "the set-down verb (Weight words)",
    drop       = "the drop verb (Weight words)",
    rest       = "the meter's lightest word (Weight words)",
    steady     = "the meter's steady word (Weight words)",
    strain     = "the meter's straining word (Weight words)",
    fail       = "the meter's failing word (Weight words)",
    spent      = "the meter's spent word (Weight words)",
}

-- The catalog, grouped for reading. Pronoun forms follow ns.Tokens.FORMS so
-- this never drifts from what the renderer actually knows.
local GROUPS
local KNOWN = {}
do
    local function forms(who)
        local t = {}
        for _, f in ipairs(ns.Tokens.FORMS) do
            local tok = who .. f
            t[#t + 1] = tok
            KNOWN[tok] = true
        end
        return t
    end
    GROUPS = {
        { "Names and titles", { "master", "slave", "other", "mastertitle", "slavetitle" } },
        { "The master's pronouns", forms("master") },
        { "The slave's pronouns", forms("slave") },
        { "Filled in when the emote fires", { "tag", "command", "emote", "gear" } },
        { "Weight words (master's win on a bond)",
            { "object", "tired", "hold", "setdown", "drop",
              "rest", "steady", "strain", "fail", "spent" } },
    }
    for _, g in ipairs(GROUPS) do
        for _, tok in ipairs(g[2]) do KNOWN[tok] = true end
    end
end

local function Desc(tok)
    if STATIC_DESC[tok] then return STATIC_DESC[tok] end
    local who, form = string.match(tok, "^(master)([%a]+)$")
    if not who then who, form = string.match(tok, "^(slave)([%a]+)$") end
    if who then
        return "the " .. who .. "'s " .. (FORM_DESC[form] or form)
    end
    return ""
end

-- What the token is worth right now, or nil when it only has a value while
-- an emote is firing.
function Help:Now(tok)
    if tok == "mastertitle" then
        return ns.db and ns.db.titles and ns.db.titles.master
    end
    if tok == "slavetitle" then
        return ns.db and ns.db.titles and ns.db.titles.slave
    end
    local who, form = string.match(tok, "^(master)([%a]+)$")
    if not who then who, form = string.match(tok, "^(slave)([%a]+)$") end
    if who and ns.Tokens.MyPronouns then
        local p = ns.Tokens:MyPronouns()
        local v = p and p[form]
        if type(v) == "string" and v ~= "" then return v .. " (yours now)" end
        if form == "s" then return "(none - the verb stays plain)" end
        return "(blank)"
    end
    return nil
end

---------------------------------------------------------------------------
-- Which strings use which tokens (built fresh on every Open)
---------------------------------------------------------------------------
local usage = {} -- tok -> { { label = ..., text = ... }, ... }

local function LabelFor(path)
    local p1, p2, p3, p4 = path[1], path[2], path[3], path[4]
    if p1 == "options" and p2 == "emotes" and p4 == "text" then
        local def = ns.Emotes and ns.Emotes.BY_ID and ns.Emotes.BY_ID[p3]
        return "Emote text: " .. (def and def.label or tostring(p3))
    elseif p1 == "options" and p2 == "weights" and p3 == "terms" then
        return "Weight word: " .. tostring(path[4] or p4)
    elseif p1 == "titles" then
        return "Title: " .. tostring(p2)
    elseif p1 == "bonds" then
        local b = ns.db and ns.db.bonds and ns.db.bonds[p2]
        local tail = {}
        for i = 3, #path do tail[#tail + 1] = tostring(path[i]) end
        return "Bond (" .. ((b and b.partner) or tostring(p2)) .. "): " .. table.concat(tail, ".")
    end
    return table.concat(path, ".")
end

local function AddUsage(path, str)
    local seenTok = {}
    for tok in string.gmatch(str or "", "{(%w+)}") do
        tok = string.lower(tok)
        if KNOWN[tok] and not seenTok[tok] then
            seenTok[tok] = true
            usage[tok] = usage[tok] or {}
            table.insert(usage[tok], { label = LabelFor(path), text = str })
        end
    end
end

local function Walk(t, path)
    if type(t) ~= "table" then return end
    for k, v in pairs(t) do
        if type(v) == "string" then
            AddUsage(path, v)
        elseif type(v) == "table" then
            local np = {}
            for i = 1, #path do np[i] = path[i] end
            np[#path + 1] = k
            Walk(v, np)
        end
    end
end

local function Cut(s, n)
    if #s > n then return string.sub(s, 1, n) .. "..." end
    return s
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local f
local Rescan  -- forward: defined after Build, called by the Refresh button

local function BuildRows()
    local rows = {}
    for _, g in ipairs(GROUPS) do
        table.insert(rows, { head = g[1] })
        for _, tok in ipairs(g[2]) do
            table.insert(rows, { tok = tok, now = Help:Now(tok) })
            local us = usage[tok]
            if us and #us > 0 then
                for _, u in ipairs(us) do
                    table.insert(rows, { use = u.label .. ": " .. Cut(u.text, 150) })
                end
            else
                table.insert(rows, { none = "not used in any saved string" })
            end
        end
    end
    return rows
end

local function Build()
    f = UI:Window("CollaredHelp", 780, 620, "Emote tokens")

    local intro = UI:Label(f, "Tokens stand for names, titles, pronouns and situations inside any emote text, script or command. They are written in braces, are not case-sensitive, and a token that starts a sentence is capitalized. Unknown tokens are left as written. Names show as each viewer's own roleplay name where they have one.", 11)
    intro:SetPoint("TOPLEFT", 14, -12)
    intro:SetWidth(752)
    if intro.SetWordWrap then intro:SetWordWrap(true) end

    local sec = UI:Section(f, "Every token, what it means, and which strings use it now")
    sec:SetPoint("TOPLEFT", 8, -96)
    sec:SetSize(764, 22)

    f.list = UI:List(f, 24, function(list)
        local r = ns.CreateFrame("Frame", nil, list)
        r:SetHeight(24)
        r.label = UI:Text(r, 11, { 0.72, 0.68, 0.60 })
        r.label:SetPoint("TOPLEFT", 14, 0)
        r.label:SetPoint("TOPRIGHT", -10, 0)
        r.label:SetWordWrap(false)
        return r
    end, function(r, item)
        if item.head then
            r.label:SetText(GOLD .. "-- " .. item.head .. " --|r")
        elseif item.tok then
            local s = GOLD .. "{" .. item.tok .. "}|r  -  " .. Desc(item.tok)
            if item.now then
                s = s .. "   " .. GRAY .. "now: " .. item.now .. "|r"
            end
            r.label:SetText(s)
        elseif item.use then
            r.label:SetText("        in  " .. GREEN .. Cut(item.use, 160) .. "|r")
        elseif item.none then
            r.label:SetText("        " .. GRAY .. item.none .. "|r")
        end
    end)
    f.list:SetPoint("TOPLEFT", 8, -148)
    f.list:SetSize(764, 454)

    f.refresh = UI:Button(f, "Refresh", 84, 20, function() Rescan() end)
    f.refresh:SetPoint("TOPRIGHT", -10, -121)
    f.refresh.tip = "Recheck every saved string for token use"
end

Rescan = function()
    usage = {}
    Walk(ns.db and ns.db.options, { "options" })
    Walk(ns.db and ns.db.titles, { "titles" })
    Walk(ns.db and ns.db.bonds, { "bonds" })
    local rows = BuildRows()
    f.list:Hide()      -- force the scroll child rows to re-render fresh
    f.list:SetItems(rows)
    f.list:Show()
end

function Help:Open()
    if not f then Build() end
    Rescan()
    f:Show()
end
