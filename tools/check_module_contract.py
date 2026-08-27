#!/usr/bin/env python3
"""
check_module_contract.py — las cuatro prohibiciones del contrato de módulo.

Un módulo NO puede (docs/pollov2/arquitectura.md §8):
  1. crear instancias de UI ni tocar ScreenGui
  2. escribir un color, un tamaño o un TweenService
  3. leer el tema
  4. usar hooks globales

Gate estático sobre src/modules/**. No es una convención: es CI.
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODULES = os.path.join(ROOT, "src", "modules")

BANS = [
    (re.compile(r"Instance\s*%."), "nada de Instance.new: el módulo declara un spec, el renderer instancia"),
    (re.compile(r"ScreenGui"), "nada de ScreenGui: el módulo no sabe qué es un pixel"),
    (re.compile(r"\bColor3\b"), "nada de colores: eso es del tema, no del módulo"),
    (re.compile(r"\bUDim2?\b"), "nada de tamaños a mano: eso es del tema"),
    (re.compile(r"TweenService|TweenInfo"), "nada de tweens en módulos: el movimiento es del sistema"),
    (re.compile(r"plv_import\s*\(\s*[\"']src/ui/"), "un módulo no puede tocar ui/*"),
    (re.compile(r"plv_import\s*\(\s*[\"']src/core/Theme"), "un módulo no puede leer el tema"),
    (re.compile(r"hookmetamethod|hookfunction|hookproperty|replaceclosure|setrawmetatable"), "cero hooks globales"),
    (re.compile(r"RunService"), "onTick lo conduce el host; el módulo no crea loops"),
]

problems = []
for dirpath, _dirs, files in os.walk(MODULES):
    for name in sorted(files):
        if not name.endswith((".lua", ".luau")):
            continue
        full = os.path.join(dirpath, name)
        rel = os.path.relpath(full, ROOT)
        for lineno, line in enumerate(open(full, encoding="utf-8"), 1):
            if line.lstrip().startswith("--"):
                continue
            for pat, why in BANS:
                if pat.search(line):
                    problems.append(f"{rel}:{lineno}: {why}\n      {line.strip()}")

if problems:
    print("check_module_contract: FALLO:")
    for p in problems:
        print("  " + p)
    sys.exit(1)
print("check_module_contract: ok")
