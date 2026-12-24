--!strict
local Classes = {
	InfernoBrawler = { id = "InfernoBrawler", name = "Inferno Brawler" },
	TidalDuelist = { id = "TidalDuelist", name = "Tidal Duelist" },
	TempestDancer = { id = "TempestDancer", name = "Tempest Dancer" },
	StoneWarden = { id = "StoneWarden", name = "Stone Warden" },
	EclipseSovereign = { id = "EclipseSovereign", name = "Eclipse Sovereign" },
}
local RealClasses = require("../src/shared/Config/Classes")
local StudioDebugModel = require("../src/client/Dev/StudioDebugModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function parse(text: unknown)
	return StudioDebugModel.parse(text, true, Classes)
end

suite["outside Studio every command is refused, valid or not"] = function()
	for _, text in { "/lvl 250", "/cd", "/ult", "/domain", "/class tidal", "/clearance 1", "hello" } do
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
	TestKit.equal((parse("/class stone-warden").command :: any).classId, "StoneWarden")
	TestKit.equal((parse("/class TIDAL").command :: any).classId, "TidalDuelist")
	TestKit.equal((parse("/class eclipse").command :: any).classId, "EclipseSovereign")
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

suite["clearance clamps to 0..1 and rejects junk"] = function()
	TestKit.equal((parse("/clearance 0.5").command :: any).value, 0.5)
	TestKit.equal((parse("/clearance 7").command :: any).value, 1)
	TestKit.equal((parse("/clearance -2").command :: any).value, 0)
	TestKit.falsy(parse("/clearance").ok)
	TestKit.falsy(parse("/clearance x").ok)
	TestKit.falsy(parse("/clearance inf").ok)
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
	TestKit.equal(count, 10, "five levels, ult, domain, cooldowns and the two emotes")
	for key, level in { One = 1, Two = 100, Three = 250, Four = 500, Zero = 1000 } do
		TestKit.equal((parse(StudioDebugModel.HOTKEYS[key]).command :: any).level, level, key)
	end
end

suite["/emote accepts ignite and roar in any case and rejects everything else"] = function()
	local ignite = parse("/emote ignite")
	TestKit.truthy(ignite.ok, "ignite")
	TestKit.equal((ignite.command :: any).emoteId, "ignite")
	TestKit.equal((parse("  /EMOTE   Roar ").command :: any).emoteId, "roar")
	for _, bad in { "/emote", "/emote dance", "/emote 12", "/emote ignite;rm" } do
		local result = parse(bad)
		if bad == "/emote ignite;rm" then
			TestKit.truthy(result.ok, "trailing junk after a valid id is ignored, never executed")
		else
			TestKit.falsy(result.ok, bad)
		end
	end
	local outside = StudioDebugModel.parse("/emote roar", false, Classes)
	TestKit.falsy(outside.ok, "refused outside Studio")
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
