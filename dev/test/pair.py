# pair.py - two clients (one Lua each) that hear each other's addon messages:
# mutual bonds, from offer to end. Usage: python dev/test/pair.py [112|mainline]
import sys, os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
for cand in (os.path.join(ROOT, "libs"), os.path.join(os.path.dirname(ROOT), "libs")):
    if os.path.isdir(cand):
        sys.path.insert(0, cand)
        break
from lupa.lua51 import LuaRuntime  # noqa: E402

dialect = (sys.argv[1] if len(sys.argv) > 1 else "112").lower()
toc = "Collared_Mainline.toc" if dialect == "mainline" else "Collared.toc"
read = lambda p: open(p, encoding="utf-8", errors="replace").read()

BOOT = """
local me, other = ...
MOCK.Fire("ADDON_LOADED", "Collared"); MOCK.Fire("PLAYER_LOGIN")
local ns = Collared
ns.USE_C_TIMER = false
ns.db.me = { key = me, addr = me }
function ns.Net:Whisper(addr, msg) if addr == other then __send(ns.Serialize(msg)) end end
function ns.Net:Group() end
function ns.Net:InGroup(key) return key == other end
function ns.Net:Online(key) return key == other end
ns.Net.dir[other] = { addr = other, seen = 0 }
emotes, notices, asked, spot = {}, {}, nil, { 0, 0 }
function ns.Emotes:Spread(msg) table.insert(emotes, msg.line) end
function ns.Bonds:Notice(t) table.insert(notices, t) end
function ns.Net:MyPosition() return "1", spot[1], spot[2] end
-- (showing a question again answers the open one with no, as the game does)
function StaticPopup_Show(which, text, _, data)
    if asked then StaticPopupDialogs[which].OnCancel(asked.data, "override") end
    asked = { which = which, text = text, data = data }
end
function StaticPopup_Visible() return asked end
function answer(yes) local d = asked.data; asked = nil; if yes then d.yes() else d.no() end end
function hear(body) ns.Net:Dispatch(body, other, "WHISPER") end
function tick(t)
    MOCK.Now(MOCK.clock + t)
    for _, f in ipairs(MOCK.frames) do
        this, arg1 = f, t   -- (how 1.12 tells a handler)
        local s = f._scripts.OnUpdate
        if s then pcall(s, f, t) end
    end
end
function has(list, text) for _, l in ipairs(list) do if l:find(text, 1, true) then return true end end return false end
function role(r) return ns.Mutual:With(other, r) end
function bonds() local n = 0 for _ in pairs(ns.db.bonds) do n = n + 1 end return n end
function clear() emotes, notices, asked = {}, {}, nil end
ns.MainWindow:Open("mutual")
"""

class Client:
    def __init__(self, me, other):
        self.lua, self.out = LuaRuntime(), []
        self.lua.execute(read(os.path.join(HERE, "wowmock.lua")))
        self.lua.execute("MOCK.modern = " + ("true" if dialect == "mainline" else "false"))
        for line in read(os.path.join(ROOT, toc)).splitlines():
            line = line.strip()
            if line.lower().endswith(".lua") and not line.startswith("#"):
                self.lua.execute(read(os.path.join(ROOT, line)))
        self.lua.globals()["__send"] = self.out.append
        self.lua.execute(BOOT, me, other)

    def do(self, code): return self.lua.execute(code)
    def ok(self, expr): return bool(self.lua.execute("return " + expr))

fails = 0
def check(name, c, expr):
    global fails
    if not c.ok(expr):
        fails += 1
        print("FAIL ", name, "::", expr)

def run(a, b, seconds=0):
    """Delivers what each said until both are quiet, then lets time pass."""
    for _ in range(200):
        if a.out or b.out:
            for x, y in ((a, b), (b, a)):
                got, x.out[:] = list(x.out), []
                for body in got: y.lua.globals().hear(body)
        elif seconds > 0:
            a.do("tick(1)"); b.do("tick(1)"); seconds -= 1
        else: break

