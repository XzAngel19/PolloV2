--[[
	Cielo — skybox custom por asset ids, desde el cliente.

	Pegás los ids de las 6 caras (enum SkyboxBk/Dn/Ft/Lf/Rt/Up de cualquier
	skybox existente, o assets propios subidos por vos). Al desactivar, el
	cielo original del juego vuelve solo.

	El plan de packs completos (texturas del mapa, sonidos) está en
	docs/pollov2/plan-estetica.md — necesita writefile/getcustomasset y es
	su propio paso.
]]

local B = plv_import("src/core/Builders.luau")
local World = plv_import("src/game/World.luau")

local caras = {bk = "", dn = "", ft = "", lf = "", rt = "", up = ""}

local function aplicar()
	World.applySky(caras)
end

local m = B.module("sky", "world", "Cielo") {
	B.note("como", "Pegá los asset ids de las 6 caras (rbxassetid://... o un número). Podés sacarlos de cualquier Sky existente."),
	B.text("ft", "Frente (SkyboxFt)", "", "rbxassetid://…"),
	B.text("bk", "Atrás (SkyboxBk)", "", "rbxassetid://…"),
	B.text("lf", "Izquierda (SkyboxLf)", "", "rbxassetid://…"),
	B.text("rt", "Derecha (SkyboxRt)", "", "rbxassetid://…"),
	B.text("up", "Arriba (SkyboxUp)", "", "rbxassetid://…"),
	B.text("dn", "Abajo (SkyboxDn)", "", "rbxassetid://…"),
	B.separator("sep1"),
	B.button("aplicar", "Aplicar cielo", function()
		if caras.ft ~= "" or caras.bk ~= "" then
			aplicar()
			print("[PolloV2] cielo aplicado")
		else
			print("[PolloV2] cargá al menos una cara antes de aplicar")
		end
	end),
}

m.description = "Skybox propio, client-side. Al apagar vuelve el del juego."

function m.onEnable()
	if caras.ft ~= "" or caras.bk ~= "" then
		aplicar()
	end
end

function m.onDisable()
	World.restore("cielo")
end

local CARAS = {ft = true, bk = true, lf = true, rt = true, up = true, dn = true}
function m.onChange(id, value, _isActive)
	if CARAS[id] and type(value) == "string" then
		-- aceptar "12345" como rbxassetid://12345
		if value ~= "" and not value:match("^rbxassetid://") and tonumber(value) then
			value = "rbxassetid://" .. value
		end
		caras[id] = value
		-- si el cielo está aplicado, retocar en vivo
		local aplicado = false
		for _, a in ipairs(World.applied()) do
			if a.key == "cielo" then
				aplicado = true
			end
		end
		if aplicado then
			aplicar()
		end
	end
end

return m
