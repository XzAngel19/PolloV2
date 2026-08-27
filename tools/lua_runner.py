#!/usr/bin/env python3
"""
lua_runner.py — ejecuta Lua del proyecto (core + módulos) en LuaJIT (lupa).

Solo tiene sentido para los archivos que NO tocan Roblox (src/core,
src/modules, test/). Le da a ese Lua el mismo `plv_import` que tendría en
el executor, pero leyendo del disco local.

Uso:
    python3 tools/lua_runner.py test/run.lua      # corre la suite
    python3 tools/lua_runner.py archivo.lua arg…  # corre cualquier cosa
"""
import os
import sys

from lupa import LuaRuntime

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def make_loader(lua):
    """load en 5.5 / loadstring en LuaJIT: lo que haya."""
    load_fn = lua.eval("(loadstring or load)")
    def compile_lua(src, chunkname):
        fn = load_fn(src, chunkname)
        if fn is None:
            raise RuntimeError("no se pudo compilar " + chunkname)
        return fn
    return compile_lua


def make_runtime():
    lua = LuaRuntime(unpack_returned_tuples=True)
    compile_lua = make_loader(lua)
    cache = {}

    def plv_import(path):
        if path in cache:
            return cache[path]
        full = os.path.join(ROOT, path)
        with open(full, "r", encoding="utf-8") as f:
            src = f.read()
        mod = compile_lua(src, "@" + path)()
        if mod is None:
            mod = True
        cache[path] = mod
        return mod

    def plv_dofile(path):
        full = os.path.join(ROOT, path)
        with open(full, "r", encoding="utf-8") as f:
            src = f.read()
        return compile_lua(src, "@" + path)()

    g = lua.globals()
    g["plv_import"] = plv_import
    g["plv_dofile"] = plv_dofile
    return lua


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    target = sys.argv[1]
    lua = make_runtime()
    with open(os.path.join(ROOT, target), "r", encoding="utf-8") as f:
        src = f.read()
    fn = make_loader(lua)(src, "@" + target)
    result = fn()
    if isinstance(result, float) or isinstance(result, int):
        sys.exit(1 if result > 0 else 0)
    sys.exit(0)


if __name__ == "__main__":
    main()
