--[[
	MenuWindow.luau — el menú COMPUESTO (la ventana grande).

	Una sola ventana con tabs por categoría arriba (estilo la referencia
	Alpine): columna izquierda = lista de módulos, columna derecha = las
	opciones del módulo seleccionado. Las demás cosas (pegatinas, dex,
	yield, temas) son ventanas aparte — esta ES el menú.

	Sin ×: se cierra tocando otra vez el item/tab activo de la barra.
	Arrastrable por la cabecera. Identidad: menu/<cat>/<mod>[/...].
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

local W, H = 560, 396
local HEAD_H, TABS_H = 30, 26
local LEFT_W = 214

local MenuWindow = {}
MenuWindow.__index = MenuWindow

function MenuWindow.new(gui, host, opts)
	opts = opts or {}
	local self = setmetatable({}, MenuWindow)
	self.host = host
	self.gui = gui
	self.tab = opts.tab
	self.selected = nil -- módulo mostrado a la derecha
	self.tabBtns = {} -- cat -> {btn, lbl, under}
	self.rows = {} -- mod.id -> {row, tile, letter, dot}
	self.onBindsChange = nil -- la setea Panel

	local C = Theme.colors
	local M = Styles.metrics

	local win = Renderer.tag(mk("Frame", {
		Name = "Menu",
		BackgroundColor3 = c3(C.panel),
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(W, H),
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, Styles.metrics.barHeight + 10),
		Visible = false,
		ClipsDescendants = true,
	}), "menu")
	Renderer.corner(win, M.radius)
	Renderer.edge(win, C.accentDim, 0.2) -- keyline ámbar: outline serio
	win.Parent = gui
	self.instance = win

	-- cabecera: título con gradiente · fecha a la derecha · arrastrable
	local header = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, HEAD_H),
	}), "menu/header")
	header.Parent = win
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(0, M.radius)
	hc.Parent = header
	local capfix = mk("Frame", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, M.radius),
		Position = UDim2.new(0, 0, 1, -M.radius),
	})
	capfix.Parent = header

	local titulo = Renderer.label(header, "menu/header/titulo", "PolloV2", {
		font = Styles.text.fontBar,
		size = 13,
		size2d = UDim2.new(0, 120, 1, 0),
		pos = UDim2.new(0, 12, 0, 0),
	})
	Renderer.gradientText(titulo, C.bone, C.accent, 15)
	Renderer.glow(titulo, C.accent, 0.8)

	Renderer.label(header, "menu/header/fecha", ("build · %02d/%02d/%d"):format(
		tonumber(os.date("%d")), tonumber(os.date("%m")), tonumber(os.date("%Y"))
	), {
		font = Styles.text.fontBar,
		size = 11,
		color = C.ash,
		size2d = UDim2.new(0, 200, 1, 0),
		pos = UDim2.new(1, -208, 0, 0),
		align = Enum.TextXAlignment.Right,
	})

	-- pelo ámbar bajo la cabecera
	local headHair = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.accentDim),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 1, -1),
	}), "menu/header/linea")
	headHair.Parent = header

	Renderer.draggable(header, win)

	-- tabs -----------------------------------------------------------------
	local tabsRow = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -16, 0, TABS_H),
		Position = UDim2.new(0, 8, 0, HEAD_H),
	}), "menu/tabs")
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Padding = UDim.new(0, 4)
	tl.Parent = tabsRow
	tabsRow.Parent = win

	-- pelo de línea bajo tabs
	local hairT = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.line),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		Position = UDim2.new(0, 0, 0, HEAD_H + TABS_H),
	}), "menu/tabs/linea")
	hairT.Parent = win

	-- cuerpo: lista izquierda · separador · opciones derecha -------------------
	local bodyY = HEAD_H + TABS_H + 1
	local bodyH = H - bodyY

	local left = Renderer.tag(mk("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(0, LEFT_W, 0, bodyH - 30),
		Position = UDim2.new(0, 8, 0, bodyY + 22),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = c3(C.line),
	}), "menu/lista")
	local ll = Instance.new("UIListLayout")
	ll.SortOrder = Enum.SortOrder.LayoutOrder
	ll.Padding = UDim.new(0, 4)
	ll.Parent = left
	local lp = Instance.new("UIPadding")
	lp.PaddingLeft = UDim.new(0, 4)
	lp.PaddingRight = UDim.new(0, 6)
	lp.PaddingTop = UDim.new(0, 4)
	lp.PaddingBottom = UDim.new(0, 8)
	lp.Parent = left
	left.Parent = win

	local capL = Renderer.label(win, "menu/lista/caption", "MÓDULOS", {
		font = Styles.text.fontBar,
		size = 9,
		color = C.ash,
		size2d = UDim2.new(0, LEFT_W, 0, 12),
		pos = UDim2.new(0, 12, 0, bodyY + 2),
	})
	capL.TextColor3 = c3(C.ash)

	local divider = Renderer.tag(mk("Frame", {
		BackgroundColor3 = c3(C.line),
		BorderSizePixel = 0,
		Size = UDim2.new(0, 1, 0, bodyH - 22),
		Position = UDim2.new(0, LEFT_W + 12, 0, bodyY + 14),
	}), "menu/divisor")
	divider.Parent = win

	local right = Renderer.tag(mk("ScrollingFrame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(0, W - LEFT_W - 40, 0, bodyH - 16),
		Position = UDim2.new(0, LEFT_W + 20, 0, bodyY + 8),
		CanvasSize = UDim2.new(0, 0, 0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 2,
		ScrollBarImageColor3 = c3(C.line),
	}), "menu/opciones")
	local rl = Instance.new("UIListLayout")
	rl.SortOrder = Enum.SortOrder.LayoutOrder
	rl.Padding = UDim.new(0, 4)
	rl.Parent = right
	local rp = Instance.new("UIPadding")
	rp.PaddingRight = UDim.new(0, 6)
	rp.PaddingTop = UDim.new(0, 4)
	rp.PaddingBottom = UDim.new(0, 10)
	rp.Parent = right
	right.Parent = win

	self.left = left
	self.right = right
	self.tabsRow = tabsRow
	self._listsPrepared = {}
	self.bodyY = bodyY
	self.bodyH = bodyH

	-- suscripciones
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

