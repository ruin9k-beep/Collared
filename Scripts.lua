-- Collared: collar scripts. The master writes them per bond; they run on the
-- slave's Collared while the collar is on, and post Collared emotes.
-- A script: { trigger, chance (%), cooldown (seconds), text, min/max
-- (TIMER, minutes), off }. Every trigger is an event Collared is told
-- about outright (by the game, by its own sending, or by another player's
-- Collared); nothing is guessed from chat text.

local ns = Collared
local Scripts = { cooldown = {}, nextTimer = {} }
ns.Scripts = Scripts

Scripts.TRIGGERS = {
    { id = "LAND",       label = "Lands (jump or fall)" },
    { id = "MOVE",       label = "Starts moving" },
    { id = "TIMER",      label = "Every few minutes", timer = "min" },
    { id = "REST",       label = "Enters an inn or city" },
    { id = "ZONE",       label = "Enters a new zone" },
    { id = "COMBAT",     label = "Enters combat" },
    { id = "COMBAT_END", label = "Leaves combat" },
    { id = "MOUNT",      label = "Mounts up" },
    { id = "DISMOUNT",   label = "Dismounts" },
    { id = "SWIM",       label = "Starts swimming" },
    { id = "LOW_HEALTH", label = "Health drops low" },
    { id = "DEATH",      label = "Dies" },
    { id = "ALIVE",      label = "Comes back to life" },
    { id = "EMOTED_AT",  label = "Someone emotes at them" },
    { id = "SPEAK",      label = "Says something" },
    { id = "TUGGED",     label = "Leash is tugged" },
    { id = "MASTER_NEAR",label = "Master comes close" },
    -- weight scripts: only while holding a weight, at a tier (Weights.lua)
    { id = "WT_TIER",    label = "Holding: reaches a tier", weight = true },
    { id = "WT_JUMP",    label = "Holding: lands a jump", weight = true },
    { id = "WT_HURT",    label = "Holding: takes a blow", weight = true },
    { id = "WT_SIT",     label = "Holding: sits down", weight = true },
    { id = "WT_RUN",     label = "Holding: while running", weight = true },
    { id = "WT_TAKE",    label = "Holding: takes it up", weight = true },
    { id = "WT_SETDOWN", label = "Holding: sets it down", weight = true },
    { id = "WT_DROP",    label = "Holding: drops it (gives up)", weight = true },
    { id = "WT_LETGO",   label = "Holding: lets go without permission", weight = true },
    { id = "WT_TIMER",   label = "Holding: on a timer", weight = true, timer = "s" },
    -- spank scripts: at a sting level (Spank.lua)
    { id = "SP_HIT",     label = "Spanked: reacts", spank = true },
    { id = "SP_TIER",    label = "Spanked: sting reaches a level", spank = true },
    { id = "SP_CALM",    label = "Spanked: sting fades away", spank = true },
    { id = "SP_BARED",   label = "Pants pulled down", spank = true },
    { id = "SP_COVERED", label = "Pants back up", spank = true },
    -- ambient scripts: now and then, while the slave is in this state (Ambient.lua)
    { id = "AM_ANY",     label = "Idle: any time", ambient = true },
    { id = "AM_LEASHED", label = "Idle: while leashed", ambient = true },
    { id = "AM_GAGGED",  label = "Idle: while gagged", ambient = true },
    { id = "AM_BARED",   label = "Idle: pants down", ambient = true },
    { id = "AM_HOLDING", label = "Idle: while holding", ambient = true, filter = "weight" },
    { id = "AM_TIRED",   label = "Idle: tired after holding", ambient = true, filter = "weight" },
    { id = "AM_STING",   label = "Idle: while it stings", ambient = true, filter = "sting" },
    { id = "AM_NEAR",    label = "Idle: master close by", ambient = true },
    { id = "AM_APART",   label = "Idle: master far away", ambient = true },
    { id = "AM_FAVOR",   label = "Idle: at a favor level", ambient = true, filter = "favor" },
    -- rule scripts: at a favor level (Rules.lua)
    { id = "RU_BROKEN",  label = "Rules: breaks a rule", rules = true },
    { id = "RU_PRAISED", label = "Rules: is praised", rules = true },
    { id = "RU_SCOLDED", label = "Rules: is scolded", rules = true },
    { id = "RU_FAVOR",   label = "Rules: favor reaches a level", rules = true },
}
-- which filter a trigger's scripts can be kept to (Scripts:FilterFor)
for _, t in ipairs(Scripts.TRIGGERS) do
    if t.weight then t.filter = "weight" elseif t.spank then t.filter = "sting" elseif t.rules then t.filter = "favor" end
end
-- a weight script's tier filter ("any", or no tier: any tier)
Scripts.TIER_FILTER = { { "any", "any tier" }, { "fresh", "fresh" }, { "straining", "straining" },
    { "failing", "failing" }, { "spent", "spent" } }
