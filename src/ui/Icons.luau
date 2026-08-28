--[[
	Icons.luau — PNGs chiquitos para que la UI no esté vacía.

	Los archivos viven en assets/ del repo (glifos de Vape V4, GPL-3.0) y
	rutas así:

	1. Loader/Main pide Icons.ensure(path) → descarga a pollov2/assets/*.png
	   con writefile (una vez; isfile lo salta después).
	2. Icons.get(id) → rbxasset vía getcustomasset, listo para ImageLabel.

	Si el executor no tiene writefile/getcustomasset, todo devuelve nil y
	la UI sigue usando texto — degradación elegante, cero errores.
]]

local Icons = {}

local DIR = "pollov2/assets"
local BASE_DEFAULT = "https://raw.githubusercontent.com/XzAngel19/PolloV2/arena/01a041b8-pollov2/"

--- id → archivo en assets/.
local MAP = {
	combat = "combat.png",
	movement = "expandarrow.png",
	visual = "render.png",
	world = "world.png",
	player = "players.png",
	misc = "utility.png",
	widget = "pin.png",
	search = "search.png",
	dots = "settingdots.png",
	expand = "downexpand.png",
	bind = "bind.png",
	dex = "dex.png",
	cmd = "cmd.png",
	temas = "palette.png",
	clock = "clock.png",
	chicken = "chicken.png",
	spy = "spy.png",
	active = "active.png",
}

Icons.ok = false
local base = nil
local cache = {}
local canWrite = false

local function detect()
	local g = (getgenv and getgenv()) or _G
	base = rawget(g, "plv_base") or BASE_DEFAULT
	canWrite = (writefile ~= nil) and (getcustomasset ~= nil)
	Icons.ok = canWrite
end

--- Baja (una vez) todos los iconos. Seguro llamarlo muchas veces.
function Icons.ensure()
	detect()
	if not canWrite then
		return false
	end
	if makefolder then
		pcall(makefolder, "pollov2")
		pcall(makefolder, DIR)
	end
	for _, file in pairs(MAP) do
		local dest = DIR .. "/" .. file
		local exists = (isfile and pcall(isfile, dest)) and isfile(dest)
		if not exists then
			local ok, body = pcall(function()
				return game:HttpGet(base .. "assets/" .. file .. "?nc=" .. tostring(math.floor(os.clock() * 1e6)))
			end)
			if ok and type(body) == "string" and #body > 16 then
				pcall(writefile, dest, body)
			end
		end
	end
	return true
end

--- path de un icono → id usable en ImageLabel.Image, o nil.
function Icons.file(name)
	if not Icons.ok then
		return nil
	end
	local dest = DIR .. "/" .. name
	if isfile and not (pcall(isfile, dest) and isfile(dest)) then
		return nil
	end
	local ok, id = pcall(getcustomasset, dest)
	return ok and id or nil
end

--- id de MAP ("combat", "search"...) → Image id, o nil si no hay soporte.
function Icons.get(name)
	if cache[name] ~= nil then
		return cache[name]
	end
	local file = MAP[name]
	if not file then
		return nil
	end
	cache[name] = Icons.file(file) or false
	return cache[name] ~= false and cache[name] or nil
end

return Icons