def new(): return Client("Anna Ash", "Bea Birch"), Client("Bea Birch", "Anna Ash")
OFFER = 'Collared.Bonds:Offer({ { key = "Bea Birch", addr = "Bea Birch" } }, Collared.Bonds:NewSettings(), { mutual = %s })'
ACCEPT = 'local id = next(Collared.Bonds.pending); Collared.Bonds:AcceptOffer(id)'

def pair(a, b, mutual):
    a.do(OFFER % ("true" if mutual else "false")); run(a, b); b.do(ACCEPT); run(a, b)

def is_mutual(name, a, b):
    for c in (a, b):
        check(name, c, 'bonds() == 2 and Collared.Mutual:Pair(role("master")) == role("slave")')
        check(name, c, '#Collared.Mutual:List() == 1 and #Collared.Mutual:OneWay("master") == 0 and #Collared.Mutual:OneWay("slave") == 0')

# one step
a, b = new()
pair(a, b, True)
is_mutual("offer", a, b)
check("offer", a, 'role("master").askBack == nil and next(Collared.Bonds.pending) == nil')
check("offer", a, 'has(notices, "You and Bea Birch now have a mutual bond.") and has(emotes, "and @[Bea Birch] now wear each other")')
check("offer", b, 'has(notices, "You and Anna Ash now have a mutual bond.")')
check("offer: said once", b, 'not has(emotes, "now wear each other")')

# emotes: the master's defaults, with no changes of the bond's own
E = 'Collared.Emotes:Setting("%s", role("%s"))'
a3, b3 = new()
a3.do('Collared.db.options.emotes.obey = { text = "nods to {master}." }')
pair(a3, b3, False)
check("emotes: in the offer", b3, E % ("obey", "slave") + ' == "nods to {master}."')
b3.do('Collared.db.options.emotes.follow = { text = "my own text", off = true }')
a3.do("""for _, e in ipairs(Collared.Emotes.EVENTS) do Collared.db.options.emotes[e.id] = { text = "does " .. e.id .. " for {master}." } end
Collared.Emotes:SettingsChanged()""")
run(a3, b3, 4)
b3.do("""clear() tick(5)
for _, e in ipairs(Collared.Emotes.EVENTS) do
    Collared.Emotes:Send(role("slave"), e.id)
    assert(has(emotes, "does " .. e.id .. " for @[Anna Ash]."), e.id)
end""")
a3.do('Collared.db.options.emotes = { follow = { off = true } }; Collared.Emotes:SettingsChanged()'); run(a3, b3, 4)
b3.do('clear() tick(5)')
check("emotes: off", b3, 'Collared.Emotes:Send(role("slave"), "follow") == false')
a3.do('Collared.db.options.emotes = {}; Collared.Emotes:SettingsChanged()'); run(a3, b3, 4)
check("emotes: back to default", b3, 'Collared.Emotes:Send(role("slave"), "follow") ~= false and has(emotes, "obediently")')
a3.do('role("master").emotes = nil; Collared.db.options.emotes.obey = { text = "bows." }; Collared:Fire("DB_READY")')
check("emotes: older bond", a3, 'role("master").emotes.obey.text == "bows."')
a3.do('Collared.Bonds:Update(role("master"), {})'); run(a3, b3)
b3.do('keep = role("slave").emotes; role("slave").emotes = nil')
check("emotes: older master", b3, 'select(2, ' + E % ("follow", "slave") + ') == false')
b3.do('role("slave").emotes = keep')

# either partner changes either one's emotes, in the window, and both have them
WIN = """local WE = Collared.WordsEditor
if not hooked then hooked = true; local create = WE.Create
function WE:Create(p, of) local ed = create(self, p, of); if of then made = ed end return ed end end
function entry(id) for _, e in ipairs(made.entries) do if e.emote.id == id then return e end end end"""
def same(name, a, b, ids):
    for i in ids:
        x, y = (c.do("local b = role('master') or role('slave'); local t, on = Collared.Emotes:Setting('%s', b); return t .. tostring(on)" % i) for c in (a, b))
        check(name + " same " + i, a, "true" if x == y else "false --[[%s / %s]]" % (x, y))
    check(name + " same sum", a, 'Collared.Emotes:Sum(role("master")) == %d' % b.do('return Collared.Emotes:Sum(role("slave"))'))
