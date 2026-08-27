--[[
	Panel.luau — el riel principal: compacto, fijo, a la izquierda.

	Estética tipo Vape, a nuestra manera:

	- El riel es un apilado de CATEGORÍAS (baldosa + nombre). Click abre su
	  ventana flotante — ahí, y solo ahí, viven los módulos.
	- Las ventanas son infinitas y arrastrables; las opciones de cada
	  módulo se despliegan EN LÍNEA bajo su fila (botón +). Nada de
	  ventanas por módulo.
	- El buscador del riel abre la ventana de Resultados, que filtra en
	  vivo mientras escribís.
	- Nada raro en las esquinas: sin agarres de resize; el riel siempre
	  cabe en pantalla por diseño.

	Rutas de identidad: rail/<cat> para el riel, window/<id> para cromos de
	ventana, y los módulos siguen siendo panel/<cat>/<mod>/... estén donde
	estén.
]]

local Renderer = plv_import("src/ui/Renderer.luau")
local CategoryWindow = plv_import("src/ui/CategoryWindow.luau")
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

local CATEGORY_LABELS = {
	combat = "Combat",
	movement = "Movimiento",
	visual = "Visual",
	world = "Mundo",
	player = "Jugador",
	misc = "Misc",
}
local CATEGORY_ORDER = {"combat", "movement", "visual", "world", "player", "misc"}

local ROW_H = Styles.metrics.rowHeight

local Panel = {}
Panel.__index = Panel

-- -- riel ------------------------------------------------------------------------

function Panel.new(gui, host, widgets)
	local self = setmetatable({}, Panel)
	self.host = host
	self.widgets = widgets
	self.gui = gui
	self.enabledWatchers = {} -- {modId, scope, fn}
	self.windows = {} -- [id] = CategoryWindow
	self._cascade = 0

	local M = Styles.metrics
	local C = Theme.colors

	local vp = gui.AbsoluteSize
	if vp.Y < 10 then
		local cam = workspace.CurrentCamera
		vp = cam and cam.ViewportSize or Vector2.new(1366, 768)
	end
	self.size = Vector2.new(M.railWidth, math.clamp(math.floor(vp.Y * M.railHeightScale), M.railMinHeight, M.railMaxHeight))
	self.pos = Vector2.new(14, math.max((vp.Y - self.size.Y) / 2, 12))

	local rail = Renderer.tag(mk("Frame", {
		Name = "Rail",
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(self.size.X, self.size.Y),
		Position = UDim2.fromOffset(self.pos.X, self.pos.Y),
		ClipsDescendants = true,
	}), "rail")
	Renderer.corner(rail, M.radius + 2)
	Renderer.edge(rail)
	rail.Parent = gui
	self.root = rail

	-- marca (también agarre)
	local top = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
	}), "rail/top")
	top.Parent = rail

	local mark = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accent),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(10, 10),
		Position = UDim2.new(0, M.padding, 0.5, -5),
		Rotation = 45,
	}), "rail/top/marca")
	Renderer.corner(mark, 3)
	mark.Parent = top

	Renderer.label(top, "rail/top/title", "PolloV2", {
		bold = true,
		size = Styles.text.title,
		pos = UDim2.new(0, M.padding + 20, 0, 0),
		size2d = UDim2.new(1, -40, 1, 0),
	})
	Renderer.draggable(top, rail)

	-- buscador
	local search = Renderer.tag(mk("TextBox", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, -M.padding * 2, 0, 26),
		Position = UDim2.new(0, M.padding, 0, 44),
		Font = Enum.Font[Styles.text.font],
		TextSize = Styles.text.dim,
		TextColor3 = c3(C.bone),
		PlaceholderColor3 = c3(C.ash),
		PlaceholderText = "Buscar… (Ctrl+K)",
		Text = "",
		ClearTextOnFocus = false,
	}), "rail/search")
	Renderer.corner(search, 6)
	local spad = Instance.new("UIPadding")
	spad.PaddingLeft = UDim.new(0, 10)
	spad.Parent = search
	search.Parent = rail
	self.search = search

	-- lista de categorías (deja lugar al pie con el selector de tema)
	local FOOT_H = 38
	local list = Renderer.tag(mk("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, -M.padding * 2, 1, -(78 + FOOT_H + M.padding + 6)),
		Position = UDim2.new(0, M.padding, 0, 78),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = c3(C.line),
	}), "rail/lista")
	local ll = Instance.new("UIListLayout")
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.Padding = UDim.new(0, 3)
	ll.Parent = list
	list.Parent = rail

	-- pie: selector de tema (carita a carita · click = siguiente)
	local foot = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -M.padding * 2, 0, FOOT_H),
		Position = UDim2.new(0, M.padding, 1, -(FOOT_H + 8)),
	}), "rail/pie")
	foot.Parent = rail

	local footLine = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.line),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
	}), "rail/pie/linea")
	footLine.Parent = foot

	Renderer.label(foot, "rail/pie/etiqueta", "Tema", {
		color = C.ash,
		size = Styles.text.small,
		size2d = UDim2.new(0, 60, 1, 0),
	})
	local themeBtn = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, -60, 1, 0),
		Position = UDim2.new(0, 60, 0, 0),
		AutoButtonColor = false,
	}), "rail/pie/tema")
	local themeName = Renderer.label(themeBtn, "rail/pie/tema/nombre", Theme.label(Theme.current()), {
		size = Styles.text.dim,
		size2d = UDim2.new(1, -20, 1, 0),
	})
	Renderer.label(themeBtn, "rail/pie/tema/swap", "›", {
		color = C.ash,
		bold = true,
		size = 16,
		size2d = UDim2.new(0, 16, 1, 0),
		pos = UDim2.new(1, -16, 0, 0),
		align = Enum.TextXAlignment.Center,
	})
	themeBtn.Parent = foot
	themeBtn.MouseEnter:Connect(function()
		themeName.TextColor3 = c3(C.accent)
	end)
	themeBtn.MouseLeave:Connect(function()
		themeName.TextColor3 = c3(C.bone)
	end)
	themeBtn.Activated:Connect(function()
		Theme.next() -- dispara Theme.onChange → Main reconstruye la UI
	end)
	themeName.TextColor3 = c3(C.bone)

	-- poblar: una fila por categoría presente + pegatinas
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
			self:buildCategoryRow(list, cat, byCat[cat], order)
		end
	end
	if self.widgets then
		order = order + 1
		self:buildCategoryRow(list, "widget", self.widgets:list(), order, "Pegatinas")
	end

	search:GetPropertyChangedSignal("Text"):Connect(function()
		self:onSearch(search.Text)
	end)

	-- limpiar el buscador al quedar vacío
	search.FocusLost:Connect(function(enter)
		if (search.Text or "") == "" then
			self:closeSearch()
		end
	end)

	self.detach = host.onEnabledChange(function(mod)
		self:notifyEnabled(mod)
	end)

	return self
