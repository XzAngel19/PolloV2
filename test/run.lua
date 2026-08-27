-- test/run.lua — suite del paso 1. Corre con `python3 tools/lua_runner.py test/run.lua`.
-- Devuelve la cantidad de fallos (0 = ok).

local failures = 0
local passed = 0

local T = {}

function T.check(cond, msg)
	if cond then
		passed = passed + 1
	else
		failures = failures + 1
		print("  ✗ " .. msg)
	end
end

function T.eq(a, b, msg)
	T.check(a == b, ("%s (esperado %s, llegó %s)"):format(msg, tostring(b), tostring(a)))
end

local suites = {
	"test/suites/identity_test.lua",
	"test/suites/spec_test.lua",
	"test/suites/builders_test.lua",
	"test/suites/theme_test.lua",
	"test/suites/modules_test.lua",
}

for _, s in ipairs(suites) do
	print("▶ " .. s)
	local ok, err = pcall(function()
		local fn = plv_dofile(s)
		if type(fn) == "function" then
			fn(T)
		end
	end)
	if not ok then
		failures = failures + 1
		print("  ✗ ERROR: " .. tostring(err))
	end
end

print(("\n%d ok, %d fallos"):format(passed, failures))
return failures
