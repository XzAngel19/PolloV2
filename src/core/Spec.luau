--[[
	Spec.luau — tipos del árbol declarado + validación.

	Un módulo NO construye UI: la describe. Este módulo es el contrato:

	- Todo nodo lleva un `id` explícito. Sin id, la validación lo rechaza.
	- El `id` es único dentro de su nivel (la ruta completa siempre es única).
	- Kinds conocidos; kind desconocido = rechazo.

	Las rutas que emite la validación son exactamente las que el inspector va
	a mostrar: panel/<categoría>/<módulo>/<nodo>.

	Este módulo es Lua puro: no toca Roblox. Lo cubren test/suites/.
]]

local Identity = plv_import("src/core/Identity.luau")

local Spec = {}

--- Kinds de nodo del paso 1 (docs/pollov2/arquitectura.md §1).
Spec.KINDS = {
	group = true,
	module = true,
	row = true,
	toggle = true,
	slider = true,
	range = true,
	dropdown = true,
	color = true,
	bind = true,
	text = true,
	button = true,
	separator = true,
	note = true,
}

--- Callbacks que un módulo puede declarar (arquitectura §8).
local CALLBACKS = {"onEnable", "onDisable", "onTick", "onChange"}

local function fail(errors, msg)
	errors[#errors + 1] = msg
end

-- -- validación de nodos -----------------------------------------------------

local function validateNode(node, parentPath, seen, errors)
	if type(node) ~= "table" then
		fail(errors, parentPath .. ": nodo que no es una tabla")
		return
	end

	-- Regla dura 1: id explícito.
	if type(node.id) ~= "string" or node.id == "" then
		fail(errors, (parentPath ~= "" and parentPath or "<raíz>") .. ": nodo sin id explícito (kind=" .. tostring(node.kind) .. ")")
		return -- sin id no hay ruta: no se puede seguir validando este nodo
	end
	if node.id:find("/", 1, true) then
		fail(errors, parentPath .. ": id con '/' prohibido: " .. node.id)
		return
	end

	-- Kind conocido.
	if type(node.kind) ~= "string" or not Spec.KINDS[node.kind] then
		fail(errors, parentPath .. "/" .. node.id .. ": kind desconocido: " .. tostring(node.kind))
	end

	-- Regla dura 2: la ruta completa es única (id único entre hermanos).
	local path = Identity.build(parentPath ~= "" and parentPath or nil, node.id)
	if seen[path] then
		fail(errors, "ruta duplicada: " .. path)
	end
	seen[path] = true

	-- Chequeos por kind (errores de autor, no de runtime).
	if node.kind == "slider" or node.kind == "range" then
		if type(node.min) ~= "number" or type(node.max) ~= "number" then
			fail(errors, path .. ": slider/range necesita min y max numéricos")
		elseif node.min >= node.max then
			fail(errors, path .. ": min (" .. node.min .. ") tiene que ser menor que max (" .. node.max .. ")")
		end
		if node.kind == "slider" and type(node.default) == "number" and type(node.min) == "number" and type(node.max) == "number" then
			if node.default < node.min or node.default > node.max then
				fail(errors, path .. ": default fuera de rango")
			end
		end
	end

	if node.kind == "dropdown" then
		if type(node.options) ~= "table" or #node.options == 0 then
			fail(errors, path .. ": dropdown sin opciones")
		else
			for i, opt in ipairs(node.options) do
				if type(opt) ~= "string" then
					fail(errors, path .. ": opción " .. i .. " no es string")
				end
			end
		end
	end

	-- Hijos declarados.
	local children = node.children
	if children ~= nil then
		if type(children) ~= "table" then
			fail(errors, path .. ": children no es una tabla")
		else
			for _, child in ipairs(children) do
				validateNode(child, path, seen, errors)
			end
		end
	end
end

-- -- validación de módulos ---------------------------------------------------

--- Valida UN módulo. Devuelve una lista de errores (vacía = válido).
--- Las rutas se construyen como panel/<categoría>/<módulo>/..., igual que en
--- el renderer, para que el error sea la dirección real de la pieza.
function Spec.validateModule(mod)
	local errors = {}

	if type(mod) ~= "table" then
		return {"módulo que no es una tabla"}
	end

	if type(mod.id) ~= "string" or mod.id == "" then
		fail(errors, "módulo sin id explícito")
		return errors
	end
	if mod.id:find("/", 1, true) then
		fail(errors, mod.id .. ": id con '/' prohibido")
		return errors
	end

	local category = mod.category or "misc"
	if type(category) ~= "string" or category == "" then
		fail(errors, mod.id .. ": category inválida")
		category = "misc"
	end

	if type(mod.title) ~= "string" or mod.title == "" then
		fail(errors, mod.id .. ": falta title (lo que se ve en la lista)")
	end

	if mod.spec ~= nil and type(mod.spec) ~= "table" then
		fail(errors, mod.id .. ": spec no es una tabla")
	end

	for _, cb in ipairs(CALLBACKS) do
		if mod[cb] ~= nil and type(mod[cb]) ~= "function" then
			fail(errors, mod.id .. ": " .. cb .. " no es una función")
		end
	end

	local base = Identity.build("panel", category)
	local modulePath = Identity.build(base, mod.id)
	local seen = {[modulePath] = true}

	if type(mod.spec) == "table" then
		for _, node in ipairs(mod.spec) do
			validateNode(node, modulePath, seen, errors)
		end
	end

	return errors
end

--- Valida una lista de módulos, incluido el choque de ids entre módulos
--- de la misma categoría. Devuelve lista de strings.
function Spec.validateAll(modules)
	local errors = {}
	local seen = {}
	for _, mod in ipairs(modules) do
		if type(mod) == "table" and type(mod.id) == "string" then
			local key = tostring(mod.category or "misc") .. "/" .. mod.id
			if seen[key] then
				fail(errors, "módulo duplicado: " .. key)
			else
				seen[key] = true
			end
			local errs = Spec.validateModule(mod)
			for _, e in ipairs(errs) do
				errors[#errors + 1] = mod.id .. ": " .. e
			end
		else
			fail(errors, "entrada de módulo inválida (¿falta id?)")
		end
	end
	return errors
end

-- -- defaults ------------------------------------------------------------------

--- Estado inicial de un módulo, derivado del spec. Solo valores, nada de UI.
---   toggle   → false si no dice default
---   slider   → default o min
---   range    → {low, high}
---   dropdown → default o la primera opción
---   color    → default (hex) o nil (el renderer usa el primer anclaje)
---   bind     → default (nombre de KeyCode) o nil
---   text     → default o ""
function Spec.collectDefaults(mod)
	local out = {}
	local function walk(nodes)
		for _, node in ipairs(nodes or {}) do
			local k = node.kind
			if k == "toggle" then
				out[node.id] = node.default == true
			elseif k == "slider" then
				out[node.id] = node.default or node.min or 0
			elseif k == "range" then
				local d = node.default
				if type(d) == "table" and type(d[1]) == "number" and type(d[2]) == "number" then
					out[node.id] = {d[1], d[2]}
				else
					out[node.id] = {node.min or 0, node.max or 100}
				end
			elseif k == "dropdown" then
				out[node.id] = node.default or (node.options and node.options[1]) or nil
			elseif k == "color" then
				out[node.id] = node.default
			elseif k == "bind" then
				out[node.id] = node.default
			elseif k == "text" then
				out[node.id] = node.default or ""
			end
			if node.children then
				walk(node.children)
			end
		end
	end
	walk(mod.spec)
	return out
end

return Spec
