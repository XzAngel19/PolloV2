-- ============================================================================
-- PolloV2 · bundle de un solo archivo (generado por tools/bundle.py)
-- NO EDITAR A MANO — se regenera en cada commit.
--
-- Pegar entero en el executor. RightShift/logo abre el menú, Ctrl+K busca.
-- ============================================================================

local __src = {}
__src["src/Main.luau"] = [=[
--[[
	Main.luau — ensambla el menú.

	Flujo: cargar módulos → validar specs (el renderer rechaza lo inválido,
	acá se avisa con la ruta exacta del problema) → construir UI → devolver
	un handle con shutdown().

	Re-ejecutar el loader llama shutdown() del handle anterior: dos menús
	a la vez no existe, ni siquiera por accidente.
]]

local Spec = plv_import("src/core/Spec.luau")
local Renderer = plv_import("src/ui/Renderer.luau")
local Panel = plv_import("src/ui/Panel.luau")
local Dock = plv_import("src/ui/Dock.luau")
local Icons = plv_import("src/ui/Icons.luau")
local Widgets = plv_import("src/ui/Widgets.luau")
local Input = plv_import("src/platform/Input.luau")

local Main = {}

-- Registro: src/modules/index.lua lista las rutas. Agregar un módulo =
-- crear el archivo en su categoría + una línea en el índice.
local function loadModules()
	local modules, errors = {}, {}
	local okIdx, index = pcall(plv_import, "src/modules/index.lua")
	if not okIdx then
		return {}, {"index.lua: " .. tostring(index)}
	end
	for _, rel in ipairs(index) do
		local path = "src/modules/" .. rel .. ".lua"
		local ok, mod = pcall(plv_import, path)
		if not ok then
			table.insert(errors, path .. ": " .. tostring(mod))
		else
			local errs = Spec.validateModule(mod)
			if #errs == 0 then
				table.insert(modules, mod)
			else
				for _, e in ipairs(errs) do
					table.insert(errors, e)
				end
			end
		end
	end
	return modules, errors
end

local function parentGui(gui)
	local ok = pcall(function()
		gui.Parent = (gethui and gethui()) or game:GetService("CoreGui")
	end)
	if not ok then
		gui.Parent = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
	end
end

function Main.start()
	local RunService = game:GetService("RunService")

	local gui = Instance.new("ScreenGui")
	gui.Name = "PolloV2"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- on top: por encima del topbar de Roblox (DisplayOrder alto en CoreGui)
	local okDO = pcall(function()
		gui.DisplayOrder = 2147483647
	end)
	if not okDO then
		pcall(function()
			gui.DisplayOrder = 999999999
		end)
	end
	parentGui(gui)

	-- ¿celular? táctil y sin teclado → la cortina + dock; en PC nada flota
	local UserInputService = game:GetService("UserInputService")
	local isTouch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

	local modules, errors = loadModules()
	for _, e in ipairs(errors) do
		warn("[PolloV2] " .. e)
	end

	-- estado: lo que el spec declara como default; nada más
	local state = {}
	local enabled = {}
	local byId = {}
	for _, mod in ipairs(modules) do
		state[mod.id] = Spec.collectDefaults(mod)
		enabled[mod.id] = false
		byId[mod.id] = mod
	end

	-- Heartbeat solo mientras haya algo habilitado con onTick. Menú
	-- cerrado sin módulos activos → cero loops.
	local hbConn = nil
	local function refreshHeartbeat()
		local any = false
		for _, m in ipairs(modules) do
			if enabled[m.id] and m.onTick then
				any = true
				break
			end
		end
		if any and not hbConn then
			hbConn = RunService.Heartbeat:Connect(function(dt)
				for _, m in ipairs(modules) do
					if enabled[m.id] and m.onTick then
						local ok, err = pcall(m.onTick, dt)
						if not ok then
							warn(("[PolloV2] %s.onTick: %s"):format(m.id, tostring(err)))
						end
					end
				end
			end)
		elseif not any and hbConn then
			hbConn:Disconnect()
			hbConn = nil
		end
	end

	-- host: la única puerta entre el renderer y el estado de los módulos
	local host = {modules = modules}
	local enabledListeners = {} -- suscriptores globales (panel, pegatinas, …)

	function host.isEnabled(mod)
		return enabled[mod.id] == true
	end
	function host.activeCount()
		local n = 0
		for _, on in pairs(enabled) do
			if on then
				n = n + 1
			end
		end
		return n
	end
	function host.onEnabledChange(fn)
		table.insert(enabledListeners, fn)
		return function()
			for i, f in ipairs(enabledListeners) do
				if f == fn then
					table.remove(enabledListeners, i)
					break
				end
			end
		end
	end
	local function fireEnabled(mod)
		for _, fn in ipairs(enabledListeners) do
			pcall(fn, mod)
		end
	end
	function host.setEnabled(mod, on)
		if enabled[mod.id] == on then
			return
		end
		enabled[mod.id] = on
		local cb = on and mod.onEnable or mod.onDisable
		if cb then
			local ok, err = pcall(cb)
			if not ok then
				warn(("[PolloV2] %s: %s"):format(mod.id, tostring(err)))
			end
		end
		refreshHeartbeat()
		fireEnabled(mod)
	end
	function host.toggle(mod)
		host.setEnabled(mod, not enabled[mod.id])
	end
		-- keybinds: el usuario los pone (recuadrito en la fila del módulo).
	host.recording = nil
	local bindListeners = {}
	function host.startBind(mod)
		host.recording = mod
		for _, fn in ipairs(bindListeners) do
			pcall(fn)
		end
	end
	function host.stopBind()
		host.recording = nil
		for _, fn in ipairs(bindListeners) do
			pcall(fn)
		end
	end
	function host.setBind(mod, keyName)
		mod.bind = keyName -- nil = limpiar
	end
	function host.onBindsChange(fn)
		table.insert(bindListeners, fn)
		return function()
			for i, f in ipairs(bindListeners) do
				if f == fn then
					table.remove(bindListeners, i)
					break
				end
			end
		end
	end

	function host.getValue(mod, nodeId)
		return state[mod.id][nodeId]
	end
	function host.setValue(mod, nodeId, v)
		state[mod.id][nodeId] = v
		if mod.onChange then
			-- tercer argumento: si el módulo está activo (para retocar en vivo)
			local ok, err = pcall(mod.onChange, nodeId, v, enabled[mod.id])
			if not ok then
				warn(("[PolloV2] %s.onChange: %s"):format(mod.id, tostring(err)))
			end
		end
	end

	local widgets = Widgets.new(gui)
	widgets:bindHost(host)

	-- La UI es reconstruible: cambiar de tema (o futuro paso 2 completo)
	-- tira el árbol y lo vuelve a crear. El ESTADO (valores, módulos
	-- activos, corazón latiente) no se toca.
	local ui = {panel = nil, dock = nil, detachPanel = nil}

	local function buildUI()
		for _, ch in ipairs(gui:GetChildren()) do
			ch:Destroy()
		end
		Renderer.cleanup()
		if ui.detachPanel then
			pcall(ui.detachPanel)
			ui.detachPanel = nil
		end
		-- pegatinas: destruir y volver a prender las que estaban visibles
		local openStickers = {}
		for _, def in ipairs(widgets:list()) do
			if widgets:isVisible(def.id) then
				table.insert(openStickers, def.id)
			end
		end
		widgets:cleanup()

		Icons.ensure()
		ui.panel = Panel.new(gui, host, widgets, {touch = isTouch})
		ui.detachPanel = ui.panel.detach
		if isTouch then
			ui.dock = Dock.new(gui, {
				onToggle = function()
					if ui.panel then
						ui.panel:setVisible(not ui.panel:isVisible())
					end
				end,
			})
		else
			ui.dock = nil -- en PC no flota nada: RightShift y nada más
		end
		for _, id in ipairs(openStickers) do
			if not widgets:isVisible(id) then
				widgets:toggle(id)
			end
		end
	end

	local stopTheme = plv_import("src/core/Theme.luau").onChange(buildUI)
	buildUI()

	local stopInput = Input.start({
		onKey = function(keyName)
			if host.recording then
				-- grabando un bind: Esc limpia, otra tecla asigna
				if keyName == "Escape" then
					host.setBind(host.recording, nil)
				else
					host.setBind(host.recording, keyName)
				end
				host.stopBind()
				return
			end
			-- solo los binds que el USUARIO configuró
			for _, m in ipairs(modules) do
				if m.bind and tostring(m.bind):upper() == keyName then
					host.toggle(m)
					return
				end
			end
		end,
		toggleMenu = function()
			if ui.panel then
				ui.panel:setVisible(not ui.panel:isVisible())
			end
		end,
		focusSearch = function()
			if ui.panel then
				ui.panel:focusSearch()
			end
		end,
	})

	local function shutdown()
		for id, on in pairs(enabled) do
			if on and byId[id].onDisable then
				pcall(byId[id].onDisable)
			end
		end
		if hbConn then
			hbConn:Disconnect()
		end
		-- el mundo vuelve a como estaba, siempre
		pcall(function()
			plv_import("src/game/World.luau").restore()
		end)
		stopTheme()
		widgets:cleanup()
		stopInput()
		Renderer.cleanup()
		gui:Destroy()
	end

	print("[PolloV2] listo — barra superior on-top + ventanas + pegatinas + mundo.")
	print("[PolloV2] RightShift: abrir (en celular: tira de la pestaña dorada hacia abajo) · Ctrl+K: buscar · fila: activa · +: opciones · punto dorado: tema.")
	if #errors > 0 then
		warn(("[PolloV2] %d problema(s) de spec rechazados (ver arriba)."):format(#errors))
	end

	return {shutdown = shutdown, gui = gui, panel = panel, host = host}
end

return Main
]=]

__src["src/core/Builders.luau"] = [=[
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
]=]

__src["src/core/Identity.luau"] = [=[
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
]=]

__src["src/core/Spec.luau"] = [=[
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
]=]

__src["src/core/Theme.luau"] = [=[
--[[
	Theme.luau — el tema es dato, no código (idea.md).

	Paleta intercambiable: TODO el UI lee colores por nombre (C.raised,
	C.accent…) y este módulo los resuelve contra el tema activo. Cambiar de
	tema = cambiar la tabla, no tocar componentes.

	Garantías heredadas de la idea:
	- La paleta es curada: ni acá entra #FFFFFF, ni #000000, ni un primario.
	  El gate check_palette.py también vigila ESTE archivo.
	- El tema lleva solo apariencia. Nunca config de módulos ni keybinds.

	Nota de roadmap: esto es el paso 2 a nivel token (paleta completa de un
	intercambio). La granularidad por ROL con overrides por path llega con
	Resolve + inspector (paso 3–4) sin romper esta API: Theme.get("raised")
	queda como el piso de fábrica de cada rol.

	Temas:
	- nocturno: el neutro de fábrica (oscuro, esmeralda).
	- angelico: marfil + dorado. Luz curada, no blanco puro.
]]

local Styles = plv_import("src/ui/Styles.luau")

local Theme = {}

-- fábrica: el curado oscuro del doc
local nocturno = {}
for k, v in pairs(Styles.colors) do
	nocturno[k] = v
end
nocturno.cta = "EDEDEF"    -- en nocturno los botones son BLANCOS
nocturno.silver = "9FB3C8"

--[[
	Angelico — luz sin #FFFFFF:
	  panel  marfil cálido     raised  casi-blanco cremoso (jamás puro)
	  line   pelo de arena     bone    carbón cálido para texto
	  ash    gris dorado       accent  ámbar (el oro de la casa)
]]
local angelico = {
	void = "E6E1D5",
	panel = "F6F4EE",
	raised = "FDFCF8",
	line = "D9D2C4",
	bone = "2E2A23",
	ash = "7E7567",
	accent = "F59E0B", -- ámbar: el oro curado
	accentDim = "B45309",
	danger = "E11D48",
	success = "059669",
	cta = "F59E0B",    -- botones: NARANJA (regla del usuario)
	silver = "9FB3C8", -- inactivos: plata azulada fría
}

Theme.palettes = {
	{key = "angelico", label = "Angélico", tokens = angelico},
	{key = "nocturno", label = "Nocturno", tokens = nocturno},
}

local active = Theme.palettes[1]
local listeners = {}

function Theme.current()
	return active.key
end

function Theme.list()
	local out = {}
	for _, t in ipairs(Theme.palettes) do
		table.insert(out, t.key)
	end
	return out
end

function Theme.label(key)
	for _, t in ipairs(Theme.palettes) do
		if t.key == key then
			return t.label
		end
	end
	return key
end

--- Resuelve un nombre de color contra el tema activo.
--- Pánico explícito si falta (mejor que un naranja silencioso).
function Theme.get(token)
	local v = active.tokens[token]
	assert(v ~= nil, "Theme: token desconocido '" .. tostring(token) .. "' en tema " .. active.key)
	return v
end

--- Proxy para el UI: C.accent == Theme.get("accent") en el tema vigente.
Theme.colors = setmetatable({}, {
	__index = function(_, k)
		return Theme.get(k)
	end,
	__newindex = function()
		error("Theme.colors es de solo lectura — el tema se cambia con Theme.set()", 2)
	end,
})

function Theme.set(key)
	for _, t in ipairs(Theme.palettes) do
		if t.key == key then
			if active.key == key then
				return
			end
			active = t
			for _, fn in ipairs(listeners) do
				pcall(fn, key)
			end
			print("[PolloV2] tema → " .. t.label)
			return
		end
	end
	error("Theme: tema desconocido '" .. tostring(key) .. "'")
end

--- Siguiente en la lista (para el ciclador del riel).
function Theme.next()
	local i = 1
	for n, t in ipairs(Theme.palettes) do
		if t.key == active.key then
			i = n
			break
		end
	end
	local nxt = Theme.palettes[(i % #Theme.palettes) + 1]
	Theme.set(nxt.key)
end

function Theme.onChange(fn)
	table.insert(listeners, fn)
	return function()
		for i, f in ipairs(listeners) do
			if f == fn then
				table.remove(listeners, i)
				break
			end
		end
	end
end

return Theme
]=]

__src["src/game/Bridge.luau"] = [=[
--[[
	Bridge.luau — game support, no forks (no-negociable #3).

	Un juego se adapta en UN SOLO archivo: describe lo que tiene (scan) y cómo
	se usa (press). Los módulos universales lo consumen sin saber en qué juego
	están. Nunca un segundo KillAura por juego: se escribe otra fuente.

	Para adaptar Pollo a un juego nuevo:

	  1. Copiá src/game/sources/ejemplo.lua como sources/<juego>.lua
	  2. Poné su PlaceId (o una función `match()` si el id rota)
	  3. Completá scan() y press()
	  4. Listo. Ningún módulo cambia.

		lua
	-- dentro de un módulo
	local Bridge = plv_import("src/game/Bridge.luau")
	local src = Bridge.current()
	for _, t in ipairs(src.scan()) do
		-- t = {label = "nombre legible", instance = lo que el juego use}
	end
	src.press(t.label, t.instance) → true si el juego aceptó la acción
		lua

	`press` recibe el target cuando el que llama lo tiene — sin eso no se
	puede unificar un KillAura, y en ARandomMenu ese detalle costó tres
	intentos.
]]

local Bridge = {}

local byPlace = {} -- [placeId: number] = source
local matchers = {} -- { fn(game) → boolean, source }
local universal = nil

--- Registra una fuente. placeId number, o nil + match fn para ids que rotan.
function Bridge.register(placeId, source, match)
	assert(type(source) == "table" and type(source.scan) == "function" and type(source.press) == "function",
		"Bridge.register: la fuente necesita scan() y press()")
	if placeId then
		byPlace[placeId] = source
	elseif match then
		table.insert(matchers, {match = match, source = source})
	end
end

--- La fuente que aplica al juego actual. Nunca nil: cae en universal.
function Bridge.current()
	local ok, placeId = pcall(function()
		return game.PlaceId
	end)
	if ok and byPlace[placeId] then
		return byPlace[placeId]
	end
	for _, m in ipairs(matchers) do
		local mok, hit = pcall(m.match, game)
		if mok and hit then
			return m.source
		end
	end
	if not universal then
		universal = plv_import("src/game/sources/universal.lua")
	end
	return universal
end

--- Universals explícitos (para tests y overrides razonados).
function Bridge.setUniversal(source)
	universal = source
end

return Bridge
]=]

__src["src/game/World.luau"] = [=[
--[[
	World.luau — la puerta a la estética DEL MUNDO (no del menú).

	Cielo, filtros de color, niebla, packs: eso es apariencia del juego,
	client-side. Los módulos NO crean estas instancias directamente — pasan
	por acá — porque dos reglas se cuidan en un solo lugar:

	  1. Restaurar: todo lo aplicado sabe volver atrás. disable = el juego
	     queda como estaba. Nada de efectos zombie ni cielos que se quedan.
	  2. Presupuesto: los efectos del mundo entran al mismo techo duro que
	     los del menú cuando Effects/Budget aterrice (paso 6). Ya quedan
	     contados acá con `cost`.

	Los módulos llaman World.applyX(...) / World.restore(...); nunca
	Instance.new contra Lighting desde un módulo (lo vigila el gate).
]]

local World = {}

-- lazy: los tests corren esto sin Roblox (y los presets son dato puro)
local function L()
	return game:GetService("Lighting")
end

-- Lo que tenemos aplicado, para restaurar después. Cada entrada sabe
-- deshacerse.
local applied = {} -- [key] = {cleanup = fn, cost = number, desc = string}

--- Qué está aplicado ahora (para debug/inspector futuro).
function World.applied()
	local out = {}
	for key, a in pairs(applied) do
		table.insert(out, {key = key, cost = a.cost, desc = a.desc})
	end
	return out
end

------------------------------------------------ filtros de color

-- Presets curados — salen de la misma paleta que el menú, nunca de
-- primarios. Los sliders del módulo los pisan a gusto.
World.FILTER_PRESETS = {
	normal = {brightness = 0, contrast = 0, saturation = 0, tint = nil, fog = 0},
	nocturno = {brightness = -0.04, contrast = 0.08, saturation = -0.2, tint = "2563EB", fog = 0.35},
	cine = {brightness = 0, contrast = 0.12, saturation = 0.1, tint = "F59E0B", fog = 0.1},
	frio = {brightness = 0.01, contrast = 0.05, saturation = -0.1, tint = "3B82F6", fog = 0.2},
	calido = {brightness = 0.01, contrast = 0.04, saturation = 0.12, tint = "EA7C47", fog = 0.05},
	gris = {brightness = -0.01, contrast = 0.1, saturation = -1, tint = nil, fog = 0},
}

local function hexToC3(hex)
	hex = tostring(hex):gsub("#", "")
	return Color3.fromRGB(
		tonumber(hex:sub(1, 2), 16) or 0,
		tonumber(hex:sub(3, 4), 16) or 0,
		tonumber(hex:sub(5, 6), 16) or 0
	)
end

--- Aplica (o reemplaza) el filtro de cámara. props sigue FILTER_PRESETS.
--- Restaurable: World.restore("filtro") deja Lighting como estaba.
function World.applyFilter(props)
	local key = "filtro"
	if not applied[key] then
		-- guardar y SACAR los efectos originales (si no, se apilan con los nuestros)
		applied[key] = {cleanup = nil, cost = 1, desc = "ColorCorrection + Atmosphere"}
		local cc = L():FindFirstChildOfClass("ColorCorrectionEffect")
		local at = L():FindFirstChildOfClass("Atmosphere")
		if cc then cc.Parent = nil end
		if at then at.Parent = nil end
		applied[key].cleanup = function()
			local ours = L():FindFirstChild("PolloV2_FX")
			if ours then ours:Destroy() end
			local fog = L():FindFirstChild("PolloV2_Fog")
			if fog then fog:Destroy() end
			if cc then cc.Parent = L() end
			if at then at.Parent = L() end
		end
	end

	local fx = L():FindFirstChild("PolloV2_FX")
	if not fx then
		fx = Instance.new("ColorCorrectionEffect")
		fx.Name = "PolloV2_FX"
		fx.Parent = L()
	end
	fx.Brightness = props.brightness or 0
	fx.Contrast = props.contrast or 0
	fx.Saturation = props.saturation or 0
	fx.TintColor = props.tint and hexToC3(props.tint) or hexToC3("EDEDEF") -- hueso, nunca blanco puro

	local fogAmount = props.fog or 0
	local atm = L():FindFirstChild("PolloV2_Fog")
	if not atm then
		atm = Instance.new("Atmosphere")
		atm.Name = "PolloV2_Fog"
		atm.Parent = L()
	end
	atm.Density = 0.25 + fogAmount * 0.5
	atm.Offset = 0
	atm.Color = hexToC3("3B82F6")
	atm.Decay = hexToC3("1C1C1F")
	if fogAmount <= 0 then
		atm.Density = 0.25
		atm.Offset = 0.5
	end
end

------------------------------------------------ cielo

--- Aplica un sky por asset ids (las 6 caras). Restaurable.
function World.applySky(ids)
	local key = "cielo"
	if not applied[key] then
		local originales = {}
		for _, s in ipairs(L():GetChildren()) do
			if s:IsA("Sky") then
				table.insert(originales, s)
				s.Parent = nil
			end
		end
		applied[key] = {
			cost = 1,
			desc = "Sky custom",
			cleanup = function()
				local ours = L():FindFirstChild("PolloV2_Sky")
				if ours then ours:Destroy() end
				for _, s in ipairs(originales) do
					s.Parent = L()
				end
			end,
		}
	end

	local sky = L():FindFirstChild("PolloV2_Sky")
	if not sky then
		sky = Instance.new("Sky")
		sky.Name = "PolloV2_Sky"
		sky.Parent = L()
	end
	sky.SkyboxBk = ids.bk or ""
	sky.SkyboxDn = ids.dn or ""
	sky.SkyboxFt = ids.ft or ""
	sky.SkyboxLf = ids.lf or ""
	sky.SkyboxRt = ids.rt or ""
	sky.SkyboxUp = ids.up or ""
end

------------------------------------------------ restaurar

--- Restaura UNA cosa (key = "cielo" | "filtro") o TODO (key = nil).
function World.restore(key)
	if key then
		local a = applied[key]
		if a and a.cleanup then
			pcall(a.cleanup)
		end
		applied[key] = nil
		return
	end
	for k, a in pairs(applied) do
		if a.cleanup then
			pcall(a.cleanup)
		end
		applied[k] = nil
	end
end

return World
]=]

__src["src/game/sources/ejemplo.lua"] = [=[
--[[
	ejemplo.lua — PLANTILLA para adaptar un juego. Copiala como
	sources/<juego>.lua, poné el PlaceId real y completá scan/press.

	No registra nada (placeId = 0 no existe): es copiable, no cargable.
	Un módulo universal (Killaura, AutoFarm, ...) consume esto sin cambios.
]]

local Bridge = plv_import("src/game/Bridge.luau")

local PLACE_ID = 0 -- ← el PlaceId del juego (de la URL de Roblox)

local source = {
	name = "ejemplo",

	--- Devuelve objetivos como {label, instance}:
	--- lo que hay (opciones de un shop, jugadores válidos, botones del juego).
	scan = function()
		local out = {}
		-- ejemplo: jugadores vivos con equipo distinto
		-- for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
		--     if p ~= game:GetService("Players").LocalPlayer and p.Character then
		--         table.insert(out, {label = p.Name, instance = p.Character})
		--     end
		-- end
		return out
	end,

	--- Usa UNO de los objetivos. `target` es exactamente el instance que
	--- devolvió scan() (el que llama lo tiene; la fuente no re-escanea).
	--- Devuelve true si la acción se hizo.
	press = function(label, target)
		-- ejemplo: click en un botón del juego cuyo texto es `label`
		return false
	end,
}

if PLACE_ID ~= 0 then
	Bridge.register(PLACE_ID, source)
end

return source
]=]

__src["src/game/sources/universal.lua"] = [=[
--[[
	universal.lua — la fuente de último recurso.

	No sabe nada del juego: no escanea nada y no puede presionar nada. Los
	módulos que la usen simplemente no encuentran objetivos (y su onTick lo
	maneja tranquilo). Es el piso, no un error.
]]

return {
	name = "universal",

	scan = function()
		return {}
	end,

	press = function(_label, _target)
		return false
	end,
}
]=]

__src["src/modules/combat/killaura.lua"] = [=[
--[[
	Killaura — módulo de ejemplo.

	Declarado con los builders (src/core/Builders.luau): esto ES la tabla de
	la arquitectura §1, solo que escrita sin ruido. Los callbacks imprimen;
	la lógica de juego llega en el paso 8 (GameSource).

	Contrato vigente: ni instancias, ni colores, ni hooks
	(tools/check_module_contract.py).
]]

local B = plv_import("src/core/Builders.luau")

local m = B.module("killaura", "combat", "Killaura") {
	B.slider("reach", "Reach", 5, 30, 12),
	B.slider("hitmin", "Hitreg min", 1, 40, 35),
	B.slider("hitmax", "Hitreg max", 1, 40, 36),
	B.slider("targets", "Max targets", 1, 5, 1),
	B.toggle("team", "Team check", true),
}

m.description = "Spec de muestra. No pega a nada todavía; solo imprime."

function m.onEnable()
	print("[PolloV2] killaura → ON")
end

function m.onDisable()
	print("[PolloV2] killaura → OFF")
end

function m.onTick(dt)
	-- paso 1: sin lógica de juego
end

function m.onChange(id, value)
	print(("[PolloV2] killaura.%s = %s"):format(id, tostring(value)))
end

return m
]=]

__src["src/modules/index.lua"] = [=[
--[[
	index.lua — qué módulos carga el menú.

	Agregar un módulo = crear el archivo en su categoría + una línea acá.
	(Con el loader HTTP no se puede listar un directorio; el índice es la
	versión honesta de "descubrimiento automático".)
]]

return {
	"combat/killaura",
	"movement/speed",
	"visual/esp",
	"world/filtros",
	"world/sky",
	"misc/antiafk",
}
]=]

__src["src/modules/misc/antiafk.lua"] = [=[
--[[
	AntiAFK — muestra note / group / slider / button / separator.
	Sin lógica de juego hasta el paso 8.
]]

local B = plv_import("src/core/Builders.luau")

local m = B.module("antiafk", "misc", "AntiAFK") {
	B.note("aviso", "Esto es un spec: no toca el juego todavía. Sirve para probar todos los kinds del árbol."),
	B.group("general", "General") {
		B.toggle("warn", "Avisar en consola", true),
		B.slider("interval", "Intervalo (s)", 10, 300, 60, 5),
	},
	B.separator("sep1"),
	B.button("test", "Probar", function()
		print("[PolloV2] antiafk: click — el botón funciona")
	end),
}

function m.onEnable()
	print("[PolloV2] antiafk → ON")
end

function m.onDisable()
	print("[PolloV2] antiafk → OFF")
end

function m.onChange(id, value)
	print(("[PolloV2] antiafk.%s = %s"):format(id, tostring(value)))
end


return m
]=]

__src["src/modules/movement/speed.lua"] = [=[
--[[
	Speed — muestra slider / bind / toggle / text.
	Sin lógica de juego hasta el paso 8.
]]

local B = plv_import("src/core/Builders.luau")

local m = B.module("speed", "movement", "Speed") {
	B.slider("speed", "Velocidad", 16, 120, 16),
	B.bind("hotkey", "Tecla rápida"),
	B.toggle("aironly", "Solo en el aire", false),
	B.text("nickname", "Apodo en HUD", "", "ej. flash"),
}

m.description = "Mueve al personaje en el paso 8. Hoy solo declara su spec."

function m.onEnable()
	print("[PolloV2] speed → ON")
end

function m.onDisable()
	print("[PolloV2] speed → OFF")
end

function m.onChange(id, value)
	print(("[PolloV2] speed.%s = %s"):format(id, tostring(value)))
end

return m
]=]

__src["src/modules/visual/esp.lua"] = [=[
--[[
	ESP — muestra toggle / dropdown / color / range.
	Sin lógica de juego hasta el paso 8.
]]

local B = plv_import("src/core/Builders.luau")

local m = B.module("esp", "visual", "ESP") {
	B.toggle("players", "Jugadores", true),
	B.toggle("tracers", "Tracers", false),
	B.dropdown("style", "Estilo", {"Caja", "Esqueleto", "Nombre"}, "Caja"),
	B.color("accent", "Color"),
	B.range("distance", "Distancia", 0, 500, 25, 250, 5),
}

m.description = "Dibuja en el paso 8. Hoy solo declara su spec."

function m.onEnable()
	print("[PolloV2] esp → ON")
end

function m.onDisable()
	print("[PolloV2] esp → OFF")
end

function m.onChange(id, value)
	if type(value) == "table" then
		value = tostring(value[1]) .. " – " .. tostring(value[2])
	end
	print(("[PolloV2] esp.%s = %s"):format(id, tostring(value)))
end

return m
]=]

__src["src/modules/world/filtros.lua"] = [=[
--[[
	Filtros — la primera pieza de estética del mundo que ya funciona.

	Presets curados (salen de la paleta, nunca de primarios) + sliders para
	retocar. Todo client-side, todo restaurable: al desactivar, Lighting
	vuelve a estar EXACTAMENTE como estaba (World cuida eso, no el módulo).
]]

local B = plv_import("src/core/Builders.luau")
local World = plv_import("src/game/World.luau")

local PRESETS = {"normal", "nocturno", "cine", "frio", "calido", "gris"}

local valores = {
	preset = "nocturno",
	brillo = 0,
	contraste = 0,
	saturacion = 0,
	tonalidad = nil,
	neblina = 0,
}

local function aplicar()
	local p = {}
	for k, v in pairs(World.FILTER_PRESETS[valores.preset] or World.FILTER_PRESETS.normal) do
		p[k] = v
	end
	-- los sliders pisan al preset (0 = "lo que diga el preset")
	if valores.brillo ~= 0 then p.brightness = valores.brillo / 100 end
	if valores.contraste ~= 0 then p.contrast = valores.contraste / 100 end
	if valores.saturacion ~= 0 then p.saturation = valores.saturacion / 100 end
	if valores.tonalidad then p.tint = valores.tonalidad end
	if valores.neblina ~= 0 then p.fog = valores.neblina / 100 end
	World.applyFilter(p)
end

local m = B.module("filtros", "world", "Filtros") {
	B.dropdown("preset", "Preset", PRESETS, "nocturno"),
	B.slider("brillo", "Brillo", -50, 50, 0),
	B.slider("contraste", "Contraste", -50, 50, 0),
	B.slider("saturacion", "Saturación", -100, 100, 0),
	B.color("tonalidad", "Tonalidad"),
	B.slider("neblina", "Neblina", 0, 100, 0),
}

m.description = "Color del juego, client-side. Al apagar se restaura todo."

function m.onEnable()
	-- valores declarados → estado local → mundo
	aplicar()
end

function m.onDisable()
	World.restore("filtro")
end

function m.onChange(id, value, isActive)
	valores[id] = value
	if isActive then
		aplicar() -- retocar en vivo, como el tema
	end
end

return m
]=]

__src["src/modules/world/sky.lua"] = [=[
--[[
	Cielo — skybox custom por asset ids, desde el cliente.

	Pegás los ids de las 6 caras (enum SkyboxBk/Dn/Ft/Lf/Rt/Up de cualquier
	skybox existente, o assets propios subidos por vos). Al desactivar, el
	cielo original del juego vuelve solo.

	El plan de packs completos (texturas del mapa, sonidos) está en
	docs/pollov2/plan-estetica.md — necesita writefile/getcustomasset y es
	su propio paso.
]]

local B = plv_import("src/core/Builders.luau")
local World = plv_import("src/game/World.luau")

local caras = {bk = "", dn = "", ft = "", lf = "", rt = "", up = ""}

local function aplicar()
	World.applySky(caras)
end

local m = B.module("sky", "world", "Cielo") {
	B.note("como", "Pegá los asset ids de las 6 caras (rbxassetid://... o un número). Podés sacarlos de cualquier Sky existente."),
	B.text("ft", "Frente (SkyboxFt)", "", "rbxassetid://…"),
	B.text("bk", "Atrás (SkyboxBk)", "", "rbxassetid://…"),
	B.text("lf", "Izquierda (SkyboxLf)", "", "rbxassetid://…"),
	B.text("rt", "Derecha (SkyboxRt)", "", "rbxassetid://…"),
	B.text("up", "Arriba (SkyboxUp)", "", "rbxassetid://…"),
	B.text("dn", "Abajo (SkyboxDn)", "", "rbxassetid://…"),
	B.separator("sep1"),
	B.button("aplicar", "Aplicar cielo", function()
		if caras.ft ~= "" or caras.bk ~= "" then
			aplicar()
			print("[PolloV2] cielo aplicado")
		else
			print("[PolloV2] cargá al menos una cara antes de aplicar")
		end
	end),
}

m.description = "Skybox propio, client-side. Al apagar vuelve el del juego."

function m.onEnable()
	if caras.ft ~= "" or caras.bk ~= "" then
		aplicar()
	end
end

function m.onDisable()
	World.restore("cielo")
end

local CARAS = {ft = true, bk = true, lf = true, rt = true, up = true, dn = true}
function m.onChange(id, value, _isActive)
	if CARAS[id] and type(value) == "string" then
		-- aceptar "12345" como rbxassetid://12345
		if value ~= "" and not value:match("^rbxassetid://") and tonumber(value) then
			value = "rbxassetid://" .. value
		end
		caras[id] = value
		-- si el cielo está aplicado, retocar en vivo
		local aplicado = false
		for _, a in ipairs(World.applied()) do
			if a.key == "cielo" then
				aplicado = true
			end
		end
		if aplicado then
			aplicar()
		end
	end
end

return m
]=]

__src["src/platform/Input.luau"] = [=[
--[[
	Input.luau — atajos globales del menú (desktop).

	RightShift  → abrir/cerrar el menú
	Ctrl+K      → enfocar la búsqueda
	onKey(name) → binds del usuario (vacíos por defecto; él los asigna)

	Devuelve una función de cleanup: menú desinstalado → cero listeners.
]]

local UserInputService = game:GetService("UserInputService")

local Input = {}

Input.TOGGLE_KEY = Enum.KeyCode.RightShift

function Input.start(opts)
	local conn = UserInputService.InputBegan:Connect(function(io, gameProcessed)
		if gameProcessed then
			return -- escribiendo en la búsqueda, chat, etc.
		end
		if io.KeyCode == Input.TOGGLE_KEY and opts.toggleMenu then
			opts.toggleMenu()
		elseif io.KeyCode == Enum.KeyCode.K and opts.focusSearch then
			local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
				or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
			if ctrl then
				opts.focusSearch()
			end
		elseif opts.onKey and UserInputService:GetFocusedTextBox() == nil then
			opts.onKey(io.KeyCode.Name)
		end
	end)

	return function()
		conn:Disconnect()
	end
end

return Input
]=]

__src["src/platform/Loader.luau"] = [=[
--[[
	Loader.luau — entrada para executors (HTTP, archivo por archivo).

	Cada archivo de src/ se baja de raw.githubusercontent.com y se compila
	con loadstring. `plv_import` es el require del proyecto: cachea por path
	y es el mismo mecanismo que usa el bundle embebido.

	En desarrollo el cache-buster evita el CDN de raw (~5 min de TTL), así
	el ciclo de feedback es "pushear → ejecutar", no "pushear → esperar".
]]

local BASE = "https://raw.githubusercontent.com/XzAngel19/PolloV2/arena/01a041b8-pollov2/"
local NOCACHE = true -- mientras estamos en paso 1

local env = (getgenv and getgenv()) or _G

local function httpGet(url)
	if NOCACHE then
		url = url .. (url:find("?", 1, true) and "&" or "?") .. "nc=" .. tostring(math.floor(os.clock() * 1e6))
	end
	local ok, res = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(res) == "string" and #res > 0 then
		return res
	end
	local req = (syn and syn.request) or (http and http.request) or http_request or request
	assert(req, "PolloV2: este executor no tiene HttpGet ni request")
	local r = req({Url = url, Method = "GET"})
	assert(r and r.StatusCode and r.StatusCode < 400, "PolloV2: HTTP " .. tostring(r and r.StatusCode) .. " en " .. url)
	return r.Body
end

local cache = {}
local loading = {}

local function plv_import(path)
	if cache[path] ~= nil then
		return cache[path]
	end
	assert(not loading[path], "PolloV2: import circular en " .. path)
	loading[path] = true
	local src = httpGet(BASE .. path)
	local fn, err = loadstring(src, "@PolloV2/" .. path)
	assert(fn, "PolloV2: error compilando " .. path .. ": " .. tostring(err))
	local mod = fn()
	cache[path] = mod
	loading[path] = nil
	return mod
end
env.plv_import = plv_import
env.plv_base = BASE -- para Icons (PNGs)

-- re-ejecutar el loader nunca deja dos menús vivos
local prev = rawget(env, "PolloV2")
if type(prev) == "table" and prev.shutdown then
	pcall(prev.shutdown)
end

local ok, result = pcall(function()
	pcall(function()
		plv_import("src/ui/Icons.luau").ensure() -- iconos PNG (best-effort)
	end)
	local Main = plv_import("src/Main.luau")
	return Main.start()
end)

if not ok then
	warn("[PolloV2] falló la carga: " .. tostring(result))
	return nil
end

env.PolloV2 = result
return result
]=]

__src["src/ui/CategoryWindow.luau"] = [=[
--[[
	CategoryWindow.luau — la ventana flotante genérica.

	La ÚNICA clase de ventana: categorías (Combat, Mundo…), pegatinas y la
	búsqueda. Las opciones de un módulo NO son una ventana — se despliegan
	en línea bajo su fila.

	Compacta y densa: header arrastrable con título + ×, contenido con
	scroll y alto justo con techo. populate(content, scope) llena las filas;
	repopulate() las reconstruye (lo usa la búsqueda en vivo).

	El contenido mantiene las rutas de identidad: panel/<cat>/<mod>/... —
	la pieza es la misma aunque viva afuera del riel.
]]

local Renderer = plv_import("src/ui/Renderer.luau")
local Styles = plv_import("src/ui/Styles.luau")
local Theme = plv_import("src/core/Theme.luau")

local TweenService = game:GetService("TweenService")

local c3 = Renderer.c3
local mk = function(class, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	return inst
end

local CategoryWindow = {}
CategoryWindow.__index = CategoryWindow

--- opts: {id, label, width?, populate(content, scope, query), onClose(win),
---         searchable?, searchPlaceholder?, searchChanged(win, text)?
---       }
function CategoryWindow.new(gui, opts)
	local self = setmetatable({}, CategoryWindow)
	local M = Styles.metrics
	local C = Theme.colors
	self.opts = opts
	self.id = opts.id
	self.scope = "win:" .. opts.id
	self.width = opts.width or M.windowWidth
	self.query = ""

	local chrome = "window/" .. opts.id

	local win = Renderer.tag(mk("Frame", {
		Name = "Window_" .. opts.id,
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(self.width, M.windowHeaderHeight),
		ClipsDescendants = true,
	}), chrome)
	Renderer.corner(win)
	Renderer.edge(win, C.accentDim, 0.35) -- keyline con carácter (outlines serias)
	win.Parent = gui

	-- celestial: mármol dentro + aura dorada fuera, siguiendo al drag
	Renderer.textureMarble(win, chrome .. "/fondo", C.raised, 0.74)
	local auraWin = Renderer.aura(gui, chrome, C.accent)
	if auraWin then
		local function sync()
			auraWin.Position = win.Position
			auraWin.Visible = win.Visible
		end
		win:GetPropertyChangedSignal("Position"):Connect(sync)
		win:GetPropertyChangedSignal("Visible"):Connect(sync)
		sync()
	end
	self.instance = win

	-- header: título + ×; arrastrable
	local header = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, M.windowHeaderHeight),
	}), chrome .. "/header")
	header.Parent = win
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(0, M.radius)
	hc.Parent = header
	local cap = mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, M.radius),
		Position = UDim2.new(0, 0, 1, -M.radius),
	})
	cap.Parent = header

	-- línea base ámbar bajo la cabecera, finita
	local headLine = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accentDim),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -1),
	}), chrome .. "/header/linea")
	headLine.Parent = header

	-- icono de categoría en el header (PNG via Icons; si no hay, solo texto)
	local titleX = 10
	if opts.icon then
		local img = Renderer.tag(mk("ImageLabel", {
			BackgroundTransparency = 1,
			Image = opts.icon,
			ImageColor3 = c3(C.accent),
			Size = UDim2.fromOffset(12, 12),
			SizeConstraint = Enum.SizeConstraint.RelativeXY,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
		}), chrome .. "/icono")
		img.Parent = header
		titleX = 28
	end

	local tlabel = Renderer.label(header, chrome .. "/title", opts.label, {
		font = Styles.text.fontBar,
		size = 13,
		color = C.bone,
		size2d = UDim2.new(1, -(titleX + 12), 1, 0),
		pos = UDim2.new(0, titleX, 0, 0),
		truncate = true,
	})
	Renderer.glow(tlabel, Renderer.NEON, 0.85)

	-- sin ×: la ventana se cierra volviendo a tocar su item en la barra

	-- contenido: filas densas; alto justo con techo
	local content = Renderer.tag(mk("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.new(0, 0, 0, M.windowHeaderHeight + 4),
		Size = UDim2.new(1, 0, 0, 120),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = c3(C.line),
	}), chrome .. "/content")
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 3)
	layout.Parent = content
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 2)
	pad.Parent = content
	content.Parent = win
	self.content = content
	self.layout = layout

	-- caja de búsqueda interna (la ventana de Buscar la usa)
	if opts.searchable then
		local box = Renderer.tag(mk("TextBox", {
			BackgroundColor3 = c3(C.raised),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 26),
			Font = Enum.Font[Styles.text.font],
			TextSize = Styles.text.dim,
			TextColor3 = c3(C.bone),
			PlaceholderColor3 = c3(C.ash),
			PlaceholderText = opts.searchPlaceholder or "Escribí para filtrar…",
			Text = "",
			ClearTextOnFocus = false,
			LayoutOrder = -1,
		}), "window/" .. opts.id .. "/buscarbox")
		Renderer.corner(box, 6)
		local bpad = Instance.new("UIPadding")
		bpad.PaddingLeft = UDim.new(0, 8)
		bpad.Parent = box
		box.Parent = content
		self.searchBox = box
		box:GetPropertyChangedSignal("Text"):Connect(function()
			self.query = box.Text
			if self.opts.searchChanged then
				self.opts.searchChanged(self, box.Text)
			end
		end)
	end

	local function fit()
		local used = self.layout.AbsoluteContentSize.Y
		local h = math.clamp(used + 10, 60, Styles.metrics.windowMaxHeight)
		self.content.Size = UDim2.new(1, 0, 0, h)
		self.fullHeight = Styles.metrics.windowHeaderHeight + 6 + h
		if self.instance.Visible and not self._animating then
			self.instance.Size = UDim2.fromOffset(self.width, self.fullHeight)
		end
	end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	task.defer(fit)
	self._fit = fit

	Renderer.draggable(header, win)

	if opts.populate then
		opts.populate(content, self.scope, "")
	end
	return self
