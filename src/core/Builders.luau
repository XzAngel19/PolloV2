--[[
	Builders.luau — la forma cómoda de declarar un módulo.

	El árbol declarado corre el riesgo de ser verboso (riesgo #1 del doc, y
	el feedback del paso 1 lo confirmó). Estos helpers producen EXACTAMENTE
	el mismo spec plano que valida Spec.luau — no hay un segundo formato,
	no hay magia: son atajos para escribir menos.

	Antes (válido, sigue andando):

		spec = {
			{id = "reach", kind = "slider", label = "Reach", min = 5, max = 30, default = 12},
		}

	Ahora:

		local B = plv_import("src/core/Builders.luau")
		return B.module("killaura", "combat", "Killaura") {
			B.slider("reach", "Reach", 5, 30, 12),
			B.toggle("team", "Team check", true),
		}

	Reglas que se mantienen igual de duras: todo nodo sigue llevando su id
	explícito (el primer argumento, siempre string) y el id no se cambia
	nunca. El texto visible ES derivable del id (si no pasás label se
	embellece el id), porque el override se guarda por id, no por etiqueta.

	Formas admitidas (el label siempre es opcional y va segundo):
		B.slider(id, [label,] min, max, [default,] [step])
		B.range(id, [label,] min, max, [lo, hi,] [step])
		B.toggle(id, [label,] [default])
		B.dropdown(id, [label,] {opciones}, [default])
		B.color(id, [label,] [hexDefault])
		B.bind(id, [label,] [teclaDefault])
		B.text(id, [label,] [default,] [placeholder])
		B.button(id, [label,] onPress)
		B.note(id, texto)
		B.separator(id)
		B.group(id, [label]) { hijos }
		B.module(id, categoria, titulo) { nodos }
]]

local Builders = {}

-- ids estables, etiquetas cosméticas: "team_check" → "Team check"
local function prettify(id)
	return (id:gsub("_", " "):gsub("^%l", string.upper))
end

local function base(kind, id, label)
	local node = {id = id, kind = kind}
	node.label = (type(label) == "string" and label ~= "") and label or prettify(id)
	return node
end

-- si el segundo argumento es string, es el label; si no, todo corre un lugar
local function split(kind, args)
	local id = args[1]
	local node = base(kind, id, type(args[2]) == "string" and args[2] or nil)
	local i = type(args[2]) == "string" and 3 or 2
	return node, i
end

function Builders.slider(...)
	local a = {...}
	local node, i = split("slider", a)
	node.min = a[i]
	node.max = a[i + 1]
	node.default = a[i + 2]
	node.step = a[i + 3]
	return node
end

function Builders.range(...)
	local a = {...}
	local node, i = split("range", a)
	node.min = a[i]
	node.max = a[i + 1]
	if type(a[i + 2]) == "number" then
		node.default = {a[i + 2], a[i + 3]}
		node.step = a[i + 4]
	else
		node.step = a[i + 2]
	end
	return node
end

function Builders.toggle(...)
	local a = {...}
	local node, i = split("toggle", a)
	node.default = a[i]
	return node
end

function Builders.dropdown(...)
	local a = {...}
	local node, i = split("dropdown", a)
	node.options = a[i]
	node.default = a[i + 1]
	return node
end

function Builders.color(...)
	local a = {...}
	local node, i = split("color", a)
	node.default = a[i]
	return node
end

function Builders.bind(...)
	local a = {...}
	local node, i = split("bind", a)
	node.default = a[i]
	return node
end

function Builders.text(...)
	local a = {...}
	local node, i = split("text", a)
	node.default = a[i]
	node.placeholder = a[i + 1]
	return node
end

function Builders.button(...)
	local a = {...}
	local node, i = split("button", a)
	node.onPress = a[i]
	return node
end

function Builders.note(id, text)
	local node = base("note", id, nil)
	node.label = nil
	node.text = text
	return node
end

function Builders.separator(id)
	return base("separator", id, nil)
end

--- group con azúcar: B.group("general", "General") { B.toggle(...), ... }
function Builders.group(id, label)
	return function(children)
		local node = base("group", id, label or prettify(id))
		node.children = children
		return node
	end
end

--- module con azúcar: B.module("killaura", "combat", "Killaura") { ... }
--- Después se le cuelgan los callbacks de siempre:
---   local m = B.module(...)... end
---   function m.onEnable() ... end
---   return m
function Builders.module(id, category, title)
	return function(nodes)
		return {
			id = id,
			category = category,
			title = title or prettify(id),
			spec = nodes,
		}
	end
end

return Builders
