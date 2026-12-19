# tools/makezip.py - package the addon folder into a release zip.
# Usage: python tools/makezip.py [suffix]
# Output: Collared-YYYY-MM-DD[-suffix].zip in the repo root, matching the
# naming convention of previous releases. The zip contains the addon folder
# only (Collared/...) - docs, tests and refs stay out.
import os, sys, zipfile, datetime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "Collared")
suffix = ("-" + sys.argv[1]) if len(sys.argv) > 1 else ""
name = "Collared-" + datetime.date.today().isoformat() + suffix + ".zip"
out = os.path.join(ROOT, name)

with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for dirpath, _, files in os.walk(SRC):
        for fn in sorted(files):
            full = os.path.join(dirpath, fn)
            rel = os.path.relpath(full, ROOT)
            z.write(full, rel)

zf = zipfile.ZipFile(out)
bad = zf.testzip()
n = len(zf.namelist())
print(f"{name}: {n} entries, integrity {'OK' if bad is None else 'BAD: ' + bad}")
sys.exit(1 if bad else 0)
