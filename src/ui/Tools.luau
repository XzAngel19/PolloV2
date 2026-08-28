--[[
	Tools.luau — las ventanitas de herramientas que caen de la barra:
	Temas (galería), Dex (explorador mínimo), Yield (comandos).

	Cada función llena el `content` de una CategoryWindow. Son simples a
	postas: utilidad rápida, cero carga. Nada corre cerrado.
]]

local Renderer = plv_import("src/ui/Renderer.luau")
local Styles = plv_import("src/ui/Styles.luau")
local Theme = plv_import("src/core/Theme.luau")

local c3 = Renderer.c3
local mk = function(class, props)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		inst[k] = v
	end
	return inst
end

local Tools = {}

-- -- Temas -------------------------------------------------------------

function Tools.themes(content)
	local C = Theme.colors
	for i, key in ipairs(Theme.list()) do
		local path = "tools/temas/" .. key
		local row = Renderer.tag(mk("TextButton", {
			BackgroundColor3 = c3(C.raised),
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.new(1, 0, 0, 34),
			LayoutOrder = i,
			AutoButtonColor = false,
		}), path)
		Renderer.corner(row, 6)

		local swatch = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3((Theme.palettes[i].tokens.accent) or "F59E0B"),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(14, 14),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
		}), path .. "/muestra")
		Renderer.corner(swatch, 4)
		Renderer.edge(swatch).Transparency = 0.4
		swatch.Parent = row

		Renderer.label(row, path .. "/nombre", Theme.label(key), {
			font = Styles.text.fontBar,
			size = 13,
			size2d = UDim2.new(1, -64, 1, 0),
			pos = UDim2.new(0, 32, 0, 0),
		})

		local dot = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.accent),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(7, 7),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(1, -16, 0.5, 0),
			Visible = Theme.current() == key,
		}), path .. "/activo")
		Renderer.corner(dot, 4)
		dot.Parent = row

		row.Activated:Connect(function()
			if Theme.current() ~= key then
				Theme.set(key)
			end
		end)
		row.Parent = content
	end
	local n = Renderer.note(content, "tools/temas/nota", {
		id = "nota",
		kind = "note",
		text = "El estado del menú sobrevive al cambio de tema.",
	})
	n.instance.LayoutOrder = 99
end

-- -- scripts externos ---------------------------------------------------

--- Dex Recontinued / Infinite Yield / Hydroxide cargan como snippets que
--- se auto-descargan (como los pega cualquiera en su executor).
Tools.EXTERNALS = {
	dex = {
		label = "Dex",
		snippet = [[loadstring(game:HttpGet("https://github.com/Tesker-103/DexRecontinued/releases/latest/download/out.lua"))()]],
		guiNames = {"dex"},
	},
	yield = {
		label = "Inf Yield",
		snippet = [[loadstring(game:HttpGet('https://raw.githubusercontent.com/DarkNetworks/Infinite-Yield/main/latest.lua'))()]],
		guiNames = {"iy", "yield"},
	},
	hydroxide = {
		label = "Hydroxide",
		snippet = [[local function w(p) return loadstring(game:HttpGet(("https://raw.githubusercontent.com/Upbolt/Hydroxide/revision/%s.lua"):format(p)), p .. ".lua")() end  w("init")  w("ui/main")]],
		guiNames = {"hydroxide", "hydro"},
	},
}

Tools.launched = {} -- key -> {at = os.clock(), before = {topGuiName → true}}

local function hui()
	return (gethui and gethui()) or game:GetService("CoreGui")
end

local function topGuiSnapshot()
	local out = {}
	for _, ch in ipairs(hui():GetChildren()) do
		if ch:IsA("GuiObject") or ch.ClassName == "ScreenGui" then
			out[ch.Name] = true
		end
	end
	return out
end

--- Inyecta el script y deja constancia (para la ventana Active).
function Tools.runExternal(key)
	local ext = Tools.EXTERNALS[key]
	assert(ext, "externo desconocido: " .. tostring(key))
	if Tools.launched[key] then
		print("[PolloV2] " .. ext.label .. " ya está inyectado (la ventana Active lo cierra).")
		return
	end
	task.spawn(function()
		print("[PolloV2] " .. ext.label .. ": inyectando…")
		Tools.launched[key] = {at = os.clock(), before = topGuiSnapshot()}
		local fn, cerr = loadstring(ext.snippet, "@" .. key)
		if not fn then
			Tools.launched[key] = nil
			warn("[PolloV2] " .. ext.label .. ": error compilando: " .. tostring(cerr))
			return
		end
		local okRun, rerr = pcall(fn)
		if not okRun then
			Tools.launched[key] = nil
			warn("[PolloV2] " .. ext.label .. ": error al correr: " .. tostring(rerr))
		else
			print("[PolloV2] " .. ext.label .. " listo.")
		end
	end)
end

function Tools.isActive(key)
	return Tools.launched[key] ~= nil
end

