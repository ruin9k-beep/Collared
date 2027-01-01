# trp3.py - Collared on WoW Forever against TRP3's own profile, inventory and
# aura code (dev/refs): what happens to the collar and weights when the TRP3
# profile or its modules change. Usage: python dev/test/trp3.py
import os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "libs"))
from lupa.lua51 import LuaRuntime  # noqa: E402

CORE = os.path.join(ROOT, "dev", "refs", "totalRP3")
EXT = os.path.join(ROOT, "dev", "refs", "totalRP3_Extended")

def read(*p):
    return open(os.path.join(*p), encoding="utf-8", errors="replace").read()

# What the Extended files not loaded here would provide
EXT_STUBS = '''
for _, k in ipairs{"dropItemDirect","closeBags","initInventoryPage","initLootFrame","isInTransaction"} do TRP3_API.inventory[k] = function() end end
TRP3_API.inventory.countItemInstances = function() return 0 end
TRP3_API.inventory.isItemInContainer = function() return false end
TRP3_API.quest.getQuestLog = function() return {} end
TRP3_API.quest.onStart = function() end
TRP3_API.extended.document.onStart = function() end
TRP3_API.extended.dialog.onStart = function() end
TRP3_API.extended.unitpopups = { init = function() end }
TRP3_API.extended.flyway = { applyPatches = function() end }
'''

HELPERS = r'''
function RUN(s) for _ = 1, s * 4 do MOCK.Advance(0.25) end end
function BOOT(module)
    local ns = Collared
    MOCK.Now(1000)
    MOCK.Fire("ADDON_LOADED", "Collared")
    if TRP3_Extended then TRP3_Extended:OnInitialize() end
    if TRP3_Extended and module then EXT_MODULE.onInit() end
    TRP3_API.profile.init()
    if TRP3_Extended and module then EXT_MODULE.onStart() end
    MOCK.Fire("PLAYER_LOGIN")
    SENT, EMOTES = {}, {}
    local send, emote = ns.Bonds.Send, ns.Emotes.Send
    ns.Bonds.Send = function(self, b, m) table.insert(SENT, m) return send(self, b, m) end
    ns.Emotes.Send = function(self, b, k, ...) table.insert(EMOTES, k) return emote(self, b, k, ...) end
    ns.Net.Seen = function() return { seen = GetTime(), addr = "Boss" } end
    ns.Net.Online = function() return true end
    ns.Net.InGroup = function() return true end
    MOCK.Fire("PLAYER_ENTERING_WORLD")
    RUN(8)
end
function PID(name) for id, p in pairs(TRP3_Profiles) do if p.profileName == name then return id end end end
function NEW(name) TRP3_API.profile.selectProfile(TRP3_API.profile.createProfile(name)) RUN(4) end
function SWITCH(name) TRP3_API.profile.selectProfile(PID(name)) RUN(4) end
function BOND(over)
    local ns = Collared
    local s = ns.Bonds:NewSettings()
    s.mode = "item"
    for k, v in pairs(over or {}) do s[k] = v end
    ns.Bonds.pending.b1 = { from = "Boss", addr = "Boss", s = s }
    ns.Bonds:AcceptOffer("b1")
    RUN(4)
    SENT, EMOTES = {}, {}
end
function IN(op, m) m.id = "b1"; m.op = op; for _, f in ipairs(Collared.Net.handlers[op]) do f(m, "Boss", "Boss", "WHISPER") end RUN(4) end
function HOLD(cfg)
    cfg.sizes = { light = { rate = 0.1 } }
    BOND({ wtcfg = Collared.Weights.CleanCfg(cfg) })
    IN("WT", { w = "light", p = "out" })
    SENT, EMOTES = {}, {}
end
function INV(name)
    local o = {}
    for k, v in pairs((TRP3_Profiles[PID(name)].inventory or {}).content or {}) do
        if k ~= "17" then table.insert(o, k .. "=" .. v.id) end
    end
    table.sort(o)
    return table.concat(o, ",")
end
function AURAS(name)
    local o = {}
    for _, a in ipairs(TRP3_Profiles[PID(name)].auras or {}) do table.insert(o, a.id) end
    return table.concat(o, ",")
end
function DROP(id)
    local c = TRP3_API.inventory.getInventory().content
    for k, v in pairs(c) do if v.id == id then TRP3_API.inventory.removeSlotContent(TRP3_API.inventory.getInventory(), k, v) end end
    RUN(4)
end
function STATE() local b = Collared.db.bonds.b1 return tostring(b.worn) .. " " .. tostring(Collared.Collar:Where("b1")) end
function QUIET() local n = 0 for _, m in ipairs(SENT) do if m.op == "ST" or m.r then n = n + 1 end end return #EMOTES == 0 and n == 0 end
function SAVE()
    for _, p in pairs(TRP3_Profiles) do p.player.characteristics = p.player.characteristics or { v = 1 } end
    local function q(v)
        if type(v) == "table" then
            local o = {}
            for k, x in pairs(v) do if type(x) ~= "function" then o[#o + 1] = "[" .. q(k) .. "]=" .. q(x) end end
            return "{" .. table.concat(o, ",") .. "}"
        end
        if type(v) == "string" then return (string.gsub(string.format("%q", v), "\\\n", "\\n")) end
        return v == math.huge and "math.huge" or tostring(v)
    end
    return "CollaredDB=" .. q(CollaredDB) .. " CollaredCharDB=" .. q(CollaredCharDB) .. " TRP3_Profiles=" .. q(TRP3_Profiles)
        .. " TRP3_Characters=" .. q(TRP3_Characters) .. " for k, v in pairs(" .. q(TRP3_CFG) .. ") do TRP3_CFG[k] = v end"
end
'''

