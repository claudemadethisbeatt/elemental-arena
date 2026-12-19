--!strict
--[[
	Builds a fresh place file from the Rojo project. Usage (from the repo root): lune run build
	Output: build/place.rbxl (gitignored). It holds only the Git-owned code, no map.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

if not fs.isDir("build") then
	fs.writeDir("build")
end

local result = process.exec(
	"rojo",
	{ "build", "default.project.json", "-o", "build/place.rbxl" },
	{ stdio = "inherit" }
)
if not result.ok then
	process.exit(result.code)
end
