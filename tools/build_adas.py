#!/usr/bin/env python3
"""puts the two new driver assists together from tools/adas/, so both use exactly the same eyes

python tools/build_adas.py          write Plugins/aegis_adas1.lua and aegis_adas2.lua
python tools/build_adas.py --check  only check, exit code 1 if they are old
"""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "tools" / "adas"
PARTS = {"aegis_adas1": ["one", "core", "run"], "aegis_adas2": ["two", "core", "foresight", "run"]}
old = []
for name, parts in PARTS.items():
    text = "\n".join((SRC / f"{p}.lua").read_text(encoding="utf-8").strip("\n") + "\n" for p in parts)
    out = ROOT / "Plugins" / f"{name}.lua"
    if out.exists() and out.read_text(encoding="utf-8") == text:
        continue
    old.append(name)
    if "--check" not in sys.argv:
        out.write_text(text, encoding="utf-8", newline="\n")
print("old: " + ", ".join(old) if old else "up to date")
sys.exit(1 if old and "--check" in sys.argv else 0)
