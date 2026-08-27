-- Theme: el tema es dato. Intercambiable, curada, y jamás blanco puro.
local Theme = plv_import("src/core/Theme.luau")
local Styles = plv_import("src/ui/Styles.luau")

local BANNED = {FFFFFF = true, ["000000"] = true, FF0000 = true, ["00FF00"] = true, ["0000FF"] = true, FF00FF = true}

return function(T)
	local check, eq = T.check, T.eq

	-- ambos temas cubren TODOS los tokens de fábrica
	for _, t in ipairs(Theme.palettes) do
		for token in pairs(Styles.colors) do
			check(t.tokens[token] ~= nil, "tema " .. t.key .. " cubre token " .. token)
		end
	end

	-- ningún tema usa un color prohibido (la regla del gate, también en tests)
	for _, t in ipairs(Theme.palettes) do
		for token, hex in pairs(t.tokens) do
			check(not BANNED[hex:upper()], "tema " .. t.key .. "." .. token .. " no puede ser #" .. hex)
		end
	end

	-- resolución contra el tema activo
	eq(Theme.get("accent"), Theme.palettes[1].tokens.accent, "get() resuelve el tema default")
	check(Theme.colors.panel == Theme.get("panel"), "el proxy C.x == get(x)")

	-- el proxy es de solo lectura
	check(not pcall(function()
		Theme.colors.accent = "FF0000"
	end), "no se puede escribir el proxy")

	-- set + next + onChange + restaurar
	local changed = nil
	local off = Theme.onChange(function(k)
		changed = k
	end)
	local antes = Theme.current()
	Theme.next()
	check(Theme.current() ~= antes, "next cambia de tema")
	eq(changed, Theme.current(), "onChange dispara con el tema nuevo")
	eq(Theme.get("panel"), Theme.palettes[Theme.current() == "angelico" and 1 or 2].tokens.panel, "get() refleja el cambio")
	Theme.set(antes)
	off()
	check(not pcall(Theme.set, "inexistente"), "tema desconocido = error explícito")
	eq(Theme.current(), antes, "restaurado")
end