-- a spank script's sting filter: the level ids, shown in the master's words
function Scripts:StingFilter()
    local out = { { "any", "any sting" } }
    local n = ns.Spank and ns.Spank:Names(nil)
    for _, id in ipairs(ns.Spank and ns.Spank.TIERS or {}) do
        table.insert(out, { id, string.lower(n and n["sting" .. id] or id) })
    end
    return out
end
-- a rule script's favor filter: the level ids, in the master's words
function Scripts:FavorFilter()
    local out = { { "any", "any favor" } }
    local n = ns.Rules and ns.Rules:Names(nil)
    for _, id in ipairs(ns.Rules and ns.Rules.TIERS or {}) do
        table.insert(out, { id, string.lower(n and n["favor" .. id] or id) })
    end
    return out
end
-- The filter a trigger's scripts can be kept to ({ {id, label}... }), its
-- tooltip and its level ids; nil when it has none.
function Scripts:FilterFor(trig)
    local f = trig and trig.filter
    if f == "weight" then return self.TIER_FILTER, "Only run at this level of tiredness.", ns.Weights and ns.Weights.TIERS end
    if f == "sting" then return self:StingFilter(), "Only run at this sting level.", ns.Spank and ns.Spank.TIERS end
    if f == "favor" then return self:FavorFilter(), "Only run at this favor level.", ns.Rules and ns.Rules.TIERS end
    return nil
end
Scripts.BY_ID = {}
for _, t in ipairs(Scripts.TRIGGERS) do Scripts.BY_ID[t.id] = t end

local GLOBAL_GAP = 4
Scripts.GLOBAL_GAP = GLOBAL_GAP
Scripts.lastAny = 0     -- (when any script last went out: Ambient.lua keeps the gap too)

-- One bond's scripts for this trigger (the weight scripts), at this tier.
-- Returns the line that went out, or nil. force skips the gap between any
-- two scripts (a new tier always gets its line).
function Scripts:RunFor(bond, trigger, tier, extra, force)
    if not (ns.db and bond and bond.role == "slave" and ns.Bonds:Active(bond)) then return nil end
    local now = GetTime()
    if not force and now - Scripts.lastAny < GLOBAL_GAP then return nil end
    for i, sc in ipairs(bond.scripts or {}) do
        if sc.trigger == trigger and not sc.off and sc.text and sc.text ~= "" and (not sc.tier or sc.tier == "any" or sc.tier == tier) then
            local k = bond.id .. ":" .. i
            local cool = tonumber(sc.cooldown) or 0
            if not (self.cooldown[k] and now - self.cooldown[k] < cool) and math.random(1, 100) <= (tonumber(sc.chance) or 100) then
                local line = ns.Emotes:SendText(bond, sc.text, extra, "script" .. i)
                if line then
                    self.cooldown[k] = now
                    Scripts.lastAny = now
                    return line
                end
            end
        end
    end
    return nil
end

function Scripts:Run(trigger, extra)
    if not ns.db then return end
    for _, bond in pairs(ns.db.bonds) do
        if bond.role == "slave" and ns.Bonds:Active(bond) then
            for i, sc in ipairs(bond.scripts or {}) do
                if sc.trigger == trigger and not sc.off and sc.text and sc.text ~= "" then
                    local ok = true
                    local k = bond.id .. ":" .. i
                    local now = GetTime()
                    if ok and self.cooldown[k] and now - self.cooldown[k] < (tonumber(sc.cooldown) or 0) then ok = false end
                    if ok and now - Scripts.lastAny < GLOBAL_GAP and trigger ~= "TIMER" then ok = false end
                    if ok and math.random(1, 100) <= (tonumber(sc.chance) or 100) then
                        self.cooldown[k] = now
                        Scripts.lastAny = now
                        ns.Emotes:SendText(bond, sc.text, extra, "script" .. i)
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Triggers
---------------------------------------------------------------------------
local airborne, swimming, lowHealth, mounted, nearMaster = nil, false, false, false, {}

