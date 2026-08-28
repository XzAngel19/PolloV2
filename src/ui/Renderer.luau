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
function Renderer.aura(gui, path, color, spread)
	local Icons = plv_import("src/ui/Icons.luau")
	local id = Icons.get("glow")
	if not id then
		return nil
	end
	local img = tag(mk("ImageLabel", {
		BackgroundTransparency = 1,
		Image = id,
		ImageColor3 = c3(color),
		ImageTransparency = 0.42,
		Size = UDim2.new(1, spread or 120, 1, spread or 120),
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
