--!strict
local Classes = {
	InfernoBrawler = { id = "InfernoBrawler", name = "Inferno Brawler" },
	VoltHerald = { id = "VoltHerald", name = "Volt Herald" },
	RimeWarden = { id = "RimeWarden", name = "Rime Warden" },
	DawnTemplar = { id = "DawnTemplar", name = "Dawn Templar" },
}
local RealClasses = require("../src/shared/Config/Classes")
local StudioDebugModel = require("../src/client/Dev/StudioDebugModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function parse(text: unknown)
	return StudioDebugModel.parse(text, true, Classes)
end

suite["outside Studio every command is refused, valid or not"] = function()
	for _, text in { "/lvl 250", "/cd", "/ult", "/domain", "/class volt", "/xp 5", "hello" } do
		local result = StudioDebugModel.parse(text, false, Classes)
		TestKit.falsy(result.ok, text)
		TestKit.equal(result.command, nil, text)
		TestKit.truthy(result.error ~= nil, text)
	end
end

suite["level commands, aliases, case and spacing"] = function()
	for _, text in { "/lvl 250", "/LVL 250", "  /level   250  ", "/Level 250.9" } do
		local r = parse(text)
		TestKit.truthy(r.ok, text)
		TestKit.equal((r.command :: any).kind, "lvl")
		TestKit.equal((r.command :: any).level, 250)
	end
	TestKit.equal((parse("/lvl 1").command :: any).level, 1)
	TestKit.equal(
		(parse("/lvl 500").command :: any).level,
		500,
		"clamping happens in PlayerLevel.set"
	)
	for _, bad in { "/lvl", "/lvl abc", "/lvl inf", "/lvl nan", "/lvl 1e999", "/lvl 5 6" } do
		TestKit.falsy(parse(bad).ok, bad)
	end
end

suite["cooldown, ult and domain commands"] = function()
	TestKit.equal((parse("/cd").command :: any).kind, "cd")
	TestKit.equal((parse("/NoCD").command :: any).kind, "cd")
	TestKit.equal((parse("/ult").command :: any).kind, "ult")
	TestKit.equal((parse("/domain").command :: any).kind, "domain")
end

suite["class resolves by id, display name or unique prefix"] = function()
	TestKit.equal((parse("/class Inferno Brawler").command :: any).classId, "InfernoBrawler")
	TestKit.equal((parse("/class infernobrawler").command :: any).classId, "InfernoBrawler")
	TestKit.equal((parse("/class rime-warden").command :: any).classId, "RimeWarden")
	TestKit.equal((parse("/class VOLT").command :: any).classId, "VoltHerald")
	TestKit.equal((parse("/class dawn").command :: any).classId, "DawnTemplar")
	TestKit.falsy(parse("/class").ok)
	TestKit.falsy(parse("/class pirate").ok)
	TestKit.falsy(parse("/class t").ok, "t matches two classes, so it is ambiguous")
end

suite["every real class resolves through the parser"] = function()
	for id, class in RealClasses do
		TestKit.equal(
			(StudioDebugModel.parse("/class " .. class.name, true, RealClasses).command :: any).classId,
			id
		)
	end
end

suite["non-commands, junk and oversized input never error"] = function()
	for _, text in
		{
			"",
			"hello",
			"/",
			"/unknown 1",
			"lvl 5",
			"//lvl 5",
			5,
			false,
			{},
			string.rep("/lvl 1 ", 40),
		}
	do
		local r = parse(text)
		TestKit.falsy(r.ok)
		TestKit.equal(r.command, nil)
	end
	TestKit.equal(parse("hello").error, "not a command", "chat that is not a command stays silent")
end

suite["every hotkey maps to a valid command"] = function()
	local count = 0
	for _, text in StudioDebugModel.HOTKEYS do
		count += 1
		TestKit.truthy(parse(text).ok, text)
	end
	TestKit.equal(count, 8, "five levels, ult, domain and cooldowns")
	for key, level in { One = 1, Two = 100, Three = 250, Four = 500, Zero = 1000 } do
		TestKit.equal((parse(StudioDebugModel.HOTKEYS[key]).command :: any).level, level, key)
	end
end

suite["/servertier resolves Novice, Sky and Domain and is refused outside Studio"] = function()
	local ServerTiers = require("../src/shared/Config/ServerTiers")
	local function tier(text: string, studio: boolean?)
		return StudioDebugModel.parse(text, studio ~= false, Classes, ServerTiers :: any)
	end
	TestKit.equal((tier("/servertier Novice").command :: any).tierId, "Novice")
	TestKit.equal((tier("/ServerTier sky").command :: any).tierId, "Sky")
	TestKit.equal((tier("/servertier DOMAIN").command :: any).tierId, "Domain")
	TestKit.equal((tier("/servertier d").command :: any).tierId, "Domain", "unique prefix")
	TestKit.falsy(tier("/servertier").ok)
	TestKit.falsy(tier("/servertier Mythic").ok)
	TestKit.falsy(tier("/servertier Sky", false).ok, "disabled outside Studio")
	TestKit.falsy(parse("/servertier Sky").ok, "no tier list given means nothing resolves")
end

return suite
