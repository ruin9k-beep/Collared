# run.py - headless test driver: loads Collared into the mocked WoW API
# and runs collared_tests.lua. Usage: python dev/test/run.py [112|mainline]
import sys, os, io

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))  # repo root, which is the addon folder

# lupa lives in libs/ (gitignored); fall back to an adjacent checkout if needed
for cand in (os.path.join(ROOT, "libs"), os.path.join(os.path.dirname(ROOT), "libs")):
    if os.path.isdir(cand):
        sys.path.insert(0, cand)
        break
from lupa.lua51 import LuaRuntime  # noqa: E402

dialect = (sys.argv[1] if len(sys.argv) > 1 else "112").lower()
toc_name = "Collared_Mainline.toc" if dialect == "mainline" else "Collared.toc"
src_dir = ROOT

lua = LuaRuntime()
lua.execute(open(os.path.join(HERE, "wowmock.lua"), encoding="utf-8").read())
lua.execute("MOCK.modern = " + ("true" if dialect == "mainline" else "false"))
if dialect == "mainline":
    lua.execute("ChatEdit_ParseText = MOCK.ModernParseText")

def load_files(toc):
    order = []
    for line in open(os.path.join(src_dir, toc), encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if line.lower().endswith(".lua"):
            order.append(line)
    failed = []
    for fn in order:
        path = os.path.join(src_dir, fn)
        if not os.path.exists(path):
            failed.append((fn, "missing"))
            continue
        code = open(path, encoding="utf-8", errors="replace").read()
        try:
            lua.execute(code)
        except Exception as e:
            failed.append((fn, str(e).splitlines()[-1][:160]))
    return order, failed

order, failed = load_files(toc_name)
print("== dialect:", dialect, "| toc:", toc_name, "| files:", len(order), "==")
for fn, err in failed:
    msg = str(err)
    keep = [ln.strip() for ln in msg.splitlines() if 'stack traceback' not in ln]
    print("LOAD FAIL:", fn)
    print("   ", " // ".join(keep[:4])[:400], flush=True)
if failed:
    print(len(failed), "FILE(S) FAILED TO LOAD")
    sys.exit(1)

buf = io.StringIO()
def echo(s):
    buf.write(str(s) + "\n")
lua.execute('print = function(...) local a={} for i=1,select("#",...) do a[i]=tostring((select(i,...))) end _G.__echo(table.concat(a, " ")) end')
lua.globals()["__echo"] = echo  # capture addon prints; tests report via MOCK.Report
for tname in ("collared_tests.lua", "audit_tests.lua"):
    tpath = os.path.join(HERE, tname)
    if os.path.exists(tpath):
        lua.execute(open(tpath, encoding="utf-8").read())
out = buf.getvalue()
print(out, end="")
n_chat = lua.execute("return #MOCK.chat") or 0
if n_chat and n_chat > 0:
    print("-- addon chat output during tests --")
    chat = (lua.execute('return table.concat(MOCK.chat, "\\n")') or "").splitlines()
    for line in chat[:15]:
        print("   ", line)
sys.exit(1 if "FAILED" in out else 0)