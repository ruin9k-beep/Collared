-- Collared: two orders about the slave's own character.
--
-- Pace: walk or run. A standing order, kept on the bond (bond.pace) like the
-- leash and the gag, until the master gives another or lets them choose.
--   Orders:Pace(bond, mode)   master: "walk", "run" or "free"
--   slave -> master  PCR { mode, ok }              they keep the pace now
--                        { mode, wait = true }     waiting for their key press
--                        { mode, broke = true }    they aren't keeping it
-- 1.12 lets an addon switch between walking and running, so the slave's
-- Collared does it, and switches back if they change it. WoW Forever doesn't
-- (ToggleRun is protected there): the slave's Obey key becomes the game's own
-- Toggle Run/Walk key until they've pressed it (Obey.lua, "binding" items).
-- No client says which of the two a character is set to: it's worked out from
-- the presses seen, and put right from how fast they move (ns.SeenPace).
-- Pace is left alone in combat, on a flight and while dead.
--
-- Buffs: the master has the slave drop one buff, or all of them.
--   Orders:Dismiss(bond, name)   master: a buff's name, or nil for all
--   master -> slave  BQ  {}                  which buffs do you have?
--   slave -> master  BL  { b = { names } }
--   master -> slave  BX  { n = name / nil }
--   slave -> master  BR  { done = { names }, left = { { n, why } }, b = { names } }
-- Not in combat (Forever protects it there). What the game won't drop by
-- itself waits for the slave's Obey press on Forever.

local ns = Collared
local Orders = {}
ns.Orders = Orders

