--!strict
-- A Level 1 and a Level 1,000 fighter are the same fighter. No server or shared module that decides a fight may read a
-- player's level: the ones below may, each for the reason given, and anything new has to be argued for here.
local TestKit = require("./TestKit")
local fs = require("@lune/fs")
local suite: TestKit.Suite = {}

local MAY_READ_LEVEL: { [string]: string } = {
	["src/server/DropBlastService.luau"] = "publishes the level its effect is drawn at",
	["src/shared/ClassSlot.luau"] = "a class's own save",
	["src/server/DuelService.luau"] = "names both fighters' levels on the scoreboard",
	["src/server/KoService.luau"] = "names the opponent's level on the knockout card",
	["src/server/ProfileService.luau"] = "owns progression",
	["src/server/ServerGateService.luau"] = "level brackets for servers, off by default",
	["src/server/SpawnDropService.luau"] = "the Studio preview level",
	["src/server/StudioDebugService.luau"] = "the Studio debug command",
	["src/server/UltBroadcast.luau"] = "publishes the level an ult is drawn at",
	["src/shared/Config/ServerTiers.luau"] = "level brackets",
	["src/shared/DropBlastRules.luau"] = "the size of the landing effect",
	["src/shared/LevelCurve.luau"] = "progression",
	["src/shared/Net/Contract.luau"] = "bounds of the Studio debug payload",
	["src/shared/PlayerLevel.luau"] = "the level itself",
	["src/shared/ProfileSchema.luau"] = "progression",
	["src/shared/ServerGate.luau"] = "level brackets",
	["src/shared/StudioPreviewRules.luau"] = "the Studio preview level",
	["src/shared/UltRules.luau"] = "the size of an ult's effect",
}

local function collect(dir: string, out: { string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			collect(path, out)
		elseif string.sub(name, -5) == ".luau" then
			table.insert(out, path)
		end
	end
end

suite["no module that decides a fight reads a player's level"] = function()
	local files: { string } = {}
	collect("src/server", files)
	collect("src/shared", files)
	TestKit.truthy(#files > 60, "found the modules")
	for _, path in files do
		local source = string.gsub(fs.readFile(path), "%-%-%[%[.-%]%]", "")
		source = string.gsub(source, "%-%-[^\n]*", "")
		local reads = string.find(source, "PlayerLevel", 1, true)
			or string.find(source, 'GetAttribute("Level")', 1, true)
			or string.find(source, "LevelCurve", 1, true)
		if reads then
			TestKit.truthy(MAY_READ_LEVEL[path], path .. " reads a player's level")
		end
	end
end

suite["Combat, its rules and its numbers are among the modules checked"] = function()
	for _, path in
		{
			"src/server/Combat.luau",
			"src/server/Elemental.luau",
			"src/server/Movement.luau",
			"src/shared/Fighter.luau",
			"src/shared/Config/Abilities.luau",
			"src/shared/Config/LightCombo.luau",
		}
	do
		TestKit.truthy(fs.isFile(path), path .. " moved: check the new place")
		TestKit.equal(MAY_READ_LEVEL[path], nil, path .. " may never read a level")
	end
end

return suite
