"""Run Postmann's tests outside the game: python -X utf8 tests/run.py (needs lupa)."""
import os
import sys

import lupa.lua51 as lupa

here = os.path.dirname(os.path.abspath(__file__))
L = lupa.LuaRuntime()
L.globals().DIR = os.path.dirname(here).replace("\\", "/")
with open(os.path.join(here, "run.lua"), encoding="utf-8") as f:
    L.execute(f.read())
sys.exit(1 if L.globals().FAILED else 0)