--- Desinyección BEST-EFFORT: un script ajeno no viene con botón de
--- apagado; cerramos sus GUI top-level (los que aparecieron tras la
--- inyección o casan por nombre, nunca el nuestro).
function Tools.desinject(key)
	local info = Tools.launched[key]
	if not info then
		return false
	end
	local closed = 0
	-- SEGURO: SOLO top-level cuyo nombre CASE con las marcas reales de ese
	-- script (dex*/iy*/hydro*). NADA de cosas "nuevas desde la inyección":
	-- eso nos cepillaba las GUIs del juego. Nunca tocamos PlayerGui salvo
	-- que el nombre sea marca exacta del intruso.
	local roots = {}
	pcall(function() table.insert(roots, hui()) end)
	pcall(function() table.insert(roots, game:GetService("CoreGui")) end)
	pcall(function()
		local lp = game:GetService("Players").LocalPlayer
		if lp and lp:FindFirstChild("PlayerGui") then
			table.insert(roots, lp.PlayerGui)
		end
	end)
	local markers = Tools.EXTERNALS[key].guiNames
	for _, root in ipairs(roots) do
		if root then
			for _, ch in ipairs(root:GetChildren()) do
				if ch.Name ~= "PolloV2" then
					local n = ch.Name:lower()
					local hit = false
					for _, marker in ipairs(markers) do
						if n:find(marker, 1, true) then
							hit = true
							break
						end
					end
					if hit then
						pcall(function()
							if ch:IsA("GuiObject") then
								ch.Visible = false
							end
							pcall(function()
								ch.Enabled = false
							end)
							ch:Destroy()
						end)
						closed = closed + 1
					end
				end
			end
		end
	end
	Tools.launched[key] = nil
	print("[PolloV2] " .. Tools.EXTERNALS[key].label .. ": " .. closed .. " GUI(s) cerrada(s). Los hooks internos del script pueden quedar vivos — eso vive en el ejecutor, no en la GUI.")
	return true
end

--- Ventana Active: qué hay inyectado + botón Desinyectar.
function Tools.active(content)
	local C = Theme.colors

	local i = 0
	for key, ext in pairs(Tools.EXTERNALS) do
		i = i + 1
		local path = "tools/active/" .. key
		local row = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(C.raised),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 36),
			LayoutOrder = i,
		}), path)
		Renderer.corner(row, 6)

		local dotC = Tools.isActive(key) and C.success or C.ash
		local dot = Renderer.tag(mk("Frame", {
			BackgroundColor3 = c3(dotC),
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(8, 8),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 10, 0.5, 0),
		}), path .. "/estado")
		Renderer.corner(dot, 4)
		dot.Parent = row

		local nameLbl = Renderer.label(row, path .. "/n", ext.label, {
			font = Styles.text.fontBar,
			size = 13,
			size2d = UDim2.new(1, -(26 + 96), 1, -10),
			pos = UDim2.new(0, 26, 0, 4),
			truncate = true,
		})
		local stLbl = Renderer.label(row, path .. "/s", Tools.isActive(key) and "inyectado" or "sin inyectar", {
			font = Styles.text.fontBar,
			size = 10,
			color = Tools.isActive(key) and C.success or C.ash,
			size2d = UDim2.new(1, -(26 + 96), 0, 10),
			pos = UDim2.new(0, 26, 1, -14),
			truncate = true,
		})

		local btn = Renderer.tag(mk("TextButton", {
			BackgroundColor3 = c3(Tools.isActive(key) and C.cta or C.line),
			BorderSizePixel = 0,
			Text = "",
			Size = UDim2.new(0, 86, 0, 22),
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			AutoButtonColor = false,
		}), path .. "/btn")
		Renderer.corner(btn, 6)
		local btnLbl = Renderer.label(btn, path .. "/btn/t", Tools.isActive(key) and "Desinyectar" or "—", {
			font = Styles.text.fontBar,
			size = 11,
			color = Tools.isActive(key) and (Theme.current() == "angelico" and C.bone or C.panel) or C.ash,
			size2d = UDim2.new(1, 0, 1, 0),
			align = Enum.TextXAlignment.Center,
		})
		btn.Parent = row

		local K, E = key, ext
		btn.Activated:Connect(function()
			if not Tools.isActive(K) then
				return
			end
			Tools.desinject(K)
			dot.BackgroundColor3 = c3(C.ash)
			nameLbl.TextColor3 = c3(C.bone)
			stLbl.Text = "desinyectado"
			stLbl.TextColor3 = c3(C.ash)
			btn.BackgroundColor3 = c3(C.line)
			btnLbl.Text = "—"
			btnLbl.TextColor3 = c3(C.ash)
		end)
		row.Parent = content
	end

	local n = Renderer.note(content, "tools/active/nota", {
		id = "nota",
		kind = "note",
		text = "Desinyectar cierra su GUI. Un script ajeno no trae botón de apagado: sus hooks pueden quedar vivos entre bambalinas.",
	})
	n.instance.LayoutOrder = 999
end

return Tools
