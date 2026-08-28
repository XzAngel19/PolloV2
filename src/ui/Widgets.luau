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
