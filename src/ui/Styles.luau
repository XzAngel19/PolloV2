--[[
	Styles.luau — estilos de fábrica del PASO 1.

	Esto es deliberadamente temporal: en el paso 2 (Theme + Resolve) ningún
	componente va a leer de acá, todo va a pasar por la cadena de resolución
	por rol. Mientras tanto, es el ÚNICO lugar del renderer donde viven los
	colores y las métricas — si hay un color escrito a mano en otro lado,
	está mal.

	Los valores son los tokens curados de docs/pollov2/idea.md. El gate
	tools/check_palette.py bloquea blancos puros, negros puros y primarios.

	Este módulo es Lua puro (fuentes como strings, no Enums): no toca Roblox.
]]

local Styles = {}

-- Neutros curados (idea.md). Nunca #FFFFFF ni #000000.
Styles.colors = {
	void = "0B0B0C", -- fondo. Negro con un pelo de azul
	panel = "141416", -- superficie del panel
	raised = "1C1C1F", -- hover y selección
	line = "2A2A2E", -- bordes y separadores
	bone = "EDEDEF", -- texto. Hueso, no blanco
	ash = "8A8A93", -- etiquetas y unidades
	accent = "10B981", -- esmeralda, el de fábrica
	accentDim = "0E5C43",
	danger = "E11D48", -- rubí (semántico)
	success = "10B981",
}

-- Anclajes de acento, en el orden de la rueda de armonía. El kind `color`
-- del paso 1 cicla por acá; en pasos posteriores esto lo agarra Harmony.
Styles.accents = {
	{name = "Esmeralda", hex = "10B981"},
	{name = "Jade", hex = "059669"},
	{name = "Turquesa", hex = "14B8A6"},
	{name = "Cobalto", hex = "2563EB"},
	{name = "Zafiro", hex = "3B82F6"},
	{name = "Orquídea", hex = "A855F7"},
	{name = "Coral", hex = "FB7185"},
	{name = "Rubí", hex = "E11D48"},
	{name = "Ámbar", hex = "F59E0B"},
	{name = "Cobre", hex = "EA7C47"},
}

-- Métrica del sistema. Tamaños escritos a mano en otro archivo = bug.
Styles.metrics = {
	-- riel principal: compacto, fijo, siempre cabe a la izquierda
	railWidth = 232,
	railHeightScale = 0.82, -- del alto del viewport
	railMaxHeight = 680,
	railMinHeight = 360,
	-- ventanas flotantes (categorías, buscador, pegatinas): densas,
	-- infinitas, arrastrables a cualquier lado
	windowWidth = 264,
	windowMaxHeight = 470,
	windowHeaderHeight = 32,
	cascadeStep = 24,
	-- controles
	radius = 8,
	rowHeight = 36,
	controlHeight = 34,
	sliderHeight = 54,
	padding = 10,
	dockSize = 44,
	-- pegatinas: tarjeta compacta (etiqueta chica + valor grande)
	stickerWidth = 122,
	stickerHeight = 48,
}

Styles.text = {
	size = 14,
	dim = 13,
	small = 11,
	title = 17,
	font = "Gotham",
	fontBold = "GothamBold",
}

return Styles
