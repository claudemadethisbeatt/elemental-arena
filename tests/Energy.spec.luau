--!strict
local Energy = require("../src/shared/Energy")
local EnergyConfig = require("../src/shared/Config/Energy")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local C = EnergyConfig

local function near(actual: number, expected: number, label: string)
	TestKit.truthy(
		math.abs(actual - expected) < 1e-9,
		label .. ": got " .. actual .. ", expected " .. expected
	)
end

local function at(value: number, now: number): Energy.Energy
	local energy = Energy.new(C, now)
	energy.value = value
	return energy
end

suite["the shipped config is valid and a new life starts at the spawn value"] = function()
	Energy.check(C)
	TestKit.equal(Energy.new(C, 0).value, C.spawn, "spawn")
	TestKit.equal(C.spawn, 100, "spawn 100")
end

suite["passive regeneration over time, capped at the maximum"] = function()
	local energy = at(50, 0)
	near(Energy.get(energy, C, 5), 50 + 5 * C.passivePerSecond, "five seconds")
	near(Energy.get(energy, C, 1000), C.max, "capped")
end

suite["time running backwards or asked twice changes nothing"] = function()
	local energy = at(50, 10)
	near(Energy.get(energy, C, 12), 54, "two seconds")
	near(Energy.get(energy, C, 11), 54, "an earlier time is the latest already seen")
	near(Energy.get(energy, C, 12), 54, "asking again at the same time gains nothing")
end

suite["charging gives nothing during the startup, then the charging rate, and no passive on top"] = function()
	local energy = at(20, 0)
	TestKit.truthy(Energy.startCharging(energy, C, 0), "starts")
	near(
		Energy.get(energy, C, C.chargeStartupSeconds),
		20,
		"nothing during the startup, not even passive"
	)
	near(
		Energy.get(energy, C, C.chargeStartupSeconds + 2),
		20 + 2 * C.chargePerSecond,
		"the rate only"
	)
	TestKit.truthy(Energy.stopCharging(energy, C, C.chargeStartupSeconds + 2), "stops")
	near(
		Energy.get(energy, C, C.chargeStartupSeconds + 3),
		20 + 2 * C.chargePerSecond + C.passivePerSecond,
		"passive again after the charge"
	)
end

suite["a charge released inside its startup gains nothing"] = function()
	local energy = at(20, 0)
	Energy.startCharging(energy, C, 0)
	Energy.stopCharging(energy, C, C.chargeStartupSeconds / 2)
	near(energy.value, 20, "nothing")
end

suite["a second charge, a charge at full, and a stop without a charge are refused"] = function()
	local energy = at(20, 0)
	TestKit.truthy(Energy.startCharging(energy, C, 0), "first")
	TestKit.falsy(Energy.startCharging(energy, C, 0.1), "a duplicate request")
	TestKit.truthy(Energy.stopCharging(energy, C, 0.2), "stop")
	TestKit.falsy(Energy.stopCharging(energy, C, 0.3), "a duplicate release")
	TestKit.falsy(Energy.startCharging(at(C.max, 0), C, 0), "already full")
end

suite["fullAt says when a charge fills the bar, and the value is exactly full then"] = function()
	local energy = at(40, 0)
	TestKit.equal(Energy.fullAt(energy, C), nil, "not charging")
	Energy.startCharging(energy, C, 0)
	local full = Energy.fullAt(energy, C) :: number
	near(full, C.chargeStartupSeconds + 60 / C.chargePerSecond, "startup plus 60 at the rate")
	near(Energy.get(energy, C, full), C.max, "full then")
	near(Energy.get(energy, C, full + 5), C.max, "and never past it")
end

suite["spending: enough is taken, too little takes nothing"] = function()
	local energy = at(30, 0)
	TestKit.truthy(Energy.spend(energy, C, Energy.costOf(C, "InfernalRoar"), 0), "30 for the Roar")
	near(energy.value, 0, "empty")
	TestKit.falsy(Energy.spend(energy, C, Energy.costOf(C, "IgnitionFist"), 0), "15 is too much")
	near(energy.value, 0, "a refused spend takes nothing")
	near(Energy.get(energy, C, 7.5), 15, "regenerates to 15 in 7.5 s")
	TestKit.truthy(Energy.spend(energy, C, 15, 7.5), "exactly enough is enough")
	TestKit.falsy((pcall(Energy.spend, energy, C, -1, 8)), "a negative cost is a programmer error")
	TestKit.falsy((pcall(Energy.spend, energy, C, 0 / 0, 8)), "and so is NaN")
end

suite["costs by ability: the Brawler's three, Awakened forms by their base id, others free"] = function()
	TestKit.equal(Energy.costOf(C, "IgnitionFist"), 15, "Fist")
	TestKit.equal(Energy.costOf(C, "CrimsonRush"), 20, "Rush")
	TestKit.equal(Energy.costOf(C, "InfernalRoar"), 30, "Roar")
	TestKit.equal(Energy.costOf(C, "Nothing"), 0, "unlisted is free")
	local Abilities = require("../src/shared/Config/Abilities")
	for id, def in Abilities.awakened do
		TestKit.equal(
			def.id,
			id,
			"an Awakened form keeps its base id, so it keeps its cost: " .. id
		)
	end
end

