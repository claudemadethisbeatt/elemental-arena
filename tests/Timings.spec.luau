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
	"src/server/RimService.luau",
	"src/client/Vfx/SwapFx.luau",
	"src/server/RigLock.luau",
	"src/server/Teleport.luau",
	"src/client/World",
	"src/client/Profile.luau",
	"src/client/CombatActions.luau",
	"src/client/LocalFighter.luau",
	"src/client/Settings",
	"src/client/Audio/Mixer.luau",
	"src/client/Audio/Beds.luau",
	"src/client/Audio/Footsteps.luau",
	"src/client/Feedback/GuardFx.luau",
	"src/client/Feedback/TargetOutline.luau",
	"src/client/Hud/Hud.luau",
	"src/client/Hud/HudKit.luau",
	"src/client/Hud/LayoutEditor.luau",
	"src/client/Hud/Panel.luau",
	"src/client/Hud/PhotoMode.luau",
	"src/client/Hud/TouchControls.luau",
	"src/client/Hud/TravelPanel.luau",
	"src/client/Hud/Widgets",
	"src/server/MotionGuard.luau",
	"src/server/AdminService.luau",
	"src/server/ClashService.luau",
	"src/server/ClassService.luau",
	"src/server/DuelService.luau",
	"src/server/HubService.luau",
	"src/server/KoService.luau",
	"src/server/Ragdoll.luau",
	"src/server/Respawn.luau",
	"src/server/StatsService.luau",
	"src/client/Audio/MusicDirector.luau",
	"src/client/Audio/PathAudio.luau",
	"src/client/Duel",
	"src/client/Feedback/ClashFx.luau",
	"src/client/Feedback/FlourishFx.luau",
	"src/client/Hud/DuelHud.luau",
	"src/client/Hud/HubHud.luau",
	"src/client/Hud/KoScreen.luau",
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

suite["every timing is used by something"] = function()
	local files = {}
	collect("src", files)
	local all = {}
	for _, path in files do
		if not string.find(path, "Config/Timings", 1, true) then
			table.insert(all, fs.readFile(path))
		end
	end
	local source = table.concat(all, "\n")
	for name in Timings :: { [string]: any } do
		TestKit.truthy(
			string.find(source, "Timings%." .. name .. "%f[%W]") ~= nil,
			name .. " tunes nothing"
		)
	end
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
