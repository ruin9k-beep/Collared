-- Collared: two orders about the slave's own character.
--
-- Pace: walk or run. A standing order, kept on the bond (bond.pace) like the
-- leash and the gag, until the master gives another or lets them choose.
--   Orders:Pace(bond, mode)   master: "walk", "run" or "free"
--   slave -> master  PCR { mode, ok }              they keep the pace now
--                        { mode, wait = true }     waiting for their key press
--                        { mode, broke = true }    they aren't keeping it
--                        { mode, back = true }     they keep it again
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
    walkonce = "You must walk now. You may change pace again afterwards.",
    runonce = "You must run now. You may change pace again afterwards.",
    paceheld = "You were ordered to {pace}, so your pace was changed back.",
    paceok = "obeying", pacewait = "not obeyed yet", paceoff = "not obeying",
    pacelabel = "{pace} for {master}",
    pacebanner = "{master} orders you to {pace}",
    pacehint = "Press {pacekey} to {pace}.",
    pacebroke = "{slave} is {paceword} against your order.",
    buffs = "Buffs", buffsall = "Dismiss every buff", allbuffs = "every enchantment", somebuffs = "several enchantments",
    buffslist = "Their buffs:", buffsasking = "Asking for their buffs...",
    buffsnone = "They have no buffs to dismiss.", buffsnoanswer = "They didn't answer.",
    buffsrefused = "Their buffs can't be dismissed now",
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
    { "Slave: told to walk once", "walkonce", wide = true, g = "words" },
    { "Slave: told to run once", "runonce", wide = true, g = "words" },
    { "Slave: pace changed back (1.12)", "paceheld", wide = true, g = "words" },
    { "How a pace order is going", "paceok", "pacewait", "paceoff", g = "words" },
    { "Slave: pace order on the badge and under the Obey button", "pacelabel", wide = true, g = "words" },
    { "Slave: pace banner", "pacebanner", wide = true, g = "words" },
    { "Slave: which key to press", "pacehint", wide = true, g = "words" },
    { "Master: pace order broken", "pacebroke", wide = true, g = "words" },
    { "Buffs button", "buffs", g = "words" },
    { "Buffs menu: all of them", "buffsall", wide = true, g = "words" },
    { "What {buff} says for every buff", "allbuffs", wide = true, g = "words" },
    { "What {buff} says for more than three buffs", "somebuffs", wide = true, g = "words" },
    { "Buffs menu: heading", "buffslist", wide = true, g = "words" },
    { "Buffs menu: waiting for the list", "buffsasking", wide = true, g = "words" },
    { "Buffs menu: no buffs", "buffsnone", wide = true, g = "words" },
    { "Buffs menu: no answer", "buffsnoanswer", wide = true, g = "words" },
    { "Buffs menu: refused (the reason follows)", "buffsrefused", wide = true, g = "words" },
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
-- Pace: how the order stands (either side)
---------------------------------------------------------------------------
-- bond.paceState: "wait", "ok" or "broke", about the order given at
-- bond.paceFor. nil when it isn't known.
function Orders:PaceState(bond)
    if not bond.pace then return nil end
    if bond.paceFor == bond.pace.at then return bond.paceState end
    if bond.role == "slave" then return bond.paceDone == bond.pace.at and "ok" or "wait" end
    return nil
end

local function SetPaceState(bond, state)
    bond.paceState, bond.paceFor = state, bond.pace.at
end

-- "walk" or "run" while that order is in force, else nil.
function Orders:InForce(bond)
    local p = bond.pace
    if not p or p.mode == "free" or not ns.Bonds:Active(bond) then return nil end
    if not self:Cfg(bond).hold then
        -- (one time only: over once it's obeyed)
        if bond.role == "slave" then if bond.paceDone == p.at then return nil end
        elseif self:PaceState(bond) == "ok" then return nil end
    end
    return p.mode
end

-- What the slave is told about an order.
function Orders:PaceNote(bond, mode)
    if mode == "free" then return self:Say(bond, "freenote") end
    return self:Say(bond, mode .. (self:Cfg(bond).hold and "note" or "once"))
end

-- "Walk - obeying", or nil with no order in force.
function Orders:PaceLine(bond)
    local mode = self:InForce(bond)
    if not mode then return nil end
    local n, state = self:Names(bond), self:PaceState(bond)
    local word = state == "ok" and n.paceok or state == "wait" and n.pacewait or state == "broke" and n.paceoff
    return n[mode] .. (word and (" - " .. word) or "")
end

---------------------------------------------------------------------------
-- Pace: the slave's side
---------------------------------------------------------------------------
local TICK = 0.25
local walking = false      -- is my character set to walk?
local settle = 0           -- (speeds seen until then are from before the last switch)
local wrongFor, armed = 0, nil
local heldAt = nil         -- when they were last told their pace was changed back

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
        if b.role == "slave" and self:InForce(b) and (not best or b.pace.at > best.pace.at) then best = b end
    end
    return best
end

local function PaceBusy()
    return (UnitAffectingCombat and UnitAffectingCombat("player")) or ns.InCombatLockdown()
        or (UnitOnTaxi and UnitOnTaxi("player")) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))
