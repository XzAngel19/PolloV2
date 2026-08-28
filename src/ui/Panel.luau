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

	-- título: sans limpia + gradiente marfil→ámbar + hilo de brillo
	local titulo = Renderer.label(bar, "barra/titulo", "PolloV2", {
		font = Styles.text.fontBar,
		size = 12,
		pos = UDim2.new(0, 12, 0, 0),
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

	-- items: categorías + Pegatinas + Buscar, con scroll horizontal
	local itemsX = 88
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
			self:barItem(cat, CATEGORY_LABELS[cat] or cat, order, Icons.get(cat), function(btn)
				self:toggleCategoryWindow(cat, btn)
			end)
		end
	end
	if self.widgets then
		order = order + 1
		self:barItem("widget", "Pegatinas", order, Icons.get("widget"), function()
			self:toggleWidgetsWindow()
		end)
	end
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

	self.detach = host.onEnabledChange(function(mod)
		self:notifyEnabled(mod)
	end)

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
		color = C.ash,
		size2d = UDim2.new(0, 0, 1, 0),
		pos = UDim2.new(0, img and 16 or 0, 0, 0),
	})
	lbl.AutomaticSize = Enum.AutomaticSize.X

	btn.MouseEnter:Connect(function()
		if not self:isOpen(id) then
			lbl.TextColor3 = c3(C.bone)
			if img then
				img.ImageColor3 = c3(C.bone)
			end
		end
	end)
	btn.MouseLeave:Connect(function()
		if not self:isOpen(id) then
			lbl.TextColor3 = c3(C.ash)
			if img then
				img.ImageColor3 = c3(C.ash)
			end
		end
	end)
	btn.Activated:Connect(function()
		onClick(btn)
	end)

	btn.Parent = self.itemsFrame
	self.items[id] = {btn = btn, label = lbl, icon = img, glow = nil}
	return btn
end

function Panel:isOpen(id)
	if id == "buscar" then
		return self.searchActive
	end
	return self.windows[id] ~= nil
end

--- Repinta los items: el que tiene ventana abierta (o búsqueda) brilla ámbar.
function Panel:refreshBarItems()
	local C = Theme.colors
	for id, it in pairs(self.items) do
		local open = self:isOpen(id)
		local color = open and C.accent or C.ash
		it.label.TextColor3 = c3(color)
		if it.icon then
			it.icon.ImageColor3 = c3(color)
		end
		if open and not it.glow then
			it.glow = Renderer.glow(it.label, C.accent, 0.55)
		elseif not open and it.glow then
			it.glow:Destroy()
			it.glow = nil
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

	local box = Renderer.tag(mk("TextBox", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, -8, 1, -10),
		Position = UDim2.new(0, 4, 0, 5),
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
	bpad.PaddingLeft = UDim.new(0, 26)
	bpad.PaddingRight = UDim.new(0, 8)
	bpad.Parent = box
	local sicon = Renderer.iconImg(box, "barra/buscar", Icons.get("search"), C.ash, 11)
	if sicon then
		sicon.AnchorPoint = Vector2.new(0.5, 0.5)
		sicon.Position = UDim2.new(0, 13, 0.5, 0)
	end
	box.Parent = wrap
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
	Renderer.edge(drop)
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

--- Debajo del item clickeado; el item es el interruptor (no hay ×).
function Panel:toggleCategoryWindow(cat, btn)
	if self.windows[cat] then
		self.windows[cat]:close()
		return
	end
	local mods = self.byCat[cat] or {}
	local itemsAbs = btn and btn.AbsolutePosition or Vector2.new(200, 0)
	local label = CATEGORY_LABELS[cat] or cat
	self:_spawnWindow(cat, label, function(content, scope)
		self:purgeWatchers(scope)
		for i, mod in ipairs(mods) do
			self:renderModule(content, mod, i, scope)
		end
	end, {at = Vector2.new(itemsAbs.X - 24, Styles.metrics.barHeight + 6), icon = cat})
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

-- -- fila de módulo: el recuadrito es para la KEYBIND ----------------------------

--- module → row con letra de bind, título, toggle, + drawer en línea.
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

	-- tecla del keybind (o nada si el módulo no tiene): nunca la inicial
	local bind = mod.bind and tostring(mod.bind):upper() or nil
	local titleX = 12
	local keyTile, keyLetter = nil, nil
	if bind then
		keyTile = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.panel),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(18, 18),
			Position = UDim2.new(0, 8, 0.5, -9),
			ZIndex = 2,
		}), path .. "/tecla")
		Renderer.corner(keyTile, 5)
		local ks = Renderer.edge(keyTile)
		ks.Transparency = 0.45
		keyLetter = Renderer.label(keyTile, path .. "/tecla/l", bind:sub(1, 2), {
			font = Styles.text.fontBar,
			size = 10,
			color = C.ash,
			size2d = UDim2.new(1, 0, 1, 0),
			align = Enum.TextXAlignment.Center,
		})
		keyTile.Parent = head
		titleX = 34
	end

	Renderer.label(head, path .. "/title", mod.title or mod.id, {
		size = Styles.text.dim,
		size2d = UDim2.new(1, -(titleX + 104), 1, 0),
		pos = UDim2.new(0, titleX, 0, 0),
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
		Visible = hasOptions or mod.description ~= nil,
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
		if not (hasOptions or mod.description) then
			return
		end
		expanded = v
		if v then
			buildDrawer()
		end
		drawer.Visible = v
		TweenService:Create(plus, TweenInfo.new(0.12), {Rotation = v and 45 or 0, TextColor3 = c3(v and C.accent or C.ash)}):Play()
	end

	head.Activated:Connect(function()
		host.toggle(mod)
	end)
	plus.Activated:Connect(function()
		setExpanded(not expanded)
	end)

	local function applyEnabled(on)
		stroke.Enabled = on
		if keyLetter then
			keyLetter.TextColor3 = c3(on and C.accent or C.ash)
		end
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
