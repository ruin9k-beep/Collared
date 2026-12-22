-- Collared: ambient flavor. Now and then, while nothing much is happening,
-- the slave's Collared posts one of the master's ambient scripts that fits
-- how the slave is right now: leashed, gagged, bared, holding a weight,
-- tired, stinging, near or far from their master, at a favor level, or any
-- time at all. The master sets, per bond (Bond settings > Ambient), whether
-- it runs and how often (a random wait between min and max minutes), and
-- writes the scripts; Options > Scripts > Ambient holds the defaults new
-- bonds get.
--   bond.ambient = { on, min, max }   (minutes; sent with the bond)
-- A script's chance is how likely it is to be in the draw when it fits;
-- its cooldown keeps it from coming up again too soon. Nothing goes out
-- in combat, while dead, on a flight, or within a few seconds of another
-- script.

local ns = Collared
local Ambient = { due = {}, sig = {} }
ns.Ambient = Ambient

Ambient.DEFAULT = { on = true, min = 6, max = 14 }
Ambient.LIMITS = { min = { 1, 240 }, max = { 1, 480 } }
Ambient.NEAR, Ambient.FAR = 8, 40    -- yards: close by, far away

function Ambient.Clean(t)
    if type(t) ~= "table" then return nil end
    local lo = math.max(Ambient.LIMITS.min[1], math.min(Ambient.LIMITS.min[2], tonumber(t.min) or Ambient.DEFAULT.min))
    local hi = math.max(lo, math.min(Ambient.LIMITS.max[2], tonumber(t.max) or Ambient.DEFAULT.max))
    return { on = t.on and true or false, min = lo, max = hi }
end

