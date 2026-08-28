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

-- -- Dex (explorador mínimo) ---------------------------------------------

local function dexRow(parent, path, name, class, order, depth)
	local C = Theme.colors
	local row = Renderer.tag(mk("TextLabel", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Text = "",
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = order,
	}), path)
	Renderer.corner(row, 4)
	Renderer.label(row, path .. "/n", name, {
		font = Styles.text.fontBar,
		size = 11,
		size2d = UDim2.new(1, -(14 + 90 + depth * 10), 1, 0),
		pos = UDim2.new(0, 8 + depth * 10, 0, 0),
		truncate = true,
	})
	Renderer.label(row, path .. "/c", class, {
		font = Styles.text.fontBar,
		size = 9,
		color = C.ash,
		size2d = UDim2.new(0, 84, 1, 0),
		pos = UDim2.new(1, -90, 0, 0),
		align = Enum.TextXAlignment.Right,
		truncate = true,
	})
	row.Parent = parent
	return row
end

function Tools.dex(content)
	local C = Theme.colors
	local order = 0

	local function listObj(obj, depth, cap)
		local kids
		local ok, res = pcall(function()
			return obj:GetChildren()
		end)
		if not ok then
			return false
		end
		kids = res
		table.sort(kids, function(a, b)
			return a.Name < b.Name
		end)
		for _, child in ipairs(kids) do
			order = order + 1
			if order > cap then
				return true
			end
			dexRow(content, "tools/dex/" .. tostring(order), tostring(child.Name), child.ClassName, order, depth)
		end
		return false
	end

	-- servicios principales
	local services = {"Workspace", "Players", "Lighting", "ReplicatedStorage", "StarterGui"}
	for _, sname in ipairs(services) do
		local svc
		pcall(function()
			svc = game:GetService(sname)
		end)
		if svc then
			order = order + 1
			dexRow(content, "tools/dex/svc-" .. sname, sname .. "  ▸", "Service", order, 0)
			if sname == "Workspace" then
				listObj(svc, 1, 70)
			end
		end
	end

	local n = Renderer.note(content, "tools/dex/nota", {
		id = "nota",
		kind = "note",
		text = "Dex mínimo: servicios + primer nivel del mundo. El completo llega con el inspector (paso 4).",
	})
	n.instance.LayoutOrder = 999
	n.instance.BackgroundColor3 = c3(C.raised)
end

-- -- Yield (comandos) ------------------------------------------------------

local function characterParts()
	local lp = game:GetService("Players").LocalPlayer
	if not lp then
		return nil
	end
	local char = lp.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return lp, char, hum
end

local COMMANDS = {
	help = function(_, say)
		say(";speed n · ;jump n · ;respawn · ;re · ;sit · ;stand — prefijo ;")
	end,
	speed = function(args, say)
		local _, _, hum = characterParts()
		local n = tonumber(args[2])
		if hum and n then
			hum.WalkSpeed = n
			say("WalkSpeed → " .. n)
		end
	end,
	jump = function(args, say)
		local _, _, hum = characterParts()
		local n = tonumber(args[2])
		if hum and n then
			pcall(function()
				hum.UseJumpPower = true
			end)
			hum.JumpPower = n
			say("JumpPower → " .. n)
		end
	end,
	respawn = function(_, say)
		local lp = game:GetService("Players").LocalPlayer
		if lp then
			pcall(function()
				lp:LoadCharacter()
			end)
			say("respawn")
		end
	end,
	re = function(_, say)
		COMMANDS.respawn(_, say)
	end,
	sit = function(_, say)
		local _, _, hum = characterParts()
		if hum then
			hum.Sit = true
			say("sentado")
		end
	end,
	stand = function(_, say)
		local _, _, hum = characterParts()
		if hum then
			hum.Sit = false
			say("de pie")
		end
	end,
}

function Tools.yield(content)
	local C = Theme.colors

	local log = Renderer.label(content, "tools/yield/log", "esperando comando…", {
		size = Styles.text.small,
		color = C.ash,
		size2d = UDim2.new(1, 0, 0, 22),
		pos = UDim2.new(0, 0, 0, 0),
		truncate = true,
	})
	log.LayoutOrder = 1
	log.BackgroundTransparency = 0
	log.BackgroundColor3 = c3(C.panel)

	local box = Renderer.tag(mk("TextBox", {
		BackgroundColor3 = c3(C.raised),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 28),
		Font = Enum.Font[Styles.text.fontBar],
		TextSize = 13,
		TextColor3 = c3(C.bone),
		PlaceholderColor3 = c3(C.ash),
		PlaceholderText = ";speed 100",
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		LayoutOrder = 2,
	}), "tools/yield/caja")
	Renderer.corner(box, 6)
	Renderer.edge(box).Transparency = 0.4
	local bp = Instance.new("UIPadding")
	bp.PaddingLeft = UDim.new(0, 10)
	bp.Parent = box
	box.Parent = content

	local function run(text)
		text = text:gsub("^%s*;?", "")
		local args = {}
		for w in text:gmatch("%S+") do
			table.insert(args, w)
		end
		local cmd = args[1] and args[1]:lower()
		if cmd and COMMANDS[cmd] then
			local ok, err = pcall(COMMANDS[cmd], args, function(msg)
				log.Text = "ok: " .. msg
				log.TextColor3 = c3(C.success)
			end)
			if not ok then
				log.Text = "error: " .. tostring(err)
				log.TextColor3 = c3(C.danger)
			end
		else
			log.Text = "? comando desconocido — ;help"
			log.TextColor3 = c3(C.accent)
		end
	end

	box.FocusLost:Connect(function(enter)
		if enter then
			run(box.Text)
			box.Text = ""
		end
	end)

	local n = Renderer.note(content, "tools/yield/nota", {
		id = "nota",
		kind = "note",
		text = "Mini Inf Yield: ;speed · ;jump · ;respawn · ;re · ;sit · ;stand · ;help",
	})
	n.instance.LayoutOrder = 99
end

return Tools
