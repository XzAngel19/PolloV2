--[[
	Bridge.luau — game support, no forks (no-negociable #3).

	Un juego se adapta en UN SOLO archivo: describe lo que tiene (scan) y cómo
	se usa (press). Los módulos universales lo consumen sin saber en qué juego
	están. Nunca un segundo KillAura por juego: se escribe otra fuente.

	Para adaptar Pollo a un juego nuevo:

	  1. Copiá src/game/sources/ejemplo.lua como sources/<juego>.lua
	  2. Poné su PlaceId (o una función `match()` si el id rota)
	  3. Completá scan() y press()
	  4. Listo. Ningún módulo cambia.

		lua
	-- dentro de un módulo
	local Bridge = plv_import("src/game/Bridge.luau")
	local src = Bridge.current()
	for _, t in ipairs(src.scan()) do
		-- t = {label = "nombre legible", instance = lo que el juego use}
	end
	src.press(t.label, t.instance) → true si el juego aceptó la acción
		lua

	`press` recibe el target cuando el que llama lo tiene — sin eso no se
	puede unificar un KillAura, y en ARandomMenu ese detalle costó tres
	intentos.
]]

local Bridge = {}

local byPlace = {} -- [placeId: number] = source
local matchers = {} -- { fn(game) → boolean, source }
local universal = nil

--- Registra una fuente. placeId number, o nil + match fn para ids que rotan.
function Bridge.register(placeId, source, match)
	assert(type(source) == "table" and type(source.scan) == "function" and type(source.press) == "function",
		"Bridge.register: la fuente necesita scan() y press()")
	if placeId then
		byPlace[placeId] = source
	elseif match then
		table.insert(matchers, {match = match, source = source})
	end
end

--- La fuente que aplica al juego actual. Nunca nil: cae en universal.
function Bridge.current()
	local ok, placeId = pcall(function()
		return game.PlaceId
	end)
	if ok and byPlace[placeId] then
		return byPlace[placeId]
	end
	for _, m in ipairs(matchers) do
		local mok, hit = pcall(m.match, game)
		if mok and hit then
			return m.source
		end
	end
	if not universal then
		universal = plv_import("src/game/sources/universal.lua")
	end
	return universal
end

--- Universals explícitos (para tests y overrides razonados).
function Bridge.setUniversal(source)
	universal = source
end

return Bridge
