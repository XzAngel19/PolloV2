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

--- Dex Recontinued / Infinite Yield se ejecutan directo (como los carga
--- cualquier menú): HttpGet + loadstring, con pcall y aviso en consola.
function Tools.runExternal(name, url)
	task.spawn(function()
		print("[PolloV2] " .. name .. ": descargando…")
		local ok, body = pcall(function()
			return game:HttpGet(url)
		end)
		if not ok or type(body) ~= "string" or #body < 64 then
			warn("[PolloV2] " .. name .. ": no se pudo descargar el script.")
			return
		end
		local fn, cerr = loadstring(body, "@" .. name)
		if not fn then
			warn("[PolloV2] " .. name .. ": error compilando: " .. tostring(cerr))
			return
		end
		local okRun, rerr = pcall(fn)
		if not okRun then
			warn("[PolloV2] " .. name .. ": error al correr: " .. tostring(rerr))
		else
			print("[PolloV2] " .. name .. " listo.")
		end
	end)
end

return Tools