COLLAR, WEIGHT = "CollaredLeatherCollar", "CollaredWeightLight"

class Client:
    def __init__(self, extended=True, module=True, saved=None):
        lua = self.lua = LuaRuntime()
        lua.execute(read(HERE, "wowmock.lua"))
        lua.execute("MOCK.modern = true")
        lua.execute(read(HERE, "trp3_stubs.lua"))
        lua.execute("EXTMOD = " + str(module).lower())
        if saved:
            lua.execute(saved)
        lua.execute('assert(loadstring(..., "@Profiles.lua"))("totalRP3", TRP3_API)', read(CORE, "Core", "Profiles.lua"))
        if extended:
            for f in ("Main.lua", "Inventory/InventoryUtils.lua", "Inventory/Inventory.lua", "Aura/Aura.lua"):
                if f == "Inventory/Inventory.lua":
                    lua.execute(EXT_STUBS)
                lua.execute('local code, name = ... assert(loadstring(code, "@" .. name))("totalRP3_Extended", {})', read(EXT, f), f)
            lua.execute('for id, n in pairs{bag="Bag", main="Main"} do TRP3_DB.inner[id] = {TY="IT", BA={NA=n, CT=true, IC="x"}, CO={SR=5, SC=4}} end')
        else:
            lua.execute("TRP3_API.inventory = false TRP3_API.extended = false")
        for line in read(ROOT, "Collared_Mainline.toc").splitlines():
            if line.strip().endswith(".lua"):
                lua.execute(read(ROOT, line.strip()))
        lua.execute(HELPERS)
        lua.execute("BOOT(%s)" % str(module).lower())

    def run(self, code):
        self.lua.execute(code)
        return self

    def reload(self, before="", **kw):
        saved = self.lua.eval("SAVE()")
        return Client(saved=saved + " " + before, **kw)

    def eq(self, expr, want):
        got = self.lua.eval(expr)
        if got != want:
            raise AssertionError("%s: expected [%s] got [%s]" % (expr, want, got))
        return self

def worn(c, quiet=True):
    c.eq("STATE()", "true equipped")
    if quiet:
        c.eq("QUIET()", True)

def pet(code="BOND()", **kw):
    return Client(**kw).run('NEW("Pet") ' + code)

def test_new_profile():
    c = pet().run('NEW("Alt")')
    worn(c)
    c.eq('INV("Pet")', "").run('SWITCH("Pet")')
    worn(c)
    c.eq('INV("Alt")', "")

def test_deleted_profile():
    c = pet().run('''local id = PID("Pet") TRP3_API.profile.selectProfile(TRP3_CFG.default_profile_id)
        wipe(TRP3_Profiles[id]) TRP3_Profiles[id] = nil RUN(4)''')
    worn(c)

