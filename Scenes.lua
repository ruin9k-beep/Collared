-- Collared: scenes. A scene is a named bundle of a bond's settings (the
-- gag's channels and style, the leash, every script, the master's own
-- commands, ambient flavor, the rules and the bond's own emotes) a master saves from Bond
-- settings and loads onto any bond, to change the tone quickly. Scenes are
-- kept for the whole account (ns.global.scenes), and can be shared as
-- text (Packs).
-- Loading fills Bond settings; nothing changes for the slave until Save.
-- Whether the gag and leash are on stays as it is.

local ns = Collared
local Scenes = {}
ns.Scenes = Scenes

Scenes.FIELDS = { "gag", "leash", "scripts", "commands", "ambient", "rules", "ownEmotes" }
Scenes.NAME_MAX = 40

local function Store()
    ns.global.scenes = ns.global.scenes or {}
    return ns.global.scenes
end

function Scenes.CleanName(name)
    name = ns.Trim(string.gsub(tostring(name or ""), "[|\r\n]", ""))
    return string.sub(name, 1, Scenes.NAME_MAX)
end

-- Only well-formed fields (a scene from a pack is a stranger's), as
-- Bonds.CleanSettings keeps them; the gag and leash never say "on".
function Scenes.Clean(t)
    if type(t) ~= "table" then return nil end
    local c = ns.Bonds.CleanSettings(t) or {}
    local out = {}
    for _, k in ipairs(Scenes.FIELDS) do out[k] = c[k] end
    out.ownEmotes = ns.Emotes.Clean(t.ownEmotes)
    if out.gag then out.gag.on = nil end
    if out.leash then out.leash.on = nil end
    if out.rules then out.rules.on = t.rules and t.rules.on and true or false end
    return out
end

-- The names, in order.
function Scenes:List()
    local out = {}
    for name in pairs(Store()) do table.insert(out, name) end
    table.sort(out, function(a, b) return string.lower(a) < string.lower(b) end)
    return out
end

function Scenes:Get(name) return Store()[name or ""] end

-- Saves these settings (a bond's, or Bond settings' copy) as a scene.
function Scenes:Save(name, settings)
    name = self.CleanName(name)
    if name == "" then return false, "give the scene a name" end
    local sc = self.Clean(settings)
    if not sc then return false, "nothing to save" end
    Store()[name] = sc
    return true, name
end

-- A name not taken yet ("Strict", "Strict (2)"...).
function Scenes:Free(name)
    name = self.CleanName(name)
    if name == "" then name = "Scene" end
    if not Store()[name] then return name end
    local i = 2
    while Store()[name .. " (" .. i .. ")"] do i = i + 1 end
    return name .. " (" .. i .. ")"
end

function Scenes:Delete(name) Store()[name or ""] = nil end

-- Copies the scene into these settings (Bond settings' copy). The gag
-- and the leash stay on or off as they are.
function Scenes:Apply(name, work)
    local sc = self:Get(name)
    if not sc then return false end
    for _, k in ipairs(self.FIELDS) do
        if sc[k] ~= nil then
            local v = ns.Copy(sc[k])
            if (k == "gag" or k == "leash") and type(v) == "table" then
                v.on = work[k] and work[k].on or false
            end
            work[k] = v
        end
    end
    return true
end