suite["melee rewards by stage: 2, 2, 2, then the finisher's 4, clamped, capped at the maximum"] = function()
	local energy = at(10, 0)
	Energy.reward(energy, C, 1, false, 0)
	Energy.reward(energy, C, 2, false, 0)
	Energy.reward(energy, C, 3, false, 0)
	Energy.reward(energy, C, 4, true, 0)
	near(energy.value, 20, "10 + 2 + 2 + 2 + 4")
	Energy.reward(energy, C, 99, true, 0)
	near(energy.value, 24, "a final stage past the table is the finisher's")
	Energy.reward(energy, C, 9, false, 0)
	near(energy.value, 26, "a stage past the table that is not the last is the last ordinary one")
	Energy.reward(energy, C, 0 / 0, false, 0)
	near(energy.value, 28, "a broken stage is stage 1")
	local full = at(C.max - 1, 0)
	Energy.reward(full, C, 4, true, 0)
	near(full.value, C.max, "capped")
end
suite["a combo of three ends on the finisher's reward, as one of four does"] = function()
	local three, four = at(0, 0), at(0, 0)
	for stage = 1, 3 do
		Energy.reward(three, C, stage, stage == 3, 0)
	end
	for stage = 1, 4 do
		Energy.reward(four, C, stage, stage == 4, 0)
	end
	near(three.value, 2 + 2 + 4, "the Vanguard's three strokes")
	near(four.value, 2 + 2 + 2 + 4, "the Brawler's four")
end
suite["every ability that costs energy is an ability, so a typo is not a free cast"] = function()
	local Abilities = require("../src/shared/Config/Abilities")
	for id in C.costs do
		TestKit.truthy(Abilities.defs[id] ~= nil, "no ability " .. id)
	end
end

suite["a bad config is a programmer error"] = function()
	local function bad(changes: { [string]: any }): boolean
		local copy = table.clone(C) :: any
		for key, value in changes do
			copy[key] = value
		end
		return not pcall(Energy.check, copy)
	end
	TestKit.truthy(bad({ max = 0 }), "max 0")
	TestKit.truthy(bad({ spawn = 101 }), "spawn above max")
	TestKit.truthy(bad({ chargePerSecond = 0 }), "no charging rate")
	TestKit.truthy(bad({ homeChargeFactor = 0.9 }), "slower at home")
	TestKit.truthy(bad({ chargeMaxSeconds = 1 }), "a charge that ends before it can fill the bar")
	TestKit.truthy(bad({ costs = { Roar = 200 } }), "a cost above max")
	TestKit.truthy(bad({ meleeRewards = {} }), "no rewards")
end

suite["a client's prediction from the published value adds the regeneration the server does not publish"] = function()
	local function predict(value: any, gainAt: number?, now: number, factor: any): number
		local reading =
			{ value = value, at = 100, gainAt = gainAt, factor = factor, gathered = nil :: any }
		return Energy.predict(C, reading, now)
	end
	near(predict(50, nil, 105), 60, "passive: 50 at 100, 5 s later")
	near(predict(50, 100.35, 100.2), 50, "charging, inside the startup")
	near(predict(50, 100.35, 101.35), 65, "charging, a second after the startup")
	near(predict(50, 100.35, 101.35, 1.5), 72.5, "and half as fast again")
	near(predict(50, nil, 105, 1.5), 60, "which is nothing to who does not charge")
	near(predict(50, 100.35, 101.35, 0 / 0), 65, "a pace that is none")
	near(predict(90, nil, 1000), C.max, "capped")
	near(predict(50, nil, 90), 50, "a clock behind the write gains nothing")
	TestKit.equal(predict(nil, nil, 105), 0, "nothing published shows 0")
	TestKit.equal(predict(0 / 0, nil, 105), 0, "NaN shows 0")
	TestKit.equal(predict("50", nil, 105), 0, "a string shows 0")
end

suite["a charge stopped at a moment earlier than the last update ends exactly then, the rest is passive"] = function()
	local energy = at(20, 0)
	Energy.startCharging(energy, C, 0)
	near(Energy.get(energy, C, C.chargeStartupSeconds + 2), 50, "two seconds of charging read")
	-- The hit that ended it was at startup + 1, processed after the read above.
	TestKit.truthy(Energy.stopCharging(energy, C, C.chargeStartupSeconds + 1), "stops")
	near(
		energy.value,
		20 + C.chargePerSecond + C.passivePerSecond,
		"one second charged, then one passive"
	)
	near(Energy.get(energy, C, C.chargeStartupSeconds + 3), 39, "and passive from there")
	local early = at(20, 0)
	Energy.startCharging(early, C, 5)
	Energy.stopCharging(early, C, 4)
	near(
		early.value,
		20 + 5 * C.passivePerSecond,
		"a stop before the start is the start: nothing charged"
	)
end

suite["two blows of one late frame processed latest first: the charge ends at the earlier one"] = function()
	local energy = at(20, 0)
	Energy.startCharging(energy, C, 0)
	local first, second = C.chargeStartupSeconds + 1.2, C.chargeStartupSeconds + 1
	TestKit.truthy(
		Energy.stopCharging(energy, C, first),
		"the later blow, processed first, stops it"
	)
	TestKit.falsy(Energy.stopCharging(energy, C, second), "the earlier one is not a second stop")
	near(
		energy.value,
		20 + C.chargePerSecond + 0.2 * C.passivePerSecond,
		"one second charged, then passive to the later blow"
	)
	TestKit.falsy(Energy.stopCharging(energy, C, first + 1), "a later call corrects nothing")
	near(energy.value, 20 + C.chargePerSecond + 1.2 * C.passivePerSecond, "it only regenerates")
	Energy.reward(energy, C, 1, false, first + 1)
	local value = energy.value
	Energy.stopCharging(energy, C, second)
	near(energy.value, value, "after any other change, an old blow changes nothing")
end

return suite
