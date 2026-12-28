# dev/test/run_all.py - run the suite for both dialects, then two clients together, then with TRP3; exit nonzero if any fails.
import subprocess, sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
rc = 0
for d in ("112", "mainline"):
    print("=" * 20, "dialect:", d, "=" * 20)
    rc |= subprocess.call([sys.executable, os.path.join(HERE, "run.py"), d])
for d in ("112", "mainline"):
    print("=" * 20, "two players:", d, "=" * 20)
    rc |= subprocess.call([sys.executable, os.path.join(HERE, "pair.py"), d])
print("=" * 20, "with TRP3", "=" * 20)
rc |= subprocess.call([sys.executable, os.path.join(HERE, "trp3.py")])
sys.exit(1 if rc else 0)
