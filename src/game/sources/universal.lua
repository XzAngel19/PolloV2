--[[
	universal.lua — la fuente de último recurso.

	No sabe nada del juego: no escanea nada y no puede presionar nada. Los
	módulos que la usen simplemente no encuentran objetivos (y su onTick lo
	maneja tranquilo). Es el piso, no un error.
]]

return {
	name = "universal",

	scan = function()
		return {}
	end,

	press = function(_label, _target)
		return false
	end,
}
