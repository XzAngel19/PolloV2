#!/usr/bin/env python3
"""
check_identity.py — todo nodo con id explícito.

La identidad nunca se deriva del índice ni del texto de la etiqueta. Este
gate recorre src/modules/** y exige que cada entrada con `kind = ...` tenga
un `id = ...` en el mismo bloque de tabla, y que el módulo tenga su propio
id antes del spec.

(La unicidad de las rutas completas la verifica la suite de tests en Lua,
que ejecuta Spec.validateAll de verdad; esto es el gate estático rápido.)
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODULES = os.path.join(ROOT, "src", "modules")

kind_re = re.compile(r"\bkind\s*=")
id_re = re.compile(r"\bid\s*=\s*[\"']")
spec_re = re.compile(r"\bspec\s*=")

problems = []

for dirpath, _dirs, files in os.walk(MODULES):
    for name in sorted(files):
        if not name.endswith((".lua", ".luau")) or name == "index.lua":
            continue # index.lua es el registro, no un módulo
        full = os.path.join(dirpath, name)
        rel = os.path.relpath(full, ROOT)
        src = open(full, encoding="utf-8").read()

        # el módulo mismo necesita id antes del spec
        m_spec = spec_re.search(src)
        head = src[: m_spec.start()] if m_spec else src

        # estilo builders: local B = plv_import("src/core/Builders.luau")
        m_alias = re.search(r"local\s+(\w+)\s*=\s*plv_import\s*\(\s*[\"']src/core/Builders\.luau", src)
        if m_alias:
            alias = m_alias.group(1)
            # module(id, ...) ya declara el id del módulo
            if not re.search(re.escape(alias) + r"\.module\s*\(\s*[\"']", src):
                problems.append(f"{rel}: módulo sin id explícito (falta {alias}.module(\"id\", ...))")
            # todo llamado a builder arranca con un id string literal
            for m in re.finditer(re.escape(alias) + r'\.(\w+)\s*\(\s*([^\s)\'",])', src):
                fn, first = m.group(1), m.group(2)
                if fn == "module" or fn in ("slider", "range", "toggle", "dropdown", "color", "bind", "text", "button", "note", "separator", "group"):
                    if first not in ("\"", "'"):
                        line = src.count("\n", 0, m.start()) + 1
                        problems.append(f"{rel}:{line}: {alias}.{fn}(...) sin id string literal como primer argumento")
        elif not id_re.search(head):
            problems.append(f"{rel}: módulo sin id explícito")

        # en estilo builders no hay `kind =` literales en el módulo: el gate
        # de bloque de abajo queda para los specs escritos a mano
        if m_alias:
            continue

        # cada `kind =` debe tener un `id =` dentro de su bloque { ... }
        depth = 0
        stack = []  # posiciones de '{' abiertos
        i = 0
        n = len(src)
        while i < n:
            ch = src[i]
            if ch == "{":
                stack.append(i)
                depth += 1
            elif ch == "}":
                if stack:
                    stack.pop()
                depth -= 1
            i += 1

        # estrategia: para cada match de kind=, buscar el '{' más cercano
        # hacia atrás que esté por debajo en profundidad y verificar que
        # haya un id= entre ese '{' y el kind=
        # (reconstruimos profundidades por posición)
        opens = []
        depth_at = {}
        d = 0
        for idx, ch in enumerate(src):
            if ch == "{":
                opens.append(idx)
                d += 1
            elif ch == "}":
                if opens:
                    opens.pop()
                d -= 1
            depth_at[idx] = d

        for m in kind_re.finditer(src):
            pos = m.start()
            # '{' abierto más cercano antes de pos
            opener = None
            opens2 = []
            d = 0
            for idx, ch in enumerate(src[: pos + 1]):
                if ch == "{":
                    opens2.append(idx)
                elif ch == "}" and opens2:
                    opens2.pop()
            if opens2:
                opener = opens2[-1]
            if opener is None:
                problems.append(f"{rel}: kind= fuera de una tabla en offset {pos}")
                continue
            block = src[opener : pos + 1]
            if not id_re.search(block):
                line = src.count("\n", 0, pos) + 1
                problems.append(f"{rel}:{line}: nodo con kind= sin id explícito en su bloque")

if problems:
    print("check_identity: FALLO — sin id no hay identidad, sin identidad no hay inspector:")
    for p in problems:
        print("  " + p)
    sys.exit(1)
print("check_identity: ok")