end

--- fila del riel: baldosa + nombre + chevron; click = abrir ventana
function Panel:buildCategoryRow(parent, cat, items, order, labelOverride)
	local C = Theme.colors
	local label = labelOverride or CATEGORY_LABELS[cat] or cat
	local path = "rail/" .. cat

	local row = Renderer.tag(mk("TextButton", {
		BackgroundColor3 = c3(C.raised),
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		Text = "",
		Size = UDim2.new(1, 0, 0, 38),
		LayoutOrder = order,
		AutoButtonColor = false,
	}), path)
	Renderer.corner(row, 6)

	local tile, letra = Renderer.tile(row, path .. "/icono", label:sub(1, 1), 24)
	tile.Position = UDim2.new(0, 8, 0.5, -12)

	Renderer.label(row, path .. "/titulo", label, {
		bold = true,
		size = Styles.text.size,
		size2d = UDim2.new(1, -78, 1, 0),
		pos = UDim2.new(0, 42, 0, 0),
		truncate = true,
	})
	Renderer.label(row, path .. "/cuenta", tostring(#items), {
		color = C.ash,
		size = Styles.text.small,
		size2d = UDim2.new(0, 28, 1, 0),
		pos = UDim2.new(1, -58, 0, 0),
		align = Enum.TextXAlignment.Right,
	})

	Renderer.label(row, path .. "/chevron", "›", {
		color = C.ash,
		size = 17,
		bold = true,
		size2d = UDim2.new(0, 22, 1, 0),
		pos = UDim2.new(1, -24, 0, 0),
		align = Enum.TextXAlignment.Center,
	})

	row.MouseEnter:Connect(function()
		TweenService:Create(row, TweenInfo.new(0.08), {BackgroundTransparency = 0}):Play()
	end)
	row.MouseLeave:Connect(function()
		TweenService:Create(row, TweenInfo.new(0.1), {BackgroundTransparency = 0.55}):Play()
	end)
	row.Activated:Connect(function()
		if cat == "widget" then
			self:openWidgetsWindow()
		else
			self:openCategoryWindow(cat)
		end
	end)

	row.Parent = parent
end

-- -- fila de módulo (dentro de ventanas): opciones EN LÍNEA ------------------------

