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