for c, r in ((a3, "master"), (b3, "slave")):
    c.do(WIN); c.do('Collared.EmotesWindow:Open(role("%s")); assert(#made.entries == #Collared.Emotes.EVENTS)' % r)
b3.do('entry("follow").Set("trots after {master}."); entry("tug").Set("yanks {slave} close."); entry("taut").SetOn(false)'); run(a3, b3, 4)
check("shared: the slave's edits reach the master", a3, E % ("tug", "master") + ' == "yanks {slave} close." and not select(2, ' + E % ("taut", "master") + ')')
check("shared: shown in the open window", a3, 'entry("follow").Get() == "trots after {master}." and entry("follow").changed()')
check("shared: logged", a3, 'role("master").log[#role("master").log].s:find("Bea Birch changed emotes: \\"Tug\\", \\"Follows\\"", 1, true)')
a3.do('entry("follow").Set("skips."); entry("taut").Reset()'); run(a3, b3, 4)
check("shared: the master's edit wins when later", b3, E % ("follow", "slave") + ' == "skips." and select(2, ' + E % ("taut", "slave") + ') and not entry("taut").changed()')
same("shared", a3, b3, ("follow", "tug", "taut", "obey"))
check("shared: blank uses the master's default", b3, 'entry("obey").default == "bows."')
# turned on for the bond though it's off by default
a3.do('Collared.db.options.emotes.strip = { off = true }; Collared.Emotes:SettingsChanged()'); run(a3, b3, 4)
b3.do('assert(not entry("strip").IsOn()); entry("strip").SetOn(true)'); run(a3, b3, 4)
same("on over off", a3, b3, ("strip",)); check("on over off", a3, 'select(2, ' + E % ("strip", "master") + ')')
# both at once: the same emote goes the master's way, others are both kept
a3.do('entry("obey").Set("from a"); entry("dress").Set("dress a")'); b3.do('entry("obey").Set("from b"); entry("release").Set("release b")'); run(a3, b3, 4)
same("at once", a3, b3, ("obey", "dress", "release"))
check("at once", b3, E % ("obey", "slave") + ' == "from a" and ' + E % ("release", "slave") + ' == "release b" and ' + E % ("dress", "slave") + ' == "dress a"')
# apart: nothing arrives until they check in with each other
a3.do('entry("leashon").Set("apart a"); entry("follow").Reset()'); b3.do('entry("gagon").Set("apart b")')
for c in (a3, b3): c.do("tick(2) tick(2)"); c.out.clear()
check("apart", b3, E % ("leashon", "slave") + ' ~= "apart a"')
a3.do('local b = role("master"); b.synced = nil; Collared:Fire("PLAYER_SEEN", "Bea Birch", { addr = "Bea Birch" }, "WHISPER")'); run(a3, b3, 4)
same("apart", a3, b3, ("leashon", "gagon", "follow"))
check("apart", b3, E % ("leashon", "slave") + ' == "apart a"'); check("apart", a3, E % ("gagon", "master") + ' == "apart b"')
# a scene holds the bond's own emotes, and loading one sends only what differs
a3.do('assert(Collared.Scenes:Save("S", { ownEmotes = { follow = { text = "scene." }, leashon = { text = "apart a" } } }))')
a3.do("""local S, apply = Collared.BondSettings, Collared.Scenes.Apply
S:Open(role("master")); S:Save()""")
check("plain save changes nothing", a3, E % ("gagon", "master") + ' == "apart b"')
a3.do("""local own = Collared.Emotes.Own
function Collared.Emotes:Own(b) local t = own(self, b); opened_ = t return t end
Collared.BondSettings:Open(role("master")); Collared.Emotes.Own = own
-- (what the scene menu does to the settings being edited)
opened_.follow, opened_.gagon = { text = "scene." }, nil
Collared.BondSettings:Save()"""); run(a3, b3, 4)
same("scene", a3, b3, ("follow", "gagon", "leashon"))
check("scene", b3, E % ("follow", "slave") + ' == "scene." and ' + E % ("gagon", "slave") + ' == "fits a gag over {slave}\'s mouth."')
# a partner on an older Collared sends no sum: nothing is sent back
b3.out.clear(); b3.do('Collared.Emotes:Compare(role("slave"), nil)')
if b3.out: fails += 1; print("FAIL  older partner")
# a mutual bond: both collars, in one window
a4, b4 = new(); pair(a4, b4, True)
for c in (a4, b4): c.do(WIN)
a4.do('Collared.EmotesWindow:Open(role("slave")); entry("tug").Set("worn."); Collared.EmotesWindow:Open(role("master")); entry("tug").Set("given.")'); run(a4, b4, 4)
check("mutual emotes", b4, E % ("tug", "master") + ' == "worn." and ' + E % ("tug", "slave") + ' == "given."')
check("mutual emotes", a4, E % ("tug", "master") + ' == "given." and ' + E % ("tug", "slave") + ' == "worn."')

