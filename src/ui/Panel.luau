--[[
	Panel.luau — la BARRA superior: todo el menú vive arriba de la pantalla.

	Inspiración Alpine estética, ejecución nuestra (angélica curada):

	- Barra fina a todo lo ancho: rombo dorado + PolloV2 · categorías en
	  línea · a la derecha tema, reloj con fecha.
	- Click en una categoría → su ventana cae debajo del item (dropdown)
	  y sigue arrastrable a cualquier lado. Item abierto = dorado.
	- Buscar es un item que abre su ventana con caja de filtro (Ctrl+K).
	- RightShift/logo → la barra se desliza fuera; queda solo el logo.

	Las rutas de identidad no cambian: los módulos siguen siendo
	panel/<cat>/<mod>/... — solo cambió la vitrina.
]]

local Renderer = plv_import("src/ui/Renderer.luau")
local CategoryWindow = plv_import("src/ui/CategoryWindow.luau")
local Styles = plv_import("src/ui/Styles.luau")
local Theme = plv_import("src/core/Theme.luau")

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
	self.items = {} -- [id] = btn de barra
	self._hidden = false

	local M = Styles.metrics
	local C = Theme.colors
	local H = M.barHeight

	local bar = Renderer.tag(mk("Frame", {
		Name = "Barra",
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, H),
		Position = UDim2.fromOffset(0, 0),
		ClipsDescendants = true,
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

	-- título (sin logo: en PC la pantalla queda limpia)
	Renderer.label(bar, "barra/titulo", "PolloV2", {
		font = Styles.text.fontBar,
		size = 13,
		pos = UDim2.new(0, 12, 0, 0),
		size2d = UDim2.new(0, 76, 1, 0),
	})

	-- cluster derecho: tema · reloj con fecha (una sola línea cada uno)
	local rightW = 252
	local right = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(0, rightW, 1, 0),
		Position = UDim2.new(1, -(rightW + 8), 0, 0),
	}), "barra/derecha")
	right.Parent = bar

	local themeBtn = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(0, 92, 1, 0),
		AutoButtonColor = false,
	}), "barra/derecha/tema")
	themeBtn.Parent = right
	local themeDot = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(7, 7),
		Position = UDim2.new(0, 0, 0.5, -3),
	}), "barra/derecha/tema/punto")
	Renderer.corner(themeDot, 4)
	themeDot.Parent = themeBtn
	local themeName = Renderer.label(themeBtn, "barra/derecha/tema/nombre", Theme.label(Theme.current()), {
		font = Styles.text.fontBar,
		size = 11,
		color = C.ash,
		size2d = UDim2.new(1, -16, 1, 0),
		pos = UDim2.new(0, 13, 0, 0),
		truncate = true,
	})
	themeBtn.Activated:Connect(function()
		Theme.next()
	end)
	themeBtn.MouseEnter:Connect(function()
		themeName.TextColor3 = c3(C.bone)
	end)
	themeBtn.MouseLeave:Connect(function()
		themeName.TextColor3 = c3(C.ash)
	end)

	local clock = Renderer.label(right, "barra/reloj", "", {
		font = Styles.text.fontBar,
		size = 11,
		size2d = UDim2.new(1, -100, 1, 0),
		pos = UDim2.new(0, 96, 0, 0),
		align = Enum.TextXAlignment.Right,
		truncate = true,
	})

	-- items: categorías + Buscar + Pegatinas, en scroll horizontal
	local itemsX = 92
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

	local order = 0
	for _, cat in ipairs(CATEGORY_ORDER) do
		if byCat[cat] then
			order = order + 1
			self:barItem(cat, CATEGORY_LABELS[cat] or cat, order, function(btn)
				self:toggleCategoryWindow(cat, btn)
			end)
		end
	end
	if self.widgets then
		order = order + 1
		self:barItem("widget", "Pegatinas", order, function()
			self:toggleWidgetsWindow()
		end)
	end
	order = order + 1
	self:barItem("buscar", "Buscar", order, function()
		self:toggleSearchWindow()
	end)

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

	-- móvil: pestaña-cortina. Deslizar de arriba hacia abajo (una corriente
	-- como la de "desliza para desbloquear", pero arriba) abre la barra.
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
		-- agarre ámbar: la invitación a tirar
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

	self.detach = host.onEnabledChange(function(mod)
		self:notifyEnabled(mod)
	end)

	self:refreshBarItems()
	return self
end

