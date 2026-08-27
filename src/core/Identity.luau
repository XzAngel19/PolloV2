--[[
	Identity.luau — la identidad de un nodo es su ruta.

	panel/combat/killaura/reach/knob
	panel/combat/killaura/title
	dock/logo

	Estable, legible y única. No depende del índice en el array ni del texto
	de la etiqueta: depende del `id` explícito del nodo, que no se cambia
	nunca.

	Este módulo es Lua puro: no toca Roblox. Lo cubren test/suites/.
]]

local Identity = {}

--- Construye la ruta hija. build(nil, "panel") == "panel".
function Identity.build(parent, id)
	assert(type(id) == "string" and id ~= "", "Identity.build: id requerido")
	assert(not id:find("/", 1, true), "Identity.build: el id no puede tener '/': " .. id)
	if parent == nil or parent == "" then
		return id
	end
	return parent .. "/" .. id
end

--- Ruta del padre, o nil si ya es raíz. parent("panel/combat") == "panel".
function Identity.parent(path)
	return path:match("^(.+)/[^/]+$")
end

--- Último segmento. leaf("panel/combat/killaura") == "killaura".
function Identity.leaf(path)
	return path:match("[^/]+$") or path
end

--- true si path es prefix o cuelga de él. Es lo que permite sobreescribir un
--- subárbol entero: matches("panel/combat/killaura/reach", "panel/combat")
--- es true, y la especificidad se define por profundidad, igual que CSS.
function Identity.matches(path, prefix)
	if path == prefix then
		return true
	end
	return path:sub(1, #prefix + 1) == prefix .. "/"
end

--- Cantidad de segmentos. depth("panel/combat/killaura") == 3.
function Identity.depth(path)
	local n = 1
	for _ in path:gmatch("/") do
		n = n + 1
	end
	return n
end

--- Lista de prefijos de más específico a menos:
--- {"panel/combat/killaura", "panel/combat", "panel"}.
--- Es el orden en que Resolve consulta los overrides por ancestro.
function Identity.lineage(path)
	local out = {}
	local p = path
	while p do
		table.insert(out, 1, p)
		p = Identity.parent(p)
	end
	return out
end

return Identity
