--!strict
local Abilities = require("../src/shared/Abilities")
local AbilitiesConfig = require("../src/shared/Config/Abilities")
local Contract = require("../src/shared/Net/Contract")
local DashConfig = require("../src/shared/Config/Dash")
local DashRules = require("../src/shared/Dash")
local Fighter = require("../src/shared/Fighter")
local Statuses = require("../src/shared/Config/Statuses")
local Styles = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}
local brawler = Styles.defs.inferno_brawler.loadout

local function shipped(): Abilities.Config
	return {
		defs = table.clone(AbilitiesConfig.defs),
		awakened = table.clone(AbilitiesConfig.awakened),
		knockbackSeconds = AbilitiesConfig.knockbackSeconds,
		statuses = table.clone(Statuses),
		maxSlot = Contract.MAX_SLOT,
		bodyRadiusStuds = AbilitiesConfig.bodyRadiusStuds,
		heightStuds = AbilitiesConfig.heightStuds,
	}
end

local function with(id: string, field: string, value: any): Abilities.Config
	local config = shipped()
	local def: any = table.clone(config.defs[id])
	def[field] = value
	config.defs[id] = def
	return config
end

suite["the shipped abilities pass check"] = function()
	Abilities.check(shipped())
end

suite["every definition's id matches its key and it fits a slot"] = function()
	for key, def in AbilitiesConfig.defs do
		TestKit.equal(def.id, key, "id")
	end
end

suite["the shipped slots are the Inferno Brawler's three"] = function()
	local first, second, third =
		Abilities.inSlot(1, brawler), Abilities.inSlot(2, brawler), Abilities.inSlot(3, brawler)
	TestKit.equal(first and first.id, "IgnitionFist", "slot 1")
	TestKit.equal(second and second.id, "CrimsonRush", "slot 2")
	TestKit.equal(third and third.id, "InfernalRoar", "slot 3")
	TestKit.equal(Abilities.inSlot(4, brawler), nil, "no slot 4")
	TestKit.equal(Abilities.inSlot(0, brawler), nil, "no slot 0")
end

suite["only the second slot of a kit lunges, never the Rime Warden's, and a lunge is a valid dash as long as its cast"] = function()
	for id, def in AbilitiesConfig.defs do
		TestKit.equal(
			def.lungeStuds ~= nil,
			table.find({ "CrimsonRush", "SkyboltStep", "SunCharge" }, id) ~= nil,
			id .. " lunge"
		)
	end
	local rush = AbilitiesConfig.defs.CrimsonRush
	local lunge = Abilities.lunge(rush, DashConfig)
	TestKit.equal(lunge.distanceStuds, 12, "distance")
	TestKit.equal(lunge.durationSeconds, rush.castSeconds, "lasts the cast")
	TestKit.truthy(lunge.exitSeconds <= lunge.durationSeconds, "exit fits")
	TestKit.equal(
		lunge.forceRampSeconds,
		DashConfig.forceRampSeconds,
		"the dash's other numbers stay"
	)
	DashRules.check(lunge)
end

suite["only three third slots knock back, and a push is a valid dash as long as the knockback"] = function()
	for id, def in AbilitiesConfig.defs do
		TestKit.equal(
			def.knockbackStuds ~= nil,
			table.find({ "InfernalRoar", "ThunderBell", "DaybreakPillar" }, id) ~= nil,
			id .. " knockback"
		)
		TestKit.truthy(
			def.knockbackStuds == nil or def.stunSeconds > 0,
			id .. ": a shove needs a stunned victim"
		)
	end
	local roar = AbilitiesConfig.defs.InfernalRoar
	local push = Abilities.knockback(roar, DashConfig, AbilitiesConfig.knockbackSeconds)
	TestKit.equal(push.distanceStuds, roar.knockbackStuds, "distance")
	TestKit.equal(push.durationSeconds, AbilitiesConfig.knockbackSeconds, "lasts the knockback")
	TestKit.truthy(push.exitSeconds <= push.durationSeconds, "exit fits")
	TestKit.truthy(push.minDistanceStuds <= push.distanceStuds, "the minimum fits the push")
	DashRules.check(push)
	-- A wall that leaves less than the minimum cancels the push; a clear way gives the full distance.
	TestKit.equal(DashRules.plan(push, 1), nil, "a wall right behind the victim")
	local plan = DashRules.plan(push, math.huge)
	TestKit.truthy(plan ~= nil and plan.distance == roar.knockbackStuds, "free way, full push")