end

--- Reconstruye las filas (búsqueda en vivo). No toca el header.
function CategoryWindow:repopulate()
	for _, ch in ipairs(self.content:GetChildren()) do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	if self.opts.populate then
		self.opts.populate(self.content, self.scope, self.query or "")
	end
	self._fit()
end

function CategoryWindow:unroll()
	local M = Styles.metrics
	self._animating = true
	local target = self.fullHeight or 120
	local t = TweenService:Create(self.instance, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(self.width, target),
	})
	t.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			self._animating = false
		end
	end)
	t:Play()
end

function CategoryWindow:focusSearchBox()
	if self.searchBox then
		self.searchBox:CaptureFocus()
	end
end

function CategoryWindow:focus()
	self._zbase = (self._zbase or 20) + 1
	self.instance.ZIndex = self._zbase
	local stroke = self.instance:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = c3(C.accent)
		TweenService:Create(stroke, TweenInfo.new(0.3), {Color = c3(C.line)}):Play()
	end
end

function CategoryWindow:close()
	if self.opts.onClose then
		self.opts.onClose(self)
	end
	self.instance:Destroy()
end

return CategoryWindow
]=]

__src["src/ui/Dock.luau"] = [=[
--[[
	Dock.luau — el logo. Lo único vivo cuando el menú está cerrado.

	dock/logo: 40×40, acento curado, arrastrable. Tap/click corto abre o
	cierra el panel; arrastrar lo mueve (con umbral para no confundir tap
	con drag). En mobile esto es TODA la interacción de apertura.
]]

local Renderer = plv_import("src/ui/Renderer.luau")
local Styles = plv_import("src/ui/Styles.luau")
local Theme = plv_import("src/core/Theme.luau")

local UserInputService = game:GetService("UserInputService")

local c3 = Renderer.c3

local Dock = {}

function Dock.new(gui, opts)
	local M = Styles.metrics
	local C = Theme.colors

	local btn = Renderer.tag((function()
		local b = Instance.new("TextButton")
		b.Name = "Dock"
		b.BackgroundColor3 = c3(C.accent)
		b.BorderSizePixel = 0
		b.Size = UDim2.fromOffset(M.dockSize, M.dockSize)
		b.Position = UDim2.fromOffset(16, 16)
		b.Font = Enum.Font[Styles.text.fontBold]
		b.TextSize = 18
		b.TextColor3 = c3(C.bone)
		b.Text = "P"
		b.AutoButtonColor = true
		return b
	end)(), "dock/logo")
	Renderer.corner(btn, 10)

	local shadow = Renderer.edge(btn)
	shadow.Color = c3(C.accentDim)

	btn.Parent = gui

	-- drag con umbral: menos de 6px de movimiento cuenta como tap
	local startPos, origin, moved = nil, nil, false

	btn.InputBegan:Connect(function(io)
		if io.UserInputType == Enum.UserInputType.MouseButton1
			or io.UserInputType == Enum.UserInputType.Touch then
			startPos = io.Position
			origin = btn.Position
			moved = false
		end
	end)

	Renderer.connect(UserInputService.InputChanged, function(io)
		if not startPos then
			return
		end
		if io.UserInputType ~= Enum.UserInputType.MouseMovement
			and io.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		local d = io.Position - startPos
		if d.Magnitude > 6 then
			moved = true
		end
		if moved then
			btn.Position = UDim2.new(0, origin.X.Offset + d.X, 0, origin.Y.Offset + d.Y)
		end
	end)

	Renderer.connect(UserInputService.InputEnded, function(io)
		if io.UserInputType ~= Enum.UserInputType.MouseButton1
			and io.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		if startPos and not moved and opts.onToggle then
			opts.onToggle()
		end
		startPos = nil
		moved = false
	end)

	return {instance = btn}
end

return Dock
]=]

