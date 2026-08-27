-- Los módulos reales del repo: válidos, con defaults y rutas únicas.
-- Es el mismo chequeo que hace Main al arrancar — si esto está rojo, el
-- menú se carga con warnings.
local Spec = plv_import("src/core/Spec.luau")

-- misma fuente que Main: el índice
return function(T)
	local check, eq = T.check, T.eq

	local index = plv_import("src/modules/index.lua")
	local mods = {}
	for _, rel in ipairs(index) do
		local path = "src/modules/" .. rel .. ".lua"
		local mod = plv_import(path)
		check(type(mod) == "table", path .. " devuelve una tabla")
		table.insert(mods, mod)
	end

	local errs = Spec.validateAll(mods)
	eq(#errs, 0, "todos los módulos pasan validateAll" .. (#errs > 0 and (" → " .. table.concat(errs, " | ")) or ""))

	-- defaults presentes para cada nodo con valor
	for _, mod in ipairs(mods) do
		local d = Spec.collectDefaults(mod)
		local function walk(nodes)
			for _, node in ipairs(nodes or {}) do
				if ({toggle = 1, slider = 1, range = 1, dropdown = 1, text = 1})[node.kind] then
					check(d[node.id] ~= nil, mod.id .. "." .. node.id .. " tiene default")
				end
				if node.children then
					walk(node.children)
				end
			end
		end
		walk(mod.spec)
	end

	-- el ejemplo canónico de la arquitectura: killaura tiene los 5 nodos del doc
	local d = Spec.collectDefaults(mods[1])
	eq(d.reach, 12, "killaura.reach default 12, como en el doc")
	eq(d.team, true, "killaura.team default true, como en el doc")
end