ns:Every(0.1, function()
    if not ns.db then return end
    local falling = IsFalling and IsFalling()
    if falling then
        airborne = airborne or GetTime()
    elseif airborne then
        local t = GetTime() - airborne
        airborne = nil
        if t > 0.35 then Scripts:Run("LAND"); ns:Fire("LANDED") end
    end
end)
-- 1.12 has no IsFalling: a jump is seen from the jump key, and it lands
-- about two thirds of a second later (falls off ledges aren't seen there)
if not IsFalling then
    local lastJump = 0
    ns.HookGlobal("Jump", function()
        local now = GetTime()
        if now - lastJump < 0.8 or (IsSwimming and IsSwimming()) then return end
        lastJump = now
        ns:After(0.65, function() if ns.db then Scripts:Run("LAND"); ns:Fire("LANDED") end end)
    end)
end

ns:Every(1, function()
    if not ns.db then return end
    local sw = IsSwimming and IsSwimming() or false
    if sw and not swimming then Scripts:Run("SWIM") end
    swimming = sw
    local m = IsMounted and IsMounted() or false
    if m ~= mounted then Scripts:Run(m and "MOUNT" or "DISMOUNT") end
    mounted = m
    -- timers
    local now = GetTime()
    for _, bond in pairs(ns.db.bonds) do
        if bond.role == "slave" and ns.Bonds:Active(bond) then
            for i, sc in ipairs(bond.scripts or {}) do
                if sc.trigger == "TIMER" and not sc.off then
                    local k = bond.id .. ":" .. i
                    local lo = math.max(1, tonumber(sc.min) or 10)
                    local hi = math.max(lo, tonumber(sc.max) or lo)
                    if not Scripts.nextTimer[k] then
                        Scripts.nextTimer[k] = now + math.random(lo * 60, hi * 60)
                    elseif now >= Scripts.nextTimer[k] then
                        Scripts.nextTimer[k] = now + math.random(lo * 60, hi * 60)
                        if math.random(1, 100) <= (tonumber(sc.chance) or 100) then
                            ns.Emotes:SendText(bond, sc.text, nil, "script" .. i)
                        end
                    end
                end
            end
            -- master comes close
            if ns.Leash then
                local d = ns.Leash:Distance(bond)
                local near = d and d < 8 or false
                if near and not nearMaster[bond.id] then Scripts:Run("MASTER_NEAR") end
                nearMaster[bond.id] = near
            end
        end
    end
end)

ns:On("PLAYER_STARTED_MOVING", function() Scripts:Run("MOVE") end)
-- 1.12 has no PLAYER_STARTED_MOVING: starting to move is seen from the position
if ns.IS112 then
    local lastX, lastY, moving
    ns:Every(0.25, function()
        local _, x, y = ns.MyPosition()
        if not x then return end
        local now = lastX and (math.abs(x - lastX) + math.abs(y - lastY)) > 0.05
        if now and not moving then Scripts:Run("MOVE") end
        moving, lastX, lastY = now, x, y
    end)
end
ns:On("PLAYER_UPDATE_RESTING", function() if IsResting and IsResting() then Scripts:Run("REST") end end)
ns:On("ZONE_CHANGED_NEW_AREA", function() Scripts:Run("ZONE") end)
ns:On("PLAYER_REGEN_DISABLED", function() Scripts:Run("COMBAT") end)
ns:On("PLAYER_REGEN_ENABLED", function() Scripts:Run("COMBAT_END") end)
ns:On("PLAYER_DEAD", function() Scripts:Run("DEATH") end)
-- PLAYER_ALIVE also fires on release to a ghost: only alive counts.
ns:On("PLAYER_ALIVE", function() if not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then Scripts:Run("ALIVE") end end)
ns:On("PLAYER_UNGHOST", function() Scripts:Run("ALIVE") end)
ns:On("UNIT_HEALTH", function(unit)
    if unit ~= "player" then return end
    -- (the player frame's bar, should UnitHealthMax ever be missing)
    local ok, low = pcall(function()
        local hp = UnitHealth("player")
        local max = UnitHealthMax and UnitHealthMax("player")
        if not hp then return nil end
        if not max and PlayerFrameHealthBar and PlayerFrameHealthBar.GetMaxValue then
            max = PlayerFrameHealthBar:GetMaxValue()
        end
        if not max or max <= 0 then return nil end
        return hp / math.max(1, max) < 0.35
    end)
    if not ok then return end
    if low and not lowHealth then Scripts:Run("LOW_HEALTH") end
    lowHealth = low
end)

-- Someone emotes at the slave: the emoter's Collared tells the slave's
-- Collared outright (the game doesn't say who an emote is aimed at). The
-- script's text can use {emote}, the emote's name ("hug").
local lastAt = {}
local function EmotedAt(token, target)
    if ns.suspended or type(token) ~= "string" or token == "" then return end
    -- aimed at: a unit (my target when none is given), or a player Collared knows by key
    local unit = (type(target) == "string" and target ~= "") and target or "target"
    local key, e
    if UnitExists and UnitExists(unit) then
        if not UnitIsPlayer(unit) or (UnitIsUnit and UnitIsUnit(unit, "player")) then return end
        key, e = ns.Net:KeyForUnit(unit)
    else
        key, e = unit, ns.Net:Seen(unit)
    end
    if not key or not e or not e.addr or ns:IsMe(key) then return end
    local now = GetTime()
    if lastAt[key] and now - lastAt[key] < 0.5 then return end
    lastAt[key] = now
    ns.Net:Whisper(e.addr, { op = "EA", tok = token })
end

if C_ChatInfo and C_ChatInfo.PerformEmote and hooksecurefunc then hooksecurefunc(C_ChatInfo, "PerformEmote", EmotedAt) end
ns.HookGlobal("DoEmote", EmotedAt)

ns.Net:On("EA", function(msg, key)
    if ns:IsMe(key) or type(msg.tok) ~= "string" then return end
    Scripts:Run("EMOTED_AT", { other = key, emote = string.lower(msg.tok) })
end)

-- The slave says something: told by Collared's own sending (Gag.lua), when
-- a /say actually goes out.
ns:Listen("SAID", function() Scripts:Run("SPEAK") end)

ns:Listen("TUGGED", function() Scripts:Run("TUGGED") end)
