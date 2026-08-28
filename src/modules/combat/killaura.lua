--[[
	Killaura — módulo de ejemplo.

	Declarado con los builders (src/core/Builders.luau): esto ES la tabla de
	la arquitectura §1, solo que escrita sin ruido. Los callbacks imprimen;
	la lógica de juego llega en el paso 8 (GameSource).

	Contrato vigente: ni instancias, ni colores, ni hooks
	(tools/check_module_contract.py).
]]

local B = plv_import("src/core/Builders.luau")

local m = B.module("killaura", "combat", "Killaura") {
	B.slider("reach", "Reach", 5, 30, 12),
	B.slider("hitmin", "Hitreg min", 1, 40, 35),
	B.slider("hitmax", "Hitreg max", 1, 40, 36),
	B.slider("targets", "Max targets", 1, 5, 1),
	B.toggle("team", "Team check", true),
}

m.bind = "R" -- Wurst-style
m.description = "Spec de muestra. No pega a nada todavía; solo imprime."

function m.onEnable()
	print("[PolloV2] killaura → ON")
end

function m.onDisable()
	print("[PolloV2] killaura → OFF")
end

function m.onTick(dt)
	-- paso 1: sin lógica de juego
end

function m.onChange(id, value)
	print(("[PolloV2] killaura.%s = %s"):format(id, tostring(value)))
end

return m
