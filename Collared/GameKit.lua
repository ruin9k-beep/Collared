-- Collared: what the spanking and weights games share. Each game has a
-- master's set of words (sent with the bond), scripts of its own kind in
-- the bond's script list, and a few helpers built on those.
--   GameKit.Mixin(game, {
--       opt = "spank",          -- options key (ns.db.options.spank: names, scripts, cfg)
--       field = "spnames",      -- the bond's field for the master's words
--       inner = { "sting" },    -- words other words can use as {word}, in order
--       prefix = "SP_",         -- its script triggers start with this
--       word = "spank",         -- its name word, for "Your spank scripts were changed."
--   })
-- gives the game: Cap, MyNames, Names(bond), CleanNames(t), Say(bond, key,
-- extra), IsScript(sc), SendScripts(). The game keeps NAMES and NAME_MAX.

local ns = Collared
local GK = {}
ns.GameKit = GK

function GK.Cap(s)
    s = tostring(s or "")
    return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
end

function GK.Mixin(game, o)
    game.Cap = GK.Cap
    local inner = {}
    for _, w in ipairs(o.inner or {}) do inner[w] = true end

    -- My own words (as a master), from Options.
    function game:MyNames()
        local opt = ns.db and ns.db.options and ns.db.options[o.opt]
        return opt and opt.names or nil
    end

    -- The words a bond uses: the master's (sent with the bond's settings),
    -- or mine when I'm the master of an older bond that has none yet. Blank
    -- ones fall back to Collared's own. One proxy per source table: it reads
    -- the table live, so edits show at once.
    local cache = setmetatable({}, { __mode = "k" })
    local NONE = {}
    function game:Names(bond)
        local src
        if bond then src = bond[o.field] or (bond.role == "master" and self:MyNames()) or nil
        else src = self:MyNames() end
        local cached = cache[src or NONE]
        if cached then return cached end
        local function Raw(k)
            local v = src and src[k]
            if type(v) == "string" and v ~= "" then return v end
            return game.NAMES[k]
        end
        local proxy = setmetatable({}, { __index = function(_, k)
            local v = Raw(k)
            if type(v) ~= "string" or inner[k] or not string.find(v, "{", 1, true) then return v end
            -- a word can use the game's own nouns ("a heavy {weight}", "The {sting} has faded")
            for _, w in ipairs(o.inner or {}) do
                v = string.gsub(v, "{" .. w .. "}", (string.gsub(Raw(w), "%%", "%%%%")))
            end
            return v
        end })
        cache[src or NONE] = proxy
        return proxy
    end

    -- Only well-formed words from a partner (Bonds.CleanSettings).
    function game.CleanNames(t)
        if type(t) ~= "table" then return nil end
        local out = {}
        for k in pairs(game.NAMES) do
            local v = t[k]
            if type(v) == "string" and v ~= "" then
                v = string.gsub(v, "[|\r\n]", "")
                out[k] = string.sub(v, 1, game.NAME_MAX)
            end
        end
        return out
    end

    -- One of the longer texts (or any text with tokens), filled in for a
    -- bond, with names shown (not @[markers]).
    function game:Say(bond, key, extra)
        local text = self:Names(bond)[key] or key
        local ctx = bond and ns.Tokens:Context(bond, extra) or (extra or {})
        if not bond then self:Tokens(nil, ctx) end
        return GK.Cap(ns.Tokens:Names(ns.Tokens:Render(text, ctx)))
    end

    function game:IsScript(sc)
        return type(sc) == "table" and type(sc.trigger) == "string" and string.sub(sc.trigger, 1, string.len(o.prefix)) == o.prefix
    end

    -- My default scripts of this game (Options) replace this game's scripts
    -- on every slave of mine; their other scripts stay.
    function game:SendScripts()
        return GK.SendScripts(function(sc) return game:IsScript(sc) end, ns.db.options[o.opt].scripts, nil,
            function(b) return game:Names(b)[o.word] end)
    end
end

-- These scripts (my defaults of one kind) in place of that kind's scripts
-- (isScript) on every slave of mine. word: what the slave's note calls
-- them ("Your ambient scripts were changed."), or wordFor(bond). Returns
-- how many bonds got them.
function GK.SendScripts(isScript, scripts, word, wordFor)
    local n = 0
    for _, b in pairs(ns.db.bonds) do
        if b.role == "master" and b.status == "active" then
            local list = {}
            for _, sc in ipairs(b.scripts or {}) do if not isScript(sc) then table.insert(list, ns.Copy(sc)) end end
            for _, sc in ipairs(scripts or {}) do table.insert(list, ns.Copy(sc)) end
            ns.Bonds:Update(b, { scripts = list }, "Your " .. (wordFor and wordFor(b) or word or "") .. " scripts were changed.")
            n = n + 1
        end
    end
    return n
end