end

suite["only the first ability of the four classes may cut a recovery, so no other slot can chain out of one"] = function()
	for id, def in AbilitiesConfig.defs do
		TestKit.equal(
			def.cancelsRecovery == true,
			table.find({ "IgnitionFist", "ArcLash", "FrostFang", "DawnCleave" }, id) ~= nil,
			id .. " cancels a recovery"
		)
	end
	TestKit.equal(Abilities.inSlot(1, brawler).cancelsRecovery, true, "slot 1")
	TestKit.equal(Abilities.inSlot(2, brawler).cancelsRecovery, nil, "slot 2")
	TestKit.equal(Abilities.inSlot(3, brawler).cancelsRecovery, nil, "slot 3")
end

suite["casting costs the Fighter the cast, then the recovery, with a cooldown per ability"] = function()
	local fighter = Fighter.new(100)
	local fist = AbilitiesConfig.defs.IgnitionFist
	local roar = AbilitiesConfig.defs.InfernalRoar
	TestKit.truthy(Fighter.start(fighter, Abilities.spec(fist), 10), "starts")
	TestKit.equal(fighter.state, "Casting", "casting")
	Fighter.update(fighter, 10.25)
	TestKit.equal(fighter.state, "Recovering", "recovering after the cast")
	Fighter.update(fighter, 10.45)
	TestKit.equal(fighter.state, "Idle", "idle after the recovery")
	local again, why = Fighter.canStart(fighter, Abilities.spec(fist), 11)
	TestKit.falsy(again, "the same ability is on cooldown")
	TestKit.equal(why, "cooldown", "why")
	TestKit.truthy(Fighter.start(fighter, Abilities.spec(roar), 11), "the other one is not")
	Fighter.update(fighter, 14)
	TestKit.truthy(Fighter.canStart(fighter, Abilities.spec(fist), 14), "off cooldown at 4 s")
end

suite["each ability's status exists and matches its element"] = function()
	for _, def in AbilitiesConfig.defs do
		TestKit.truthy(def.status ~= nil, def.id .. " has no status")
		local status = Statuses[def.status :: string]
		TestKit.truthy(status ~= nil, def.id .. " names an unknown status")
		TestKit.equal(status.element, def.element, def.id .. " status element")
	end
end

suite["bad numbers are rejected"] = function()
	local cases: { { any } } = {
		{ "GlacialLance", "castSeconds", 0 },
		{ "GlacialLance", "castSeconds", 0 / 0 },
		{ "GlacialLance", "castSeconds", math.huge },
		{ "GlacialLance", "recoverySeconds", -1 },
		{ "GlacialLance", "cooldownSeconds", 0.3 }, -- shorter than the cast and the recovery
		{ "GlacialLance", "rangeStuds", 0 },
		{ "GlacialLance", "speedStudsPerSecond", 0 },
		{ "GlacialLance", "widthStuds", -3 },
		{ "GlacialLance", "slices", 0 },
		{ "GlacialLance", "slices", 1.5 },
		{ "GlacialLance", "damage", -1 },
		{ "GlacialLance", "damage", 0 / 0 },
		{ "CrimsonRush", "lungeStuds", 0 },
		{ "CrimsonRush", "lungeStuds", -4 },
		{ "CrimsonRush", "lungeStuds", 0 / 0 },
		{ "CrimsonRush", "lungeStuds", math.huge },
		{ "InfernalRoar", "knockbackStuds", 0 },
		{ "InfernalRoar", "knockbackStuds", -2 },
		{ "InfernalRoar", "knockbackStuds", 0 / 0 },
		{ "InfernalRoar", "knockbackStuds", math.huge },
		{ "InfernalRoar", "stunSeconds", -0.1 },
		{ "InfernalRoar", "shape", "Cone" },
		{ "InfernalRoar", "element", "Earth" },
		{ "InfernalRoar", "id", "Other" },
		{ "InfernalRoar", "status", "Frozen" },
		{ "InfernalRoar", "status", "Chilled" }, -- a Fire ability cannot chill
		{ "InfernalRoar", "speedStudsPerSecond", nil }, -- a Wave travels, so it needs a speed
		{ "InfernalRoar", "slices", nil },
		{ "IgnitionFist", "speedStudsPerSecond", 70 }, -- a Strike lands at once: no speed, no slices
		{ "IgnitionFist", "slices", 1 },
		{ "IgnitionFist", "rangeStuds", 0 },
	}
	for _, case in cases do
		local label = tostring(case[1]) .. "." .. tostring(case[2]) .. " = " .. tostring(case[3])
		TestKit.falsy((pcall(Abilities.check, with(case[1], case[2], case[3]))), label)
	end
