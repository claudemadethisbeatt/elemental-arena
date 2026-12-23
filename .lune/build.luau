--!strict
--[[
	Builds a place file from the Rojo project, with the valley already standing in it. Usage (from the repo root): lune run build
	Output: build/place.rbxl (gitignored).

	Rojo writes the code. Then the game's own world builder runs here, in the mock engine the tests use, and what it made goes
	into the file: every part under Workspace.Valley, and the surveyed land, packed, under ServerStorage.ValleyLand. A
	server that starts with this place adopts the parts as they are and only has to write the ground.

	The ground is not written into Terrain here: its saved form is private to Roblox, and a wrong byte would make a place
	Studio cannot open. World/Bake, run once in Studio, saves it natively.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Engine = require("../tests/support/Engine")

local OUTPUT = "build/place.rbxl"

if not fs.isDir("build") then
	fs.writeDir("build")
end

local result = process.exec(
	"rojo",
	{ "build", "default.project.json", "-o", OUTPUT },
	{ stdio = "inherit" }
)
if not result.ok then
	process.exit(result.code)
end

local engine = Engine.new()
engine.environment.task = table.clone(engine.environment.task)
engine.environment.task.wait = function() end -- the builder's breathing pauses
local builder = engine.server("World/Builder/Main")
local origin = roblox.Vector3.zero
local land = builder.survey()
local valley, stats = builder.build(engine.workspace.Terrain, origin, land)
local packed = builder.pack(land)
valley:SetAttribute("Packed", true)

local place: any = roblox.deserializePlace(fs.readFile(OUTPUT))
valley.Parent = place:GetService("Workspace")
packed.Parent = place:GetService("ServerStorage")
fs.writeFile(OUTPUT, roblox.serializePlace(place))

-- read back what was written: a file that lost something must fail the build, not a server
local saved: any = roblox.deserializePlace(fs.readFile(OUTPUT))
local kept = saved:GetService("Workspace"):FindFirstChild(valley.Name)
local parts = if kept then #Engine.baseParts(kept) else 0
local strips = saved:GetService("ServerStorage"):FindFirstChild(packed.Name)
assert(parts == stats.parts, `the place holds {parts} of the valley's {stats.parts} parts`)
assert(strips and #strips:GetChildren() == #packed:GetChildren(), "the place lost its land")
assert(saved:GetService("Workspace").StreamingEnabled == false, "the place must not stream")
print(
	string.format(
		"Baked the valley into %s: %d parts, %d strips of land, %.1f MB",
		OUTPUT,
		parts,
		#strips:GetChildren(),
		#fs.readFile(OUTPUT) / 1e6
	)
)
