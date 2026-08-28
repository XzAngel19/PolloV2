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