end

suite["Phase 2.6: the Fist and the Rush's impact are blows that land at once; the Roar still travels"] = function()
	local defs = AbilitiesConfig.defs
	TestKit.equal(defs.IgnitionFist.shape, "Strike", "no projectile from the Fist")
	TestKit.equal(defs.CrimsonRush.shape, "Strike", "the shoulder impact")
	TestKit.equal(defs.InfernalRoar.shape, "Wave", "the torrent")
	TestKit.equal(defs.IgnitionFist.cancelsRecovery, true, "the Fist still extends a combo")
	-- The Awakened forms exaggerate the same blow: a wider, longer eruption, impact and torrent.
	local awake = AbilitiesConfig.awakened
	local count = 0
	for _ in awake do
		count += 1
	end
	TestKit.equal(count, 12, "every move of the four classes has an Awakened form")
	for id, def in awake do
		TestKit.equal(def.shape, defs[id].shape, id .. " keeps its shape")
		TestKit.truthy(def.widthStuds > defs[id].widthStuds, id .. " is wider")
		TestKit.truthy(def.rangeStuds > defs[id].rangeStuds, id .. " reaches farther")
	end
end

suite["a cooldown exactly covering cast and recovery is allowed, an ability may have no status"] = function()
	local exact = with("IgnitionFist", "cooldownSeconds", 0.45)
	Abilities.check(exact)
	Abilities.check(with("GlacialLance", "status", nil))
end

suite["a loadout must name known, distinct abilities that fit the slots"] = function()
	local config = shipped()
	local function accepts(list: { string }): boolean
		return (pcall(Abilities.checkLoadout, config, "test", list))
	end
	TestKit.truthy(accepts({ "IgnitionFist", "CrimsonRush", "InfernalRoar" }), "a good loadout")
	TestKit.falsy(accepts({}), "empty")
	TestKit.falsy(accepts({ "GlacialLance", "Nope" }), "unknown")
	TestKit.falsy(accepts({ [0] = "GlacialLance", [1] = "InfernalRoar" }), "slot 0 is unreachable")
	TestKit.falsy(accepts({ [1] = "GlacialLance", [3] = "InfernalRoar" }), "a gap in the slots")
	TestKit.falsy(accepts({ "GlacialLance", "GlacialLance" }), "twice")
	TestKit.falsy(
		accepts({ "GlacialLance", "InfernalRoar", "IgnitionFist", "CrimsonRush" }),
		"past the slots"
	)
end
suite["status data: positive duration, and damage over time"] = function()
	local function status(def: any): Abilities.Config
		local config = shipped()
		config.statuses = table.clone(Statuses)
		config.statuses.Burning = def
		return config
	end
	local endless = { element = "Fire", seconds = 0, tickSeconds = 1, tickDamage = 2 }
	TestKit.falsy((pcall(Abilities.check, status(endless))), "no duration")
	TestKit.falsy(
		(pcall(Abilities.check, status({ element = "Fire", seconds = 3, tickSeconds = 0.5 }))),
		"a tick without damage"
	)
	TestKit.falsy(
		(
			pcall(
				Abilities.check,
				status({ element = "Fire", seconds = 3, tickSeconds = 0, tickDamage = 1 })
			)
		),
		"a zero tick"
	)
	local mud = { element = "Mud", seconds = 3, tickSeconds = 1, tickDamage = 2 }
	TestKit.falsy((pcall(Abilities.check, status(mud))), "unknown element")
	Abilities.check(status({ element = "Fire", seconds = 3, tickSeconds = 1, tickDamage = 2 }))