def test_settings_reset():
    worn(Client().run("BOND()").reload("TRP3_CFG.default_profile_id = nil"))

def test_taken_off_stays_off():
    c = pet().run('DROP("%s")' % COLLAR).eq("STATE()", "false nil")
    c.run('NEW("Alt")').eq("STATE()", "false nil")

def test_moves_as_it_was():
    c = pet('''BOND() local i = TRP3_API.inventory.getInventory().content
        i["17"].content["1"], i["2"] = i["2"], nil RUN(4) NEW("Alt")''')
    c.eq("STATE()", "false carried").eq('INV("Pet")', "")

def test_own_variables_kept():
    c = pet('BOND() TRP3_API.inventory.getInventory().content["2"].vars.engraving = "Mine" NEW("Alt")')
    c.eq('TRP3_API.inventory.getInventory().content["2"].vars.engraving', "Mine")

def test_no_room():
    c = pet('''BOND() local id = TRP3_API.profile.createProfile("Full")
        local inv = {} for i = 1, 16 do inv[tostring(i)] = { id = "bag" } end
        TRP3_Profiles[id].inventory = { content = inv } SWITCH("Full")''')
    c.eq("STATE()", "true carried").eq("QUIET()", True)
    # put on after all: from then on it's an ordinary collar
    c.run('''local i = TRP3_API.inventory.getInventory().content i["3"] = i["17"].content["1"] i["17"].content["1"] = nil RUN(4)''')
    worn(c)
    c.run('DROP("%s")' % COLLAR).eq("STATE()", "false nil")

def test_lost_before_the_update():
    # saved by 0.7.0: off, and left behind on another profile
    c = pet('BOND() NEW("Alt") SWITCH("Pet")').run('''TRP3_Characters["Tester-TestRealm"].profileID = PID("Alt")
        local db = CollaredCharDB db.trp3Profile = nil db.bonds.b1.itemAt = nil db.bonds.b1.worn = false''').reload()
    worn(c, quiet=False)

def test_weight_moves():
    for cfg in ("{}", '{ letGo = "setdown" }', '{ letGo = "ignore" }', "{ keepItem = true }"):
        c = pet("HOLD(%s)" % cfg).run('NEW("Alt")')
        worn(c)
        c.eq("Collared.Weights.mine.b1.w", "light").eq('INV("Alt")', "1=%s,2=%s" % (WEIGHT, COLLAR))
        c.eq('INV("Pet")', "").eq('AURAS("Pet")', "").eq('AURAS("Alt")', "CollaredHoldingAura")

def test_weight_moved_out_still_counts():
    c = pet('HOLD({}) NEW("Alt")').run('DROP("%s")' % WEIGHT)
    c.eq("Collared.Weights.mine.b1.w", None).eq("EMOTES[1]", "wtletgo")

def test_aching_moves():
    c = pet('HOLD({ fadeAfter = 100 }) Collared.Weights.mine.b1.tired = 50 IN("WT", { w = "none" })')
    c.eq('AURAS("Pet")', "CollaredAchingAura").run('NEW("Alt")')
    c.eq('AURAS("Pet")', "").eq('AURAS("Alt")', "CollaredAchingAura")

def test_extended_turned_on():
    for kw in (dict(extended=False), dict(module=False)):
        c = pet(**kw).eq("Collared.db.bonds.b1.worn", True).reload()
        worn(c)
        c.run('DROP("%s")' % COLLAR).eq("STATE()", "false nil")

def test_extended_turned_off():
    for kw in (dict(extended=False), dict(module=False)):
        c = pet("HOLD({})").reload(**kw)
        c.eq("Collared.db.bonds.b1.worn", True).eq("Collared.Weights.mine.b1.w", "light").eq("QUIET()", True)
        c = c.reload()
        worn(c)
        c.eq('INV("Pet")', "1=%s,2=%s" % (WEIGHT, COLLAR))

def test_no_profile_loaded():
    c = pet().run("TRP3_API.profile.getPlayerCurrentProfile = function() end RUN(8)")
    c.eq("Collared.db.bonds.b1.worn", True).eq("QUIET()", True)

