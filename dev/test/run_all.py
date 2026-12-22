# dev/test/run_all.py - run the suite for both dialects; exit nonzero if either fails.
import subprocess, sys, os
HERE = os.path.dirname(os.path.abspath(__file__))
rc = 0
for d in ("112", "mainline"):
    print("=" * 20, "dialect:", d, "=" * 20)
    rc |= subprocess.call([sys.executable, os.path.join(HERE, "run.py"), d])
sys.exit(1 if rc else 0)