# both command, order and leash each other at the same time
WEAR = 'for _, b in pairs(Collared.db.bonds) do b.worn = true end'
for c in (a, b): c.do(WEAR); c.do("clear() tick(5)")
for c in (a, b):
    c.do('assert(Collared.Control:Command(role("master"), "Come"))')
    c.do('tick(2) assert(Collared.Orders:Pace(role("master"), "walk"))')
run(a, b)
for c in (a, b):
    check("both order", c, 'Collared.Obey:Top().kind == "follow" and Collared.Obey:Top().bond == role("slave")')
    check("both order", c, 'Collared.Orders:Standing() == role("slave") and role("master").pace.mode == "walk"')
    c.do('Collared.Obey:Cancel()')
for c in (a, b): c.do('Collared.Leash:SetClipped(role("master"), true)')
run(a, b, 15)
for c in (a, b):
    check("one leash line", c, 'Collared.HUD.SharedLine(role("master")) ~= Collared.HUD.SharedLine(role("slave"))')
    c.do("clear()")
b.do("spot = { 40, 0 }"); run(a, b, 4)
for c in (a, b):
    check("both taut", c, 'Collared.Leash.taut[role("master").id] and Collared.Leash.taut[role("slave").id]')
    check("both taut", c, 'Collared.Obey:Top().kind == "follow"')
if sum(c.ok('has(emotes, "goes taut")') for c in (a, b)) != 1:
    fails += 1; print("FAIL  taut: one emote for the pair")
for c in (a, b):
    n = c.do('local n = 0 for _, t in ipairs(notices) do if t:find("taut", 1, true) then n = n + 1 end end return n')
    if n != 1: fails += 1; print("FAIL  taut: told once, not", n)
b.do("spot = { 0, 0 }"); run(a, b, 3)
for c in (a, b): check("slack again", c, 'not Collared.Leash.taut[role("master").id] and not Collared.Leash.taut[role("slave").id]')
for c in (a, b): check("slack again", c, 'not (Collared.Obey:Top() and Collared.Obey:Top().kind == "follow")'); c.do("clear()")

# one side ends, then it's made mutual again from the bond that's left
a.do('Collared.Bonds:End(role("slave"))'); run(a, b)
for c in (a, b): check("one side ends", c, 'bonds() == 1 and #Collared.Mutual:List() == 0')
check("one side ends", b, 'has(notices, "the other collar stays on")')
for c in (a, b): c.do("clear()")
a.do('assert(Collared.Mutual:Make(role("master")))'); run(a, b)
check("asked", b, 'asked and asked.which == "COLLARED_MUTUAL" and asked.text:find("Give them your collar?", 1, true)')
b.do("answer(false)"); run(a, b)
check("no", a, 'has(notices, "want a mutual bond") and role("master").askBack == nil and bonds() == 1')
a.do('assert(Collared.Mutual:Make(role("master")))'); run(a, b)
a.do('assert(Collared.Mutual:Make(role("master")))'); run(a, b)
check("asked twice", a, 'not has(notices[2] and { notices[#notices] } or {}, "want a mutual bond") and role("master").askBack')
b.do("answer(true)"); run(a, b)
is_mutual("asked", a, b)