--- Un item de la barra: texto plano; dorado mientras su ventana está abierta.
function Panel:barItem(id, label, order, onClick)
	local C = Theme.colors
	local M = Styles.metrics

	local btn = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = label,
		Font = Enum.Font[Styles.text.fontBar],
		TextSize = 12,
		TextColor3 = c3(C.ash),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, -8),
		LayoutOrder = order,
		AutoButtonColor = false,
	}), "barra/items/" .. id)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 9)
	pad.PaddingRight = UDim.new(0, 9)
	pad.Parent = btn

	btn.MouseEnter:Connect(function()
		if not self.windows[id] then
			btn.TextColor3 = c3(C.bone)
		end
	end)
	btn.MouseLeave:Connect(function()
		if not self.windows[id] then
			btn.TextColor3 = c3(C.ash)
		end
	end)
	btn.Activated:Connect(function()
		onClick(btn)
	end)

	btn.Parent = self.itemsFrame
	self.items[id] = btn
	return btn
end

--- Repinta los items: dorado el que tiene ventana abierta.
function Panel:refreshBarItems()
	local C = Theme.colors
	for id, btn in pairs(self.items) do
		local open = self.windows[id] ~= nil
		btn.TextColor3 = c3(open and C.accent or C.ash)
	end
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
		populate = populate,
		searchable = spawn and spawn.searchable,
		searchPlaceholder = spawn and spawn.searchPlaceholder,
		searchChanged = spawn and spawn.searchChanged,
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

--- Debajo del item clickeado (dropdown), arrastrable después.
function Panel:toggleCategoryWindow(cat, btn)
	if self.windows[cat] then
		self.windows[cat]:close()
		return
	end
	local mods = self.byCat[cat] or {}
	local itemsAbs = btn and btn.AbsolutePosition or Vector2.new(200, 0)
	local label = CATEGORY_LABELS[cat] or cat
	self:_spawnWindow(cat, label, function(content, scope)
		self:purgeWatchers(scope) -- seguro si repopula
		for i, mod in ipairs(mods) do
			self:renderModule(content, mod, i, scope)
		end
	end, {at = Vector2.new(itemsAbs.X - 24, Styles.metrics.barHeight + 6)})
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

function Panel:toggleSearchWindow()
	if self.windows["buscar"] then
		self.windows["buscar"]:focusSearchBox()
		self.windows["buscar"]:focus()
		return
	end
	local guiSize = self.gui.AbsoluteSize
	local w = Styles.metrics.windowWidth
	local win
	win = self:_spawnWindow("buscar", "Buscar", function(content, scope, q)
		self:purgeWatchers(scope)
		q = (q or ""):lower()
		local i = 0
		for _, mod in ipairs(self.host.modules) do
			local title = (mod.title or mod.id):lower()
			local catLabel = (CATEGORY_LABELS[mod.category or "misc"] or ""):lower()
			if q == "" or title:find(q, 1, true) or mod.id:lower():find(q, 1, true) or catLabel:find(q, 1, true) then
				i = i + 1
				self:renderModule(content, mod, i, scope)
			end
		end
		for _, def in ipairs(self.widgets and self.widgets:list() or {}) do
			if q == "" or def.title:lower():find(q, 1, true) then
				i = i + 1
				self:renderWidget(content, def, 100 + i, scope)
			end
		end
		if i == 0 then
			local n = Renderer.note(content, "panel/buscar/vacio", {id = "vacio", kind = "note", text = "Sin resultados para «" .. q .. "»."})
			n.instance.LayoutOrder = 1
		end
	end, {
		at = Vector2.new(guiSize.X / 2 - w / 2, Styles.metrics.barHeight + 6),
		searchable = true,
		searchPlaceholder = "Buscar módulos, opciones, pegatinas…",
		searchChanged = function(w2, _text)
			w2:repopulate()
		end,
	})
	task.defer(function()
		win:focusSearchBox()
	end)
end

-- -- fila de módulo (en ventanas): opciones EN LÍNEA ----------------------------------