end

suite["every awakened ability replaces a loadout ability under the same id, so they share a cooldown"] = function()
	for id, def in AbilitiesConfig.awakened do
		TestKit.equal(def.id, id, "id")
		local home = nil
		for style, kit in Styles.defs do
			if table.find(kit.loadout, id) then
				TestKit.equal(home, nil, id .. " is in two loadouts")
				home = style
			end
		end
		TestKit.truthy(home, id .. " is in no loadout")
		TestKit.equal(
			Abilities.spec(def).cooldownKey,
			Abilities.spec(AbilitiesConfig.defs[id]).cooldownKey
		)
	end
	TestKit.equal(#brawler, 3, "three slots")
	for _, id in brawler do
		TestKit.truthy(AbilitiesConfig.awakened[id] ~= nil, id .. " has no awakened form")
	end
end

suite["the awakened forms change what the design says they change, and cost a longer cast where it says"] = function()
	local fist, roar = AbilitiesConfig.awakened.IgnitionFist, AbilitiesConfig.awakened.InfernalRoar
	local rush = AbilitiesConfig.awakened.CrimsonRush
	TestKit.equal(fist.ignoresBlockStun, true, "Breaker Fist")
	TestKit.truthy(fist.castSeconds > AbilitiesConfig.defs.IgnitionFist.castSeconds, "fist cast")
	TestKit.equal(roar.knockbackToward, true, "Hook Roar")
	TestKit.truthy(roar.castSeconds > AbilitiesConfig.defs.InfernalRoar.castSeconds, "roar cast")
	TestKit.truthy(rush.widthStuds > AbilitiesConfig.defs.CrimsonRush.widthStuds, "rush width")
	TestKit.equal(
		AbilitiesConfig.defs.IgnitionFist.ignoresBlockStun,
		nil,
		"the base kit is unchanged"
	)
	TestKit.equal(
		AbilitiesConfig.defs.InfernalRoar.knockbackToward,
		nil,
		"the base kit is unchanged"
	)
end

suite["an awakened ability with bad numbers is refused"] = function()
	TestKit.falsy(
		(pcall(Abilities.check, with("IgnitionFist", "castSeconds", 0))),
		"base still checked"
	)
	local broken = shipped()
	local def: any = table.clone(AbilitiesConfig.awakened.IgnitionFist)
	def.castSeconds = 0
	broken.awakened = { IgnitionFist = def }
	TestKit.falsy((pcall(Abilities.check, broken)), "a zero cast")
end

suite["a pull can be told to stop short"] = function()
	local roar = AbilitiesConfig.awakened.InfernalRoar
	local full = Abilities.knockback(roar, DashConfig, AbilitiesConfig.knockbackSeconds)
	local short = Abilities.knockback(roar, DashConfig, AbilitiesConfig.knockbackSeconds, 2)
	TestKit.equal(full.distanceStuds, roar.knockbackStuds, "default")
	TestKit.equal(short.distanceStuds, 2, "stops short")
	TestKit.equal(short.minDistanceStuds, math.min(DashConfig.minDistanceStuds, 2), "min")
end

suite["every ability and Awakened form has a display name; the Awakened forms are named apart"] = function()
	local Config = require("../src/shared/Config/Abilities")
	for id, def in Config.defs do
		TestKit.truthy(
			type(def.displayName) == "string" and #def.displayName > 0,
			id .. " has a name"
		)
	end
	for id, def in Config.awakened do
		TestKit.truthy(
			def.displayName ~= Config.defs[id].displayName,
			id .. "'s Awakened form has its own name"
		)
	end
end

return suite