-- (a bond whose master's Collared predates ambient flavor: off)
local OFF = { on = false, min = Ambient.DEFAULT.min, max = Ambient.DEFAULT.max }
function Ambient:Settings(bond)
    return self.Clean(bond and bond.ambient) or OFF
end

function Ambient:IsScript(sc)
    return type(sc) == "table" and type(sc.trigger) == "string" and string.sub(sc.trigger, 1, 3) == "AM_"
end

---------------------------------------------------------------------------
-- How the slave is right now: for each ambient trigger, does it fit, and
-- at what level (for the ones a script can be kept to)?
---------------------------------------------------------------------------
function Ambient:State(bond)
    local st = { AM_ANY = "any" }
    if bond.leash and bond.leash.on and not (ns.Leash and ns.Leash:Paused(bond)) then st.AM_LEASHED = "any" end
    if bond.gag and bond.gag.on then st.AM_GAGGED = "any" end
    if ns.Strip and ns.Strip.bared and ns.Strip.bared[bond.id] then st.AM_BARED = "any" end
    local W = ns.Weights
    local h = W and W.mine[bond.id]
    if h then
        local t = W:Now(h, bond)
        local tier = W.TIERS[W:Tier(t, bond)]
        if h.w then st.AM_HOLDING = tier elseif t > 0 then st.AM_TIRED = tier end
    end
    local S = ns.Spank
    local s = S and S.mine[bond.id]
    if s then
        local now = S:Now(s, bond)
        if now > 0 then st.AM_STING = S.TIERS[S:Tier(now, bond) + 1] end
    end
    local d = ns.Leash and ns.Leash:Distance(bond)
    if d and d < self.NEAR then st.AM_NEAR = "any" end
    if (not d and not (ns.Net and ns.Net:Online(bond.partner))) or (d and d > self.FAR) then st.AM_APART = "any" end
    if ns.Rules then st.AM_FAVOR = ns.Rules:TierId(ns.Rules:Favor(bond), bond) end
    return st
end

-- Can anything go out now?
function Ambient:Quiet()
    if ns.InCombatLockdown and ns.InCombatLockdown() then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return false end
    if UnitOnTaxi and UnitOnTaxi("player") then return false end
    if ns.Scripts and GetTime() - ns.Scripts.lastAny < ns.Scripts.GLOBAL_GAP then return false end
    return true
end

-- The scripts that fit now (each in the draw by its chance), one picked at
-- random. Returns the script and its index in the bond's list.
function Ambient:Pick(bond, state)
    state = state or self:State(bond)
    local now = GetTime()
    local pool = {}
    for i, sc in ipairs(bond.scripts or {}) do
        local at = state[sc.trigger]
        if at and not sc.off and sc.text and sc.text ~= "" and (not sc.tier or sc.tier == "any" or sc.tier == at) then
            local k = bond.id .. ":" .. i
            local cool = tonumber(sc.cooldown) or 0
            local cd = ns.Scripts.cooldown[k]
            if not (cd and now - cd < cool) and math.random(1, 100) <= (tonumber(sc.chance) or 100) then
                table.insert(pool, i)
            end
        end
    end
    if not pool[1] then return nil end
    local i = pool[math.random(ns.len(pool))]
    return bond.scripts[i], i
end

-- One ambient line for this bond now (force: whatever the wait). Returns
-- the line that went out.
function Ambient:Fire(bond, force)
    if not (bond and bond.role == "slave" and ns.Bonds:Active(bond)) then return nil end
    if not force and not self:Quiet() then return nil end
    local sc, i = self:Pick(bond)
    if not sc then return nil end
    local line = ns.Emotes:SendText(bond, sc.text, nil, "script" .. i)
    if line then
        local now = GetTime()
        ns.Scripts.cooldown[bond.id .. ":" .. i] = now
        ns.Scripts.lastAny = now
    end
    return line
end

local function Wait(a)
    return math.random(math.floor(a.min * 60), math.floor(a.max * 60))
end

-- The next one is due a random wait from now; when it's due and nothing
-- fits (or it isn't quiet), it tries again a little later.
ns:Every(5, function()
    if not ns.db then return end
    local now = GetTime()
    for id, bond in pairs(ns.db.bonds) do
        if bond.role == "slave" and bond.status == "active" then
            local a = Ambient:Settings(bond)
            -- new settings from the master: the wait starts over
            local sig = (a.on and "1" or "0") .. ":" .. a.min .. ":" .. a.max
            if Ambient.sig[id] ~= sig then Ambient.sig[id], Ambient.due[id] = sig, nil end
            if not a.on then
                Ambient.due[id] = nil
            elseif not Ambient.due[id] then
                Ambient.due[id] = now + Wait(a)
            elseif now >= Ambient.due[id] then
                if Ambient:Fire(bond) then Ambient.due[id] = now + Wait(a)
                else Ambient.due[id] = now + 30 end
            end
        end
    end
end)

---------------------------------------------------------------------------
-- Defaults (Options > Scripts > Ambient): what new bonds start with.
---------------------------------------------------------------------------
Ambient.DEFAULT_SCRIPTS = {
    { trigger = "AM_ANY", chance = 60, cooldown = 600, text = "fidgets with {slavehis} collar, running a thumb over the tag." },
    { trigger = "AM_NEAR", chance = 80, cooldown = 600, text = "drifts a little closer to {slavehis} {mastertitle}." },
    { trigger = "AM_APART", chance = 80, cooldown = 900, text = "glances around, a little lost without {slavehis} {mastertitle} nearby." },
    { trigger = "AM_LEASHED", chance = 80, cooldown = 600, text = "gives the leash an idle tug, testing its length." },
    { trigger = "AM_GAGGED", chance = 80, cooldown = 600, text = "works {slavehis} jaw around the gag with a soft, muffled sigh." },
    { trigger = "AM_STING", tier = "burning", chance = 100, cooldown = 300, text = "shifts gingerly from foot to foot, {slavehis} {rear} still burning." },
    { trigger = "AM_TIRED", chance = 100, cooldown = 600, text = "rolls {slavehis} aching shoulders." },
}

ns:Listen("DB_READY", function()
    local o = ns.db.options
    o.ambient = o.ambient or {}
    o.ambient.cfg = Ambient.Clean(o.ambient.cfg or Ambient.DEFAULT)
    if not o.ambient.scripts then o.ambient.scripts = ns.Copy(Ambient.DEFAULT_SCRIPTS) end
    -- my older bonds as a master: ambient settings (off until I turn it on), once
    for _, b in pairs(ns.db.bonds) do
        if b.role == "master" and b.status == "active" and not b.test and not b.ambient then
            b.ambient = { on = false, min = o.ambient.cfg.min, max = o.ambient.cfg.max }
            b.rev = (b.rev or 1) + 1
        end
    end
end)

function Ambient:NewBondSettings(s)
    local o = (ns.db and ns.db.options.ambient) or {}
    s.ambient = ns.Copy(o.cfg or self.DEFAULT)
    for _, sc in ipairs(o.scripts or self.DEFAULT_SCRIPTS) do table.insert(s.scripts, ns.Copy(sc)) end
end

-- My default ambient scripts replace the ambient scripts on every slave of
-- mine (their other scripts stay).
function Ambient:SendScripts()
    return ns.GameKit.SendScripts(function(sc) return Ambient:IsScript(sc) end, ns.db.options.ambient.scripts, "ambient")
end