-- -- tabs ---------------------------------------------------------------------

function MenuWindow:buildTabs(categories)
	local C = Theme.colors
	for i, cat in ipairs(categories) do
		local label = cat.label
		local btnWrap = Renderer.tag(mk("TextButton", {
			BackgroundTransparency = 1,
			Text = "",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.new(0, 0, 1, 0),
			LayoutOrder = i,
			AutoButtonColor = false,
		}), "menu/tabs/" .. cat.id)
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 6)
		pad.PaddingRight = UDim.new(0, 6)
		pad.Parent = btnWrap

		local lbl = Renderer.label(btnWrap, "menu/tabs/" .. cat.id .. "/t", label, {
			font = Styles.text.fontBar,
			size = 12,
			color = C.bone,
			size2d = UDim2.new(0, 0, 1, -2),
			pos = UDim2.new(0, 0, 0, 0),
		})
		lbl.AutomaticSize = Enum.AutomaticSize.X

		local under = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.accent),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 2),
			Position = UDim2.new(0, 0, 1, -2),
			Visible = false,
		}), "menu/tabs/" .. cat.id .. "/sub")
		under.Parent = btnWrap

		btnWrap.Parent = self.tabsRow
		btnWrap.Activated:Connect(function()
			if self.tab == cat.id then
				self:close() -- segundo toque al tab activo = cerrar
			else
				self:setTab(cat.id)
				self:open()
			end
		end)
		self.tabBtns[cat.id] = {btn = btnWrap, label = lbl, under = under, glow = nil}
	end
end

function MenuWindow:setTab(cat)
	local C = Theme.colors
	self.tab = cat
	self.selected = nil
	for id, t in pairs(self.tabBtns) do
		local active = (id == cat)
		t.label.TextColor3 = c3(active and C.accent or C.bone)
		t.under.Visible = active
		if active and not t.glow then
			t.glow = Renderer.glow(t.label, C.accent, 0.6)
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

