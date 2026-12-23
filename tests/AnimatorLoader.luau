--!strict
-- Loads src/client/Animation modules under a mocked Roblox environment (no Studio needed).
-- Relative requires ("./X" and "../Folder/X") resolve to files beside src/client/Animation. Not a spec.

local fs = require("@lune/fs")
local luau = require("@lune/luau")

local DIR = "src/client/Animation/"

local AnimatorLoader = {}

function AnimatorLoader.load(env: { [string]: any }, entry: string?): any
	local cache: { [string]: any } = {}
	local function loadModule(name: string): any
		if cache[name] ~= nil then
			return cache[name]
		end
		local source = fs.readFile(DIR .. name .. ".luau")
		local moduleEnv = table.clone(env)
		moduleEnv.require = function(path: string)
			local sibling = string.match(path, "^%./(%w+)$") or string.match(path, "^%.%./%w+/%w+$")
			assert(sibling ~= nil, "unsupported require in test harness: " .. path)
			return loadModule(sibling)
		end
		local chunk = luau.load(luau.compile(source), {
			debugName = name .. ".luau",
			environment = moduleEnv,
		})
		local result = chunk()
		cache[name] = result
		return result
	end
	return loadModule(entry or "ProceduralAnimator")
end

return AnimatorLoader
