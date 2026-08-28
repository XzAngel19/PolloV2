--[[
	Theme.luau — el tema es dato, no código (idea.md).

	Paleta intercambiable: TODO el UI lee colores por nombre (C.raised,
	C.accent…) y este módulo los resuelve contra el tema activo. Cambiar de
	tema = cambiar la tabla, no tocar componentes.

	Garantías heredadas de la idea:
	- La paleta es curada: ni acá entra #FFFFFF, ni #000000, ni un primario.
	  El gate check_palette.py también vigila ESTE archivo.
	- El tema lleva solo apariencia. Nunca config de módulos ni keybinds.

	Nota de roadmap: esto es el paso 2 a nivel token (paleta completa de un
	intercambio). La granularidad por ROL con overrides por path llega con
	Resolve + inspector (paso 3–4) sin romper esta API: Theme.get("raised")
	queda como el piso de fábrica de cada rol.

	Temas:
	- nocturno: el neutro de fábrica (oscuro, esmeralda).
	- angelico: marfil + dorado. Luz curada, no blanco puro.
]]

local Styles = plv_import("src/ui/Styles.luau")

local Theme = {}

-- fábrica: el curado oscuro del doc
local nocturno = {}
for k, v in pairs(Styles.colors) do
	nocturno[k] = v
end
nocturno.cta = "EDEDEF"    -- en nocturno los botones son BLANCOS
nocturno.silver = "9FB3C8"

--[[
	Angelico — luz sin #FFFFFF:
	  panel  marfil cálido     raised  casi-blanco cremoso (jamás puro)
	  line   pelo de arena     bone    carbón cálido para texto
	  ash    gris dorado       accent  ámbar (el oro de la casa)
]]
local angelico = {
	void = "E6E1D5",
	panel = "F6F4EE",
	raised = "FDFCF8",
	line = "D9D2C4",
	bone = "2E2A23",
	ash = "7E7567",
	accent = "F59E0B", -- ámbar: el oro curado
	accentDim = "B45309",
	danger = "E11D48",
	success = "059669",
	cta = "F59E0B",    -- botones: NARANJA (regla del usuario)
	silver = "9FB3C8", -- inactivos: plata azulada fría
}

Theme.palettes = {
	{key = "angelico", label = "Angélico", tokens = angelico},
	{key = "nocturno", label = "Nocturno", tokens = nocturno},
}

local active = Theme.palettes[1]
local listeners = {}

function Theme.current()
	return active.key
end

function Theme.list()
	local out = {}
	for _, t in ipairs(Theme.palettes) do
		table.insert(out, t.key)
	end
	return out
end

function Theme.label(key)
	for _, t in ipairs(Theme.palettes) do
		if t.key == key then
			return t.label
		end
	end
	return key
end

--- Resuelve un nombre de color contra el tema activo.
--- Pánico explícito si falta (mejor que un naranja silencioso).
function Theme.get(token)
	local v = active.tokens[token]
	assert(v ~= nil, "Theme: token desconocido '" .. tostring(token) .. "' en tema " .. active.key)
	return v
end

--- Proxy para el UI: C.accent == Theme.get("accent") en el tema vigente.
Theme.colors = setmetatable({}, {
	__index = function(_, k)
		return Theme.get(k)
	end,
	__newindex = function()
		error("Theme.colors es de solo lectura — el tema se cambia con Theme.set()", 2)
	end,
})

function Theme.set(key)
	for _, t in ipairs(Theme.palettes) do
		if t.key == key then
			if active.key == key then
				return
			end
			active = t
			for _, fn in ipairs(listeners) do
				pcall(fn, key)
			end
			print("[PolloV2] tema → " .. t.label)
			return
		end
	end
	error("Theme: tema desconocido '" .. tostring(key) .. "'")
end

--- Siguiente en la lista (para el ciclador del riel).
function Theme.next()
	local i = 1
	for n, t in ipairs(Theme.palettes) do
		if t.key == active.key then
			i = n
			break
		end
	end
	local nxt = Theme.palettes[(i % #Theme.palettes) + 1]
	Theme.set(nxt.key)
end

function Theme.onChange(fn)
	table.insert(listeners, fn)
	return function()
		for i, f in ipairs(listeners) do
			if f == fn then
				table.remove(listeners, i)
				break
			end
		end
	end
end

return Theme
