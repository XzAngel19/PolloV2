#!/usr/bin/env python3
"""
bundle.py — arma dist/bundle.lua: todo src/ en UN solo archivo ejecutable.

Para el usuario es la vía sin red: pegar el bundle entero en el executor y
ya. Usa el mismo contrato que el Loader HTTP: plv_import como require,
cache por path, y re-ejecutar apaga la instancia anterior.
"""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "src")
OUT = os.path.join(ROOT, "dist", "bundle.lua")

HEADER = """-- ============================================================================
-- PolloV2 · bundle de un solo archivo (generado por tools/bundle.py)
-- NO EDITAR A MANO — se regenera en cada commit.
--
-- Pegar entero en el executor. RightShift/logo abre el menú, Ctrl+K busca.
-- ============================================================================
"""

FOOTER = """
local __cache = {}
local __g = (getgenv and getgenv()) or _G
__g.plv_base = "https://raw.githubusercontent.com/XzAngel19/PolloV2/arena/01a041b8-pollov2/"

do -- re-ejecutar nunca deja dos menús vivos
	local prev = rawget(__g, "PolloV2")
	if type(prev) == "table" and prev.shutdown then
		pcall(prev.shutdown)
	end
end

local function plv_import(path)
	local m = __cache[path]
	if m ~= nil then
		return m
	end
	local src = __src[path]
	assert(src, "PolloV2: falta " .. tostring(path) .. " en el bundle")
	local fn, err = loadstring(src, "@PolloV2/" .. path)
	assert(fn, "PolloV2: error compilando " .. path .. ": " .. tostring(err))
	m = fn()
	__cache[path] = m
	return m
end
__g.plv_import = plv_import

local __ok, __res = pcall(function()
	return plv_import("src/Main.luau").start()
end)
if __ok then
	__g.PolloV2 = __res
else
	warn("[PolloV2] falló la carga: " .. tostring(__res))
end
"""


def bracket_level(src: str) -> int:
    """Nivel mínimo de long-bracket tal que el cierre no aparece en src."""
    level = 0
    while True:
        close = "]" + ("=" * level) + "]"
        openb = "[" + ("=" * level) + "["
        if close not in src and openb not in src:
            return level
        level += 1


def main():
    files = []
    for dirpath, _dirs, names in os.walk(SRC):
        for name in sorted(names):
            if name.endswith((".lua", ".luau")):
                full = os.path.join(dirpath, name)
                rel = os.path.relpath(full, ROOT).replace(os.sep, "/")
                files.append((rel, full))
    files.sort()

    parts = [HEADER, "\nlocal __src = {}\n"]
    for rel, full in files:
        src = open(full, encoding="utf-8").read()
        lv = bracket_level(src)
        eq = "=" * lv
        parts.append(f'__src["{rel}"] = [{eq}[\n')
        parts.append(src)
        if not src.endswith("\n"):
            parts.append("\n")
        parts.append(f"]{eq}]\n\n")

    parts.append(FOOTER)

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("".join(parts))
    n = sum(len(open(f, encoding="utf-8").read()) for _, f in files)
    print(f"bundle: {len(files)} archivos → {os.path.relpath(OUT, ROOT)} ({n} bytes fuente)")


if __name__ == "__main__":
    main()
