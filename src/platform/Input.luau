--[[
	Input.luau — atajos globales del menú (desktop).

	RightShift  → abrir/cerrar el menú
	Ctrl+K      → enfocar la búsqueda
	onKey(name) → binds del usuario (vacíos por defecto; él los asigna)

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
		elseif opts.onKey and UserInputService:GetFocusedTextBox() == nil then
			opts.onKey(io.KeyCode.Name)
		end
	end)

	return function()
		conn:Disconnect()
	end
end

return Input
