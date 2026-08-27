-- Builders: los atajos producen el MISMO spec plano que valida Spec (riesgo
-- #1 del doc: si declarar duele, nadie escribe módulos — de ahí estos).
local B = plv_import("src/core/Builders.luau")
local Spec = plv_import("src/core/Spec.luau")

return function(T)
	local check, eq = T.check, T.eq

	-- forma completa y forma sin label dan el mismo nodo (salvo label)
	local a = B.slider("reach", "Reach", 5, 30, 12)
	local b = B.slider("reach", 5, 30, 12)
	eq(a.id, "reach", "slider:id")
	eq(a.kind, "slider", "slider:kind")
	eq(a.min, 5, "slider:min")
	eq(a.max, 30, "slider:max")
	eq(a.default, 12, "slider:default")
	eq(a.label, "Reach", "slider:label explícito")
	eq(b.label, "Reach", "slider:label derivado del id (embellecido)")

	-- ids con guion bajo se embellecen
	eq(B.toggle("team_check").label, "Team check", "prettify: team_check → Team check")
	eq(B.toggle("team", true).default, true, "toggle default sin label")

	-- range con y sin default explícito
	local r = B.range("dist", 0, 500, 25, 250, 5)
	eq(r.default[1], 25, "range: low")
	eq(r.default[2], 250, "range: high")
	eq(r.step, 5, "range: step")
	local r2 = B.range("dist", 0, 500)
	check(r2.default == nil, "range sin default lo completa el spec (min..max)")

	-- azúcar de group y module: f(args) { ... }
	local g = B.group("general", "General") {
		B.toggle("warn", true),
		B.slider("interval", 10, 300, 60, 5),
	}
	eq(g.kind, "group", "group:kind")
	eq(#g.children, 2, "group:hijos")

	local m = B.module("demo", "misc", "Demo") {
		B.slider("x", 0, 10, 5),
		B.toggle("y", false),
	}
	eq(m.id, "demo", "module:id")
	eq(m.category, "misc", "module:category")
	eq(m.title, "Demo", "module:title")
	eq(#m.spec, 2, "module:spec")

	-- y lo más importante: lo que sale de los builders ES un spec válido
	eq(#Spec.validateModule(m), 0, "el módulo con builders pasa validateModule")
	eq(#Spec.validateModule({id = "g", category = "misc", title = "G", spec = {g}}), 0, "y con group adentro")

	-- los callbacks se cuelgan como siempre
	function m.onEnable() end
	eq(#Spec.validateModule(m), 0, "callback colgado después también valida")

	-- dropdown/color/bind/text/button/note/separator
	eq(B.dropdown("s", {"A", "B"}).options[2], "B", "dropdown:options")
	eq(B.bind("k").default, nil, "bind sin tecla")
	local t = B.text("nickname", "Apodo", "", "ej. flash")
	eq(t.placeholder, "ej. flash", "text:placeholder (id, label, default, placeholder)")
	eq(t.default, "", "text:default")
	eq(t.label, "Apodo", "text:label")
	check(type(B.button("go", "Ir", function() end).onPress) == "function", "button:onPress")
	eq(B.note("n1", "hola").text, "hola", "note:text")
	eq(B.separator("sep1").kind, "separator", "separator lleva id explícito igual que todos")
end
