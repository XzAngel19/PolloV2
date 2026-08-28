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
