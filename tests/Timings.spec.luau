--!strict
--[[
	Milliseconds first. In the systems that follow Config/Timings no wait, delay or tween may be given a bare number of
	seconds: it comes from a timing in ms through Shared/Ms. Older combat modules are not on the list; a module joins it
	when it is next reworked and does not leave.
]]
local TestKit = require("./TestKit")
local Timings = require("../src/shared/Config/Timings")
local fs = require("@lune/fs")
local suite: TestKit.Suite = {}

-- Files and folders that follow the rule.
local FOLLOWS = {
	"src/server/World",
	"src/server/AirJumpService.luau",
	"src/server/ProfileService.luau",
	"src/server/RigLock.luau",
	"src/server/Teleport.luau",
	"src/client/World",
	"src/client/Profile.luau",
}

local PATTERNS = {
	"task%.wait%(%s*[%d%.]",
	"task%.delay%(%s*[%d%.]",
	"TweenInfo%.new%(%s*[%d%.]",
	"[^%.]wait%(%s*[%d%.]",
	"[^%.]delay%(%s*[%d%.]",
}

local function collect(path: string, out: { string })
	if fs.isFile(path) then
		table.insert(out, path)
		return
	end
	for _, name in fs.readDir(path) do
		collect(path .. "/" .. name, out)
	end
end

suite["no system on the ms list waits for a bare number of seconds"] = function()
	local found = {}
	for _, root in FOLLOWS do
		local files = {}
		collect(root, files)
		TestKit.truthy(#files > 0, root .. " is there")
		for _, path in files do
			local source = string.gsub(fs.readFile(path), "%-%-[^\n]*", "")
			for _, pattern in PATTERNS do
				for match in string.gmatch(source, pattern) do
					table.insert(found, path .. ": " .. match)
				end
			end
		end
	end
	TestKit.equal(#found, 0, "bare seconds:\n      " .. table.concat(found, "\n      "))
end

suite["every timing says it is in ms and is a sane one"] = function()
	for name, value in Timings :: { [string]: any } do
		TestKit.truthy(string.sub(name, -2) == "Ms", name .. " says its unit")
		TestKit.truthy(
			type(value) == "number" and value >= 1 and value <= 600000,
			name .. " is a duration"
		)
		TestKit.equal(value, math.floor(value), name .. " is whole milliseconds")
	end
end

return suite