end

-- Tells the master how the order is going: "wait", "ok", "broke", or "back"
-- (obeying again after breaking it).
local function Report(bond, state)
    SetPaceState(bond, state == "back" and "ok" or state)
    ns.Bonds:Send(bond, { op = "PCR", mode = bond.pace.mode, [state] = true })
    ns.Bonds:Changed(bond)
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
    wrongFor = 0
    local label = self:Say(bond, "pacelabel")
    if not ns.Obey:Key() then label = label .. " (" .. self:PaceKey() .. ")" end
    -- behind everything else: a mouse click on Obey can't switch pace
    ns.Obey:Push({ kind = "pace", bond = bond, pace = id, binding = "TOGGLERUN", label = label, expires = GetTime() + 86400,
        click = function() if ns.HUD then ns.HUD:Banner(self:Say(bond, "pacebanner"), self:Say(bond, "pacehint")) end end })
    if ns.HUD then ns.HUD:Banner(self:Say(bond, "pacebanner"), self:Say(bond, "pacehint")); ns.HUD:Flash() end
    if armed ~= id then
        armed = id
        if bond.paceDone ~= bond.pace.at then Report(bond, "wait") end
    end
end

function Orders:CheckPace()
    if not ns.db then return end
    local bond = self:Standing()
    if not bond then DropPaceItem(); wrongFor = 0 return end
    if PaceBusy() then DropPaceItem(); return end
    local seen = ns.SeenPace()
    if GetTime() < settle then seen = nil end
    if seen then walking = seen == "walk" end
    local p = bond.pace
    if walking == (p.mode == "walk") then
        wrongFor = 0
        DropPaceItem()
        if bond.paceDone ~= p.at then
            bond.paceDone = p.at
            ns.Emotes:Send(bond, p.mode == "walk" and "pacewalks" or "paceruns")
            Report(bond, "ok")
            ns.Bonds:Log(bond, self:Names(bond)[p.mode] .. " - obeyed")
        elseif self:PaceState(bond) == "broke" then
            Report(bond, "back")
        end
        return
    end
    if ns.IS112 then
        local was = walking
        ToggleRun()   -- (the hook above notes it; the next check reports it)
        if walking == was then walking = not was; settle = GetTime() + 0.6 end   -- (another addon took the hook's place)
        -- not the order's first switch: they changed pace themselves
        if bond.paceDone == p.at and (not heldAt or GetTime() - heldAt > 10) then
            heldAt = GetTime()
            ns.Bonds:Notice(self:Say(bond, "paceheld"))
        end
        return
    end
    self:ArmPace(bond)
    if seen then
        wrongFor = wrongFor + TICK
        if wrongFor >= self:Cfg(bond).grace and self:PaceState(bond) ~= "broke" then
            Report(bond, "broke")
        end
    end
end
ns:Every(TICK, function() Orders:CheckPace() end)

---------------------------------------------------------------------------
-- Pace: the master's side
---------------------------------------------------------------------------
function Orders:Pace(bond, mode)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    local at = math.max(time(), (bond.pace and bond.pace.at or 0) + 1)
    ns.Emotes:Send(bond, "paceorder" .. mode)
    bond.paceState, bond.paceFor = "wait", at
    ns.Bonds:Update(bond, { pace = { mode = mode, at = at } }, self:PaceNote(bond, mode),
        "Command: " .. self:Names(bond)[mode == "free" and "pacefree" or mode])
    return true
end

ns.Bonds:OnPartner("PCR", "master", function(bond, msg)
    if not bond.pace or msg.mode ~= bond.pace.mode then return end   -- (about an older order)
    local word = Orders:Names(bond)[msg.mode]
    SetPaceState(bond, msg.broke and "broke" or (msg.ok or msg.back) and "ok" or "wait")
    if msg.broke then
        local n = Orders:Names(bond)
        local text = Orders:Say(bond, "pacebroke", { paceword = msg.mode == "walk" and n.running or n.walking })
        ns.Bonds:Log(bond, text)
        ns.Bonds:Notice(text)
    else
        ns.Bonds:Log(bond, word .. " - " .. (msg.ok and "obeyed" or msg.back and "obeying again" or "waiting for their key press"))
    end
    ns.Bonds:Changed(bond)
end)

---------------------------------------------------------------------------
-- Buffs: the slave's side
---------------------------------------------------------------------------
local WAITING = "waiting for the Obey press"
Orders.WAITING = WAITING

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

-- These buffs as {buff} says them.
local function BuffWords(bond, names)
    return ns.len(names) <= 3 and table.concat(names, ", ") or Orders:Names(bond).somebuffs
end

local function BuffReport(bond, done, left, all)
    if done[1] then
        -- (nil: every one of them)
        ns.Emotes:Send(bond, "buffdrop", { buff = not (all and not left[1]) and BuffWords(bond, done) or nil })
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

local Drop
-- Drops these buffs ({ [name] = true }), then looks a moment later at which
-- are gone. pressed: the Obey press did the dropping.
function Drop(bond, want, all, pressed)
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
            local again = {}
            for _, n in ipairs(stuck) do again[n] = true; table.insert(left, { n = n, why = WAITING }) end
            -- an order still waiting for Obey joins this one
            for i = ns.len(ns.Obey.queue), 1, -1 do
                local q = ns.Obey.queue[i]
                if q.kind == "buffs" and q.bond.id == bond.id then
                    for n in pairs(q.names) do if now[n] and not again[n] then again[n] = true; table.insert(stuck, n) end end
                    table.remove(ns.Obey.queue, i)
                end
            end
            local extra = { buff = BuffWords(bond, stuck) }
            ns.Obey:Push({ kind = "buffs", bond = bond, label = Orders:Say(bond, "bufflabel", extra), expires = GetTime() + 120,
                names = again, macro = CancelMacro(stuck), run = function() Drop(bond, again, false, true) end,
                onDrop = function(reason)
                    local kept = {}
                    for _, n in ipairs(Orders:MyBuffs()) do
                        if again[n] then table.insert(kept, { n = n, why = reason == "it took too long" and "Obey wasn't pressed in time" or reason }) end
                    end
                    BuffReport(bond, {}, kept)
                end }, true)
            if ns.HUD then ns.HUD:Banner(Orders:Say(bond, "buffbanner", extra), Orders:Say(bond, "buffhint", extra)); ns.HUD:Flash() end
        else
            for _, n in ipairs(stuck) do table.insert(left, { n = n, why = "the game wouldn't drop it" }) end
        end
        BuffReport(bond, done, left, all)
    end)
