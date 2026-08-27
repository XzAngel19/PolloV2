--[[
	World.luau — la puerta a la estética DEL MUNDO (no del menú).

	Cielo, filtros de color, niebla, packs: eso es apariencia del juego,
	client-side. Los módulos NO crean estas instancias directamente — pasan
	por acá — porque dos reglas se cuidan en un solo lugar:

	  1. Restaurar: todo lo aplicado sabe volver atrás. disable = el juego
	     queda como estaba. Nada de efectos zombie ni cielos que se quedan.
	  2. Presupuesto: los efectos del mundo entran al mismo techo duro que
	     los del menú cuando Effects/Budget aterrice (paso 6). Ya quedan
	     contados acá con `cost`.

	Los módulos llaman World.applyX(...) / World.restore(...); nunca
	Instance.new contra Lighting desde un módulo (lo vigila el gate).
]]

local World = {}

-- lazy: los tests corren esto sin Roblox (y los presets son dato puro)
local function L()
	return game:GetService("Lighting")
end

-- Lo que tenemos aplicado, para restaurar después. Cada entrada sabe
-- deshacerse.
local applied = {} -- [key] = {cleanup = fn, cost = number, desc = string}

--- Qué está aplicado ahora (para debug/inspector futuro).
function World.applied()
	local out = {}
	for key, a in pairs(applied) do
		table.insert(out, {key = key, cost = a.cost, desc = a.desc})
	end
	return out
end

------------------------------------------------ filtros de color

-- Presets curados — salen de la misma paleta que el menú, nunca de
-- primarios. Los sliders del módulo los pisan a gusto.
World.FILTER_PRESETS = {
	normal = {brightness = 0, contrast = 0, saturation = 0, tint = nil, fog = 0},
	nocturno = {brightness = -0.04, contrast = 0.08, saturation = -0.2, tint = "2563EB", fog = 0.35},
	cine = {brightness = 0, contrast = 0.12, saturation = 0.1, tint = "F59E0B", fog = 0.1},
	frio = {brightness = 0.01, contrast = 0.05, saturation = -0.1, tint = "3B82F6", fog = 0.2},
	calido = {brightness = 0.01, contrast = 0.04, saturation = 0.12, tint = "EA7C47", fog = 0.05},
	gris = {brightness = -0.01, contrast = 0.1, saturation = -1, tint = nil, fog = 0},
}

local function hexToC3(hex)
	hex = tostring(hex):gsub("#", "")
	return Color3.fromRGB(
		tonumber(hex:sub(1, 2), 16) or 0,
		tonumber(hex:sub(3, 4), 16) or 0,
		tonumber(hex:sub(5, 6), 16) or 0
	)
end

--- Aplica (o reemplaza) el filtro de cámara. props sigue FILTER_PRESETS.
--- Restaurable: World.restore("filtro") deja Lighting como estaba.
function World.applyFilter(props)
	local key = "filtro"
	if not applied[key] then
		-- guardar y SACAR los efectos originales (si no, se apilan con los nuestros)
		applied[key] = {cleanup = nil, cost = 1, desc = "ColorCorrection + Atmosphere"}
		local cc = L():FindFirstChildOfClass("ColorCorrectionEffect")
		local at = L():FindFirstChildOfClass("Atmosphere")
		if cc then cc.Parent = nil end
		if at then at.Parent = nil end
		applied[key].cleanup = function()
			local ours = L():FindFirstChild("PolloV2_FX")
			if ours then ours:Destroy() end
			local fog = L():FindFirstChild("PolloV2_Fog")
			if fog then fog:Destroy() end
			if cc then cc.Parent = L() end
			if at then at.Parent = L() end
		end
	end

	local fx = L():FindFirstChild("PolloV2_FX")
	if not fx then
		fx = Instance.new("ColorCorrectionEffect")
		fx.Name = "PolloV2_FX"
		fx.Parent = L()
	end
	fx.Brightness = props.brightness or 0
	fx.Contrast = props.contrast or 0
	fx.Saturation = props.saturation or 0
	fx.TintColor = props.tint and hexToC3(props.tint) or hexToC3("EDEDEF") -- hueso, nunca blanco puro

	local fogAmount = props.fog or 0
	local atm = L():FindFirstChild("PolloV2_Fog")
	if not atm then
		atm = Instance.new("Atmosphere")
		atm.Name = "PolloV2_Fog"
		atm.Parent = L()
	end
	atm.Density = 0.25 + fogAmount * 0.5
	atm.Offset = 0
	atm.Color = hexToC3("3B82F6")
	atm.Decay = hexToC3("1C1C1F")
	if fogAmount <= 0 then
		atm.Density = 0.25
		atm.Offset = 0.5
	end
end

------------------------------------------------ cielo

--- Aplica un sky por asset ids (las 6 caras). Restaurable.
function World.applySky(ids)
	local key = "cielo"
	if not applied[key] then
		local originales = {}
		for _, s in ipairs(L():GetChildren()) do
			if s:IsA("Sky") then
				table.insert(originales, s)
				s.Parent = nil
			end
		end
		applied[key] = {
			cost = 1,
			desc = "Sky custom",
			cleanup = function()
				local ours = L():FindFirstChild("PolloV2_Sky")
				if ours then ours:Destroy() end
				for _, s in ipairs(originales) do
					s.Parent = L()
				end
			end,
		}
	end

	local sky = L():FindFirstChild("PolloV2_Sky")
	if not sky then
		sky = Instance.new("Sky")
		sky.Name = "PolloV2_Sky"
		sky.Parent = L()
	end
	sky.SkyboxBk = ids.bk or ""
	sky.SkyboxDn = ids.dn or ""
	sky.SkyboxFt = ids.ft or ""
	sky.SkyboxLf = ids.lf or ""
	sky.SkyboxRt = ids.rt or ""
	sky.SkyboxUp = ids.up or ""
end

------------------------------------------------ restaurar

--- Restaura UNA cosa (key = "cielo" | "filtro") o TODO (key = nil).
function World.restore(key)
	if key then
		local a = applied[key]
		if a and a.cleanup then
			pcall(a.cleanup)
		end
		applied[key] = nil
		return
	end
	for k, a in pairs(applied) do
		if a.cleanup then
			pcall(a.cleanup)
		end
		applied[k] = nil
	end
end

return World
