-- Collared: packs. Scripts, words, emote texts and scenes as one line of
-- text players can trade (paste it in a whisper, a forum, a Discord):
--   "!Collared1!" .. Net.Escape(Serialize({ v = 1, scripts, words, emotes, scenes }))
-- Importing reads it as a stranger's: only well-formed parts are kept
-- (Bonds.CleanSettings for scripts, each game's CleanNames for words,
-- known emote ids, Scenes.Clean), and nothing changes until Import.
--   scripts -> my default scripts (each by its game; collar ones need a
--              bond) or a bond of mine (added to its scripts and sent)
--   words   -> my words (Options > Words), and on to my slaves
--   emotes  -> my emote texts
--   scenes  -> my scenes (a name already taken gets a number)

local ns = Collared
local UI = ns.UI
local C = UI.C
local Packs = {}
ns.Packs = Packs

Packs.HEAD = "!Collared1!"
Packs.TEXT_MAX = 255
Packs.SCENES_MAX = 20

-- The games whose words travel, and where mine are kept.
local GAMES = { { "weights", "Weights" }, { "spank", "Spank" }, { "rules", "Rules" }, { "orders", "Orders" }, { "mutual", "Mutual" }, { "popups", "Popups" } }
-- The kinds of default scripts, and where mine are kept.
local DEFAULTS = { "weights", "spank", "ambient", "rules" }

---------------------------------------------------------------------------
-- Text
---------------------------------------------------------------------------
function Packs.Encode(pack)
    pack.v = 1
    return Packs.HEAD .. ns.Net.Escape(ns.Serialize(pack))
end

-- The pack in this text, cleaned; or nil and why not.
function Packs.Decode(text)
    text = ns.Trim(string.gsub(tostring(text or ""), "[\r\n]", ""))
    if string.sub(text, 1, string.len(Packs.HEAD)) ~= Packs.HEAD then return nil, "that isn't a Collared pack" end
    local raw = ns.Deserialize(ns.Net.Unescape(string.sub(text, string.len(Packs.HEAD) + 1)))
    if type(raw) ~= "table" then return nil, "the pack is cut short or damaged" end
    return Packs.Clean(raw)
end

local function Text(v)
    if type(v) ~= "string" then return nil end
    v = string.gsub(v, "[|\r\n]", "")
    if v == "" then return nil end
    return string.sub(v, 1, Packs.TEXT_MAX)
end

function Packs.Clean(raw)
    local pack = {}
    if type(raw.scripts) == "table" then
        local c = ns.Bonds.CleanSettings({ scripts = raw.scripts }) or {}
        local list = {}
        for _, sc in ipairs(c.scripts or {}) do
            if ns.Scripts.BY_ID[sc.trigger] and sc.text and sc.text ~= "" then
                sc.text = Text(sc.text)
                if sc.text then table.insert(list, sc) end
            end
        end
        if list[1] then pack.scripts = list end
    end
    if type(raw.words) == "table" then
        local words = {}
        for _, g in ipairs(GAMES) do
            local game = ns[g[2]]
            local w = game and game.CleanNames(raw.words[g[1]])
            if w and next(w) then words[g[1]] = w end
        end
        if next(words) then pack.words = words end
    end
    if type(raw.emotes) == "table" then
        local em = {}
        for id, t in pairs(raw.emotes) do
            if type(id) == "string" and ns.Emotes.BY_ID[id] then em[id] = Text(t) end
        end
        if next(em) then pack.emotes = em end
    end
    if type(raw.scenes) == "table" then
        local sc, n = {}, 0
        for name, s in pairs(raw.scenes) do
            name = ns.Scenes.CleanName(name)
            local clean = name ~= "" and ns.Scenes.Clean(s)
            if clean and n < Packs.SCENES_MAX then sc[name] = clean; n = n + 1 end
        end
        if n > 0 then pack.scenes = sc end
    end
    if not next(pack) then return nil, "it has nothing Collared can use" end
    return pack
end