--- module → background, title, icon(tile), toggle, expand, drawer.
function Panel:renderModule(parent, mod, order, scope)
	local C = Theme.colors
	local host = self.host
	local cat = mod.category or "misc"
	local path = "panel/" .. cat .. "/" .. mod.id

	local row = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, ROW_H),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}), path)
	Renderer.corner(row, 6)
	local stroke = Renderer.edge(row)
	stroke.Enabled = false

	local head = Renderer.tag(mk("TextButton", {
		BackgroundTransparency = 1,
		Text = "",
		Size = UDim2.new(1, 0, 0, ROW_H),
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

	-- "+" despliega las opciones en línea (nunca una ventana)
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

	-- toggle activar
	local toggleApi = Renderer.toggle(head, path .. "/toggle", {id = "toggle", kind = "toggle", label = ""}, function()
		return host.isEnabled(mod)
	end, function(v)
		host.setEnabled(mod, v)
	end)
	toggleApi.instance.Size = UDim2.new(0, 40, 1, 0)
	toggleApi.instance.Position = UDim2.new(1, -60, 0, 0)

	-- drawer: opciones, en línea bajo el head
	local drawer = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.new(0, 0, 0, ROW_H),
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

	-- click en el cuerpo = activar; "+" = desplegar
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

-- -- ventanas -----------------------------------------------------------------------

function Panel:_spawnWindow(id, label, populate)
	local existing = self.windows[id]
	if existing then
		existing:focus()
		return existing
	end

	local win = CategoryWindow.new(self.gui, {
		id = id,
		label = label,
		populate = populate,
		onClose = function(w)
			self.windows[w.id] = nil
			self:purgeWatchers("win:" .. w.id)
		end,
	})

	local M = Styles.metrics
	-- cascada desde arriba-izquierda del riel, hacia adentro
	local step = M.cascadeStep * (self._cascade % 6)
	self._cascade = self._cascade + 1
	local guiSize = self.gui.AbsoluteSize
	local x = self.pos.X + self.size.X + 12 + step
	if x + win.width > guiSize.X - 10 then
		x = guiSize.X - win.width - 10 - (step % 50)
	end
	local y = math.clamp(self.pos.Y + step, 10, math.max(guiSize.Y - 140, 10))
	win.instance.Position = UDim2.fromOffset(x, y)
	win:unroll()

	self.windows[id] = win
	return win
end

function Panel:openCategoryWindow(cat)
	local mods = self.byCat[cat] or {}
	local label = CATEGORY_LABELS[cat] or cat
	self:_spawnWindow(cat, label, function(content, scope)
		for i, mod in ipairs(mods) do
			self:renderModule(content, mod, i, scope)
		end
	end)
end

function Panel:openWidgetsWindow()
	local defs = self.widgets:list()
	self:_spawnWindow("pegatinas", "Pegatinas", function(content, scope)
		for i, def in ipairs(defs) do
			self:renderWidget(content, def, i, scope)
		end
	end)
end

-- -- búsqueda → ventana de resultados -------------------------------------------------

function Panel:onSearch(text)
	local q = (text or ""):lower()
	if q == "" then
		self:closeSearch()
		return
	end

	local existed = self.windows["buscar"] ~= nil
	local win = self:_spawnWindow("buscar", "Buscar", function(content, scope)
		local i = 0
		for _, mod in ipairs(self.host.modules) do
			local title = (mod.title or mod.id):lower()
			local catLabel = (CATEGORY_LABELS[mod.category or "misc"] or ""):lower()
			if title:find(q, 1, true) or mod.id:lower():find(q, 1, true) or catLabel:find(q, 1, true) then
				i = i + 1
				self:renderModule(content, mod, i, scope)
			end
		end
		if i == 0 then
			local n = Renderer.note(content, "panel/buscar/vacio", {id = "vacio", kind = "note", text = "Sin resultados para «" .. q .. "»."})
			n.instance.LayoutOrder = 1
		end
		for _, def in ipairs(self.widgets and self.widgets:list() or {}) do
			if def.title:lower():find(q, 1, true) then
				i = i + 1
				self:renderWidget(content, def, 100 + i, scope)
			end
		end
	end)

	-- refresco en vivo: solo si ya existía (una ventana nueva ya pobló)
	if existed then
		self:purgeWatchers("win:buscar") -- sus filas van a morir
		win:repopulate()
	end
	-- la ventana de búsqueda nace pegada al riel
	win.instance.Position = UDim2.fromOffset(self.pos.X + self.size.X + 12, self.pos.Y)
end

function Panel:closeSearch()
	local win = self.windows["buscar"]
	if win then
		win:close()
	end
end

-- -- filas de pegatinas ----------------------------------------------------------------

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

-- -- visibilidad del riel ----------------------------------------------------------------

function Panel:_animate(v)
	if self._tween then
		self._tween:Cancel()
		self._tween = nil
	end
	local M = Styles.metrics
	local root = self.root
	if v then
		root.Visible = true
		root.Size = UDim2.fromOffset(self.size.X, 40)
		self._tween = TweenService:Create(root, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = UDim2.fromOffset(self.size.X, self.size.Y),
		})
		self._tween:Play()
	else
		for _, w in pairs(self.windows) do
			w.instance.Visible = false
		end
		self._tween = TweenService:Create(root, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Size = UDim2.fromOffset(self.size.X, 40),
		})
		self._tween.Completed:Connect(function(state)
			if state == Enum.PlaybackState.Completed then
				root.Visible = false
				root.Size = UDim2.fromOffset(self.size.X, self.size.Y)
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
end

-- -- watchers --------------------------------------------------------------------------

function Panel:focusSearch()
	if not self.root.Visible then
		self:setVisible(true)
	end
	self.search:CaptureFocus()
end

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
