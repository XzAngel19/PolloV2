--[[
	Filtros — la primera pieza de estética del mundo que ya funciona.

	Presets curados (salen de la paleta, nunca de primarios) + sliders para
	retocar. Todo client-side, todo restaurable: al desactivar, Lighting
	vuelve a estar EXACTAMENTE como estaba (World cuida eso, no el módulo).
]]

local B = plv_import("src/core/Builders.luau")
local World = plv_import("src/game/World.luau")

local PRESETS = {"normal", "nocturno", "cine", "frio", "calido", "gris"}

local valores = {
	preset = "nocturno",
	brillo = 0,
	contraste = 0,
	saturacion = 0,
	tonalidad = nil,
	neblina = 0,
}

local function aplicar()
	local p = {}
	for k, v in pairs(World.FILTER_PRESETS[valores.preset] or World.FILTER_PRESETS.normal) do
		p[k] = v
	end
	-- los sliders pisan al preset (0 = "lo que diga el preset")
	if valores.brillo ~= 0 then p.brightness = valores.brillo / 100 end
	if valores.contraste ~= 0 then p.contrast = valores.contraste / 100 end
	if valores.saturacion ~= 0 then p.saturation = valores.saturacion / 100 end
	if valores.tonalidad then p.tint = valores.tonalidad end
	if valores.neblina ~= 0 then p.fog = valores.neblina / 100 end
	World.applyFilter(p)
end

local m = B.module("filtros", "world", "Filtros") {
	B.dropdown("preset", "Preset", PRESETS, "nocturno"),
	B.slider("brillo", "Brillo", -50, 50, 0),
	B.slider("contraste", "Contraste", -50, 50, 0),
	B.slider("saturacion", "Saturación", -100, 100, 0),
	B.color("tonalidad", "Tonalidad"),
	B.slider("neblina", "Neblina", 0, 100, 0),
}

m.description = "Color del juego, client-side. Al apagar se restaura todo."
m.bind = "B"

function m.onEnable()
	-- valores declarados → estado local → mundo
	aplicar()
end

function m.onDisable()
	World.restore("filtro")
end

function m.onChange(id, value, isActive)
	valores[id] = value
	if isActive then
		aplicar() -- retocar en vivo, como el tema
	end
end

return m