---------------------------------------------------------------------------
-- What can be shared
---------------------------------------------------------------------------
local function MyDefaultScripts()
    local out = {}
    for _, k in ipairs(DEFAULTS) do
        for _, sc in ipairs(ns.db.options[k] and ns.db.options[k].scripts or {}) do table.insert(out, ns.Copy(sc)) end
    end
    return out
end
local function MyWords()
    local out = {}
    for _, g in ipairs(GAMES) do
        local names = ns.db.options[g[1]] and ns.db.options[g[1]].names
        if names and next(names) then out[g[1]] = ns.Copy(names) end
    end
    return next(out) and out or nil
end
local function MyEmotes()
    local out = {}
    for id, s in pairs(ns.db.options.emotes or {}) do
        if type(s) == "table" and s.text and s.text ~= "" and ns.Emotes.BY_ID[id] then out[id] = s.text end
    end
    return next(out) and out or nil
end
local function MyScenes(only)
    local out = {}
    for _, name in ipairs(ns.Scenes:List()) do
        if not only or only == name then out[name] = ns.Copy(ns.Scenes:Get(name)) end
    end
    return next(out) and out or nil
end

-- { label, make() -> pack } for the export menu.
function Packs:Sources()
    local out = {}
    for _, b in ipairs(ns.Bonds:List("master")) do local b = b
        if b.status == "active" then
            table.insert(out, { label = "Every script on " .. ns.Tokens:Name(b.partner) .. "'s collar", make = function()
                return { scripts = ns.Copy(b.scripts or {}) }
            end })
        end
    end
    table.insert(out, { label = "My default scripts (weights, spanking, ambient, rules)", make = function() return { scripts = MyDefaultScripts() } end })
    table.insert(out, { label = "My words (Options > Words)", make = function() return { words = MyWords() } end })
    table.insert(out, { label = "My emote texts (the ones I changed)", make = function() return { emotes = MyEmotes() } end })
    for _, name in ipairs(ns.Scenes:List()) do local name = name
        table.insert(out, { label = "Scene: " .. name, make = function() return { scenes = MyScenes(name) } end })
    end
    table.insert(out, { label = "Everything of mine (defaults, words, emote texts, scenes)", make = function()
        return { scripts = MyDefaultScripts(), words = MyWords(), emotes = MyEmotes(), scenes = MyScenes() }
    end })
    return out
end

---------------------------------------------------------------------------
-- What's in a pack, and taking it in
---------------------------------------------------------------------------
local function Count(t) local n = 0; for _ in pairs(t or {}) do n = n + 1 end; return n end
local function Plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

function Packs.Summary(pack)
    local parts = {}
    if pack.scripts then
        local by = {}
        for _, sc in ipairs(pack.scripts) do
            local g = ns.BondSettings.GameOf(sc.trigger)
            by[g] = (by[g] or 0) + 1
        end
        local list = {}
        for _, g in ipairs(ns.BondSettings.GAMES) do if by[g] then table.insert(list, by[g] .. " " .. g) end end
        table.insert(parts, Plural(ns.len(pack.scripts), "script", "scripts") .. " (" .. table.concat(list, ", ") .. ")")
    end
    if pack.words then
        local n = 0
        for _, w in pairs(pack.words) do n = n + Count(w) end
        table.insert(parts, Plural(n, "word", "words"))
    end
    if pack.emotes then table.insert(parts, Plural(Count(pack.emotes), "emote text", "emote texts")) end
    if pack.scenes then
        local names = {}
        for name in pairs(pack.scenes) do table.insert(names, "\"" .. name .. "\"") end
        table.sort(names)
        table.insert(parts, (ns.len(names) == 1 and "scene " or "scenes ") .. table.concat(names, ", "))
    end
    return table.concat(parts, "; ")
end

