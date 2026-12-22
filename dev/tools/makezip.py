# dev/tools/makezip.py - check the addon and package it for a release.
# Usage: python dev/tools/makezip.py [vX.Y.Z]
#   With a tag, also fails unless the tag matches the addon's version.
# The repo root is the addon folder; dev/ and dot files stay out of the zip.
# Output, in dev/dist/:
#   Collared-<version>.zip   one top-level Collared/ folder, for both clients
#   release.json             tells WowUp which game the zip is for
# See "Releases" in PROJECT-NOTES.md for why the names matter.
import json, os, re, sys, zipfile

DEV = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADDON = "Collared"
SRC = os.path.dirname(DEV)
DIST = os.path.join(DEV, "dist")
TOCS = ("Collared.toc", "Collared_Mainline.toc")


def read(name):
    with open(os.path.join(SRC, name), encoding="utf-8") as f:
        return f.read()


def field(text, name):
    m = re.search(r"^## %s:[ \t]*(.*?)[ \t]*$" % re.escape(name), text, re.M)
    return m.group(1) if m else None


def on_disk(rel):
    """True if the file exists with exactly this capitalization."""
    d = SRC
    for part in rel.split("/"):
        if not os.path.isdir(d) or part not in os.listdir(d):
            return False
        d = os.path.join(d, part)
    return os.path.isfile(d)


errors = []
tocs = {name: read(name) for name in TOCS}
versions = {name: field(text, "Version") for name, text in tocs.items()}
m = re.search(r'^ns\.VERSION = .*"([^"\n]+)"$', read("Core.lua"), re.M)
versions["Core.lua (ns.VERSION)"] = m and m.group(1)
version = versions["Collared.toc"]
if len(set(versions.values())) != 1 or not re.fullmatch(r"\d+(\.\d+)+(-[0-9A-Za-z.]+)?", version or ""):
    errors.append("versions are missing, malformed or different: %s" % versions)
if len(sys.argv) > 1 and sys.argv[1] != "v%s" % version:
    errors.append("tag %s doesn't match the addon's version, %s" % (sys.argv[1], version))

for name, text in tocs.items():
    for line in text.splitlines():
        line = line.strip()
        if line and not line.startswith("#") and not on_disk(line.replace("\\", "/")):
            errors.append("%s lists %s, which doesn't exist" % (name, line))

if errors:
    sys.exit("\n".join("ERROR: " + e for e in errors))

os.makedirs(DIST, exist_ok=True)
zipname = "%s-%s.zip" % (ADDON, version)
with zipfile.ZipFile(os.path.join(DIST, zipname), "w", zipfile.ZIP_DEFLATED) as z:
    for dirpath, dirs, files in os.walk(SRC):
        if dirpath == SRC:
            dirs[:] = [d for d in dirs if d != "dev" and not d.startswith(".")]
        dirs.sort()
        for fn in sorted(files):
            if not fn.startswith("."):
                full = os.path.join(dirpath, fn)
                z.write(full, os.path.join(ADDON, os.path.relpath(full, SRC)))
    count = len(z.namelist())

# Only Forever is listed: "classic" would offer the 1.12 build to Classic Era.
interface = int(field(tocs["Collared_Mainline.toc"], "Interface"))
meta = {"releases": [{
    "name": ADDON, "version": version, "filename": zipname, "nolib": False,
    "metadata": [{"flavor": "forever", "interface": interface}],
}]}
with open(os.path.join(DIST, "release.json"), "w", encoding="utf-8") as f:
    json.dump(meta, f)

print("dev/dist/%s: %d files" % (zipname, count))
if os.environ.get("GITHUB_OUTPUT"):
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as f:
        f.write("version=%s\nzip=dev/dist/%s\n" % (version, zipname))
