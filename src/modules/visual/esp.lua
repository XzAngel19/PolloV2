--[[
	ESP — muestra toggle / dropdown / color / range.
	Sin lógica de juego hasta el paso 8.
]]

local B = plv_import("src/core/Builders.luau")

local m = B.module("esp", "visual", "ESP") {
	B.toggle("players", "Jugadores", true),
	B.toggle("tracers", "Tracers", false),
	B.dropdown("style", "Estilo", {"Caja", "Esqueleto", "Nombre"}, "Caja"),
	B.color("accent", "Color"),
	B.range("distance", "Distancia", 0, 500, 25, 250, 5),
}

m.bind = "V"
m.description = "Dibuja en el paso 8. Hoy solo declara su spec."

function m.onEnable()
	print("[PolloV2] esp → ON")
end

function m.onDisable()
	print("[PolloV2] esp → OFF")
end

function m.onChange(id, value)
	if type(value) == "table" then
		value = tostring(value[1]) .. " – " .. tostring(value[2])
	end
	print(("[PolloV2] esp.%s = %s"):format(id, tostring(value)))
end

return m
