--[[
	Speed — muestra slider / bind / toggle / text.
	Sin lógica de juego hasta el paso 8.
]]

local B = plv_import("src/core/Builders.luau")

local m = B.module("speed", "movement", "Speed") {
	B.slider("speed", "Velocidad", 16, 120, 16),
	B.bind("hotkey", "Tecla rápida"),
	B.toggle("aironly", "Solo en el aire", false),
	B.text("nickname", "Apodo en HUD", "", "ej. flash"),
}

m.bind = "X"
m.description = "Mueve al personaje en el paso 8. Hoy solo declara su spec."

function m.onEnable()
	print("[PolloV2] speed → ON")
end

function m.onDisable()
	print("[PolloV2] speed → OFF")
end

function m.onChange(id, value)
	print(("[PolloV2] speed.%s = %s"):format(id, tostring(value)))
end

return m
