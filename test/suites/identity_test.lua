-- Rutas de identidad: estables, legibles, únicas (arquitectura §2).
local Identity = plv_import("src/core/Identity.luau")

return function(T)
	local eq = T.eq

	eq(Identity.build(nil, "panel"), "panel", "build sin padre = id")
	eq(Identity.build("", "panel"), "panel", "build con padre vacío = id")
	eq(Identity.build("panel/combat", "killaura"), "panel/combat/killaura", "build concatena")

	eq(Identity.parent("panel/combat/killaura"), "panel/combat", "parent baja un nivel")
	eq(Identity.parent("panel"), nil, "parent de raíz es nil")

	eq(Identity.leaf("panel/combat/killaura"), "killaura", "leaf toma el último")
	eq(Identity.leaf("panel"), "panel", "leaf de raíz es la raíz")

	T.check(Identity.matches("panel/combat/killaura/reach/knob", "panel/combat/killaura"),
		"matches: el nodo cuelga del prefijo")
	T.check(Identity.matches("panel/combat", "panel/combat"), "matches: igualdad")
	T.check(not Identity.matches("panel/combatX", "panel/combat"), "matches: sin falsos positivos por prefijo de string")
	T.check(not Identity.matches("panel", "panel/combat"), "matches: el padre no matchea al hijo")

	eq(Identity.depth("panel/combat/killaura"), 3, "depth cuenta segmentos")

	local lin = Identity.lineage("panel/combat/killaura")
	eq(#lin, 3, "lineage largo")
	eq(lin[1], "panel", "lineage ordenado de raíz a hoja")
	eq(lin[3], "panel/combat/killaura", "lineage termina en la ruta")

	-- los ids con '/' no existen: romperían la ruta
	local ok = pcall(Identity.build, "panel", "mal/id")
	T.check(not ok, "build rechaza ids con '/'")
end
