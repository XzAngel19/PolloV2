#!/bin/sh
# validate.sh — los gates son lo que mantiene las reglas vivas (arquitectura §9).
set -e
cd "$(dirname "$0")/.."

python3 -c "import lupa" 2>/dev/null || {
	echo "falta lupa (runner Lua de tests): pip install --break-system-packages lupa" >&2
	exit 1
}

echo "== gates estáticos =="
python3 tools/check_palette.py
python3 tools/check_module_contract.py
python3 tools/check_identity.py

echo "== suite Lua (lupa/LuaJIT) =="
python3 tools/lua_runner.py test/run.lua

echo "== bundle =="
python3 tools/bundle.py

echo "== compile-check (src/ + bundle, sin ejecutar) =="
python3 tools/compile_check.py

echo "validate: todo ok"