# both sides end at once, told once
for c in (a, b): c.do("clear()")
b.do('Collared.Mutual:EndBoth(role("slave"))'); run(a, b)
for c in (a, b):
    check("both end", c, 'bonds() == 0 and #notices == 1 and has(notices, "Both collars are off")')

# two collars given one at a time (or by an older version) are one mutual bond too
a, b = new()
pair(a, b, False)
check("one way", a, 'bonds() == 1 and #Collared.Mutual:List() == 0 and #Collared.Mutual:OneWay("master") == 1')
b.do('Collared.Bonds:Offer({ { key = "Anna Ash", addr = "Anna Ash" } }, Collared.Bonds:NewSettings())'); run(a, b)
check("a plain offer still asks", a, 'next(Collared.Bonds.pending) and bonds() == 1')
a.do(ACCEPT); run(a, b)
is_mutual("one at a time", a, b)

# a collar nobody asked for isn't put on, whatever it says
a, b = new()
pair(a, b, False)
b.do('Collared.Bonds:Offer({ { key = "Anna Ash", addr = "Anna Ash" } }, Collared.Bonds:NewSettings(), { re = role("slave").id })'); run(a, b)
check("unasked", a, 'next(Collared.Bonds.pending) and role("slave") == nil')

# an older Collared accepts the collar but gives none back
a, b = new()
a.do(OFFER % "true"); run(a, b)
b.do('local _, o = next(Collared.Bonds.pending); o.mu = nil'); b.do(ACCEPT); run(a, b)
check("older", a, 'bonds() == 1 and role("master").askBack == nil and has(notices, "too old")')

# the window follows a bond that turns mutual, and shows either half
a, b = new()
pair(a, b, False)
a.do('Collared.MainWindow:Select(role("master").id); assert(Collared.MainWindow.Bond() == role("master"))')
a.do('Collared.Mutual:Make(role("master"))'); run(a, b); b.do("answer(true)"); run(a, b)
check("window", a, 'Collared.MainWindow.Bond() == role("master")')
a.do('Collared.MainWindow:Select(role("slave").id)')
check("window", a, 'Collared.MainWindow.Bond() == role("slave")')
b.do('Collared.Bonds:End(role("slave"))'); run(a, b)
a.do("Collared.MainWindow:Refresh()")
check("window: the half that's left", a, 'Collared.MainWindow.Bond() == role("slave") and bonds() == 1')

# the wearer changes the settings of the collar they wear, in Bond settings
SPY = """
function open(r) local copy = Collared.Copy; local got = {}
    Collared.Copy = function(t) local c = copy(t); table.insert(got, c); return c end
    Collared.BondSettings:Open(role(r)); Collared.Copy = copy
    for _, t in ipairs(got) do if type(t) == 'table' and type(t[1]) == 'table' and t[1].trigger and not scripts then scripts = t end
        if type(t) == 'table' and type(t.master) == 'string' and t.slave and not titles then titles = t end end
end
win = function() for _, f in ipairs(MOCK.frames) do if f._name == 'CollaredBondSettings' then return f end end end"""
a, b = new(); pair(a, b, True)
for c in (a, b): c.do(SPY + ' for _, b in pairs(Collared.db.bonds) do b.mode = "plain" end tick(5) clear()')
a.do('Collared.Leash:SetClipped(role("master"), true)'); run(a, b)
count = b.do('return #role("slave").scripts')
before = a.do('return Collared.Serialize(role("slave").scripts)')
b.do('open("slave"); scripts[1].text = "my own script."; scripts[1].chance = 77; table.remove(scripts, 2)')
check("worn: whose title is whose", b, 'win().theirTitle:GetText() == role("slave").titles.master and win().myTitle:GetText() == role("slave").titles.slave')
b.do('titles.master = "Keeper"')
b.do('Collared.BondSettings:Save()')
check("worn: waits for the master", b, 'win():IsShown()')
run(a, b)
for c, r in ((a, "master"), (b, "slave")):
    check("worn: saved on both sides", c, 'role("%s").scripts[1].text == "my own script." and role("%s").scripts[1].chance == 77 and #role("%s").scripts == %d' % (r, r, r, count - 1))
    check("worn: title", c, 'role("%s").titles.master == "Keeper" and role("%s").leash.on' % (r, r))