-- -- lista izquierda --------------------------------------------------------------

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

		-- recuadrito de KEYBIND: en blanco salvo que el usuario lo asigne
		local tile = Renderer.tag(mk("TextButton", {
			BackgroundColor3 = c3(C.panel),
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.fromOffset(18, 18),
			Position = UDim2.new(0, 5, 0.5, -9),
			AutoButtonColor = false,
			ZIndex = 2,
		}), path .. "/tecla")
		Renderer.corner(tile, 5)
		local ts = Renderer.edge(tile)
		ts.Transparency = 0.45
		local letter = Renderer.label(tile, path .. "/tecla/l", mod.bind and tostring(mod.bind):upper():sub(1, 2) or "", {
			font = Styles.text.fontBar,
			size = 10,
			color = C.ash,
			size2d = UDim2.new(1, 0, 1, 0),
			align = Enum.TextXAlignment.Center,
		})
		tile.Parent = row

		Renderer.label(row, path .. "/titulo", mod.title or mod.id, {
			size = Styles.text.small,
			size2d = UDim2.new(1, -(32 + 44), 1, 0),
			pos = UDim2.new(0, 32, 0, 0),
			truncate = true,
		})

		local dot = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.accent),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(6, 6),
			Position = UDim2.new(1, -14, 0.5, -3),
			Visible = host.isEnabled(mod),
		}), path .. "/estado")
		Renderer.corner(dot, 3)
		dot.Parent = row

		row.Parent = self.left
		self.rows[mod.id] = {row = row, tile = tile, letter = letter, dot = dot, mod = mod}

		-- tap en la fila: selecciona (opciones a la derecha)
		row.Activated:Connect(function()
			self:select(mod)
		end)
		-- tap en el recuadrito: GRABAR keybind (el usuario pone su letra)
		tile.Activated:Connect(function()
			host.startBind(mod)
		end)
	end

	if #mods > 0 then
		self:select(mods[1], true)
	else
		self:fillOptions(nil)
	end
end

function MenuWindow:select(mod, silent)
	local C = Theme.colors
	self.selected = mod
	for id, r in pairs(self.rows) do
		local sel = (mod and id == mod.id)
		TweenService:Create(r.row, TweenInfo.new(0.1), {BackgroundColor3 = c3(sel and C.line or C.raised)}):Play()
	end
	self:fillOptions(mod)
	if not silent then
		-- feedback: parpadeo sutil en el borde de la fila
	end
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
		r.letter.TextColor3 = c3(recording and C.accent or C.ash)
	end
end

-- -- columna derecha: opciones del seleccionado ----------------------------------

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

	-- cabecera del módulo + toggle maestro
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
		Renderer.glow(lbl, C.accent, 0.75)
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
	end

	-- groupbox: caja con keyline ámbar + etiqueta en caps — el sello Alpine
	local box = Renderer.tag(mk("Frame", {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 10,
	}), path .. "/groupbox")
	Renderer.corner(box, 6)
	Renderer.edge(box, C.accentDim, 0.45)
	local bl = Instance.new("UIListLayout")
	bl.SortOrder = Enum.SortOrder.LayoutOrder
	bl.Padding = UDim.new(0, 4)
	bl.Parent = box
	local bp = Instance.new("UIPadding")
	bp.PaddingLeft = UDim.new(0, 10)
	bp.PaddingRight = UDim.new(0, 10)
	bp.PaddingTop = UDim.new(0, 6)
	bp.PaddingBottom = UDim.new(0, 10)
	bp.Parent = box
	local cap = Renderer.label(box, path .. "/groupbox/cap", "O P C I O N E S", {
		font = Styles.text.fontBar,
		size = 9,
		color = C.ash,
		size2d = UDim2.new(1, 0, 0, 12),
		pos = UDim2.new(0, 0, 0, 0),
		truncate = true,
	})
	cap.LayoutOrder = 0
	box.Parent = self.right

	for i, node in ipairs(spec) do
		local api = Renderer.node(box, path .. "/" .. node.id, node, {host = host, mod = mod})
		if api and api.instance then
			api.instance.LayoutOrder = i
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