-- Takes the pack in. bond: where its scripts go (nil: my defaults).
-- Returns what was done, as a line.
function Packs:Import(pack, bond)
    local done = {}
    local o = ns.db.options
    if pack.scripts then
        if bond then
            local list = ns.Copy(bond.scripts or {})
            local n = 0
            for _, sc in ipairs(pack.scripts) do
                if ns.len(list) >= ns.Bonds.SCRIPT_MAX then break end
                table.insert(list, ns.Copy(sc)); n = n + 1
            end
            ns.Bonds:Update(bond, { scripts = list }, "Your collar's scripts were changed.", nil)
            table.insert(done, Plural(n, "script", "scripts") .. " added to " .. ns.Tokens:Name(bond.partner) .. "'s collar")
        else
            local n, skipped = 0, 0
            for _, sc in ipairs(pack.scripts) do
                local g = ns.BondSettings.GameOf(sc.trigger)
                local key = (g == "spank" and "spank") or g
                if o[key] and o[key].scripts then
                    table.insert(o[key].scripts, ns.Copy(sc)); n = n + 1
                else
                    skipped = skipped + 1
                end
            end
            table.insert(done, Plural(n, "script", "scripts") .. " added to your defaults" ..
                (skipped > 0 and (" (" .. Plural(skipped, "collar script", "collar scripts") .. " skipped, because those can only be added to a collar)") or ""))
        end
    end
    if pack.words then
        local n = 0
        for _, g in ipairs(GAMES) do
            local w = pack.words[g[1]]
            local game = ns[g[2]]
            if w and game and o[g[1]] then
                o[g[1]].names = o[g[1]].names or {}
                for k, v in pairs(w) do o[g[1]].names[k] = v; n = n + 1 end
                game:NamesChanged()
            end
        end
        table.insert(done, Plural(n, "word", "words"))
    end
    if pack.emotes then
        o.emotes = o.emotes or {}
        for id, t in pairs(pack.emotes) do
            o.emotes[id] = o.emotes[id] or {}
            o.emotes[id].text = t
        end
        ns.Emotes:SettingsChanged()
        table.insert(done, Plural(Count(pack.emotes), "emote text", "emote texts"))
    end
    if pack.scenes then
        local names = {}
        for name, sc in pairs(pack.scenes) do
            local free = ns.Scenes:Free(name)
            ns.global.scenes = ns.global.scenes or {}
            ns.global.scenes[free] = ns.Copy(sc)
            table.insert(names, "\"" .. free .. "\"")
        end
        table.sort(names)
        table.insert(done, (ns.len(names) == 1 and "scene " or "scenes ") .. table.concat(names, ", "))
    end
    if ns.Options and ns.Options.Refresh then ns.Options:Refresh() end
    return "Imported " .. table.concat(done, "; ") .. "."
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local f