check("worn: closes", b, 'not win():IsShown() and role("slave").log[#role("slave").log].s:find("You changed the settings", 1, true)')
check("worn: the master is told", a, 'has(notices, "Bea Birch changed the settings of the collar you gave them.")')
check("worn: the other collar is as it was", a, 'Collared.Serialize(role("slave").scripts) == %r' % before)
if a.do('return role("master").rev') != b.do('return role("slave").rev'): fails += 1; print("FAIL  worn: rev")
# the leash and gag aren't put on or taken off this way, and nothing else gets through
b.do('Collared.Mutual:EditWorn(role("slave"), { leash = { on = false, length = 9 }, gag = { on = true, channels = {} }, wtFrozen = true, rev = 99 }, function(ok) saved = ok end)'); run(a, b)
check("worn: leash", a, 'role("master").leash.on and role("master").leash.length == 9 and not role("master").gag.on and not role("master").wtFrozen and role("master").rev < 99')
check("worn: answered", b, 'saved == true')
# no answer: the window stays, with what was typed
b.do('scripts = nil; open("slave"); scripts[1].text = "again."; Collared.BondSettings:Save()'); b.out[:] = []; run(a, b, 50)
check("worn: no answer", b, 'win():IsShown() and scripts[1].text == "again." and has(MOCK.chat, "didn\'t answer")')
b.do('Collared.BondSettings:Save()'); run(a, b)
check("worn: again", a, 'role("master").scripts[1].text == "again."')
# not grouped
b.do('scripts = nil; open("slave"); scripts[1].text = "alone."; keep = Collared.Net.InGroup; Collared.Net.InGroup = function() return false end; Collared.BondSettings:Save(); Collared.Net.InGroup = keep')
check("worn: not grouped", b, 'win():IsShown() and has(MOCK.chat, "online in your party")')
if b.out: fails += 1; print("FAIL  worn: sent while not grouped")
# the half that's left isn't mutual: its slave can't
a.do('Collared.Bonds:End(role("slave"))'); run(a, b)
b.do('win():Hide(); Collared.BondSettings:Open(role("slave"))')
check("worn: one way", b, 'not win():IsShown()')
b.do('Collared.Bonds:Send(role("slave"), { op = "BE", n = "x", s = { tag = "nope" } })'); run(a, b)
check("worn: one way", a, 'role("master").tag ~= "nope"')

