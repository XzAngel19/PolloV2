--[[
	AntiAFK — muestra note / group / slider / button / separator.
	Sin lógica de juego hasta el paso 8.
]]

local B = plv_import("src/core/Builders.luau")

local m = B.module("antiafk", "misc", "AntiAFK") {
	B.note("aviso", "Esto es un spec: no toca el juego todavía. Sirve para probar todos los kinds del árbol."),
	B.group("general", "General") {
		B.toggle("warn", "Avisar en consola", true),
		B.slider("interval", "Intervalo (s)", 10, 300, 60, 5),
	},
	B.separator("sep1"),
	B.button("test", "Probar", function()
		print("[PolloV2] antiafk: click — el botón funciona")
	end),
}

function m.onEnable()
	print("[PolloV2] antiafk → ON")
end

function m.onDisable()
	print("[PolloV2] antiafk → OFF")
end

function m.onChange(id, value)
	print(("[PolloV2] antiafk.%s = %s"):format(id, tostring(value)))
end

m.bind = "N"

return m