local function Build()
    f = UI:Window("CollaredPacks", 640, 420, "Collared Packs")
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)

    local ex = UI:Section(f, "Share")
    ex:SetPoint("TOPLEFT", 12, -48); ex:SetPoint("RIGHT", f, "RIGHT", -12, 0); ex:SetHeight(64)
    f.source = UI:Button(ex, "", 440, 24, function(self)
        local items = {}
        for _, s in ipairs(Packs:Sources()) do local s = s
            table.insert(items, { label = s.label, fn = function() f.pick = s; Packs:Refresh() end })
        end
        UI:Menu(self, items)
    end, "chip")
    f.source:SetPoint("TOPLEFT", 10, -28)
    f.make = UI:Button(ex, "Create pack", 140, 24, function()
        if not f.pick then return end
        local pack = f.pick.make()
        local ok = Packs.Clean(pack)
        if not ok then f.result:SetText("|cfff2a898There's nothing to share there yet.|r") return end
        f.text:SetText(Packs.Encode(pack))
        f.text:SetFocus(); f.text:HighlightText()
        f.result:SetText("This pack has " .. Packs.Summary(ok) .. ". Press Ctrl+C to copy it, then paste it anywhere.")
        f.pack = nil
        Packs:Refresh()
    end, "good")
    f.make:SetPoint("LEFT", f.source, "RIGHT", 8, 0)

    UI:Label(f, "Pack text (copy it to share, or paste one to import)", 10):SetPoint("TOPLEFT", 14, -126)
    f.text = UI:Edit(f, 616, 26)
    f.text:SetPoint("TOPLEFT", 12, -140)
    f.text:SetMaxLetters(200000)
    f.text.hint = UI:Label(f.text, "Paste a pack here (Ctrl+V)...", 11)
    f.text.hint:SetPoint("LEFT", 8, 0)
    f.text:HookScript("OnTextChanged", function(self, user)
        f.text.hint:SetShown(self:GetText() == "")
        if user then f.pack = nil; Packs:Read(true) end
    end)

    f.result = UI:Text(f, 12, C.text)
    f.result:SetPoint("TOPLEFT", 14, -178); f.result:SetWidth(610); f.result:SetJustifyH("LEFT")

    local im = UI:Section(f, "Import")
    im:SetPoint("BOTTOMLEFT", 12, 12); im:SetPoint("RIGHT", f, "RIGHT", -12, 0); im:SetHeight(110)
    UI:Label(im, "Add scripts to", 11):SetPoint("TOPLEFT", 10, -32)
    f.target = UI:Button(im, "", 330, 24, function(self)
        local items = { { label = "My default scripts", fn = function() f.bondID = nil; Packs:Refresh() end } }
        for _, b in ipairs(ns.Bonds:List("master")) do local b = b
            if b.status == "active" then
                table.insert(items, { label = ns.Tokens:Name(b.partner) .. "'s collar", fn = function() f.bondID = b.id; Packs:Refresh() end })
            end
        end
        UI:Menu(self, items)
    end, "chip")
    f.target:SetPoint("TOPLEFT", 120, -28)
    f.target.tip = "Scripts added to a collar are sent to that slave right away. Collar scripts can't be added to your defaults."
    UI:Label(im, "Words, emote texts and scenes go into your own settings. New words replace yours for all your slaves.", 10):SetPoint("TOPLEFT", 10, -62)
    f.import = UI:Button(im, "Import", 110, 26, function()
        if not f.pack then Packs:Read() end
        if not f.pack then return end
        local bond = f.bondID and ns.Bonds:Get(f.bondID) or nil
        local pack = f.pack
        ns:Confirm("Import " .. Packs.Summary(pack) .. "?", function()
            f.result:SetText("|cff9fd98a" .. Packs:Import(pack, bond) .. "|r")
            f.pack = nil
            Packs:Refresh()
        end)
    end, "good")
    f.import:SetPoint("TOPRIGHT", -10, -26)
    f.Refresh = function() Packs:Refresh() end
end

-- Reads the box: what's in it (quiet: say nothing for a box that's empty
-- or isn't a pack yet).
function Packs:Read(quiet)
    local text = f.text:GetText()
    if text == "" then if not quiet then f.result:SetText("") end; self:Refresh(); return end
    local pack, why = Packs.Decode(text)
    f.pack = pack
    if pack then
        f.result:SetText("This pack has " .. Packs.Summary(pack) .. ".")
    elseif not quiet or string.sub(text, 1, string.len(Packs.HEAD)) == Packs.HEAD then
        f.result:SetText("|cfff2a898This pack can't be read: " .. tostring(why) .. ".|r")
    end
    self:Refresh()
end

function Packs:Refresh()
    if not f or not f:IsShown() then return end
    f.source:SetLabel((f.pick and f.pick.label or "What to share...") .. " " .. UI.ICON.down)
    if f.pick then f.make:Enable() else f.make:Disable() end
    local b = f.bondID and ns.Bonds:Get(f.bondID)
    if f.bondID and not b then f.bondID = nil end
    f.target:SetLabel((b and (ns.Tokens:Name(b.partner) .. "'s collar") or "My default scripts") .. " " .. UI.ICON.down)
    if f.pack then f.import:Enable() else f.import:Disable() end
end

function Packs:Toggle()
    if not f then Build() end
    if f:IsShown() then f:Hide() else f:Show(); self:Refresh() end
end