# pop-up messages, in both directions of a mutual bond
a, b = new()
pair(a, b, True)
for c in (a, b): c.do('role("master").mode, role("slave").mode = "plain", "plain"')
for x, y, them in ((a, b, "Bea Birch"), (b, a, "Anna Ash")):
    for c in (x, y): c.do("tick(5) clear() Collared.Obey.queue = {}")
    x.do('SlashCmdList.COLLAREDPOPUP("Kneel, {slave}.")'); run(a, b)
    check("message", y, 'Collared.Obey:Top().kind == "popup" and Collared.Obey:Top().label:find("Kneel, %s.", 1, true)' % them)
    y.do('local q = table.remove(Collared.Obey.queue, 1); q.run()'); run(a, b)
    check("message obeyed", x, 'has(notices, "%s obeyed your message: \\"Kneel, %s.\\"") and #notices == 1' % (them, them))
    x.do('clear() tick(5) SlashCmdList.COLLAREDPOPUP("Sit.")'); run(a, b, 70)
    check("message ignored", y, 'Collared.Obey:Top() == nil')
    check("message ignored", x, 'has(notices, "ignored your message") and #notices == 1')
    x.do('clear() tick(5) SlashCmdList.COLLAREDNOTE("Hello.")'); run(a, b)
    check("message without Obey", y, 'Collared.Obey:Top() == nil and has(role("slave").log and { role("slave").log[#role("slave").log].s }, "Hello.")')
    # nobody there to answer
    x.do('clear() tick(5) SlashCmdList.COLLAREDPOPUP("Stay.")'); x.out[:] = []; run(a, b, 100)
    check("message lost", x, 'has(notices, "answer your message") and #notices == 1')

# the answer comes while the master is away: it's asked for again
a, b = new()
pair(a, b, False)
for c in (a, b): c.do('for _, b in pairs(Collared.db.bonds) do b.mode = "plain" end tick(5) clear()')
a.do('SlashCmdList.COLLAREDPOPUP("Kneel.")'); run(a, b)
b.do('local q = table.remove(Collared.Obey.queue, 1); q.run()'); b.out[:] = []
a.do('Collared:Fire("SUSPEND_CHANGED", nil, "battleground")'); run(a, b, 15)
check("answer lost", a, 'has(notices, "obeyed your message") and next(role("master").waiting) == nil')

# so is how a walk order stands
a.do('clear() assert(Collared.Orders:Pace(role("master"), "walk"))'); run(a, b)
b.do('tick(1) ToggleRun() local q = Collared.Obey:ClickTop(); if q then q.run() end tick(1)'); b.out[:] = []   # (1.12 without SuperWoW: and Obey)
check("pace news lost", a, 'Collared.Orders:PaceState(role("master")) == "wait"')
b.do('Collared.Bonds:ReportWorn(role("slave"))'); run(a, b)
check("pace news again", a, 'Collared.Orders:PaceState(role("master")) == "ok"')

# out of the group a walk order is paused, on both sides
for c, them in ((a, "Bea Birch"), (b, "Anna Ash")):
    c.do('inGroup = Collared.Net.InGroup; Collared.Net.InGroup = function() return false end; Collared.Net.dir["%s"] = nil; tick(1)' % them)
check("paused", b, 'Collared.Orders:Standing() == nil and not Collared.HUD.paceBadge:IsShown()')
check("paused", a, 'Collared.Orders:PaceLine(role("master")):find("paused", 1, true)')
for c in (a, b): c.do('Collared.Net.InGroup = inGroup; tick(1)')
check("on again", b, 'Collared.Orders:Standing() == role("slave") and Collared.HUD.paceBadge:IsShown()')

# settings an older Collared didn't keep are sent again after its update
b.do('local s = role("slave"); s.setBy, s.pace = "0.7.1", nil; s.synced = nil; Collared:Fire("PLAYER_SEEN", "Anna Ash", { addr = "Anna Ash" })'); run(a, b)
check("after an update", b, 'role("slave").pace and role("slave").pace.mode == "walk" and role("slave").setBy == Collared.VERSION')

# a bond that ends takes what waits for Obey with it
a.do('tick(5) SlashCmdList.COLLAREDPOPUP("Kneel.")'); run(a, b)
check("waits", b, 'Collared.Obey:Top().kind == "popup"')
a.do('Collared.Bonds:End(role("master"))'); run(a, b)
check("bond over", b, 'Collared.Obey:Top() == nil and Collared.Orders:Standing() == nil')

for c in (a, b):
    check("no errors", c, 'not has(MOCK.chat, "error in")')
print("ALL PAIR TESTS PASSED" if not fails else "%d PAIR CHECK(S) FAILED" % fails)
sys.exit(1 if fails else 0)