---------------------------------------------------------------------------
-- The master's settings (Options > Rules), sent with every bond
---------------------------------------------------------------------------
Orders.CFG = {
    hold = true,     -- a pace order stands until the master changes it (off: done once it's obeyed)
    grace = 5,       -- seconds moving at the wrong pace before the master is told
}
Orders.GRACE = { 1, 600 }

function Orders.CleanCfg(t)
    t = type(t) == "table" and t or {}
    local grace = tonumber(t.grace) or Orders.CFG.grace
    return { hold = t.hold ~= false, grace = math.max(Orders.GRACE[1], math.min(Orders.GRACE[2], grace)) }
end

function Orders:Cfg(bond)
    local o = ns.db and ns.db.options.orders
    return (bond and bond.orcfg) or (o and o.cfg) or self.CFG
end

Orders.MODES = { "walk", "run", "free" }
-- { mode, at }: at tells one order from the next
function Orders.CleanPace(t)
    if type(t) ~= "table" or not tonumber(t.at) then return nil end
    for _, m in ipairs(Orders.MODES) do
        if t.mode == m then return { mode = m, at = tonumber(t.at) } end
    end
    return nil
end

---------------------------------------------------------------------------
-- Words: the master's (Options > Words), each a token too
---------------------------------------------------------------------------
Orders.NAMES = {
    walk = "Walk", run = "Run", pacefree = "Choose their own pace",
    walking = "walking", running = "running",
    walknote = "You must walk until you're told otherwise.",
    runnote = "You must run until you're told otherwise.",
    freenote = "You may walk or run as you like again.",
    pacelabel = "{pace} for {master}",
    pacebanner = "{master} orders you to {pace}",
    pacehint = "Press {pacekey} to {pace}.",
    pacebroke = "{slave} is {paceword} against your order.",
    buffs = "Buffs", buffsall = "Dismiss every buff", allbuffs = "every enchantment",
    bufflabel = "Dismiss {buff} for {master}",
    buffbanner = "{master} orders you to give up {buff}",
    buffhint = "Press Obey to dismiss it.",
}
Orders.NAME_ROWS = {
    { "Pace orders", "walk", "run", "pacefree", g = "words", sub = { "walk", "run", "let them choose" } },
    { "Pace words", "walking", "running", g = "words" },
    { "Slave: told to walk", "walknote", wide = true, g = "words" },
    { "Slave: told to run", "runnote", wide = true, g = "words" },
    { "Slave: free to choose a pace", "freenote", wide = true, g = "words" },
    { "Slave: pace order under the Obey button", "pacelabel", wide = true, g = "words" },
    { "Slave: pace banner", "pacebanner", wide = true, g = "words" },
    { "Slave: which key to press", "pacehint", wide = true, g = "words" },
    { "Master: pace order broken", "pacebroke", wide = true, g = "words" },
    { "Buffs button", "buffs", g = "words" },
    { "Buffs menu: all of them", "buffsall", wide = true, g = "words" },
    { "What {buff} says for every buff", "allbuffs", wide = true, g = "words" },
    { "Slave: buff order under the Obey button", "bufflabel", wide = true, g = "words" },
    { "Slave: buff banner", "buffbanner", wide = true, g = "words" },
    { "Slave: buff banner, second line", "buffhint", wide = true, g = "words" },
}
Orders.NAME_MAX = 160
Orders.TOKEN = { pace = true, paceword = true, pacekey = true, buff = true }
for k in pairs(Orders.NAMES) do Orders.TOKEN[k] = true end

ns.GameKit.Mixin(Orders, { opt = "orders", field = "ornames", prefix = "OR_", word = "walk" })

-- Token values: the words, the pace ordered now, and what the event filled in.
function Orders:Tokens(bond, ctx)
    local n = self:Names(bond)
    for k in pairs(self.NAMES) do if ctx[k] == nil then ctx[k] = n[k] end end
    local mode = bond and bond.pace and bond.pace.mode
    local run = mode == "run"
    if ctx.pace == nil then ctx.pace = string.lower(run and n.run or n.walk) end
    if ctx.paceword == nil then ctx.paceword = run and n.running or n.walking end
    if ctx.pacekey == nil then ctx.pacekey = self:PaceKey() end
    if ctx.buff == nil then ctx.buff = n.allbuffs end
end

---------------------------------------------------------------------------
-- Pace: the slave's side
---------------------------------------------------------------------------
local TICK = 0.25
local walking = false      -- is my character set to walk?
local settle = 0           -- (speeds seen until then are from before the last switch)
local wrongFor, told, armed = 0, nil, nil

-- The key that switches pace: Obey's while the order waits, or the game's own.
function Orders:PaceKey()
    local key = ns.Obey:Key() or (GetBindingKey and GetBindingKey("TOGGLERUN"))
    return key or "your Toggle Run/Walk key"
end

ns.HookGlobal("ToggleRun", function()
    walking = not walking
    settle = GetTime() + 0.6
end)

-- A character starts out running, but a /reload keeps the pace it had.
local RELOAD_TAKES = 30
ns:On("PLAYER_LOGOUT", function()
    if ns.db then ns.db.walked = walking and time() or nil end
end)
ns:Listen("LOGIN", function()
    local at = ns.db.walked
    ns.db.walked = nil
    walking = at ~= nil and time() - at < RELOAD_TAKES
end)

-- The pace order I'm under: the newest, of the masters whose collar is on.
function Orders:Standing()
    local best
    for _, b in pairs(ns.db.bonds) do
        local p = b.pace
        if b.role == "slave" and p and p.mode ~= "free" and ns.Bonds:Active(b)
            and (self:Cfg(b).hold or b.paceDone ~= p.at) and (not best or p.at > best.pace.at) then best = b end
    end
    return best
end

local function PaceBusy()
    return (UnitAffectingCombat and UnitAffectingCombat("player")) or ns.InCombatLockdown()
        or (UnitOnTaxi and UnitOnTaxi("player")) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
end

local function PaceItem()
    for _, q in ipairs(ns.Obey.queue) do if q.kind == "pace" then return q end end
end

local function DropPaceItem()
    if PaceItem() then ns.Obey:Cancel(nil, "pace") end
end

-- Forever: the slave has to press the key.
function Orders:ArmPace(bond)
    local id = bond.id .. ":" .. bond.pace.at
    local item = PaceItem()
    if item and item.pace == id then return end
    DropPaceItem()
    local label = self:Say(bond, "pacelabel")
    if not ns.Obey:Key() then label = label .. " (" .. self:PaceKey() .. ")" end
    -- behind everything else: a mouse click on Obey can't switch pace
    ns.Obey:Push({ kind = "pace", bond = bond, pace = id, binding = "TOGGLERUN", label = label, expires = GetTime() + 86400 })
    if ns.HUD then ns.HUD:Banner(self:Say(bond, "pacebanner"), self:Say(bond, "pacehint")); ns.HUD:Flash() end
    if armed ~= id then
        armed = id
        if bond.paceDone ~= bond.pace.at then ns.Bonds:Send(bond, { op = "PCR", mode = bond.pace.mode, wait = true }) end
    end
end

function Orders:CheckPace()
    if not ns.db then return end
    local bond = self:Standing()
    if not bond then DropPaceItem(); wrongFor, told = 0, nil return end
    if PaceBusy() then DropPaceItem(); return end
    local seen = ns.SeenPace()
    if GetTime() < settle then seen = nil end
    if seen then walking = seen == "walk" end
    local p = bond.pace
    if walking == (p.mode == "walk") then
        wrongFor, told = 0, nil
        DropPaceItem()
        if bond.paceDone ~= p.at then
            bond.paceDone = p.at
            ns.Emotes:Send(bond, p.mode == "walk" and "pacewalks" or "paceruns")
            ns.Bonds:Send(bond, { op = "PCR", mode = p.mode, ok = true })
            ns.Bonds:Log(bond, self:Names(bond)[p.mode] .. " - obeyed")
        end
        return
    end
    if ns.IS112 then
        local was = walking
        ToggleRun()   -- (the hook above notes it; the next check reports it)
        if walking == was then walking = not was; settle = GetTime() + 0.6 end   -- (another addon took the hook's place)
        return
    end
    self:ArmPace(bond)
    if seen then
        wrongFor = wrongFor + TICK
        if wrongFor >= self:Cfg(bond).grace and told ~= p.at then
            told = p.at
            ns.Bonds:Send(bond, { op = "PCR", mode = p.mode, broke = true })
        end
    end
end
ns:Every(TICK, function() Orders:CheckPace() end)

---------------------------------------------------------------------------
-- Pace: the master's side
---------------------------------------------------------------------------
local PACE = { walk = { "paceorderwalk", "walknote" }, run = { "paceorderrun", "runnote" }, free = { "paceorderfree", "freenote" } }

function Orders:Pace(bond, mode)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    local at = math.max(time(), (bond.pace and bond.pace.at or 0) + 1)
    ns.Emotes:Send(bond, PACE[mode][1])
    ns.Bonds:Update(bond, { pace = { mode = mode, at = at } }, self:Say(bond, PACE[mode][2]),
        "Command: " .. self:Names(bond)[mode == "free" and "pacefree" or mode])
    return true
end

ns.Bonds:OnPartner("PCR", "master", function(bond, msg)
    if not bond.pace or msg.mode ~= bond.pace.mode then return end   -- (about an older order)
    local word = Orders:Names(bond)[msg.mode]
    if msg.broke then
        local n = Orders:Names(bond)
        local text = Orders:Say(bond, "pacebroke", { paceword = msg.mode == "walk" and n.running or n.walking })
        ns.Bonds:Log(bond, text)
        ns.Bonds:Notice(text)
    else
        ns.Bonds:Log(bond, word .. " - " .. (msg.ok and "obeyed" or "waiting for their key press"))
    end
    ns.Bonds:Changed(bond)
end)

---------------------------------------------------------------------------
-- Buffs: the slave's side
---------------------------------------------------------------------------
local WAITING = "waiting for the Obey press"

-- The names of my buffs, each once.
function Orders:MyBuffs()
    local out, seen = {}, {}
    for _, b in ipairs(ns.MyBuffs()) do
        if not seen[b.n] then seen[b.n] = true; table.insert(out, b.n) end
    end
    return out
end

local function CantDismiss()
    if ns.InCombatLockdown() or (UnitAffectingCombat and UnitAffectingCombat("player")) then return "in combat" end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return "dead" end
    return nil
end

local function BuffReport(bond, done, left, all)
    if done[1] then
        ns.Emotes:Send(bond, "buffdrop", { buff = not (all and not left[1]) and ns.len(done) <= 3 and table.concat(done, ", ") or nil })
    end
    ns.Bonds:Send(bond, { op = "BR", done = done, left = left, b = Orders:MyBuffs() })
    ns.Bonds:Log(bond, "Dismissed " .. (done[1] and table.concat(done, ", ") or "no buffs") ..
        (left[1] and (" (" .. ns.len(left) .. " stayed)") or ""))
end

-- As many "/cancelaura" lines as one macro takes.
local MACRO_MAX = 255
local function CancelMacro(names)
    local text = ""
    for _, n in ipairs(names) do
        local line = (text == "" and "" or "\n") .. "/cancelaura " .. n
        if string.len(text) + string.len(line) <= MACRO_MAX then text = text .. line end
    end
    return text
end

-- Drops these buffs ({ [name] = true }), then looks a moment later at which
-- are gone. pressed: the Obey press did the dropping.
local function Drop(bond, want, all, pressed)
    local left, tried, had = {}, {}, {}
    local list = ns.MyBuffs()
    -- the last first, so dropping one doesn't renumber the ones to come
    for i = ns.len(list), 1, -1 do
        local b = list[i]
        if want[b.n] then
            if b.form then
                table.insert(left, { n = b.n, why = "the game keeps forms and stances" })
            else
                if not pressed then pcall(ns.CancelBuff, b) end
                if not had[b.n] then had[b.n] = true; table.insert(tried, 1, b.n) end
            end
        end
    end
    ns:After(1, function()
        if not ns.Bonds:Get(bond.id) then return end
        local now = {}
        for _, n in ipairs(Orders:MyBuffs()) do now[n] = true end
        local done, stuck = {}, {}
        for _, n in ipairs(tried) do table.insert(now[n] and stuck or done, n) end
        if stuck[1] and not pressed and not ns.IS112 then
            local extra = { buff = (not all and ns.len(stuck) == 1) and stuck[1] or nil }
            local again = {}
            for _, n in ipairs(stuck) do again[n] = true; table.insert(left, { n = n, why = WAITING }) end
            ns.Obey:Push({ kind = "buffs", bond = bond, label = Orders:Say(bond, "bufflabel", extra), expires = GetTime() + 120,
                macro = CancelMacro(stuck), run = function() Drop(bond, again, all, true) end }, true)
            if ns.HUD then ns.HUD:Banner(Orders:Say(bond, "buffbanner", extra), Orders:Say(bond, "buffhint", extra)); ns.HUD:Flash() end
        else
            for _, n in ipairs(stuck) do table.insert(left, { n = n, why = "the game wouldn't drop it" }) end
        end
        BuffReport(bond, done, left, all)
    end)
end

ns.Bonds:OnPartner("BQ", "slave", function(bond)
    local why = ns.Bonds:Why(bond, "in")
    if why then ns.Bonds:Refuse(bond, "buffs", why) return end
    ns.Bonds:Send(bond, { op = "BL", b = Orders:MyBuffs() })
end)

ns.Bonds:OnPartner("BX", "slave", function(bond, msg, key)
    local why = ns.Bonds:Why(bond, "in") or CantDismiss()
    if why then ns.Bonds:Refuse(bond, "buffs", why) return end
    ns.Bonds:Log(bond, ns.Tokens:Name(key) .. " ordered you to dismiss " .. (msg.n and tostring(msg.n) or "every buff") .. ".")
    local want = {}
    if type(msg.n) == "string" then want[msg.n] = true
    else for _, n in ipairs(Orders:MyBuffs()) do want[n] = true end end
    Drop(bond, want, not msg.n)
end)

---------------------------------------------------------------------------
-- Buffs: the master's side
---------------------------------------------------------------------------
Orders.buffs = {}   -- [bond id] = { names }, as the slave's Collared last said

function Orders:AskBuffs(bond)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    ns.Bonds:Send(bond, { op = "BQ" })
    return true
end

function Orders:Dismiss(bond, name)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    ns.Emotes:Send(bond, "bufforder", { buff = name })
    ns.Bonds:Send(bond, { op = "BX", n = name })
    ns.Bonds:Log(bond, "Dismiss: " .. (name or "every buff"))
    return true
end

local function SetBuffs(bond, list)
    local out = {}
    for _, n in ipairs(type(list) == "table" and list or {}) do
        if type(n) == "string" then table.insert(out, n) end
    end
    Orders.buffs[bond.id] = out
    ns:Fire("BUFFS", bond.id)
end

ns.Bonds:OnPartner("BL", "master", function(bond, msg) SetBuffs(bond, msg.b) end)

ns.Bonds:OnPartner("BR", "master", function(bond, msg, key)
    local done, why = {}, {}
    for _, n in ipairs(type(msg.done) == "table" and msg.done or {}) do table.insert(done, tostring(n)) end
    local stayed = false
    for _, l in ipairs(type(msg.left) == "table" and msg.left or {}) do
        if type(l) == "table" then
            table.insert(why, tostring(l.n) .. " (" .. tostring(l.why) .. ")")
            if l.why ~= WAITING then stayed = true end
        end
    end
    ns.Bonds:Log(bond, "Dismiss - " .. (done[1] and ("gone: " .. table.concat(done, ", ")) or "nothing went") ..
        (why[1] and ("; stayed: " .. table.concat(why, ", ")) or ""))
    if stayed then ns.Bonds:Notice(ns.Tokens:Name(key) .. " kept " .. table.concat(why, ", ") .. ".") end
    SetBuffs(bond, msg.b)
    ns.Bonds:Changed(bond)
end)

---------------------------------------------------------------------------
-- Saved words and settings
---------------------------------------------------------------------------
ns:Listen("DB_READY", function()
    local o = ns.db.options
    o.orders = o.orders or {}
    o.orders.names = o.orders.names or {}
    o.orders.cfg = Orders.CleanCfg(o.orders.cfg)
    -- bonds from before there were these orders: my words and settings, once
    for _, b in pairs(ns.db.bonds) do
        if b.role == "master" and b.status == "active" and not b.test and not b.orcfg then
            b.ornames = ns.Copy(o.orders.names)
            b.orcfg = ns.Copy(o.orders.cfg)
            b.rev = (b.rev or 1) + 1
        end
    end
end)

function Orders:NewBondSettings(s)
    local o = (ns.db and ns.db.options.orders) or {}
    s.ornames = ns.Copy(o.names or {})
    s.orcfg = self.CleanCfg(o.cfg)
end

-- My words or settings changed (Options): every slave of mine gets them.
local due
function Orders:NamesChanged()
    if due then return end
    due = true
    ns:After(1.5, function()
        due = nil
        local o = ns.db.options.orders
        o.cfg = Orders.CleanCfg(o.cfg)
        for _, b in pairs(ns.db.bonds) do
            if b.role == "master" and b.status == "active" then
                local ch = {}
                if ns.Serialize(b.ornames or {}) ~= ns.Serialize(o.names) then ch.ornames = o.names end
                if ns.Serialize(b.orcfg or {}) ~= ns.Serialize(o.cfg) then ch.orcfg = o.cfg end
                if next(ch) then ns.Bonds:Update(b, ch, nil, nil) end
            end
        end
    end)
end
Orders.SettingsChanged = Orders.NamesChanged