end

ns.Bonds:OnPartner("BQ", "slave", function(bond)
    local why = ns.Bonds:Why(bond, "in") or CantDismiss()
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
Orders.buffState = {}   -- [bond id] = "asking", "silent", { why = "..." }, or nil once the list is here
local BUFFS_WAIT = 6    -- seconds to wait for the list
local asks = 0

function Orders:AskBuffs(bond)
    local why = ns.Bonds:Why(bond, "out")
    if why then return false, why end
    asks = asks + 1
    local ask = asks
    self.buffs[bond.id], self.buffState[bond.id] = nil, "asking"
    ns.Bonds:Send(bond, { op = "BQ" })
    ns:After(BUFFS_WAIT, function()
        if ask == asks and self.buffState[bond.id] == "asking" then
            self.buffState[bond.id] = "silent"
            ns:Fire("BUFFS", bond.id)
        end
    end)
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
    Orders.buffs[bond.id], Orders.buffState[bond.id] = out, nil
    ns:Fire("BUFFS", bond.id)
end

ns.Bonds:OnPartner("BL", "master", function(bond, msg) SetBuffs(bond, msg.b) end)

-- (Control.lua's handler tells the master; this is for the open menu)
ns.Bonds:OnPartner("NO", "master", function(bond, msg)
    if msg.what ~= "buffs" then return end
    Orders.buffState[bond.id] = { why = tostring(msg.why or "") }
    ns:Fire("BUFFS", bond.id)
end)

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
