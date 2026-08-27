-- Spec: las reglas duras del árbol declarado (arquitectura §1).
local Spec = plv_import("src/core/Spec.luau")

local function validModule()
	return {
		id = "demo",
		category = "misc",
		title = "Demo",
		spec = {
			{id = "a", kind = "toggle", label = "A", default = true},
			{id = "b", kind = "slider", label = "B", min = 0, max = 10, default = 5},
		},
		onEnable = function() end,
	}
end

return function(T)
	local check, eq = T.check, T.eq

	-- un módulo bien formado pasa limpio
	eq(#Spec.validateModule(validModule()), 0, "módulo válido no tiene errores")

	-- regla dura 1: sin id explícito, rechazo, y el error nombra la ruta
	do
		local m = validModule()
		m.spec[1] = {kind = "toggle", label = "sin id"}
		local errs = Spec.validateModule(m)
		eq(#errs, 1, "nodo sin id = un error")
		check(errs[1]:find("panel/misc/demo", 1, true) ~= nil, "el error lleva la ruta real: " .. errs[1])
	end

	-- regla dura 2: rutas únicas (ids únicos entre hermanos)
	do
		local m = validModule()
		m.spec[2] = {id = "a", kind = "toggle"}
		local errs = Spec.validateModule(m)
		check(#errs > 0 and errs[1]:find("duplicada", 1, true) ~= nil, "ruta duplicada detectada")
	end

	-- mismos ids en módulos distintos NO chocan (la ruta completa difiere)
	do
		local m1 = validModule()
		local m2 = validModule()
		m2.id = "otro"
		eq(#Spec.validateAll({m1, m2}), 0, "ids repetidos en distinto módulo son válidos")
	end

	-- módulo duplicado en la misma categoría, no
	do
		local m1 = validModule()
		local m2 = validModule()
		check(#Spec.validateAll({m1, m2}) > 0, "módulo duplicado detectado")
	end

	-- kind desconocido
	do
		local m = validModule()
		m.spec[1] = {id = "x", kind = "inventado"}
		check(#Spec.validateModule(m) > 0, "kind desconocido rechazado")
	end

	-- slider roto
	do
		local m = validModule()
		m.spec[2] = {id = "b", kind = "slider", min = 10, max = 0}
		check(#Spec.validateModule(m) > 0, "slider con min>=max rechazado")
	end

	-- dropdown sin opciones
	do
		local m = validModule()
		m.spec[1] = {id = "d", kind = "dropdown", options = {}}
		check(#Spec.validateModule(m) > 0, "dropdown vacío rechazado")
	end

	-- callback que no es función
	do
		local m = validModule()
		m.onTick = "no"
		check(#Spec.validateModule(m) > 0, "onTick no-función rechazado")
	end

	-- defaults derivados del spec
	do
		local d = Spec.collectDefaults(validModule())
		eq(d.a, true, "default toggle")
		eq(d.b, 5, "default slider")
	end
end
