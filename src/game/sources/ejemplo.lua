--[[
	ejemplo.lua — PLANTILLA para adaptar un juego. Copiala como
	sources/<juego>.lua, poné el PlaceId real y completá scan/press.

	No registra nada (placeId = 0 no existe): es copiable, no cargable.
	Un módulo universal (Killaura, AutoFarm, ...) consume esto sin cambios.
]]

local Bridge = plv_import("src/game/Bridge.luau")

local PLACE_ID = 0 -- ← el PlaceId del juego (de la URL de Roblox)

local source = {
	name = "ejemplo",

	--- Devuelve objetivos como {label, instance}:
	--- lo que hay (opciones de un shop, jugadores válidos, botones del juego).
	scan = function()
		local out = {}
		-- ejemplo: jugadores vivos con equipo distinto
		-- for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
		--     if p ~= game:GetService("Players").LocalPlayer and p.Character then
		--         table.insert(out, {label = p.Name, instance = p.Character})
		--     end
		-- end
		return out
	end,

	--- Usa UNO de los objetivos. `target` es exactamente el instance que
	--- devolvió scan() (el que llama lo tiene; la fuente no re-escanea).
	--- Devuelve true si la acción se hizo.
	press = function(label, target)
		-- ejemplo: click en un botón del juego cuyo texto es `label`
		return false
	end,
}

if PLACE_ID ~= 0 then
	Bridge.register(PLACE_ID, source)
end

return source
