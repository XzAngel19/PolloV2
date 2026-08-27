#!/usr/bin/env python3
"""
compile_check.py — compila (sin ejecutar) todo src/ y dist/bundle.lua.

Los archivos de src/ui y src/platform tocan Roblox y no pueden correr en
tests locales, pero la sintaxis sí se puede verificar entera. Un error de
sintaxis en producción cuesta una ida y vuelta al executor; acá cuesta nada.
"""
import os
import sys

from lupa import LuaRuntime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def main():
    lua = LuaRuntime(unpack_returned_tuples=True)
    load = lua.eval("load")

    def compiles(path):
        src = open(path, encoding="utf-8").read()
        res = load(src, "@" + os.path.relpath(path, ROOT))
        if isinstance(res, tuple):  # (nil, error)
            print("  SINTAXIS", os.path.relpath(path, ROOT), "→", res[1])
            return False
        return res is not None

    bad = 0
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "src")):
        for name in sorted(files):
            if name.endswith((".lua", ".luau")):
                if not compiles(os.path.join(dirpath, name)):
                    bad += 1

    bundle = os.path.join(ROOT, "dist", "bundle.lua")
    if os.path.exists(bundle) and not compiles(bundle):
        bad += 1

    if bad:
        print(f"compile_check: {bad} archivo(s) rotos")
        sys.exit(1)
    print("compile_check: ok")


if __name__ == "__main__":
    main()
