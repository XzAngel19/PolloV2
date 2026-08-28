--[[
	Loader.luau — entrada para executors (HTTP, archivo por archivo).

	Cada archivo de src/ se baja de raw.githubusercontent.com y se compila
	con loadstring. `plv_import` es el require del proyecto: cachea por path
	y es el mismo mecanismo que usa el bundle embebido.

	En desarrollo el cache-buster evita el CDN de raw (~5 min de TTL), así
	el ciclo de feedback es "pushear → ejecutar", no "pushear → esperar".
]]

local BASE = "https://raw.githubusercontent.com/XzAngel19/PolloV2/arena/01a041b8-pollov2/"
local NOCACHE = true -- mientras estamos en paso 1

local env = (getgenv and getgenv()) or _G

local function httpGet(url)
	if NOCACHE then
		url = url .. (url:find("?", 1, true) and "&" or "?") .. "nc=" .. tostring(math.floor(os.clock() * 1e6))
	end
	local ok, res = pcall(function()
		return game:HttpGet(url)
	end)
	if ok and type(res) == "string" and #res > 0 then
		return res
	end
	local req = (syn and syn.request) or (http and http.request) or http_request or request
	assert(req, "PolloV2: este executor no tiene HttpGet ni request")
	local r = req({Url = url, Method = "GET"})
	assert(r and r.StatusCode and r.StatusCode < 400, "PolloV2: HTTP " .. tostring(r and r.StatusCode) .. " en " .. url)
	return r.Body
end

local cache = {}
local loading = {}

local function plv_import(path)
	if cache[path] ~= nil then
		return cache[path]
	end
	assert(not loading[path], "PolloV2: import circular en " .. path)
	loading[path] = true
	local src = httpGet(BASE .. path)
	local fn, err = loadstring(src, "@PolloV2/" .. path)
	assert(fn, "PolloV2: error compilando " .. path .. ": " .. tostring(err))
	local mod = fn()
	cache[path] = mod
	loading[path] = nil
	return mod
end
env.plv_import = plv_import
env.plv_base = BASE -- para Icons (PNGs)

-- re-ejecutar el loader nunca deja dos menús vivos
local prev = rawget(env, "PolloV2")
if type(prev) == "table" and prev.shutdown then
	pcall(prev.shutdown)
end

local ok, result = pcall(function()
	pcall(function()
		plv_import("src/ui/Icons.luau").ensure() -- iconos PNG (best-effort)
	end)
	local Main = plv_import("src/Main.luau")
	return Main.start()
end)

if not ok then
	warn("[PolloV2] falló la carga: " .. tostring(result))
	return nil
end

env.PolloV2 = result
return result
