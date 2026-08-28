--[[
	Input.luau — atajos globales del menú (desktop).

	RightShift      → abrir/cerrar el menú
	Ctrl+K          → enfocar la búsqueda
	mod.bind (letra) → activar/desactivar el módulo (keybind real)

	Devuelve una función de cleanup: menú desinstalado → cero listeners.
]]

local UserInputService = game:GetService("UserInputService")

local Input = {}

Input.TOGGLE_KEY = Enum.KeyCode.RightShift

function Input.start(opts)
	local conn = UserInputService.InputBegan:Connect(function(io, gameProcessed)
		if gameProcessed then
			return -- escribiendo en la búsqueda, chat, etc.
		end
		if io.KeyCode == Input.TOGGLE_KEY and opts.toggleMenu then
			opts.toggleMenu()
		elseif io.KeyCode == Enum.KeyCode.K and opts.focusSearch then
			local ctrl = UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
				or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
			if ctrl then
				opts.focusSearch()
			end
		elseif opts.binds then
			-- keybinds de módulos: la letra que muestra el recuadrito.
			-- Nunca mientras se escribe (caja de búsqueda, chat, textbox).
			local mod = opts.binds[io.KeyCode.Name]
			if mod and opts.onBind and UserInputService:GetFocusedTextBox() == nil then
				opts.onBind(mod)
			end
		end
	end)

	return function()
		conn:Disconnect()
	end
end

return Input