--- module → background, title, icon(tile), toggle, expand, drawer.
function Panel:renderModule(parent, mod, order, scope)
	local C = Theme.colors
	local host = self.host
	local cat = mod.category or "misc"
	local H = Styles.metrics.rowHeight
	local path = "panel/" .. cat .. "/" .. mod.id

	local row = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, H),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}), path)
	Renderer.corner(row, 6)
	local stroke = Renderer.edge(row)
	stroke.Enabled = false

	local head = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, H),
		AutoButtonColor = false,
	}), path .. "/head")
	head.Parent = row

	local tile, letra = Renderer.tile(head, path .. "/icono", mod.icon or (mod.title or mod.id):sub(1, 1), 20)
	tile.Position = UDim2.new(0, 8, 0.5, -10)

	Renderer.label(head, path .. "/title", mod.title or mod.id, {
		size = Styles.text.dim,
		size2d = UDim2.new(1, -104, 1, 0),
		pos = UDim2.new(0, 36, 0, 0),
		truncate = true,
	})

	local hasOptions = mod.spec and #mod.spec > 0
	local plus = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "+",
		Font = Enum.Font[Styles.text.fontBold],
		TextSize = 15,
		TextColor3 = c3(C.ash),
		Size = UDim2.new(0, 20, 1, 0),
		Position = UDim2.new(1, -20, 0, 0),
		Visible = hasOptions,
	}), path .. "/expand")
	plus.Parent = head

	local toggleApi = Renderer.toggle(head, path .. "/toggle", {id = "toggle", kind = "toggle", label = ""}, function()
		return host.isEnabled(mod)
	end, function(v)
		host.setEnabled(mod, v)
	end)
	toggleApi.instance.Size = UDim2.new(0, 40, 1, 0)
	toggleApi.instance.Position = UDim2.new(1, -60, 0, 0)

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
	dp.PaddingLeft = UDim.new(0, 8)
	dp.PaddingRight = UDim.new(0, 8)
	dp.PaddingBottom = UDim.new(0, 8)
	dp.Parent = drawer
	drawer.Parent = row

	local built = false
	local function buildDrawer()
		if built then
			return
		end
		built = true
		if mod.description then
			local n = Renderer.note(drawer, path .. "/nota", {id = "nota", kind = "note", text = mod.description})
			n.instance.LayoutOrder = 0
		end
		local sep = Renderer.separator(drawer, path .. "/sep")
		sep.instance.LayoutOrder = 1
		for i, node in ipairs(mod.spec or {}) do
			local api = Renderer.node(drawer, path .. "/" .. node.id, node, {host = host, mod = mod})
			if api and api.instance then
				api.instance.LayoutOrder = 10 + i
			end
		end
	end

	local expanded = false
	local function setExpanded(v)
		if not hasOptions then
			return
		end
		expanded = v
		if v then
			buildDrawer()
		end
		drawer.Visible = v
		TweenService:Create(plus, TweenInfo.new(0.12), {Rotation = v and 45 or 0, TextColor3 = c3(v and C.accent or C.ash)}):Play()
	end

	-- click en el cuerpo = activar; "+" = desplegar en línea
	head.Activated:Connect(function()
		host.toggle(mod)
	end)
	plus.Activated:Connect(function()
		setExpanded(not expanded)
	end)

	local function applyEnabled(on)
		stroke.Enabled = on
		letra.TextColor3 = c3(on and C.accent or C.ash)
	end
	self:watchEnabled(mod.id, scope, function(on)
		applyEnabled(on)
		toggleApi.refresh()
	end)
	applyEnabled(host.isEnabled(mod))

	head.MouseEnter:Connect(function()
		TweenService:Create(row, TweenInfo.new(0.08), {BackgroundColor3 = c3(C.line)}):Play()
	end)
	head.MouseLeave:Connect(function()
		TweenService:Create(row, TweenInfo.new(0.1), {BackgroundColor3 = c3(C.raised)}):Play()
	end)

	row.Parent = parent
	return row
end

-- -- filas de pegatinas ---------------------------------------------------------------

function Panel:renderWidget(parent, def, order, scope)
	local C = Theme.colors
	local path = "panel/widget/" .. def.id

	local row = Renderer.tag(mk("TextButton", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Text = "",
		Size = UDim2.new(1, 0, 0, 34),
		LayoutOrder = order,
		AutoButtonColor = false,
	}), path)
	Renderer.corner(row, 6)

	local tile, letra = Renderer.tile(row, path .. "/icono", def.title:sub(1, 1), 20)
	tile.Position = UDim2.new(0, 8, 0.5, -10)
	letra.TextColor3 = c3(C.accent)

	Renderer.label(row, path .. "/title", def.title, {
		size = Styles.text.dim,
		size2d = UDim2.new(1, -70, 1, 0),
		pos = UDim2.new(0, 36, 0, 0),
		truncate = true,
	})

	local indicator = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(7, 7),
		Position = UDim2.new(1, -18, 0.5, -3),
		Visible = false,
	}), path .. "/indicator")
	Renderer.corner(indicator, 4)
	indicator.Parent = row

	row.MouseEnter:Connect(function()
		row.BackgroundColor3 = c3(C.line)
	end)
	row.MouseLeave:Connect(function()
		row.BackgroundColor3 = c3(C.raised)
	end)
	row.Activated:Connect(function()
		self.widgets:toggle(def.id)
		indicator.Visible = self.widgets:isVisible(def.id)
	end)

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
	if not self.windows["buscar"] then
		self:toggleSearchWindow()
	else
		self.windows["buscar"]:focusSearchBox()
	end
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
