--!strict
-- Every module in src/shared must load without Roblox (no game, workspace or Instance at require
-- time), so it is testable here. This loads them all; a new impure shared module fails CI.

local TestKit = require("./TestKit")
local fs = require("@lune/fs")

local suite: TestKit.Suite = {}

local function collect(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			collect(path, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, string.sub(path, 1, -6))
		end
	end
end

suite["every shared module loads outside Roblox"] = function()
	local modules = {}
	collect("src/shared", modules)
	TestKit.truthy(#modules > 0, "no shared modules found")
	for _, path in modules do
		local ok, err = pcall(require, "../" .. path)
		TestKit.truthy(ok, path .. " failed to load: " .. tostring(err))
	end
end

return suite