__src["src/ui/Icons.luau"] = [=[
--[[
	Icons.luau — PNGs chiquitos para que la UI no esté vacía.

	Los archivos viven en assets/ del repo (glifos de Vape V4, GPL-3.0) y
	rutas así:

	1. Loader/Main pide Icons.ensure(path) → descarga a pollov2/assets/*.png
	   con writefile (una vez; isfile lo salta después).
	2. Icons.get(id) → rbxasset vía getcustomasset, listo para ImageLabel.

	Si el executor no tiene writefile/getcustomasset, todo devuelve nil y
	la UI sigue usando texto — degradación elegante, cero errores.
]]

local Icons = {}

local DIR = "pollov2/assets"
local BASE_DEFAULT = "https://raw.githubusercontent.com/XzAngel19/PolloV2/arena/01a041b8-pollov2/"

--- id → archivo en assets/.
local MAP = {
	combat = "combat.png",
	movement = "expandarrow.png",
	visual = "render.png",
	world = "world.png",
	player = "players.png",
	misc = "utility.png",
	widget = "pin.png",
	search = "search.png",
	dots = "settingdots.png",
	expand = "downexpand.png",
	bind = "bind.png",
	dex = "dex.png",
	cmd = "cmd.png",
	temas = "palette.png",
	clock = "clock.png",
	chicken = "chicken.png",
	spy = "spy.png",
	active = "active.png",
}

Icons.ok = false
local base = nil
local cache = {}
local canWrite = false

local function detect()
	local g = (getgenv and getgenv()) or _G
	base = rawget(g, "plv_base") or BASE_DEFAULT
	canWrite = (writefile ~= nil) and (getcustomasset ~= nil)
	Icons.ok = canWrite
end

--- Baja (una vez) todos los iconos. Seguro llamarlo muchas veces.
function Icons.ensure()
	detect()
	if not canWrite then
		return false
	end
	if makefolder then
		pcall(makefolder, "pollov2")
		pcall(makefolder, DIR)
	end
	for _, file in pairs(MAP) do
		local dest = DIR .. "/" .. file
		local exists = (isfile and pcall(isfile, dest)) and isfile(dest)
		if not exists then
			local ok, body = pcall(function()
				return game:HttpGet(base .. "assets/" .. file .. "?nc=" .. tostring(math.floor(os.clock() * 1e6)))
			end)
			if ok and type(body) == "string" and #body > 16 then
				pcall(writefile, dest, body)
			end
		end
	end
	return true
end

--- path de un icono → id usable en ImageLabel.Image, o nil.
function Icons.file(name)
	if not Icons.ok then
		return nil
	end
	local dest = DIR .. "/" .. name
	if isfile and not (pcall(isfile, dest) and isfile(dest)) then
		return nil
	end
	local ok, id = pcall(getcustomasset, dest)
	return ok and id or nil
end

--- id de MAP ("combat", "search"...) → Image id, o nil si no hay soporte.
function Icons.get(name)
	if cache[name] ~= nil then
		return cache[name]
	end
	local file = MAP[name]
	if not file then
		return nil
	end
	cache[name] = Icons.file(file) or false
	return cache[name] ~= false and cache[name] or nil
end

return Icons
]=]

__src["src/ui/MenuWindow.luau"] = [=[
--[[
	MenuWindow.luau — el menú COMPUESTO, en versión artefacto celestial.

	Estilo la referencia Alpine, versión nuestra (marfil + oro / noche):
	- AURA dorada radiante detrás del panel (sprite radial tintable).
	- Mármol etéreo bajo todo el contenido.
	- Tabs ARRIBA como cajas distintas con borde; el activo brilla en oro.
	- Cabecera en TRES compartimentos: marca · build/fecha · build/tema.
	- Izquierda = lista de módulos, cada fila en su contenedor con keyline
	  y el indicador activo = punto dorado con halo (no un checkbox).
	- Derecha = opciones en GROUPBOX con borde y etiqueta montada en el
	  borde. Los botones: naranja o blanco, siempre.

	Sin ×: el tab/item activo es el interruptor. Arrastrable por cabecera.
	Identidad: menu/<cat>/<mod>[/...].
]]

local Renderer = plv_import("src/ui/Renderer.luau")
local Styles = plv_import("src/ui/Styles.luau")
local Theme = plv_import("src/core/Theme.luau")

local TweenService = game:GetService("TweenService")

local c3 = Renderer.c3
local mk = function(class, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	return inst
end

local W, H = 560, 436
local TABS_H, TABS_GAP = 28, 6
local HEAD_H = 30
local BODY_Y = TABS_H + TABS_GAP + HEAD_H
local BODY_H = H - BODY_Y
local LEFT_W = 214

local MenuWindow = {}
MenuWindow.__index = MenuWindow

function MenuWindow.new(gui, host, opts)
	opts = opts or {}
	local self = setmetatable({}, MenuWindow)
	self.host = host
	self.gui = gui
	self.tab = opts.tab
	self.selected = nil
	self.tabBtns = {}
	self.rows = {}
	self.onTabChange = nil

	local C = Theme.colors
	local M = Styles.metrics

	-- aura radiante (hermana, debajo del panel) ------------------------------
	local aura = Renderer.aura(gui, "menu", C.accent)
	self.aura = aura

	local win = Renderer.tag(mk("Frame", {
		Name = "Menu",
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(W, H),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, Styles.metrics.barHeight + 10),
		Visible = false,
		ClipsDescendants = true,
		ZIndex = 2,
	}), "menu")
	Renderer.corner(win, M.radius)
	Renderer.edge(win, C.accentDim, 0.2)
	win.Parent = gui
	self.instance = win

	-- mármol: el fondo etéreo
	Renderer.textureMarble(win, "menu/fondo", C.raised, 0.7)

	-- aura sigue a la ventana (drag + show/hide)
	if aura then
		local function sync()
			aura.Position = win.Position
			aura.Visible = win.Visible and win.AbsoluteSize.Y > 6
		end
		win:GetPropertyChangedSignal("Position"):Connect(sync)
		win:GetPropertyChangedSignal("Visible"):Connect(sync)
		sync()
	end

	-- tabs: CAJAS separadas arriba de todo ------------------------------------
	local tabsRow = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -16, 0, TABS_H),
		Position = UDim2.new(0, 8, 0, 0),
	}), "menu/tabs")
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Padding = UDim.new(0, 6)
	tl.Parent = tabsRow
	tabsRow.Parent = win

	-- cabecera: tres compartimentos con divisores verticales finos
	local header = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, -16, 0, HEAD_H),
		Position = UDim2.new(0, 8, 0, TABS_H + TABS_GAP),
	}), "menu/header")
	header.Parent = win
	Renderer.corner(header, 6)
	Renderer.edge(header, C.accentDim, 0.35)
	-- pelo ámbar bajo la cabecera
	local headHair = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -0),
	}), "menu/header/linea")
	headHair.Parent = header

	local Icons = plv_import("src/ui/Icons.luau")

	-- compartimento izquierdo: pollito + PolloV2
	local headTitleX = 10
	local chId = Icons.get("chicken")
	if chId then
		local ch = Renderer.tag(mk("ImageLabel", {
			BackgroundTransparency = 1,
			Image = chId,
			Size = UDim2.fromOffset(15, 15),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
			ScaleType = Enum.ScaleType.Fit,
		}), "menu/header/pollo")
		ch.Parent = header
		headTitleX = 28
	end
	local titulo = Renderer.label(header, "menu/header/titulo", "PolloV2", {
		font = Styles.text.fontBar,
		size = 13,
		size2d = UDim2.new(0, 130 - headTitleX, 1, 0),
		pos = UDim2.new(0, headTitleX, 0, 0),
	})
	Renderer.gradientText(titulo, C.bone, C.cta, 15)
	Renderer.glow(titulo, C.cta, 0.7)

	local function divider(name, x)
		local dv = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.line),
			BorderSizePixel = 0,
			Size = UDim2.new(0, 1, 1, -10),
			Position = UDim2.new(0, x, 0, 5),
		}), "menu/header/div/" .. name)
		dv.Parent = header
	end
	divider("a", 134)
	divider("b", W - 16 - 138)

	-- compartimento central: fecha
	Renderer.label(header, "menu/header/fecha", ("build — %02d/%02d/%d"):format(
		tonumber(os.date("%d")), tonumber(os.date("%m")), tonumber(os.date("%Y"))
	), {
		font = Styles.text.fontBar,
		size = 11,
		color = C.silver,
		size2d = UDim2.new(0, 180, 1, 0),
		pos = UDim2.new(0, 144, 0, 0),
	})

	-- compartimento derecho: build + tema (segundo divisor a su izquierda)
	local rightLbl = Renderer.label(header, "menu/header/build", "build · " .. Theme.label(Theme.current()):lower(), {
		font = Styles.text.fontBar,
		size = 11,
		color = C.silver,
		size2d = UDim2.new(0, 120, 1, 0),
		pos = UDim2.new(1, -130, 0, 0),
		align = Enum.TextXAlignment.Right,
	})

	Renderer.draggable(header, win)

	-- cuerpo -----------------------------------------------------------------
	local capL = Renderer.label(win, "menu/lista/caption", "M Ó D U L O S", {
		font = Styles.text.fontBar,
		size = 9,
		color = C.silver,
		size2d = UDim2.new(0, LEFT_W, 0, 12),
		pos = UDim2.new(0, 16, 0, BODY_Y + 6),
	})
	Renderer.glow(capL, Renderer.NEON, 0.85)

	local left = Renderer.tag(mk("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(0, LEFT_W, 0, BODY_H - 34),
		Position = UDim2.new(0, 8, 0, BODY_Y + 24),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = c3(C.line),
	}), "menu/lista")
	local ll = Instance.new("UIListLayout")
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.Padding = UDim.new(0, 5)
	ll.Parent = left
	local lp = Instance.new("UIPadding")
	lp.PaddingLeft = UDim.new(0, 4)
	lp.PaddingRight = UDim.new(0, 6)
	lp.PaddingTop = UDim.new(0, 2)
	lp.PaddingBottom = UDim.new(0, 8)
	lp.Parent = left
	left.Parent = win

	local dividerBody = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.line),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 1, 0, BODY_H - 26),
		Position = UDim2.new(0, LEFT_W + 12, 0, BODY_Y + 16),
	}), "menu/divisor")
	dividerBody.Parent = win

	local capR = Renderer.label(win, "menu/opciones/caption", "A J U S T E S", {
		font = Styles.text.fontBar,
		size = 9,
		color = C.silver,
		size2d = UDim2.new(0, W - LEFT_W - 40, 0, 12),
		pos = UDim2.new(0, LEFT_W + 24, 0, BODY_Y + 6),
	})
	Renderer.glow(capR, Renderer.NEON, 0.85)

	local right = Renderer.tag(mk("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(0, W - LEFT_W - 44, 0, BODY_H - 34),
		Position = UDim2.new(0, LEFT_W + 20, 0, BODY_Y + 24),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = c3(C.line),
	}), "menu/opciones")
	local rl = Instance.new("UIListLayout")
	rl.SortOrder = Enum.SortOrder.LayoutOrder
	rl.Padding = UDim.new(0, 6)
	rl.Parent = right
	local rp = Instance.new("UIPadding")
	rp.PaddingRight = UDim.new(0, 8)
	rp.PaddingTop = UDim.new(0, 2)
	rp.PaddingBottom = UDim.new(0, 10)
	rp.Parent = right
	right.Parent = win

	self.left = left
	self.right = right
	self.tabsRow = tabsRow
	self.header = header
	self.headRight = rightLbl

	self.detachEnabled = host.onEnabledChange(function(mod)
		self:refreshRow(mod)
	end)
	self.detachBinds = host.onBindsChange and host.onBindsChange(function()
		self:refreshBinds()
	end) or nil

	self:buildTabs(opts.categories or {})
	if self.tab then
		self:setTab(self.tab)
	end
	return self
end

-- -- tabs: cajas con borde, activo = oro + aura --------------------------------

function MenuWindow:buildTabs(categories)
	local C = Theme.colors
	for i, cat in ipairs(categories) do
		local path = "menu/tabs/" .. cat.id
		local box = Renderer.tag(mk("TextButton", {
			BackgroundColor3 = c3(C.raised),
			BorderSizePixel = 0,
			Text = "",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			LayoutOrder = i,
			AutoButtonColor = false,
		}), path)
		Renderer.corner(box, 6)
		local boxEdge = Renderer.edge(box, C.line, 0.2)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 11)
		pad.PaddingRight = UDim.new(0, 11)
		pad.Parent = box

		local lbl = Renderer.label(box, path .. "/t", cat.label, {
			font = Styles.text.fontBar,
			size = 12,
			color = C.silver,
			size2d = UDim2.new(0, 0, 1, 0),
			pos = UDim2.new(0, 0, 0, 0),
		})
		lbl.AutomaticSize = Enum.AutomaticSize.X

		-- herradura de luz: halo dorado que solo prende el tab activo
		local haloWrap = Renderer.tag(mk("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(16, 16),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 1, -4),
			Visible = false,
			ZIndex = 5,
		}), path .. "/aurora")
		haloWrap.Parent = box
		local halo = Renderer.dotHalo(haloWrap, path .. "/aurora", C.accent, 34)

		box.Parent = self.tabsRow
		box.Activated:Connect(function()
			if self.tab == cat.id then
				self:close()
			else
				self:setTab(cat.id)
				self:open()
			end
		end)
		self.tabBtns[cat.id] = {btn = box, label = lbl, edge = boxEdge, haloWrap = haloWrap, glow = nil}
	end
end

function MenuWindow:setTab(cat)
	local C = Theme.colors
	self.tab = cat
	self.selected = nil
	for id, t in pairs(self.tabBtns) do
		local active = (id == cat)
		t.label.TextColor3 = c3(active and C.accent or C.silver)
		t.edge.Color = c3(active and C.accent or C.line)
		t.edge.Transparency = active and 0 or 0.2
		t.haloWrap.Visible = active
		if active and not t.glow then
			t.glow = Renderer.glow(t.label, C.accent, 0.5)
		elseif not active and t.glow then
			t.glow:Destroy()
			t.glow = nil
		end
	end
	self:fillList(cat)
	if self.onTabChange then
		self.onTabChange(cat)
	end
end

-- -- lista izquierda: filas-contenedor con punto dorado con halo -----------------

function MenuWindow:fillList(cat)
	local C = Theme.colors
	local host = self.host
	for _, ch in ipairs(self.left:GetChildren()) do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	self.rows = {}

	local mods = {}
	for _, mod in ipairs(host.modules) do
		if (mod.category or "misc") == cat then
			table.insert(mods, mod)
		end
	end

	for i, mod in ipairs(mods) do
		local H = 28
		local path = "menu/" .. cat .. "/" .. mod.id
		local row = Renderer.tag(mk("TextButton", {
			BackgroundColor3 = c3(C.raised),
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.new(1, 0, 0, H),
			LayoutOrder = i,
			AutoButtonColor = false,
		}), path)
		Renderer.corner(row, 5)
		local rowEdge = Renderer.edge(row, C.line, 0.35)

		-- recuadro de keybind (vacío hasta que el usuario la grabe)
		local tile = Renderer.tag(mk("TextButton", {
			BackgroundColor3 = c3(C.panel),
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.fromOffset(18, 18),
			Position = UDim2.new(0, 5, 0.5, -9),
			AutoButtonColor = false,
			ZIndex = 3,
		}), path .. "/tecla")
		Renderer.corner(tile, 5)
		Renderer.edge(tile, C.silver, 0.4)
		local letter = Renderer.label(tile, path .. "/tecla/l", mod.bind and tostring(mod.bind):upper():sub(1, 2) or "", {
			font = Styles.text.fontBar,
			size = 10,
			color = C.silver,
			size2d = UDim2.new(1, 0, 1, 0),
			align = Enum.TextXAlignment.Center,
		})
		tile.Parent = row

		Renderer.label(row, path .. "/titulo", mod.title or mod.id, {
			size = Styles.text.small,
			size2d = UDim2.new(1, -(32 + 30), 1, 0),
			pos = UDim2.new(0, 32, 0, 0),
			truncate = true,
		})

		-- indicador activo: punto dorado con halo (no un check)
		local dot = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.accent),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(7, 7),
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(1, -14, 0.5, 4),
			Visible = host.isEnabled(mod),
		}), path .. "/estado")
		Renderer.corner(dot, 4)
		dot.Parent = row
		Renderer.dotHalo(dot, path .. "/estado", C.accent, 20)

		row.Parent = self.left
		self.rows[mod.id] = {row = row, tile = tile, letter = letter, dot = dot, edge = rowEdge, mod = mod}

		row.Activated:Connect(function()
			self:select(mod)
		end)
		tile.Activated:Connect(function()
			host.startBind(mod)
		end)
		row.MouseEnter:Connect(function()
			rowEdge.Transparency = 0.1
		end)
		row.MouseLeave:Connect(function()
			if not (self.selected and self.selected == mod) then
				rowEdge.Transparency = 0.35
			end
		end)
	end

	if #mods > 0 then
		self:select(mods[1], true)
	else
		self:fillOptions(nil)
	end
end

function MenuWindow:select(mod, _silent)
	local C = Theme.colors
	self.selected = mod
	for id, r in pairs(self.rows) do
		local sel = (mod and id == mod.id)
		TweenService:Create(r.row, TweenInfo.new(0.1), {BackgroundColor3 = c3(sel and C.line or C.raised)}):Play()
		r.edge.Color = c3(sel and C.accent or C.line)
		r.edge.Transparency = sel and 0.05 or 0.35
	end
	self:fillOptions(mod)
end

function MenuWindow:refreshRow(mod)
	local r = self.rows[mod.id]
	if not r then
		return
	end
	r.dot.Visible = self.host.isEnabled(mod)
end

function MenuWindow:refreshBinds()
	local C = Theme.colors
	for _, r in pairs(self.rows) do
		local recording = self.host.recording == r.mod
		r.letter.Text = recording and "…" or (r.mod.bind and tostring(r.mod.bind):upper():sub(1, 2) or "")
		r.letter.TextColor3 = c3(recording and C.accent or C.silver)
	end
end

-- -- derecha: groupbox con la etiqueta en el borde (Alpine) --------------------

function MenuWindow:section(parent, path, title, order)
	local C = Theme.colors
	local box = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}), path)
	Renderer.corner(box, 6)
	Renderer.edge(box, C.accentDim, 0.45)
	local bl = Instance.new("UIListLayout")
	bl.SortOrder = Enum.SortOrder.LayoutOrder
	bl.Padding = UDim.new(0, 4)
	bl.Parent = box
	local bp = Instance.new("UIPadding")
	bp.PaddingLeft = UDim.new(0, 10)
	bp.PaddingRight = UDim.new(0, 10)
	bp.PaddingTop = UDim.new(0, 8)
	bp.PaddingBottom = UDim.new(0, 10)
	bp.Parent = box
	-- etiqueta montada en el borde superior (el sello de la referencia)
	local tagLbl = Renderer.label(box, path .. "/cap", title:upper(), {
		font = Styles.text.fontBar,
		size = 9,
		color = C.silver,
		size2d = UDim2.new(0, 120, 0, 10),
		pos = UDim2.new(0, 8, 0, -5),
	})
	tagLbl.BackgroundTransparency = 0
	tagLbl.BackgroundColor3 = c3(C.panel)
	tagLbl.LayoutOrder = 0
	Renderer.glow(tagLbl, Renderer.NEON, 0.85)
	box.Parent = parent
	return box
end

function MenuWindow:fillOptions(mod)
	local C = Theme.colors
	local host = self.host
	for _, ch in ipairs(self.right:GetChildren()) do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	if not mod then
		local n = Renderer.note(self.right, "menu/vacio", {id = "vacio", kind = "note", text = "Sin módulos en esta categoría."})
		n.instance.LayoutOrder = 1
		return
	end

	local path = "menu/" .. (mod.category or "misc") .. "/" .. mod.id .. "/ops"

	-- cabecera del módulo + toggle maestro dorado
	local rowHead = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 26),
		LayoutOrder = 0,
	}), path)
	local lbl = Renderer.label(rowHead, path .. "/nombre", mod.title or mod.id, {
		bold = true,
		size = Styles.text.dim,
		size2d = UDim2.new(1, -56, 1, 0),
		pos = UDim2.new(0, 2, 0, 0),
		truncate = true,
	})
	if self.host.isEnabled(mod) then
		Renderer.glow(lbl, C.accent, 0.6)
	end
	local toggleApi = Renderer.toggle(rowHead, path .. "/toggle", {id = "mastertoggle", kind = "toggle", label = ""}, function()
		return host.isEnabled(mod)
	end, function(v)
		host.setEnabled(mod, v)
	end)
	toggleApi.instance.Size = UDim2.new(0, 44, 1, 0)
	toggleApi.instance.Position = UDim2.new(1, -44, 0, 0)
	rowHead.Parent = self.right

	if mod.description then
		local n = Renderer.note(self.right, path .. "/nota", {id = "descripcion", kind = "note", text = mod.description})
		n.instance.LayoutOrder = 1
	end

	local spec = mod.spec or {}
	if #spec == 0 then
		local n = Renderer.note(self.right, path .. "/sinop", {id = "sinop", kind = "note", text = "Este módulo no tiene opciones."})
		n.instance.LayoutOrder = 3
		return
	end

	-- nodos sueltos → caja "Opciones"; groups → una caja por group
	local loose = {}
	local groups = {}
	for _, node in ipairs(spec) do
		if node.kind == "group" then
			table.insert(groups, node)
		else
			table.insert(loose, node)
		end
	end

	local order = 10
	local function put(nodes, box)
		for i, node in ipairs(nodes) do
			local api = Renderer.node(box, path .. "/" .. node.id, node, {host = host, mod = mod})
			if api and api.instance then
				api.instance.LayoutOrder = i + 1
			end
		end
	end

	if #loose > 0 then
		local box = self:section(self.right, path .. "/opcs", "Opciones", order)
		order = order + 1
		put(loose, box)
	end
	for _, group in ipairs(groups) do
		local box = self:section(self.right, path .. "/" .. group.id, group.label or group.id, order)
		order = order + 1
		for i, child in ipairs(group.children or {}) do
			local api = Renderer.node(box, path .. "/" .. group.id .. "/" .. child.id, child, {host = host, mod = mod})
			if api and api.instance then
				api.instance.LayoutOrder = i + 1
			end
		end
	end
end

-- -- show/hide --------------------------------------------------------------------

function MenuWindow:open()
	self.instance.Visible = true
	self.instance.Size = UDim2.fromOffset(W, 0)
	TweenService:Create(self.instance, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(W, H),
	}):Play()
end

function MenuWindow:openAt(cat)
	if self.tab ~= cat then
		self:setTab(cat)
	end
	self:open()
end

function MenuWindow:close()
	local win = self.instance
	local tw = TweenService:Create(win, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Size = UDim2.fromOffset(W, 0),
	})
	tw.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			win.Visible = false
		end
	end)
	tw:Play()
	if self.onTabChange then
		self.onTabChange(nil)
	end
end

function MenuWindow:isOpen()
	return self.instance.Visible
end

function MenuWindow:focus()
	if not self:isOpen() then
		self:open()
	end
end

return MenuWindow
]=]

__src["src/ui/Panel.luau"] = [=[
--[[
	Panel.luau — la BARRA superior: todo el menú vive arriba de la pantalla.

	Etapa Alpine-curada, afinada:
	- 32px de alto, a todo lo ancho, POR ENCIMA del topbar de Roblox.
	- Categorías con icono PNG (assets de Vape) + texto; el abierto brilla
	  en ámbar (neon suave: UIStroke contextual).
	- Click en la categoría ↔ su ventana cae debajo; segundo click la
	  cierra (la ventana no tiene ×: el item es el interruptor).
	- "Buscar" no abre ventana: se vuelve una barra de búsqueda en la
	  propia barra con un dropdown fino de resultados.
	- Módulos: el recuadrito es para la LETRA DEL KEYBIND, no la inicial.
	- Móvil: pestaña-cortina arriba; tirar hacia abajo abre la barra.
]]

local Renderer = plv_import("src/ui/Renderer.luau")
local CategoryWindow = plv_import("src/ui/CategoryWindow.luau")
local Styles = plv_import("src/ui/Styles.luau")
local Theme = plv_import("src/core/Theme.luau")
local Icons = plv_import("src/ui/Icons.luau")
local MenuWindow = plv_import("src/ui/MenuWindow.luau")
local Tools = plv_import("src/ui/Tools.luau")

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local c3 = Renderer.c3
local mk = function(class, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	return inst
end

local CATEGORY_LABELS = {
	combat = "Combat",
	movement = "Movimiento",
	visual = "Visual",
	world = "Mundo",
	player = "Jugador",
	misc = "Misc",
}
local CATEGORY_ORDER = {"combat", "movement", "visual", "world", "player", "misc"}

local MESES = {"ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"}

local Panel = {}
Panel.__index = Panel

-- -- barra -----------------------------------------------------------------------

function Panel.new(gui, host, widgets, opts)
	opts = opts or {}
	local touch = opts.touch == true

	local self = setmetatable({}, Panel)
	self.host = host
	self.widgets = widgets
	self.gui = gui
	self.enabledWatchers = {}
	self.windows = {}
	self.items = {} -- [id] = {btn, label, icon, glow}
	self._hidden = false
	self.searchActive = false

	local M = Styles.metrics
	local C = Theme.colors
	local H = M.barHeight -- 32

	local bar = Renderer.tag(mk("Frame", {
		Name = "Barra",
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, H),
		Position = UDim2.fromOffset(0, 0),
		ClipsDescendants = true, -- la búsqueda agranda el wrap, no la barra
	}), "barra")
	bar.Parent = gui
	self.root = bar

	-- pelo de línea abajo de la barra
	local under = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.line),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -1),
	}), "barra/linea")
	under.Parent = bar

	-- pollito PNG + título: marca con alma
	local titleX = 12
	local chId = Icons.get("chicken")
	if chId then
		local ch = Renderer.tag(mk("ImageLabel", {
			BackgroundTransparency = 1,
			Image = chId,
			Size = UDim2.fromOffset(16, 16),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
			ScaleType = Enum.ScaleType.Fit,
		}), "barra/pollo")
		ch.Parent = bar
		titleX = 30
	end
	local titulo = Renderer.label(bar, "barra/titulo", "PolloV2", {
		font = Styles.text.fontBar,
		size = 12,
		pos = UDim2.new(0, titleX, 0, 0),
		size2d = UDim2.new(0, 72, 1, 0),
	})
	Renderer.gradientText(titulo, C.bone, C.accent, 15)
	Renderer.glow(titulo, C.accent, 0.78)

	-- cluster derecho: tema · reloj con fecha (una línea cada uno)
	local rightW = 232
	local right = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, rightW, 1, 0),
		Position = UDim2.new(1, -(rightW + 8), 0, 0),
	}), "barra/derecha")
	right.Parent = bar

	local themeBtn = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(0, 84, 1, 0),
		AutoButtonColor = false,
	}), "barra/derecha/tema")
	themeBtn.Parent = right
	local themeDot = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(6, 6),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
	}), "barra/derecha/tema/punto")
	Renderer.corner(themeDot, 3)
	themeDot.Parent = themeBtn
	local themeName = Renderer.label(themeBtn, "barra/derecha/tema/nombre", Theme.label(Theme.current()), {
		font = Styles.text.fontBar,
		size = 11,
		color = C.ash,
		size2d = UDim2.new(1, -14, 1, 0),
		pos = UDim2.new(0, 12, 0, 0),
		truncate = true,
	})
	themeBtn.Activated:Connect(function()
		Theme.next()
	end)
	themeBtn.MouseEnter:Connect(function()
		themeName.TextColor3 = c3(C.bone)
	end)
	themeBtn.MouseLeave:Connect(function()
		if not self._hidden then
			themeName.TextColor3 = c3(C.ash)
		end
	end)

	local clock = Renderer.label(right, "barra/reloj", "", {
		font = Styles.text.fontBar,
		size = 11,
		size2d = UDim2.new(1, -92, 1, 0),
		pos = UDim2.new(0, 88, 0, 0),
		align = Enum.TextXAlignment.Right,
		truncate = true,
	})
	Renderer.glow(clock, Renderer.NEON, 0.85)

	-- items: categorías + Pegatinas + Buscar, con scroll horizontal
	local itemsX = 94
	local items = Renderer.tag(mk("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -(itemsX + rightW + 24), 1, 0),
		Position = UDim2.new(0, itemsX, 0, 0),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.X,
		ScrollBarThickness = 0,
		ScrollingDirection = Enum.ScrollingDirection.X,
	}), "barra/items")
	local il = Instance.new("UIListLayout")
	il.FillDirection = Enum.FillDirection.Horizontal
	il.SortOrder = Enum.SortOrder.LayoutOrder
	il.Padding = UDim.new(0, 2)
	il.VerticalAlignment = Enum.VerticalAlignment.Center
	il.Parent = items
	items.Parent = bar
	self.itemsFrame = items

	local byCat = {}
	for _, mod in ipairs(host.modules) do
		local cat = mod.category or "misc"
		byCat[cat] = byCat[cat] or {}
		table.insert(byCat[cat], mod)
	end
	self.byCat = byCat

	local cats = {}
	for _, cat in ipairs(CATEGORY_ORDER) do
		if byCat[cat] then
			table.insert(cats, {id = cat, label = CATEGORY_LABELS[cat] or cat})
		end
	end

	-- el menú COMPUESTO: una ventana con tabs; las categorías saltan a su tab
	self.menu = MenuWindow.new(gui, host, {tab = cats[1] and cats[1].id or "misc", categories = cats})
	self.menu.onTabChange = function()
		self:refreshBarItems()
	end

	local order = 0
	for _, catTab in ipairs(cats) do
		order = order + 1
		local cat = catTab.id
		self:barItem(cat, catTab.label, order, Icons.get(cat), function()
			self:toggleMenuTab(cat)
		end)
	end
	if self.widgets then
		order = order + 1
		self:barItem("widget", "Pegatinas", order, Icons.get("widget"), function()
			self:toggleWidgetsWindow()
		end)
	end
	order = order + 1
	self:barItem("dex", "Dex", order, Icons.get("dex"), function()
		Tools.runExternal("dex")
	end)
	order = order + 1
	self:barItem("yield", "Yield", order, Icons.get("cmd"), function()
		Tools.runExternal("yield")
	end)
	order = order + 1
	self:barItem("hydroxide", "Hydroxide", order, Icons.get("spy"), function()
		Tools.runExternal("hydroxide")
	end)
	order = order + 1
	self:barItem("active", "Active", order, Icons.get("active"), function()
		self:toggleToolWindow("active", "Active", Tools.active, 300)
	end)
	order = order + 1
	self:barItem("temas", "Temas", order, Icons.get("temas"), function()
		self:toggleToolWindow("temas", "Temas", Tools.themes, 220)
	end)
	order = order + 1
	self:barItem("buscar", "Buscar", order, Icons.get("search"), function()
		self:setSearch(not self.searchActive)
	end)

	self:buildSearchBox(itemsX, rightW)

	-- reloj de la barra: 1 Hz, solo mientras la barra existe
	task.spawn(function()
		while bar.Parent do
			if bar.Visible then
				local t = os.date("*t")
				local ap = t.hour < 12 and "a.m." or "p.m."
				local h = t.hour % 12
				if h == 0 then
					h = 12
				end
				clock.Text = string.format("%d:%02d %s · %d %s", h, t.min, ap, t.day, MESES[t.month] or "")
			end
			task.wait(1)
		end
	end)

	self.detachSub = host.onEnabledChange(function(mod)
		self:notifyEnabled(mod)
		if self.menu and self.menu.refreshRow then
			self.menu:refreshRow(mod)
		end
	end)

	-- móvil: pestaña-cortina. Deslizar de arriba hacia abajo (como cerrar
	-- una cortina) abre la barra.
	if touch then
		local handle = Renderer.tag(mk("TextButton", {
			Name = "Cortina",
			BackgroundColor3 = c3(C.panel),
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.fromOffset(64, 16),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 0),
			AutoButtonColor = false,
			Visible = false,
		}), "cortina")
		Renderer.corner(handle, 6)
		Renderer.edge(handle).Enabled = false
		local grip = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.accent),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(24, 3),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 0),
		}), "cortina/agarre")
		Renderer.corner(grip, 2)
		grip.Parent = handle
		handle.Parent = gui
		self.handle = handle

		local pullStart, pullDy = nil, 0
		handle.InputBegan:Connect(function(io)
			if io.UserInputType == Enum.UserInputType.Touch
				or io.UserInputType == Enum.UserInputType.MouseButton1 then
				pullStart = io.Position
				pullDy = 0
			end
		end)
		Renderer.connect(UserInputService.InputChanged, function(io)
			if not pullStart then
				return
			end
			if io.UserInputType ~= Enum.UserInputType.Touch
				and io.UserInputType ~= Enum.UserInputType.MouseMovement then
				return
			end
			local dy = io.Position.Y - pullStart.Y
			if dy > 0 then
				pullDy = dy
				handle.Position = UDim2.new(0.5, 0, 0, math.min(dy * 0.4, 14))
			end
		end)
		Renderer.connect(UserInputService.InputEnded, function(io)
			if not pullStart then
				return
			end
			if io.UserInputType ~= Enum.UserInputType.Touch
				and io.UserInputType ~= Enum.UserInputType.MouseButton1 then
				return
			end
			pullStart = nil
			handle.Position = UDim2.new(0.5, 0, 0, 0)
			if pullDy > 18 then
				self:setVisible(true)
			end
			pullDy = 0
		end)
		-- tap corto también abre (accesibilidad)
		handle.Activated:Connect(function()
			self:setVisible(true)
		end)
	end

	-- reemplaza la suscripción de arriba: detener TODO lo que engancha al host
	local detachA = self.detachSub
	local detachB = self.menu.detachEnabled
	local detachBinds = self.menu.detachBinds
	self.detach = function()
		if detachA then
			pcall(detachA)
		end
		if detachB then
			pcall(detachB)
		end
		if detachBinds then
			pcall(detachBinds)
		end
	end

	self:refreshBarItems()
	return self
end

--- Un item de la barra: icono PNG opcional + texto. Abierto = ámbar neon.
function Panel:barItem(id, label, order, iconId, onClick)
	local C = Theme.colors

	local btn = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, -6),
		LayoutOrder = order,
		AutoButtonColor = false,
	}), "barra/items/" .. id)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = btn

	local img = nil
	if iconId then
		img = Renderer.iconImg(btn, "barra/items/" .. id, iconId, C.ash, 11)
		img.Position = UDim2.new(0, 0, 0.5, 0)
	end

	local lbl = Renderer.label(btn, "barra/items/" .. id .. "/texto", label, {
		font = Styles.text.fontBar,
		size = 12,
		color = C.bone,
		size2d = UDim2.new(0, 0, 1, 0),
		pos = UDim2.new(0, img and 16 or 0, 0, 0),
	})
	lbl.AutomaticSize = Enum.AutomaticSize.X
	local baseGlow = Renderer.glow(lbl, Renderer.NEON, 0.8)

	btn.MouseEnter:Connect(function()
		if not self:isOpen(id) then
			if img then
				img.ImageColor3 = c3(C.bone)
			end
			if baseGlow then
				baseGlow.Transparency = 0.7
			end
		end
	end)
	btn.MouseLeave:Connect(function()
		if not self:isOpen(id) then
			if img then
				img.ImageColor3 = c3(C.ash)
			end
			if baseGlow then
				baseGlow.Transparency = 0.8
			end
		end
	end)
	btn.Activated:Connect(function()
		onClick(btn)
	end)

	btn.Parent = self.itemsFrame
	self.items[id] = {btn = btn, label = lbl, icon = img, glow = nil, baseGlow = baseGlow}
	return btn
end

function Panel:isOpen(id)
	if id == "buscar" then
		return self.searchActive
	end
	if self.menu and CATEGORY_LABELS[id] then
		return self.menu:isOpen() and self.menu.tab == id
	end
	return self.windows[id] ~= nil
end

--- Repinta los items: el que tiene ventana abierta (o búsqueda) brilla ámbar.
function Panel:refreshBarItems()
	local C = Theme.colors
	for id, it in pairs(self.items) do
		local open = self:isOpen(id)
		-- normal: hueso brillante con halo neón blanco; abierto: ámbar neon
		it.label.TextColor3 = c3(open and C.accent or C.bone)
		if it.icon then
			it.icon.ImageColor3 = c3(open and C.accent or C.ash)
		end
		if open and not it.glow then
			it.glow = Renderer.glow(it.label, C.accent, 0.45)
		elseif not open and it.glow then
			it.glow:Destroy()
			it.glow = nil
		end
		if it.baseGlow then
			it.baseGlow.Transparency = open and 1 or 0.8
		end
	end
end

-- -- búsqueda inline ---------------------------------------------------------------------

--- El item Buscar → textbox dentro de la barra + dropdown fino.
function Panel:buildSearchBox(itemsX, rightW)
	local C = Theme.colors
	local H = Styles.metrics.barHeight

	-- el textbox ocupa la zona de items mientras está activo
	local wrap = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -(itemsX + rightW + 24), 1, 0),
		Position = UDim2.new(0, itemsX, 0, 0),
		ClipsDescendants = false,
		Visible = false,
	}), "barra/buscar")
	wrap.Parent = self.root

	-- riel centrado: [lupa] [caja] — icono SIBLING, nunca bajo el texto
	local rail = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 372, 0, 24),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
	}), "barra/buscar/riel")
	rail.Parent = wrap

	local sicon = Renderer.iconImg(rail, "barra/buscar", Icons.get("search"), C.ash, 13)
	if sicon then
		sicon.AnchorPoint = Vector2.new(0.5, 0.5)
		sicon.Position = UDim2.new(0, 10, 0.5, 0)
	end

	local box = Renderer.tag(mk("TextBox", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 340, 1, 0),
		Position = UDim2.new(0, 28, 0, 0),
		Font = Enum.Font[Styles.text.fontBar],
		TextSize = 12,
		TextColor3 = c3(C.bone),
		PlaceholderColor3 = c3(C.ash),
		PlaceholderText = "Filtrá módulos y pegatinas…",
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
	}), "barra/buscar/caja")
	Renderer.corner(box, 6)
	local stroke = Renderer.edge(box)
	stroke.Transparency = 0.4
	local bpad = Instance.new("UIPadding")
	bpad.PaddingLeft = UDim.new(0, 10)
	bpad.PaddingRight = UDim.new(0, 8)
	bpad.Parent = box
	box.Parent = rail
	self.searchBox = box
	self.searchWrap = wrap

	-- tap/click fuera = cerrar la búsqueda (el catcher va debajo del dropdown)
	local catcher = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 1, 0),
		Visible = false,
		ZIndex = 45,
	}), "barra/buscar/fuera")
	catcher.Parent = self.gui
	catcher.Activated:Connect(function()
		self:setSearch(false)
	end)
	self.searchCatcher = catcher

	-- dropdown de resultados: fino, bajo la barra
	local drop = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(300, 0),
		Position = UDim2.new(0, itemsX, 0, H + 6),
		Visible = false,
		ZIndex = 50,
	}), "barra/buscar/drop")
	Renderer.corner(drop)
	Renderer.edge(drop, C.accentDim, 0.35)
	drop.Parent = self.gui -- fuera de la barra: la barra recorta

	local listD = Renderer.tag(mk("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.new(0, 4, 0, 4),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = c3(C.line),
	}), "barra/buscar/drop/lista")
	local dl = Instance.new("UIListLayout")
	dl.SortOrder = Enum.SortOrder.LayoutOrder
	dl.Padding = UDim.new(0, 2)
	dl.Parent = listD
	listD.Parent = drop
	self.searchDrop = drop
	self.searchList = listD

	box:GetPropertyChangedSignal("Text"):Connect(function()
		self:renderResults(box.Text)
	end)
	box.FocusLost:Connect(function(_, io)
		if io and io.KeyCode == Enum.KeyCode.Escape then
			self:setSearch(false)
		end
	end)
end

function Panel:setSearch(v)
	if v == self.searchActive then
		return
	end
	self.searchActive = v
	self.itemsFrame.Visible = not v
	self.searchWrap.Visible = v
	self.searchDrop.Visible = v
	self.searchCatcher.Visible = v
	if v then
		self.searchBox.Text = ""
		self:renderResults("")
		task.defer(function()
			self.searchBox:CaptureFocus()
		end)
	else
		self.searchBox:ReleaseFocus()
		self:purgeWatchers("search")
	end
	self:refreshBarItems()
end

--- Filas finas del dropdown: icono categoría + título + estado.
function Panel:renderResults(q)
	local C = Theme.colors
	local list = self.searchList
	self:purgeWatchers("search")
	for _, ch in ipairs(list:GetChildren()) do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end

	q = (q or ""):lower()
	local count = 0
	local function makeRow(kind, id, title, catLabel, catIcon, order, on)
		count = count + 1
		local row = Renderer.tag(mk("TextButton", {
			BackgroundColor3 = c3(C.raised),
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.new(1, 0, 0, 24),
			LayoutOrder = order,
			AutoButtonColor = false,
		}), "barra/buscar/fila/" .. kind .. "/" .. id)
		Renderer.corner(row, 5)

		local x = 7
		local ic = Renderer.iconImg(row, "barra/buscar/fila/" .. id, Icons.get(catIcon or "misc"), C.ash, 10)
		if ic then
			ic.Position = UDim2.new(0, 7, 0.5, 0)
			x = 22
		end
		Renderer.label(row, "barra/buscar/fila/" .. id .. "/t", title, {
			font = Styles.text.fontBar,
			size = 12,
			size2d = UDim2.new(1, -(x + 96), 1, 0),
			pos = UDim2.new(0, x, 0, 0),
			truncate = true,
		})
		Renderer.label(row, "barra/buscar/fila/" .. id .. "/c", catLabel, {
			font = Styles.text.fontBar,
			size = 10,
			color = C.ash,
			size2d = UDim2.new(0, 72, 1, 0),
			pos = UDim2.new(1, -92, 0, 0),
			align = Enum.TextXAlignment.Right,
			truncate = true,
		})
		-- indicador de prendido (pegatinas: punto al estar visible)
		local onDot = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.accent),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(6, 6),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(1, -12, 0.5, 0),
			Visible = on == true,
		}), "barra/buscar/fila/" .. id .. "/on")
		Renderer.corner(onDot, 3)
		onDot.Parent = row
		row.Parent = list
		return row, onDot
	end

	for _, mod in ipairs(self.host.modules) do
		local title = (mod.title or mod.id)
		local cat = mod.category or "misc"
		local catLabel = CATEGORY_LABELS[cat] or cat
		if q == ""
			or title:lower():find(q, 1, true)
			or mod.id:lower():find(q, 1, true)
			or catLabel:lower():find(q, 1, true) then
			local _, dot = makeRow("mod", mod.id, title, catLabel, cat, count, self.host.isEnabled(mod))
			local m = mod
			dot.Parent.Activated:Connect(function()
				self.host.toggle(m)
			end)
			self:watchEnabled(mod.id, "search", function(on)
				dot.Visible = on
			end)
		end
	end
	for _, def in ipairs(self.widgets and self.widgets:list() or {}) do
		if q == "" or def.title:lower():find(q, 1, true) then
			local visible = self.widgets:isVisible(def.id)
			local _, dot = makeRow("sticker", def.id, def.title, "Pegatina", "widget", count + 100, visible)
			local d = def
			dot.Parent.Activated:Connect(function()
				self.widgets:toggle(d.id)
				dot.Visible = self.widgets:isVisible(d.id)
			end)
		end
	end

	if count == 0 then
		local n = Renderer.note(list, "barra/buscar/vacio", {id = "vacio", kind = "note", text = "Sin resultados para «" .. q .. "»."})
		n.instance.LayoutOrder = 1
	end

	local rows = math.min(math.max(count, 1), 8)
	self.searchDrop.Size = UDim2.fromOffset(300, rows * 26 + 10)
end

-- -- ventanas -----------------------------------------------------------------------

function Panel:_spawnWindow(id, label, populate, spawn)
	local existing = self.windows[id]
	if existing then
		existing:focus()
		return existing, false
	end

	local win = CategoryWindow.new(self.gui, {
		id = id,
		label = label,
		width = spawn and spawn.width,
		icon = Icons.get(spawn and spawn.icon or id),
		populate = populate,
		onClose = function(w)
			self.windows[w.id] = nil
			self:purgeWatchers("win:" .. w.id)
			self:refreshBarItems()
		end,
	})

	if spawn and spawn.at then
		local guiSize = self.gui.AbsoluteSize
		local x = math.clamp(spawn.at.X, 8, math.max(guiSize.X - win.width - 8, 8))
		local y = math.clamp(spawn.at.Y, 8, math.max(guiSize.Y - 120, 8))
		win.instance.Position = UDim2.fromOffset(x, y)
	end

	win:unroll()
	self.windows[id] = win
	self:refreshBarItems()
	return win, true
end

--- La barra: 1 tap abre la categoría del menú; 2° tap cierra la ventana.
function Panel:toggleMenuTab(cat)
	if self.menu:isOpen() and self.menu.tab == cat then
		self.menu:close()
	else
		self.menu:openAt(cat)
	end
	self:refreshBarItems()
end

--- Ventanitas de herramientas (Dex / Yield / Temas…): caen bajo su item.
function Panel:toggleToolWindow(id, label, fill, width)
	if self.windows[id] then
		self.windows[id]:close()
		return
	end
	local guiSize = self.gui.AbsoluteSize
	local w = width or Styles.metrics.windowWidth
	self:_spawnWindow(id, label, function(content)
		fill(content)
	end, {at = Vector2.new(guiSize.X / 2 - w / 2, Styles.metrics.barHeight + 6), width = w})
end

function Panel:toggleWidgetsWindow()
	if self.windows["widget"] then
		self.windows["widget"]:close()
		return
	end
	local defs = self.widgets:list()
	local guiSize = self.gui.AbsoluteSize
	self:_spawnWindow("widget", "Pegatinas", function(content, scope)
		for i, def in ipairs(defs) do
			self:renderWidget(content, def, i, scope)
		end
	end, {at = Vector2.new(guiSize.X - Styles.metrics.windowWidth - 12, Styles.metrics.barHeight + 6)})
end

-- -- filas de pegatinas: ⋮ abre su configuración en línea ---------------------

function Panel:renderWidget(parent, def, order, scope)
	local C = Theme.colors
	local path = "panel/widget/" .. def.id
	local H = 38

	local row = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, H),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}), path)
	Renderer.corner(row, 6)

	local head = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, H),
		AutoButtonColor = false,
	}), path .. "/head")
	head.Parent = row

	-- pastilla con inicial de la pegatina (perdón: aquí sí va letra,
	-- el recuadro de letra/KEY solo es de los módulos)
	local tile = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(20, 20),
		Position = UDim2.new(0, 9, 0, 9),
	}), path .. "/pastilla")
	Renderer.corner(tile, 6)
	tile.Parent = head
	Renderer.label(tile, path .. "/pastilla/l", def.title:sub(1, 1), {
		font = Styles.text.fontBar,
		size = 12,
		color = C.accent,
		size2d = UDim2.new(1, 0, 1, 0),
		align = Enum.TextXAlignment.Center,
	})

	Renderer.label(head, path .. "/title", def.title, {
		size = Styles.text.dim,
		size2d = UDim2.new(1, -(40 + 60), 1, -4),
		pos = UDim2.new(0, 40, 0, 1),
		truncate = true,
	})
	if def.description then
		Renderer.label(head, path .. "/hint", def.description, {
			size = 9,
			color = C.ash,
			size2d = UDim2.new(1, -(40 + 64), 0, 10),
			pos = UDim2.new(0, 40, 1, -13),
			truncate = true,
		})
	end

	local indicator = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(7, 7),
		Position = UDim2.new(1, -18, 0, 15),
		Visible = self.widgets:isVisible(def.id),
	}), path .. "/indicator")
	Renderer.corner(indicator, 4)
	indicator.Parent = head

	-- ⋮ configuración (solo si la pegatina declara opciones)
	local hasSpec = def.spec and #def.spec > 0
	local dots = nil
	if hasSpec then
		dots = Renderer.tag(mk("TextButton", {
			BackgroundTransparency = 1,
			Text = Icons.get("dots") and "" or "…",
			Font = Enum.Font[Styles.text.fontBold],
			TextSize = 14,
			TextColor3 = c3(C.ash),
			Size = UDim2.new(0, 18, 0, H),
			Position = UDim2.new(1, -40, 0, 0),
			AutoButtonColor = false,
		}), path .. "/puntos")
		local dimg = Renderer.iconImg(dots, path .. "/puntos", Icons.get("dots"), C.ash, 12)
		if dimg then
			dimg.Position = UDim2.new(0.5, 0, 0.5, 0)
			dimg.Size = UDim2.fromOffset(3, 12) -- vertical
		end
		dots.Parent = head
		dots.MouseEnter:Connect(function()
			if dimg then
				dimg.ImageColor3 = c3(C.bone)
			else
				dots.TextColor3 = c3(C.bone)
			end
		end)
		dots.MouseLeave:Connect(function()
			if dimg then
				dimg.ImageColor3 = c3(C.ash)
			else
				dots.TextColor3 = c3(C.ash)
			end
		end)
	end

	local drawer = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.new(0, 0, 0, H),
		Visible = false,
	}), path .. "/drawer")
	local dl = Instance.new("UIListLayout")
	dl.SortOrder = Enum.SortOrder.LayoutOrder
	dl.Padding = UDim.new(0, 4)
	dl.Parent = drawer
	local dp = Instance.new("UIPadding")
	dp.PaddingLeft = UDim.new(0, 10)
	dp.PaddingRight = UDim.new(0, 10)
	dp.PaddingBottom = UDim.new(0, 8)
	dp.Parent = drawer
	drawer.Parent = row

	local built = false
	local function buildDrawer()
		if built then
			return
		end
		built = true
		local sep = Renderer.separator(drawer, path .. "/sep")
		sep.instance.LayoutOrder = 0
		for i, node in ipairs(def.spec or {}) do
			local n = node
			local api = Renderer.toggle(drawer, path .. "/opt/" .. n.id, n, function()
				return def.state and def.state[n.id]
			end, function(v)
				def.state[n.id] = v
				pcall(function()
					self.widgets:getApi(def.id).refresh()
				end)
			end)
			api.instance.Size = UDim2.new(1, 0, 0, 26)
			api.instance.LayoutOrder = 1 + i
		end
	end

	head.Activated:Connect(function()
		self.widgets:toggle(def.id)
		indicator.Visible = self.widgets:isVisible(def.id)
	end)
	head.MouseEnter:Connect(function()
		TweenService:Create(row, TweenInfo.new(0.08), {BackgroundColor3 = c3(C.line)}):Play()
	end)
	head.MouseLeave:Connect(function()
		TweenService:Create(row, TweenInfo.new(0.1), {BackgroundColor3 = c3(C.raised)}):Play()
	end)
	if dots then
		dots.Activated:Connect(function()
			local v = not drawer.Visible
			if v then
				buildDrawer()
			end
			drawer.Visible = v
		end)
	end

	row.Parent = parent
	return row
end

-- -- visibilidad de la barra ------------------------------------------------------------

function Panel:_animate(v)
	if self._tween then
		self._tween:Cancel()
		self._tween = nil
	end
	local H = Styles.metrics.barHeight
	local bar = self.root
	if v then
		bar.Visible = true
		bar.Position = UDim2.fromOffset(0, -(H + 2))
		self._tween = TweenService:Create(bar, TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.fromOffset(0, 0),
		})
		self._tween:Play()
	else
		if self.searchActive then
			self:setSearch(false)
		end
		self._menuOpenAtHide = self.menu and self.menu:isOpen() or false
		if self.menu then
			self.menu.instance.Visible = false
		end
		for _, w in pairs(self.windows) do
			w.instance.Visible = false
		end
		self._tween = TweenService:Create(bar, TweenInfo.new(0.11, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Position = UDim2.fromOffset(0, -(H + 2)),
		})
		self._tween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed then
				bar.Visible = false
			end
		end)
		self._tween:Play()
	end
end

function Panel:isVisible()
	return self.root.Visible
end

function Panel:setVisible(v)
	if v == self.root.Visible then
		return
	end
	self:_animate(v)
	if v then
		if self.menu and self._menuOpenAtHide then
			self.menu.instance.Visible = true
		end
		for _, w in pairs(self.windows) do
			w.instance.Visible = true
		end
	end
	if self.handle then
		self.handle.Visible = not v
	end
end

function Panel:focusSearch()
	if not self.root.Visible then
		self:setVisible(true)
	end
	self:setSearch(true)
end

-- -- watchers --------------------------------------------------------------------------

function Panel:watchEnabled(modId, scope, fn)
	table.insert(self.enabledWatchers, {modId = modId, scope = scope, fn = fn})
end

function Panel:purgeWatchers(scope)
	local alive = {}
	for _, w in ipairs(self.enabledWatchers) do
		if w.scope ~= scope then
			table.insert(alive, w)
		end
	end
	self.enabledWatchers = alive
end

function Panel:notifyEnabled(mod)
	local on = self.host.isEnabled(mod)
	for _, w in ipairs(self.enabledWatchers) do
		if w.modId == mod.id then
			pcall(w.fn, on)
		end
	end
end

return Panel
]=]

__src["src/ui/Renderer.luau"] = [=[
--[[
	Renderer.luau — spec → instancias.

	La decisión que ordena todo el proyecto: ningún módulo crea instancias.
	Un módulo devuelve una especificación; ESTE archivo la interpreta.
	(Aún no hay temas: los estilos salen de Styles.luau, hardcodeados de
	fábrica. En el paso 2 esto pasa a resolver por rol con Theme/Resolve
	sin que cambie ninguna firma.)

	Reglas que ya viven acá:

	- Todo lo renderizado lleva etiqueta de identidad: el atributo plv_path
	  apunta a la ruta del nodo (y de cada sub-parte: track, knob, label...).
	  El inspector del paso 4 va a vivir de ese atributo.
	- Los números de un control se escriben directo, nunca se interpolan.
	- Nada corre en loop: solo hay conexiones de eventos, y las globales se
	  pueden desconectar todas con Renderer.cleanup() — menú cerrado → nada
	  corriendo.
	- Los tweens de respuesta (toggle) nunca pasan de 400 ms.
]]

local Styles = plv_import("src/ui/Styles.luau")
local Identity = plv_import("src/core/Identity.luau")
local Theme = plv_import("src/core/Theme.luau")

local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local FONT = Enum.Font[Styles.text.font]
local FONT_BOLD = Enum.Font[Styles.text.fontBold]

local Renderer = {}
Renderer.Styles = Styles

local C = Theme.colors

local MB1 = Enum.UserInputType.MouseButton1
local TOUCH = Enum.UserInputType.Touch
local MOUSEMOVE = Enum.UserInputType.MouseMovement

------------------------------------------------------------- primitives

-- (la baldosa/monograma vive más abajo: usa c3/mk/tag/corner y Lua resuelve
-- los upvalues léxicos solo hacia adelante)

--- "10B981" → Color3. El renderer convierte; los datos viven como hex para
--- que serializar no sea un problema.
local function c3(hex)
	hex = tostring(hex):gsub("#", "")
	return Color3.fromRGB(
		tonumber(hex:sub(1, 2), 16) or 0,
		tonumber(hex:sub(3, 4), 16) or 0,
		tonumber(hex:sub(5, 6), 16) or 0
	)
end
Renderer.c3 = c3

--- Toda instancia conocida por el sistema lleva su ruta.
local function tag(inst, path)
	inst:SetAttribute("plv_path", path)
	return inst
end
Renderer.tag = tag

local function mk(class, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	return inst
end

local function corner(parent, r)
	local u = Instance.new("UICorner")
	u.CornerRadius = UDim.new(0, r or Styles.metrics.radius)
	u.Parent = parent
	return u
end
Renderer.corner = corner

local function edge(parent, color, transparency)
	local u = Instance.new("UIStroke")
	u.Color = c3(color or C.line)
	u.Transparency = transparency or 0
	u.Thickness = 1
	u.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	u.Parent = parent
	return u
end

--- Brillo "neón blanco" del texto normal: blanco que se siente puro sin
--- ser el hex prohibido (la regla de paleta sigue guardando el repo).
Renderer.NEON = "FBFBFE"
Renderer.edge = edge

--- Mosaico con la inicial del módulo. Deliberadamente SIN emojis: en
--- ejecutores el fallback de fuentes es una lotería; una inicial bold en
--- tile redondeado se ve intencional siempre. El módulo puede declarar
--- `icon = "K"` para forzar la letra.
function Renderer.tile(parent, path, letter, size)
	size = size or 34
	local tile = tag(mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(size, size),
	}), path)
	corner(tile, math.max(6, math.floor(size * 0.28)))
	local l = tag(mk("TextLabel", {
		BackgroundTransparency = 1,
		Font = FONT_BOLD,
		Text = tostring(letter):sub(1, 2):upper(),
		TextSize = math.floor(size * 0.46),
		TextColor3 = c3(C.ash),
		Size = UDim2.new(1, 0, 1, 0),
	}), path .. "/letra")
	l.Parent = tile
	tile.Parent = parent
	return tile, l
end

--- "Sensación": hover y presión con tweens cortos (80 ms). Todo event-driven,
--- cero loops — corre solo mientras el menú está abierto y encima nadie lo
--- mira cerrado.
function Renderer.juice(btn, opts)
	opts = opts or {}
	local rest = opts.rest and c3(opts.rest) or nil
	local hoverBg = c3(opts.hover or C.line)
	if rest then
		btn.MouseEnter:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.08), {BackgroundColor3 = hoverBg}):Play()
		end)
		btn.MouseLeave:Connect(function()
			TweenService:Create(btn, TweenInfo.new(0.08), {BackgroundColor3 = rest}):Play()
		end)
	end
	if opts.press ~= false then
		btn.InputBegan:Connect(function(io)
			if io.UserInputType == MB1 or io.UserInputType == TOUCH then
				TweenService:Create(btn, TweenInfo.new(0.06), {BackgroundTransparency = 0.4}):Play()
			end
		end)
		btn.InputEnded:Connect(function(io)
			if io.UserInputType == MB1 or io.UserInputType == TOUCH then
				TweenService:Create(btn, TweenInfo.new(0.12), {BackgroundTransparency = 0}):Play()
			end
		end)
	end
end

--- TextLabel con los defaults del sistema.
function Renderer.label(parent, path, str, opts)	opts = opts or {}
	local l = tag(mk("TextLabel", {
		BackgroundTransparency = 1,
		Font = (opts.font and Enum.Font[opts.font]) or (opts.bold and FONT_BOLD or FONT),
		Text = str,
		TextColor3 = c3(opts.color or C.bone),
		TextSize = opts.size or Styles.text.size,
		TextXAlignment = opts.align or Enum.TextXAlignment.Left,
		TextTruncate = opts.truncate and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None,
	}), path)
	if opts.size2d then
		l.Size = opts.size2d
	end
	if opts.pos then
		l.Position = opts.pos
	end
	if opts.wrap then
		l.TextWrapped = true
		l.AutomaticSize = Enum.AutomaticSize.Y
		l.Size = opts.size2d or UDim2.new(1, 0, 0, 0)
	end
	l.Parent = parent
	return l
end

--- Texto "neon": un hilo de borde en el color del acento (Contextual =
--- solo el texto), suave — 0.55..0.75 funciona bien.
function Renderer.glow(label, color, transparency)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Thickness = 1
	stroke.Transparency = transparency or 0.6
	stroke.Color = c3(color)
	stroke.Parent = label
	return stroke
end

--- Gradiente de color sobre el texto (marfil→ámbar, etc).
function Renderer.gradientText(label, from, to, rotation)
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(c3(from), c3(to))
	grad.Rotation = rotation or 0
	grad.Parent = label
	return grad
end

--- Icono PNG tintado. `iconId` puede venir de Icons.get(...) o ser nil
--- (en ese caso no se crea nada y devuelve nil).
function Renderer.iconImg(parent, path, iconId, tintColor, size)
	if not iconId then
		return nil
	end
	local img = tag(mk("ImageLabel", {
		BackgroundTransparency = 1,
		Image = iconId,
		ImageColor3 = c3(tintColor),
		Size = UDim2.fromOffset(size or 12, size or 12),
		ScaleType = Enum.ScaleType.Fit,
		AnchorPoint = Vector2.new(0.5, 0.5),
	}), path .. "/icon")
	img.Parent = parent
	return img
end

--- Mármol etéreo: la textura va tintada del color de superficie (multiplica:
--- el sprite es casi-blanco) y queda DEBAJO de todo el contenido (ZIndex 0
--- con ZIndexBehavior Sibling: el menor de los hermanos pinta primero).
function Renderer.textureMarble(parent, path, tint, transparency)
	local Icons = plv_import("src/ui/Icons.luau")
	local id = Icons.get("marble")
	if not id then
		return nil
	end
	local img = tag(mk("ImageLabel", {
		BackgroundTransparency = 1,
		Image = id,
		ImageColor3 = c3(tint),
		ImageTransparency = transparency or 0.72,
		Size = UDim2.new(1, 0, 1, 0),
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = 0,
	}), path .. "/marmol")
	img.Parent = parent
	return img
end

--- Aura radiante detrás de una ventana: SPRITE HERMANO (el contenido de
--- un hermano nunca pasa por debajo del fondo del otro con Sibling, así
--- que la crea el caller como hijo del GUI y la mantiene en posición).
function Renderer.aura(gui, path, color)
	local Icons = plv_import("src/ui/Icons.luau")
	local id = Icons.get("glow")
	if not id then
		return nil
	end
	local img = tag(mk("ImageLabel", {
		BackgroundTransparency = 1,
		Image = id,
		ImageColor3 = c3(color),
		ImageTransparency = 0.55,
		Size = UDim2.new(1, 120, 1, 120),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 1,
		Visible = false,
	}), path .. "/aura")
	img.Parent = gui
	return img
end

--- Halo de energía alrededor de un punto/ícono (anillo con centro libre).
function Renderer.dotHalo(parent, path, color, size)
	local Icons = plv_import("src/ui/Icons.luau")
	local id = Icons.get("dotglow")
	if not id then
		return nil
	end
	local img = tag(mk("ImageLabel", {
		BackgroundTransparency = 1,
		Image = id,
		ImageColor3 = c3(color),
		Size = UDim2.fromOffset(size or 20, size or 20),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	}), path .. "/halo")
	img.Parent = parent
	return img
end

------------------------------------------------------------- conexiones

-- Las conexiones a servicios globales (UserInputService) sobrevivirían a un
-- gui:Destroy(). Acá se registran todas para que Renderer.cleanup() deje
-- CERO cosas corriendo. Las creadas con collectable además se desconectan
-- cuando su dueño se destruye (reconstrucciones de página, etc).
local globalConns = {}

function Renderer.connect(signal, fn)
	local conn = signal:Connect(fn)
	table.insert(globalConns, conn)
	return conn
end

function Renderer.collectable(owner, signal, fn)
	local conn = signal:Connect(fn)
	table.insert(globalConns, conn)
	owner.Destroying:Connect(function()
		conn:Disconnect()
	end)
	return conn
end

function Renderer.cleanup()
	for _, conn in ipairs(globalConns) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	globalConns = {}
end

--- Arrastrar `target` agarrando de `handle`.
function Renderer.draggable(handle, target)
	local dragging = false
	local startPos, origin

	handle.InputBegan:Connect(function(io)
		if io.UserInputType == MB1 or io.UserInputType == TOUCH then
			dragging = true
			startPos = io.Position
			origin = target.Position
		end
	end)

	Renderer.connect(UserInputService.InputChanged, function(io)
		if not dragging then
			return
		end
		if io.UserInputType ~= MOUSEMOVE and io.UserInputType ~= TOUCH then
			return
		end
		local d = io.Position - startPos
		target.Position = UDim2.new(origin.X.Scale, origin.X.Offset + d.X, origin.Y.Scale, origin.Y.Offset + d.Y)
	end)

	Renderer.connect(UserInputService.InputEnded, function(io)
		if io.UserInputType == MB1 or io.UserInputType == TOUCH then
			dragging = false
		end
	end)
end

------------------------------------------------------------- toggle

--- toggle → track, knob, label
function Renderer.toggle(parent, path, node, get, set)
	local H = Styles.metrics.controlHeight
	local row = tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, H),
	}), path)
	row.Parent = parent

	local label = Renderer.label(row, path .. "/label", node.label or node.id, {
		size2d = UDim2.new(1, -52, 1, 0),
		truncate = true,
	})

	local track = tag(mk("Frame", {
		BackgroundColor3 = c3(C.line),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(40, 22),
		Position = UDim2.new(1, -40, 0.5, -11),
	}), path .. "/track")
	corner(track, 11)
	track.Parent = row

	local knob = tag(mk("Frame", {
		BackgroundColor3 = c3(C.bone),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(16, 16),
		Position = UDim2.new(0, 3, 0.5, -8),
	}), path .. "/knob")
	corner(knob, 8)
	knob.Parent = track

	local lastTween = nil
	local function render(on)
		track.BackgroundColor3 = c3(on and C.accent or C.line)
		local target = on and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8)
		-- respuesta corta (<400ms), nunca dos por el mismo motivo
		if lastTween then
			lastTween:Cancel()
		end
		lastTween = TweenService:Create(knob, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = target})
		lastTween:Play()
	end

	row.Activated:Connect(function()
		local v = not get()
		set(v)
		render(v)
	end)

	render(get())
	return {instance = row, refresh = function()
		render(get())
	end}
end

------------------------------------------------------------- slider

--- slider → track, fill, knob, label, value
--- El número se escribe directo: los valores numéricos nunca se interpolan.
function Renderer.slider(parent, path, node, get, set)
	local min, max = node.min, node.max
	local step = node.step or 1

	local row = tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Styles.metrics.sliderHeight),
	}), path)
	row.Parent = parent

	Renderer.label(row, path .. "/label", node.label or node.id, {
		size2d = UDim2.new(1, -64, 0, 20),
		truncate = true,
	})
	local value = Renderer.label(row, path .. "/value", "", {
		color = C.ash,
		size2d = UDim2.new(0, 60, 0, 20),
		pos = UDim2.new(1, -60, 0, 0),
		align = Enum.TextXAlignment.Right,
	})

	local track = tag(mk("Frame", {
		BackgroundColor3 = c3(C.line),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 5),
		Position = UDim2.new(0, 0, 0, 36),
	}), path .. "/track")
	corner(track, 3)
	track.Parent = row

	local fill = tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 0, 1, 0),
	}), path .. "/fill")
	corner(fill, 3)
	fill.Parent = track

	local knob = tag(mk("Frame", {
		BackgroundColor3 = c3(C.bone),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
	}), path .. "/knob")
	corner(knob, 7)
	knob.Parent = track

	-- Hitbox invisible encima: la fill y el knob son solo visuales.
	local hit = mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.new(0, 0, 0, 26),
		ZIndex = 3,
	})
	hit.Parent = row

	local function render(v)
		local pct = (v - min) / math.max(max - min, 1e-9)
		fill.Size = UDim2.new(pct, 0, 1, 0)
		knob.Position = UDim2.new(pct, 0, 0.5, 0)
		value.Text = tostring(v)
	end

	local function fromX(x)
		local w = track.AbsoluteSize.X
		local pct = math.clamp((x - track.AbsolutePosition.X) / math.max(w, 1), 0, 1)
		local raw = min + (max - min) * pct
		local stepped = min + math.floor((raw - min) / step + 0.5) * step
		return math.clamp(stepped, min, max)
	end

	local function commit(v)
		if v ~= get() then
			set(v)
		end
		render(v)
	end

	-- el knob "agrande" al agarrarlo: feedback táctil sin loops
	local function knobSize(px)
		TweenService:Create(knob, TweenInfo.new(0.1, Enum.EasingStyle.Quad), {Size = UDim2.fromOffset(px, px)}):Play()
	end

	local dragging = false
	hit.InputBegan:Connect(function(io)
		if io.UserInputType == MB1 or io.UserInputType == TOUCH then
			dragging = true
			knobSize(18)
			commit(fromX(io.Position.X))
		end
	end)
	Renderer.collectable(row, UserInputService.InputChanged, function(io)
		if dragging and (io.UserInputType == MOUSEMOVE or io.UserInputType == TOUCH) then
			commit(fromX(io.Position.X))
		end
	end)
	Renderer.collectable(row, UserInputService.InputEnded, function(io)
		if io.UserInputType == MB1 or io.UserInputType == TOUCH then
			dragging = false
			knobSize(14)
		end
	end)

	render(get())
	return {instance = row}
end

------------------------------------------------------------- range

--- range → dos knobs sobre el mismo track; get()/set() con {low, high}.
function Renderer.range(parent, path, node, get, set)
	local min, max = node.min, node.max
	local step = node.step or 1

	local row = tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Styles.metrics.sliderHeight),
	}), path)
	row.Parent = parent

	Renderer.label(row, path .. "/label", node.label or node.id, {
		size2d = UDim2.new(1, -100, 0, 20),
		truncate = true,
	})
	local value = Renderer.label(row, path .. "/value", "", {
		color = C.ash,
		size2d = UDim2.new(0, 96, 0, 20),
		pos = UDim2.new(1, -96, 0, 0),
		align = Enum.TextXAlignment.Right,
	})

	local track = tag(mk("Frame", {
		BackgroundColor3 = c3(C.line),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 5),
		Position = UDim2.new(0, 0, 0, 36),
	}), path .. "/track")
	corner(track, 3)
	track.Parent = row

	local fill = tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
	}), path .. "/fill")
	corner(fill, 3)
	fill.Parent = track

	local knobLow = tag(mk("Frame", {
		BackgroundColor3 = c3(C.bone),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}), path .. "/knoblow")
	corner(knobLow, 7)
	knobLow.Parent = track

	local knobHigh = tag(mk("Frame", {
		BackgroundColor3 = c3(C.bone),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(0.5, 0.5),
	}), path .. "/knobhigh")
	corner(knobHigh, 7)
	knobHigh.Parent = track

	local hit = mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, 26),
		Position = UDim2.new(0, 0, 0, 26),
		ZIndex = 3,
	})
	hit.Parent = row

	local function pctOf(v)
		return (v - min) / math.max(max - min, 1e-9)
	end

	local function render(pair)
		local lo, hi = pair[1], pair[2]
		local p1, p2 = pctOf(lo), pctOf(hi)
		fill.Position = UDim2.new(p1, 0, 0, 0)
		fill.Size = UDim2.new(p2 - p1, 0, 1, 0)
		knobLow.Position = UDim2.new(p1, 0, 0.5, 0)
		knobHigh.Position = UDim2.new(p2, 0, 0.5, 0)
		value.Text = tostring(lo) .. " – " .. tostring(hi)
	end

	local function fromX(x)
		local w = track.AbsoluteSize.X
		local pct = math.clamp((x - track.AbsolutePosition.X) / math.max(w, 1), 0, 1)
		local raw = min + (max - min) * pct
		local stepped = min + math.floor((raw - min) / step + 0.5) * step
		return math.clamp(stepped, min, max)
	end

	-- El drag agarra el knob más cercano. low nunca pasa de high y viceversa.
	local dragSide = nil
	local function press(io)
		local v = fromX(io.Position.X)
		local pair = get()
		if math.abs(v - pair[1]) <= math.abs(v - pair[2]) then
			dragSide = 1
		else
			dragSide = 2
		end
		local lo, hi = pair[1], pair[2]
		if dragSide == 1 then
			lo = math.min(v, hi)
		else
			hi = math.max(v, lo)
		end
		set({lo, hi})
		render({lo, hi})
	end

	hit.InputBegan:Connect(function(io)
		if io.UserInputType == MB1 or io.UserInputType == TOUCH then
			press(io)
		end
	end)
	Renderer.collectable(row, UserInputService.InputChanged, function(io)
		if dragSide and (io.UserInputType == MOUSEMOVE or io.UserInputType == TOUCH) then
			press(io)
		end
	end)
	Renderer.collectable(row, UserInputService.InputEnded, function(io)
		if io.UserInputType == MB1 or io.UserInputType == TOUCH then
			dragSide = nil
		end
	end)

	render(get())
	return {instance = row}
end

------------------------------------------------------------- dropdown

--- dropdown → label + botón + lista de opciones.
function Renderer.dropdown(parent, path, node, get, set)
	local wrap = tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Styles.metrics.controlHeight),
		AutomaticSize = Enum.AutomaticSize.Y,
	}), path)
	local wrapLayout = Instance.new("UIListLayout")
	wrapLayout.SortOrder = Enum.SortOrder.LayoutOrder
	wrapLayout.Padding = UDim.new(0, 4)
	wrapLayout.Parent = wrap

	local head = mk("Frame", {BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, Styles.metrics.controlHeight)})
	head.LayoutOrder = 1

	Renderer.label(head, path .. "/label", node.label or node.id, {
		size2d = UDim2.new(1, -160, 1, 0),
		truncate = true,
	})

	local current = node.default or (node.options and node.options[1]) or ""
	local btn = tag(mk("TextButton", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 160, 0, 26),
		Position = UDim2.new(1, -160, 0.5, -13),
		Font = FONT,
		TextSize = Styles.text.size,
		TextColor3 = c3(C.bone),
		Text = "",
	}), path .. "/button")
	corner(btn)
	edge(btn)
	Renderer.juice(btn, {rest = C.raised, hover = C.line})
	btn.Parent = head

	local btnText = Renderer.label(btn, path .. "/value", tostring(get() or current), {
		size2d = UDim2.new(1, -24, 1, 0),
		pos = UDim2.new(0, 10, 0, 0),
		truncate = true,
	})
	Renderer.label(btn, path .. "/arrow", "▾", {
		color = C.ash,
		size2d = UDim2.new(0, 18, 1, 0),
		pos = UDim2.new(1, -20, 0, 0),
		align = Enum.TextXAlignment.Center,
	})
	head.Parent = wrap

	-- La lista de opciones empuja el layout al abrirse (no flota sobre nada).
	local list = tag(mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, #node.options * 28),
		Visible = false,
	}), path .. "/options")
	list.LayoutOrder = 2
	corner(list, 4)
	edge(list)
	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = list

	for i, opt in ipairs(node.options) do
		local ob = mk("TextButton", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 28),
			Font = FONT,
			TextSize = Styles.text.size,
			TextColor3 = c3(C.ash),
			Text = opt,
			TextXAlignment = Enum.TextXAlignment.Left,
			LayoutOrder = i,
		})
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.Parent = ob
		ob.MouseEnter:Connect(function()
			ob.TextColor3 = c3(C.bone)
		end)
		ob.MouseLeave:Connect(function()
			ob.TextColor3 = c3(C.ash)
		end)
		ob.Activated:Connect(function()
			set(opt)
			btnText.Text = opt
			list.Visible = false
		end)
		ob.Parent = list
	end

	btn.Activated:Connect(function()
		list.Visible = not list.Visible
	end)

	wrap.Parent = parent
	btnText.Text = tostring(get())
	return {instance = wrap}
end

------------------------------------------------------------- color

--- color → muestra + ciclo por los anclajes curados (la rueda de armonía
--- completa llega con Harmony; acá nunca se sale de la paleta).
function Renderer.color(parent, path, node, get, set)
	local H = Styles.metrics.controlHeight
	local row = tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, H),
	}), path)
	row.Parent = parent

	Renderer.label(row, path .. "/label", node.label or node.id, {
		size2d = UDim2.new(1, -150, 1, 0),
		truncate = true,
	})

	local name = Renderer.label(row, path .. "/value", "", {
		color = C.ash,
		size2d = UDim2.new(0, 110, 1, 0),
		pos = UDim2.new(1, -134, 0, 0),
		align = Enum.TextXAlignment.Right,
	})

	local swatch = tag(mk("Frame", {
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(20, 20),
		Position = UDim2.new(1, -20, 0.5, -10),
	}), path .. "/swatch")
	corner(swatch, 6)
	swatch.Parent = row

	local function indexOf(hex)
		for i, a in ipairs(Styles.accents) do
			if a.hex == hex then
				return i
			end
		end
		return 0
	end

	local function render(hex)
		local i = indexOf(hex)
		local anchor = Styles.accents[i] or Styles.accents[1]
		swatch.BackgroundColor3 = c3(anchor.hex)
		name.Text = anchor.name
	end

	row.Activated:Connect(function()
		local i = indexOf(get())
		local next = Styles.accents[(i % #Styles.accents) + 1]
		set(next.hex)
		render(next.hex)
	end)

	render(get() or Styles.accents[1].hex)
	if not get() then
		set(Styles.accents[1].hex)
	end
	return {instance = row}
end

------------------------------------------------------------- bind

--- bind → captura la próxima tecla. Esc cancela.
function Renderer.bind(parent, path, node, get, set)
	local H = Styles.metrics.controlHeight
	local row = tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, H),
	}), path)
	row.Parent = parent

	Renderer.label(row, path .. "/label", node.label or node.id, {
		size2d = UDim2.new(1, -130, 1, 0),
		truncate = true,
	})

	local btn = tag(mk("TextButton", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 130, 0, 26),
		Position = UDim2.new(1, -130, 0.5, -13),
		Font = FONT,
		TextSize = Styles.text.size,
		TextColor3 = c3(C.ash),
	}), path .. "/button")
	corner(btn)
	edge(btn)
	Renderer.juice(btn, {rest = C.raised, hover = C.line})
	btn.Parent = row

	local capturing = false
	local function render()
		btn.Text = capturing and "Presioná una tecla…" or (get() or "Sin tecla")
	end

	btn.Activated:Connect(function()
		capturing = true
		render()
	end)

	Renderer.collectable(row, UserInputService.InputBegan, function(io)
		if not capturing or io.UserInputType ~= Enum.UserInputType.Keyboard then
			return
		end
		if io.KeyCode == Enum.KeyCode.Escape then
			capturing = false
			render()
			return
		end
		set(io.KeyCode.Name)
		capturing = false
		render()
	end)

	render()
	return {instance = row}
end

------------------------------------------------------------- text

--- text → TextBox editable; confirma con Enter.
function Renderer.text(parent, path, node, get, set)
	local H = Styles.metrics.controlHeight
	local row = tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, H),
	}), path)
	row.Parent = parent

	Renderer.label(row, path .. "/label", node.label or node.id, {
		size2d = UDim2.new(1, -160, 1, 0),
		truncate = true,
	})

	local box = tag(mk("TextBox", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 160, 0, 26),
		Position = UDim2.new(1, -160, 0.5, -13),
		Font = FONT,
		TextSize = Styles.text.size,
		TextColor3 = c3(C.bone),
		PlaceholderColor3 = c3(C.ash),
		PlaceholderText = node.placeholder or "…",
		Text = tostring(get() or ""),
		ClearTextOnFocus = false,
	}), path .. "/input")
	corner(box, 4)
	edge(box)
	box.Parent = row

	box.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			set(box.Text)
		end
	end)

	return {instance = row}
end

------------------------------------------------------------- button / note / separator / group

--- button → ejecuta node.onPress().
function Renderer.button(parent, path, node)
	-- regla de la casa: los botones son NARANJAS o BLANCOS (cta del tema)
	local btn = tag(mk("TextButton", {
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, Styles.metrics.controlHeight),
		Font = Enum.Font[Styles.text.fontBar],
		TextSize = Styles.text.size,
		TextColor3 = c3(C.cta),
		Text = node.label or node.id,
	}), path)
	corner(btn)
	local btnEdge = edge(btn, C.cta, 0.3)
	Renderer.glow(btn, C.cta, 0.82)
	btn.Parent = parent

	btn.MouseEnter:Connect(function()
		btnEdge.Transparency = 0.05
		btn.BackgroundColor3 = c3(C.raised)
	end)
	btn.MouseLeave:Connect(function()
		btnEdge.Transparency = 0.3
		btn.BackgroundColor3 = c3(C.panel)
	end)

	btn.Activated:Connect(function()
		if node.onPress then
			local ok, err = pcall(node.onPress)
			if not ok then
				warn("[PolloV2] botón " .. path .. ": " .. tostring(err))
			end
		end
	end)

	return {instance = btn}
end

--- note → texto dim, envuelto.
function Renderer.note(parent, path, node)
	local l = Renderer.label(parent, path, node.text or node.label or "", {
		color = C.ash,
		size = Styles.text.dim,
		wrap = true,
		size2d = UDim2.new(1, 0, 0, 0),
	})
	return {instance = l}
end

--- separator → una línea.
function Renderer.separator(parent, path)
	local wrap = tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 9),
	}), path)
	local line = tag(mk("Frame", {
		BackgroundColor3 = c3(C.line),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 0, 4),
	}), path .. "/line")
	line.Parent = wrap
	wrap.Parent = parent
	return {instance = wrap}
end

--- group/row → contenedor con hijos.
function Renderer.group(parent, path, node, ctx)
	local wrap = tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	}), path)
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = wrap

	if node.label then
		local head = Renderer.label(wrap, path .. "/header", node.label, {
			color = C.ash,
			size = Styles.text.small,
			bold = true,
			size2d = UDim2.new(1, 0, 0, 18),
		})
		head.LayoutOrder = 0
	end

	for i, child in ipairs(node.children or {}) do
		local api = Renderer.node(wrap, Identity.build(path, child.id), child, ctx)
		if api and api.instance then
			api.instance.LayoutOrder = i
		end
	end

	wrap.Parent = parent
	return {instance = wrap}
end

------------------------------------------------------------- dispatcher

local BUILDERS = {
	toggle = Renderer.toggle,
	slider = Renderer.slider,
	range = Renderer.range,
	dropdown = Renderer.dropdown,
	color = Renderer.color,
	bind = Renderer.bind,
	text = Renderer.text,
}

--- Punto de entrada: un nodo del spec → instancias.
--- ctx = {host = , mod = } — el renderer nunca toca el estado directamente:
--- lee/escribe a través del host (que dispara onChange del módulo).
function Renderer.node(parent, path, node, ctx)
	assert(type(node) == "table" and type(node.id) == "string" and node.id ~= "",
		"Renderer: nodo sin id en " .. tostring(path))
	assert(type(node.kind) == "string", "Renderer: nodo sin kind en " .. path)

	if node.kind == "group" or node.kind == "row" then
		return Renderer.group(parent, path, node, ctx)
	elseif node.kind == "button" then
		assert(type(node.onPress) == "function", "Renderer: button sin onPress en " .. path)
		return Renderer.button(parent, path, node)
	elseif node.kind == "note" then
		return Renderer.note(parent, path, node)
	elseif node.kind == "separator" then
		return Renderer.separator(parent, path)
	end

	local builder = BUILDERS[node.kind]
	if not builder then
		error("Renderer: kind desconocido '" .. tostring(node.kind) .. "' en " .. path)
	end

	local host, mod = ctx.host, ctx.mod
	local get = function()
		return host.getValue(mod, node.id)
	end
	local set = function(v)
		host.setValue(mod, node.id, v)
	end

	return builder(parent, path, node, get, set)
end

return Renderer
]=]

__src["src/ui/Styles.luau"] = [=[
--[[
	Styles.luau — estilos de fábrica del PASO 1.

	Esto es deliberadamente temporal: en el paso 2 (Theme + Resolve) ningún
	componente va a leer de acá, todo va a pasar por la cadena de resolución
	por rol. Mientras tanto, es el ÚNICO lugar del renderer donde viven los
	colores y las métricas — si hay un color escrito a mano en otro lado,
	está mal.

	Los valores son los tokens curados de docs/pollov2/idea.md. El gate
	tools/check_palette.py bloquea blancos puros, negros puros y primarios.

	Este módulo es Lua puro (fuentes como strings, no Enums): no toca Roblox.
]]

local Styles = {}

-- Neutros curados (idea.md). Nunca #FFFFFF ni #000000.
Styles.colors = {
	void = "0B0B0C", -- fondo. Negro con un pelo de azul
	panel = "141416", -- superficie del panel
	raised = "1C1C1F", -- hover y selección
	line = "2A2A2E", -- bordes y separadores
	bone = "EDEDEF", -- texto. Hueso, no blanco
	ash = "8A8A93", -- etiquetas y unidades
	accent = "10B981", -- esmeralda, el de fábrica
	accentDim = "0E5C43",
	danger = "E11D48", -- rubí (semántico)
	success = "10B981",
}

-- Anclajes de acento, en el orden de la rueda de armonía. El kind `color`
-- del paso 1 cicla por acá; en pasos posteriores esto lo agarra Harmony.
Styles.accents = {
	{name = "Esmeralda", hex = "10B981"},
	{name = "Jade", hex = "059669"},
	{name = "Turquesa", hex = "14B8A6"},
	{name = "Cobalto", hex = "2563EB"},
	{name = "Zafiro", hex = "3B82F6"},
	{name = "Orquídea", hex = "A855F7"},
	{name = "Coral", hex = "FB7185"},
	{name = "Rubí", hex = "E11D48"},
	{name = "Ámbar", hex = "F59E0B"},
	{name = "Cobre", hex = "EA7C47"},
}

-- Métrica del sistema. Tamaños escritos a mano en otro archivo = bug.
Styles.metrics = {
	-- barra superior: fina, a todo lo ancho, siempre visible arriba
	barHeight = 32,
	-- ventanas flotantes (categorías, buscador, pegatinas): densas,
	-- infinitas, arrastrables a cualquier lado
	windowWidth = 264,
	windowMaxHeight = 470,
	windowHeaderHeight = 32,
	cascadeStep = 24,
	-- controles
	radius = 8,
	rowHeight = 36,
	controlHeight = 34,
	sliderHeight = 54,
	padding = 10,
	dockSize = 44,
	-- pegatinas: tarjeta compacta (etiqueta chica + valor grande)
	stickerWidth = 122,
	stickerHeight = 48,
}

Styles.text = {
	size = 14,
	dim = 13,
	small = 11,
	title = 17,
	font = "Gotham",
	fontBold = "GothamBold",
	fontBar = "Ubuntu", -- la barra: sans limpia aire hack-client
}

return Styles
]=]

__src["src/ui/Tools.luau"] = [=[
--[[
	Tools.luau — las ventanitas de herramientas que caen de la barra:
	Temas (galería), Dex (explorador mínimo), Yield (comandos).

	Cada función llena el `content` de una CategoryWindow. Son simples a
	postas: utilidad rápida, cero carga. Nada corre cerrado.
]]

local Renderer = plv_import("src/ui/Renderer.luau")
local Styles = plv_import("src/ui/Styles.luau")
local Theme = plv_import("src/core/Theme.luau")

local c3 = Renderer.c3
local mk = function(class, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	return inst
end

local Tools = {}

-- -- Temas -------------------------------------------------------------

function Tools.themes(content)
	local C = Theme.colors
	for i, key in ipairs(Theme.list()) do
		local path = "tools/temas/" .. key
		local row = Renderer.tag(mk("TextButton", {
			BackgroundColor3 = c3(C.raised),
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.new(1, 0, 0, 34),
			LayoutOrder = i,
			AutoButtonColor = false,
		}), path)
		Renderer.corner(row, 6)

		local swatch = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3((Theme.palettes[i].tokens.accent) or "F59E0B"),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(14, 14),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
		}), path .. "/muestra")
		Renderer.corner(swatch, 4)
		Renderer.edge(swatch).Transparency = 0.4
		swatch.Parent = row

		Renderer.label(row, path .. "/nombre", Theme.label(key), {
			font = Styles.text.fontBar,
			size = 13,
			size2d = UDim2.new(1, -64, 1, 0),
			pos = UDim2.new(0, 32, 0, 0),
		})

		local dot = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.accent),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(7, 7),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(1, -16, 0.5, 0),
			Visible = Theme.current() == key,
		}), path .. "/activo")
		Renderer.corner(dot, 4)
		dot.Parent = row

		row.Activated:Connect(function()
			if Theme.current() ~= key then
				Theme.set(key)
			end
		end)
		row.Parent = content
	end
	local n = Renderer.note(content, "tools/temas/nota", {
		id = "nota",
		kind = "note",
		text = "El estado del menú sobrevive al cambio de tema.",
	})
	n.instance.LayoutOrder = 99
end

-- -- scripts externos ---------------------------------------------------

--- Dex Recontinued / Infinite Yield / Hydroxide cargan como snippets que
--- se auto-descargan (como los pega cualquiera en su executor).
Tools.EXTERNALS = {
	dex = {
		label = "Dex",
		snippet = [[loadstring(game:HttpGet("https://github.com/Tesker-103/DexRecontinued/releases/latest/download/out.lua"))()]],
		guiNames = {"dex"},
	},
	yield = {
		label = "Inf Yield",
		snippet = [[loadstring(game:HttpGet('https://raw.githubusercontent.com/DarkNetworks/Infinite-Yield/main/latest.lua'))()]],
		guiNames = {"iy", "yield"},
	},
	hydroxide = {
		label = "Hydroxide",
		snippet = [[local function w(p) return loadstring(game:HttpGet(("https://raw.githubusercontent.com/Upbolt/Hydroxide/revision/%s.lua"):format(p)), p .. ".lua")() end  w("init")  w("ui/main")]],
		guiNames = {"hydroxide", "hydro"},
	},
}

Tools.launched = {} -- key -> {at = os.clock(), before = {topGuiName → true}}

local function hui()
	return (gethui and gethui()) or game:GetService("CoreGui")
end

local function topGuiSnapshot()
	local out = {}
	for _, ch in ipairs(hui():GetChildren()) do
		if ch:IsA("GuiObject") or ch.ClassName == "ScreenGui" then
			out[ch.Name] = true
		end
	end
	return out
end

--- Inyecta el script y deja constancia (para la ventana Active).
function Tools.runExternal(key)
	local ext = Tools.EXTERNALS[key]
	assert(ext, "externo desconocido: " .. tostring(key))
	task.spawn(function()
		print("[PolloV2] " .. ext.label .. ": inyectando…")
		Tools.launched[key] = {at = os.clock(), before = topGuiSnapshot()}
		local fn, cerr = loadstring(ext.snippet, "@" .. key)
		if not fn then
			Tools.launched[key] = nil
			warn("[PolloV2] " .. ext.label .. ": error compilando: " .. tostring(cerr))
			return
		end
		local okRun, rerr = pcall(fn)
		if not okRun then
			Tools.launched[key] = nil
			warn("[PolloV2] " .. ext.label .. ": error al correr: " .. tostring(rerr))
		else
			print("[PolloV2] " .. ext.label .. " listo.")
		end
	end)
end

function Tools.isActive(key)
	return Tools.launched[key] ~= nil
end

--- Desinyección BEST-EFFORT: un script ajeno no viene con botón de
--- apagado; cerramos sus GUI top-level (los que aparecieron tras la
--- inyección o casan por nombre, nunca el nuestro).
function Tools.desinject(key)
	local info = Tools.launched[key]
	if not info then
		return false
	end
	local closed = 0
	-- barrido PROFUNDO: Dex a veces deja sus GUI anidadas/raros; tocamos
	-- con la podadora todo top-level sospechoso que no sea nuestro
	local roots = {hui()}
	pcall(function()
		table.insert(roots, game:GetService("CoreGui"))
	end)
	pcall(function()
		table.insert(roots, game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui"))
	end)
	local seenKill = {}
	for _, root in ipairs(roots) do
		if root then
			for _, ch in ipairs(root:GetChildren()) do
				if ch.Name ~= "PolloV2" and (ch:IsA("ScreenGui") or ch:IsA("Folder") or ch:IsA("Model")) and not seenKill[ch] then
					local n = ch.Name:lower()
					local hit = info.before[ch.Name] ~= true
					-- Dex: dexnew, dexnewstorage, dexinput…; habitual match por substring
					local markers = Tools.EXTERNALS[key].guiNames
					for _, marker in ipairs(markers) do
						if n:find(marker, 1, true) then
							hit = true
							break
						end
					end
					if hit then
						seenKill[ch] = true
						pcall(function()
							ch.Enabled = false
							ch:Destroy()
						end)
						closed = closed + 1
					end
				end
			end
		end
	end
	Tools.launched[key] = nil
	print("[PolloV2] " .. Tools.EXTERNALS[key].label .. ": GUI cerrada (" .. closed .. " objetos). Aviso: los hooks internos pueden quedar vivos — desincarga total = reiniciar el juego.")
	return true
end

--- Ventana Active: qué hay inyectado + botón Desinyectar.
function Tools.active(content)
	local C = Theme.colors

	local i = 0
	for key, ext in pairs(Tools.EXTERNALS) do
		i = i + 1
		local path = "tools/active/" .. key
		local row = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.raised),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 36),
			LayoutOrder = i,
		}), path)
		Renderer.corner(row, 6)

		local dotC = Tools.isActive(key) and C.success or C.ash
		local dot = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(dotC),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(8, 8),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
		}), path .. "/estado")
		Renderer.corner(dot, 4)
		dot.Parent = row

		local nameLbl = Renderer.label(row, path .. "/n", ext.label, {
			font = Styles.text.fontBar,
			size = 13,
			size2d = UDim2.new(1, -(26 + 96), 1, -10),
			pos = UDim2.new(0, 26, 0, 4),
			truncate = true,
		})
		local stLbl = Renderer.label(row, path .. "/s", Tools.isActive(key) and "inyectado" or "sin inyectar", {
			font = Styles.text.fontBar,
			size = 10,
			color = Tools.isActive(key) and C.success or C.ash,
			size2d = UDim2.new(1, -(26 + 96), 0, 10),
			pos = UDim2.new(0, 26, 1, -14),
			truncate = true,
		})

		local btn = Renderer.tag(mk("TextButton", {
			BackgroundColor3 = c3(Tools.isActive(key) and C.cta or C.line),
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.new(0, 86, 0, 22),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			AutoButtonColor = false,
		}), path .. "/btn")
		Renderer.corner(btn, 6)
		local btnLbl = Renderer.label(btn, path .. "/btn/t", Tools.isActive(key) and "Desinyectar" or "—", {
			font = Styles.text.fontBar,
			size = 11,
			color = Tools.isActive(key) and (Theme.current() == "angelico" and C.bone or C.panel) or C.ash,
			size2d = UDim2.new(1, 0, 1, 0),
			align = Enum.TextXAlignment.Center,
		})
		btn.Parent = row

		local K, E = key, ext
		btn.Activated:Connect(function()
			if not Tools.isActive(K) then
				return
			end
			Tools.desinject(K)
			dot.BackgroundColor3 = c3(C.ash)
			nameLbl.TextColor3 = c3(C.bone)
			stLbl.Text = "desinyectado"
			stLbl.TextColor3 = c3(C.ash)
			btn.BackgroundColor3 = c3(C.line)
			btnLbl.Text = "—"
			btnLbl.TextColor3 = c3(C.ash)
		end)
		row.Parent = content
	end

	local n = Renderer.note(content, "tools/active/nota", {
		id = "nota",
		kind = "note",
		text = "Desinyectar cierra su GUI. Un script ajeno no trae botón de apagado: sus hooks pueden quedar vivos entre bambalinas.",
	})
	n.instance.LayoutOrder = 999
end

return Tools
]=]

__src["src/ui/Widgets.luau"] = [=[
--[[
	Widgets.luau — pegatinas: tarjetas chiquitas que se clavan en cualquier
	lado de la pantalla y viven por fuera del panel.

	Tarjeta: etiqueta en versalita (ash) arriba, valor grande (bone) abajo,
	barra de acento a la izquierda. Arrastrables con el mismo patrón del dock
	(tap vs drag).

	Reglas de vida:
	- nada corre si la pegatina no está visible: los loops nacen con setVisible(true)
	  y mueren con setVisible(false) o con el shutdown;
	- las de estado (Módulos activos) no tienen loop: se actualizan por evento;
	- ninguna toca el juego más que para LEER (posición usa el character).
]]

local Renderer = plv_import("src/ui/Renderer.luau")
local Styles = plv_import("src/ui/Styles.luau")
local Theme = plv_import("src/core/Theme.luau")
local Icons = plv_import("src/ui/Icons.luau")

local RunService = game:GetService("RunService")

local c3 = Renderer.c3
local mk = function(class, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	return inst
end

local DIAS = {Mon = "lun", Tue = "mar", Wed = "mié", Thu = "jue", Fri = "vie", Sat = "sáb", Sun = "dom"}
local MESES = {Jan = "ene", Feb = "feb", Mar = "mar", Apr = "abr", May = "may", Jun = "jun", Jul = "jul", Aug = "ago", Sep = "sep", Oct = "oct", Nov = "nov", Dec = "dic"}

local Widgets = {}
Widgets.__index = Widgets

------------------------------------------------ fabricante genérico

--- Esqueleto compartido: tarjeta + etiqueta + valor + drag + ciclo de vida.
--- build(gui, path) recibe defs con refread(): (texto del valor) y
--- opcionalmente interval (segundos) o mode="frames" (fps).
local function sticker(gui, path, def)
	local C = Theme.colors
	local M = Styles.metrics

	local H = def.height or M.stickerHeight
	local frame = Renderer.tag(mk("Frame", {
		Name = "Sticker_" .. def.id,
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(def.width or M.stickerWidth, H),
		Position = UDim2.new(0, (def.x or 70), 0, (def.y or 16)),
		Visible = false,
	}), "widget/" .. def.id)
	Renderer.corner(frame, 10)
	Renderer.edge(frame)
	frame.Parent = gui

	-- barra de acento
	local bar = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 3, 1, -16),
		Position = UDim2.new(0, 0, 0, 8),
	}), "widget/" .. def.id .. "/barra")
	Renderer.corner(bar, 2)
	bar.Parent = frame

	Renderer.label(frame, "widget/" .. def.id .. "/etiqueta", (def.title):upper(), {
		color = C.ash,
		size = 9,
		bold = true,
		size2d = UDim2.new(1, -20, 0, 12),
		pos = UDim2.new(0, 12, 0, 7),
		truncate = true,
	})
	local valueY = 19
	local valor = Renderer.label(frame, "widget/" .. def.id .. "/valor", "—", {
		font = def.valueFont,
		bold = def.valueFont == nil,
		size = def.valueSize or 15,
		size2d = UDim2.new(1, -20, 0, (def.valueSize or 15) + 3),
		pos = UDim2.new(0, 12, 0, valueY),
		truncate = true,
	})

	-- brillo ámbar suave si la pegatina lo pide (estilo neon)
	if def.valueGlow then
		Renderer.glow(valor, C.accent, 0.8)
	end

	-- segunda línea opcional (ej. reloj: día y fecha)
	local sub = nil
	if def.sub then
		sub = Renderer.label(frame, "widget/" .. def.id .. "/sub", "", {
			color = C.ash,
			size = 10,
			size2d = UDim2.new(1, -20, 0, 12),
			pos = UDim2.new(0, 12, 0, H - 18),
			truncate = true,
		})
	end

	Renderer.draggable(frame, frame)

	local st = {dead = false, conn = nil, thread = nil}

	local function refreshNow()
		local ok, txt = pcall(def.read, def)
		valor.Text = ok and tostring(txt) or "—"
		if sub and def.sub then
			local ok2, txt2 = pcall(def.sub, def)
			sub.Text = ok2 and tostring(txt2) or ""
		end
	end

	local function stopLoop()
		if st.conn then
			st.conn:Disconnect()
			st.conn = nil
		end
	end

	function apiSetVisible(v)
		if frame.Visible == v then
			return
		end
		frame.Visible = v
		if v then
			refreshNow()
			if def.interval and not st.thread then
				st.thread = task.spawn(function()
					while frame.Visible and not st.dead do
						task.wait(def.interval)
						if frame.Visible and not st.dead then
							refreshNow()
						end
					end
					st.thread = nil
				end)
			elseif def.mode == "frames" and not st.conn then
				local frames, acc = 0, 0
				st.conn = RunService.Heartbeat:Connect(function(dt)
					frames = frames + 1
					acc = acc + dt
					if acc >= 0.5 then
						valor.Text = tostring(math.floor(frames / acc + 0.5))
						frames, acc = 0, 0
					end
				end)
			end
		else
			stopLoop() -- el thread sale solo al próximo wait
		end
	end

	local api = {
		instance = frame,
		setVisible = apiSetVisible,
		isVisible = function()
			return frame.Visible
		end,
		toggle = function()
			apiSetVisible(not frame.Visible)
		end,
		refresh = refreshNow, -- para pegatinas por evento, sin loop
		destroy = function()
			st.dead = true
			stopLoop()
			frame:Destroy()
		end,
	}
	return api
end

------------------------------------------------ watermark PolloV2

--- Idéntica cromada que las demás pegatinas (panel, redondez, keyline,
--- barra ámbar, drag); en vez de valor textual lleva el pollito + nombre
--- con brillo — el sello Watermark típicó de Vape.
local function buildPollo(gui, path, def)
	local C = Theme.colors

	local frame = Renderer.tag(mk("Frame", {
		Name = "Sticker_pollo",
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(def.width or 132, def.height or 46),
		Position = UDim2.new(0, def.x or 70, 0, def.y or 16),
		Visible = false,
	}), path)
	Renderer.corner(frame, 10)
	Renderer.edge(frame)
	frame.Parent = gui

	local bar = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 3, 1, -16),
		Position = UDim2.new(0, 0, 0, 8),
	}), path .. "/barra")
	Renderer.corner(bar, 2)
	bar.Parent = frame

	local iconId = Icons.get("chicken")
	local textX = 12
	if iconId then
		local ch = Renderer.tag(mk("ImageLabel", {
			BackgroundTransparency = 1,
			Image = iconId,
			Size = UDim2.fromOffset(22, 22),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 11, 0.5, -6),
			ScaleType = Enum.ScaleType.Fit,
		}), path .. "/pollo")
		ch.Parent = frame
		textX = 38
	end

	Renderer.label(frame, path .. "/marca", "P O L L O V 2", {
		font = Styles.text.fontBar,
		size = 13,
		bold = iconId == nil,
		size2d = UDim2.new(1, -(textX + 8), 0, 18),
		pos = UDim2.new(0, textX, 0, 11),
		truncate = true,
	})
	local nombre = frame:FindFirstChildOfClass("TextLabel")
	if nombre then
		Renderer.glow(nombre, Renderer.NEON, 0.75)
	end
	Renderer.label(frame, path .. "/sub", "menu personal", {
		font = Styles.text.fontBar,
		size = 9,
		color = C.ash,
		size2d = UDim2.new(1, -(textX + 8), 0, 10),
		pos = UDim2.new(0, textX, 1, -16),
		truncate = true,
	})

	Renderer.draggable(frame, frame)

	local api = {
		instance = frame,
		setVisible = function(v)
			frame.Visible = v
		end,
		isVisible = function()
			return frame.Visible
		end,
		toggle = function()
			frame.Visible = not frame.Visible
		end,
		refresh = function() end, -- estático: nada que refrescar
		destroy = function()
			frame:Destroy()
		end,
	}
	return api
end

------------------------------------------------ reloj análogo

--- Círculo + agujas (hora corta ámbar, minutos larga, segundos si se
--- pide desde ⋮). Rota con Rotation directo; 1 Hz mientras esté visible.
local function buildClock(gui, path, def)
	local C = Theme.colors
	local SIZE = 132

	local frame = Renderer.tag(mk("Frame", {
		Name = "Sticker_reloj",
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(def.width or 148, def.height or 172),
		Position = UDim2.new(0, def.x or 70, 0, def.y or 16),
		Visible = false,
	}), path)
	Renderer.corner(frame, 10)
	Renderer.edge(frame)
	frame.Parent = gui

	-- carátula
	local face = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(SIZE, SIZE),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
	}), path .. "/caratula")
	local fr = Instance.new("UICorner")
	fr.CornerRadius = UDim.new(1, 0) -- círculo perfecto
	fr.Parent = face
	Renderer.edge(face).Transparency = 0.3
	face.Parent = frame

	-- TRUCO: Rotation gira sobre el CENTRO del objeto. Brazo transparente
	-- de doble largo (mitad visible arriba), centrado → rota sobre el eje.
	local function arm(name, halfLen, w)
		local a = Renderer.tag(mk("Frame", {
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(w, halfLen * 2),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 0),
		}), path .. "/" .. name)
		a.Parent = face
		return a
	end
	local function tip(a, name, len, w, color)
		local t = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(color),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, len),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 0),
		}), path .. "/" .. name)
		Renderer.corner(t, math.max(math.floor(w / 2), 1))
		t.Parent = a
		return t
	end

	-- 12 marcadores de hora (cardinales ámbar y gordos)
	for i = 0, 11 do
		local cardinal = (i % 3 == 0)
		local a = arm("tick/" .. i, SIZE / 2 - 4, cardinal and 4 or 3)
		a.Rotation = i * 30
		tip(a, "tick/t/" .. i, cardinal and 10 or 6, cardinal and 3 or 2, cardinal and C.accent or C.line)
	end

	-- agujas: hora corta, minutos larga, segundero fino ámbar (opcional)
	local hourArm = arm("agujas/hora", SIZE * 0.27, 6)
	tip(hourArm, "agujas/hora/t", SIZE * 0.27, 4, C.bone)
	local minArm = arm("agujas/min", SIZE * 0.4, 4)
	tip(minArm, "agujas/min/t", SIZE * 0.4, 3, C.bone)
	local secArm = arm("agujas/seg", SIZE * 0.44, 2)
	tip(secArm, "agujas/seg/t", SIZE * 0.44, 1, C.accent)

	-- tuerca central
	local hub = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(9, 9),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 0),
	}), path .. "/tuerca")
	Renderer.corner(hub, 5)
	hub.Parent = face

	-- línea digital chica abajo: fecha
	local sub = Renderer.label(frame, path .. "/fecha", "", {
		font = Styles.text.fontBar,
		size = 10,
		color = C.ash,
		size2d = UDim2.new(1, -16, 0, 12),
		pos = UDim2.new(0, 8, 0, 148),
		align = Enum.TextXAlignment.Center,
	})

	Renderer.draggable(frame, frame)

	local st = {dead = false, thread = nil}

	local function refreshNow()
		local t = os.date("*t")
		local mFrac = t.min + (t.sec / 60)
		local hFrac = (t.hour % 12) + (mFrac / 60)
		hourArm.Rotation = hFrac * 30
		minArm.Rotation = mFrac * 6
		local showSegs = def.state and def.state.segs
		secArm.Visible = showSegs == true
		if showSegs then
			secArm.Rotation = t.sec * 6
		end
		local raw = os.date("%a %d %b")
		local d, day, mon = raw:match("(%a+) (%d+) (%a+)")
		sub.Text = ("%s · %d %s"):format(DIAS[d] or d, tonumber(day) or 0, MESES[mon] or mon)
	end

	local function apiSetVisible(v)
		if frame.Visible == v then
			return
		end
		frame.Visible = v
		if v then
			refreshNow()
			if not st.thread then
				st.thread = task.spawn(function()
					while frame.Visible and not st.dead do
						task.wait(def.interval or 1)
						if frame.Visible and not st.dead then
							refreshNow()
						end
					end
					st.thread = nil
				end)
			end
		end
	end

	return {
		instance = frame,
		setVisible = apiSetVisible,
		isVisible = function()
			return frame.Visible
		end,
		toggle = function()
			apiSetVisible(not frame.Visible)
		end,
		refresh = refreshNow,
		destroy = function()
			st.dead = true
			frame:Destroy()
		end,
	}
end

------------------------------------------------ registro

--- read() devuelve el texto del valor. interval: segundos entre refrescos.
--- mode "event": la refresca el exterior con api.refresh().
local REGISTRY = {
	{
		id = "pollo",
		title = "PolloV2",
		description = "Marca de agua, con el pollito.",
		width = 132,
		height = 46,
		x = 232, y = 16,
		build = buildPollo,
	},
	{
		id = "reloj",
		title = "Reloj",
		description = "Análogo, con manijas — y fecha abajo.",
		interval = 1,
		x = 70, y = 16,
		width = 148,
		height = 172,
		build = buildClock,
		spec = {
			{id = "segs", kind = "toggle", label = "Segundero", default = false},
		},
		read = function(def)
			local t = os.date("*t")
			local st = def.state or {}
			if st.h24 then
				if st.segs then
					return string.format("%02d:%02d:%02d", t.hour, t.min, t.sec)
				end
				return string.format("%02d:%02d", t.hour, t.min)
			end
			local ap = t.hour < 12 and "a.m." or "p.m."
			local h = t.hour % 12
			if h == 0 then
				h = 12
			end
			if st.segs then
				return string.format("%d:%02d:%02d %s", h, t.min, t.sec, ap)
			end
			return string.format("%d:%02d %s", h, t.min, ap)
		end,
		sub = function()
			local raw = os.date("%a %d %b")
			local d, day, mon = raw:match("(%a+) (%d+) (%a+)")
			return ("%s · %d %s %d"):format(DIAS[d] or d, tonumber(day) or 0, MESES[mon] or mon, os.date("*t").year)
		end,
	},
	{
		id = "fps",
		title = "FPS",
		description = "Cuadros por segundo, mientras la pegatina está visible.",
		mode = "frames",
		width = 92,
		x = 330, y = 16,
		read = function()
			return "—"
		end,
	},
	{
		id = "posicion",
		title = "Posición",
		description = "Coordenadas del personaje.",
		interval = 0.25,
		width = 170,
		x = 430, y = 16,
		read = function()
			local players = game:GetService("Players")
			local p = players.LocalPlayer
			local rootPart = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if not rootPart then
				return "—"
			end
			local pos = rootPart.Position
			return string.format("%d, %d, %d", pos.X, pos.Y, pos.Z)
		end,
	},
	{
		id = "ping",
		title = "Ping",
		description = "Latencia con el servidor.",
		interval = 1,
		width = 92,
		x = 330, y = 76,
		read = function()
			local p = game:GetService("Players").LocalPlayer
			local ms = p and p:GetNetworkPing()
			if not ms then
				return "—"
			end
			return string.format("%d ms", math.floor(ms * 1000 + 0.5))
		end,
	},
	{
		id = "sesion",
		title = "Sesión",
		description = "Tiempo desde que cargaste el menú.",
		interval = 1,
		x = 430, y = 76,
		read = function()
			local t = math.floor(os.clock() - (Widgets._startedAt or 0))
			return string.format("%02d:%02d:%02d", t / 3600, (t / 60) % 60, t % 60)
		end,
	},
	{
		id = "activos",
		title = "Módulos activos",
		description = "Cuántos módulos están prendidos.",
		mode = "event",
		width = 92,
		x = 608, y = 16,
		read = function() end, -- la setea bindHost
	},
}

------------------------------------------------ contenedor

function Widgets.new(gui)
	local self = setmetatable({}, Widgets)
	Widgets._startedAt = os.clock()
	self.gui = gui
	self.live = {}
	self.defs = REGISTRY
	for _, def in ipairs(self.defs) do
		if def.spec and not def.state then
			def.state = {}
			for _, node in ipairs(def.spec) do
				def.state[node.id] = node.default
			end
		end
	end
	return self
end

function Widgets.list(self)
	return self.defs
end

function Widgets.getApi(self, id)
	local api = self.live[id]
	if not api then
		local def
		for _, d in ipairs(self.defs) do
			if d.id == id then
				def = d
				break
			end
		end
		if not def then
			return nil
		end
		local built = def.build and def.build or sticker
		api = built(self.gui, "widget/" .. id, def)
		self.live[id] = api
	end
	return api
end

function Widgets.isVisible(self, id)
	local api = self.live[id]
	return api ~= nil and api.isVisible()
end

function Widgets.toggle(self, id)
	self:getApi(id).toggle()
end

--- Conecta la pegatina "activos" con el host: por evento, sin loop.
function Widgets.bindHost(self, host)
	local api = self:getApi("activos")
	if not api then
		return
	end
	self._activosLast = host.activeCount()
	host.onEnabledChange(function()
		self._activosLast = host.activeCount()
		local a = self.live["activos"]
		if a and a.isVisible() then
			a.refresh()
		end
	end)
	-- que "read" lea el último número conocido
	local def
	for _, d in ipairs(self.defs) do
		if d.id == "activos" then
			def = d
		end
	end
	if def then
		def.read = function()
			return tostring(self._activosLast or 0)
		end
	end
end

function Widgets.cleanup(self)
	for _, api in pairs(self.live) do
		pcall(api.destroy)
	end
	self.live = {}
end

return Widgets
]=]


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