def test_kept_weight_after_reload():
    c = pet('HOLD({ keepItem = true }) IN("WT", { w = "none" })').reload()
    c.eq('INV("Pet")', "1=%s,2=%s" % (WEIGHT, COLLAR))
    c.eq('TRP3_API.extended.getClass("%s").BA.NA' % WEIGHT, "Light weight")

# the master picks another item for a collar that's already on
def other(item, rev=2):
    return 'local s = Collared.Bonds.Shared(Collared.db.bonds.b1) s.item = %s s.rev = %d IN("SET", { s = s })' % (item, rev)
NEW = '{ class = "abc", name = "Silk Ribbon", custom = true }'
DATA = 'IN("CD", { class = "abc", data = { TY = "IT", BA = { NA = "Silk Ribbon", IC = "x" }, MD = { V = 1 } } })'
TOLD = '(function() local n, why = 0 for _, m in ipairs(SENT) do if m.op == "CW" then n = n + 1 why = m.why end end return n .. " " .. tostring(why) end)()'
ASKED = '(function() local n = 0 for _, m in ipairs(SENT) do if m.op == "CQ" then n = n + 1 end end return n end)()'

def test_new_item_takes_the_old_ones_slot():
    c = pet().run(other(NEW))
    worn(c, quiet=False)   # the old one stays on until the new one's data is here
    c.eq('INV("Pet")', "2=" + COLLAR).run(DATA)
    worn(c)
    c.eq('INV("Pet")', "2=abc").eq(TOLD, "1 nil")
    c.run(DATA).eq(TOLD, "1 nil")
    c.run(other('{ name = "Leather Collar", custom = false }', 3))
    worn(c)
    c.eq('INV("Pet")', "2=" + COLLAR).eq(TOLD, "2 nil")
    c.run('DROP("%s")' % COLLAR).eq("STATE()", "false nil")

def test_new_item_stays_carried():
    c = pet("""BOND() local i = TRP3_API.inventory.getInventory().content
        i["17"].content["1"], i["2"] = i["2"], nil RUN(4)""").run(other(NEW) + " " + DATA)
    c.eq("STATE()", "false carried").eq('INV("Pet")', "")
    c.eq('TRP3_API.inventory.getInventory().content["17"].content["1"].id', "abc")

def test_new_item_put_on_when_there_was_none():
    c = pet().run('DROP("%s")' % COLLAR).run(other(NEW) + " " + DATA)
    worn(c, quiet=False)

def test_new_item_data_lost():
    c = pet().run(other(NEW)).reload().eq(ASKED, 1).run(DATA)
    worn(c)
    c.eq('INV("Pet")', "2=abc")
    c = pet().run(other(NEW) + " RUN(600)")
    c.eq(ASKED, 4)

def test_both_items_left_by_an_older_version():
    for slot in ('i["1"]', 'i["17"].content["1"]'):
        c = pet().run(other(NEW)).run("""local i = TRP3_API.inventory.getInventory().content
            TRP3_API.extended.registerObject("abc", { TY = "IT", BA = { NA = "Silk Ribbon", IC = "x" } }, 0)
            %s = { id = "abc", vars = { collaredBond = "b1" } } RUN(4)""" % slot)
        worn(c)
        c.eq('INV("Pet")', "1=abc" if slot == 'i["1"]' else "2=abc")

def test_new_item_cant_be_added():
    c = pet().run("local add = TRP3_API.inventory.addItem TRP3_API.inventory.addItem = function() return 1 end " + other(NEW) + " " + DATA + " RUN(30)")
    worn(c)
    c.eq('INV("Pet")', "2=" + COLLAR).eq(TOLD, "1 TRP3 couldn't add it (1)")

def test_new_item_without_extended():
    c = pet(extended=False).run(other(NEW))
    c.eq("Collared.db.bonds.b1.worn", True).eq('SENT[1].op', "CW")

failed = 0
for name, fn in list(globals().items()):
    if name.startswith("test_"):
        try:
            fn()
            print("PASS  trp3: " + name[5:].replace("_", " "))
        except Exception as e:
            failed += 1
            print("FAIL  trp3: " + name[5:].replace("_", " ") + "  -> " + str(e))
print("%d TRP3 TEST(S) FAILED" % failed if failed else "ALL TRP3 TESTS PASSED")
sys.exit(1 if failed else 0)
