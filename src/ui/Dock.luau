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
