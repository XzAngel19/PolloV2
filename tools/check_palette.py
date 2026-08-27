#!/usr/bin/env python3
"""
check_palette.py — gate de la paleta curada (docs/pollov2/idea.md).

Falla si encuentra en src/:
  - blanco puro  #FFFFFF
  - negro puro   #000000
  - primarios    #FF0000 / #00FF00 / #0000FF (y #FF00FF, el ejemplo canónico
                 de lo que produce rotar HSV crudo)
  - Color3.fromRGB(255, 0, 0) y sus hermanos (dos canales en 0, uno en 255)

Es la forma de que "no uses colores simplones" sobreviva a seis meses de
cambios.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")

BANNED_HEX = ["FFFFFF", "000000", "FF0000", "00FF00", "0000FF", "FF00FF"]

hex_pat = re.compile(r"[\"'#]([0-9A-Fa-f]{6})[\"']")
rgb_pat = re.compile(
    r"Color3\.fromRGB\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*\)"
)

problems = []
for dirpath, _dirs, files in os.walk(SRC):
    for name in files:
        if not name.endswith((".lua", ".luau")):
            continue
        full = os.path.join(dirpath, name)
        rel = os.path.relpath(full, ROOT)
        for lineno, line in enumerate(open(full, encoding="utf-8"), 1):
            for m in hex_pat.finditer(line):
                if m.group(1).upper() in BANNED_HEX:
                    problems.append(f"{rel}:{lineno}: color prohibido #{m.group(1).upper()}")
            for m in rgb_pat.finditer(line):
                r, g, b = int(m.group(1)), int(m.group(2)), int(m.group(3))
                chans = [r, g, b]
                if chans.count(255) == 1 and chans.count(0) == 2:
                    problems.append(f"{rel}:{lineno}: primario crudo ({r}, {g}, {b})")
                if all(c == 255 for c in chans):
                    problems.append(f"{rel}:{lineno}: blanco puro (255, 255, 255)")
                if all(c == 0 for c in chans):
                    problems.append(f"{rel}:{lineno}: negro puro (0, 0, 0)")

if problems:
    print("check_palette: FALLO — la paleta es curada, no generada:")
    for p in problems:
        print("  " + p)
    sys.exit(1)
print("check_palette: ok")
