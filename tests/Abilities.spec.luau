--!strict
local Abilities = require("../src/shared/Abilities")
local AbilitiesConfig = require("../src/shared/Config/Abilities")
local Contract = require("../src/shared/Net/Contract")
local Fighter = require("../src/shared/Fighter")
local ReactionRules = require("../src/shared/ReactionRules")
local Statuses = require("../src/shared/Config/Statuses")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function shipped(): Abilities.Config
	return {
		defs = table.clone(AbilitiesConfig.defs),
		loadout = table.clone(AbilitiesConfig.loadout),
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
	TestKit.truthy(#AbilitiesConfig.loadout <= Contract.MAX_SLOT, "more abilities than slots")
end

suite["slot 1 is Fire's Ember Burst and slot 2 Water's Tidal Pulse"] = function()
	local first, second = Abilities.inSlot(1), Abilities.inSlot(2)
	TestKit.equal(first and first.id, "EmberBurst", "slot 1")
	TestKit.equal(first and first.element, "Fire", "slot 1 element")
	TestKit.equal(second and second.id, "TidalPulse", "slot 2")
	TestKit.equal(Abilities.inSlot(3), nil, "no slot 3")
	TestKit.equal(Abilities.inSlot(0), nil, "no slot 0")
end

suite["casting costs the Fighter the cast, then the recovery, with a cooldown per ability"] = function()
	local fighter = Fighter.new(100)
	local ember = AbilitiesConfig.defs.EmberBurst
	local tidal = AbilitiesConfig.defs.TidalPulse
	TestKit.truthy(Fighter.start(fighter, Abilities.spec(ember), 10), "starts")
	TestKit.equal(fighter.state, "Casting", "casting")
	Fighter.update(fighter, 10.25)
	TestKit.equal(fighter.state, "Recovering", "recovering after the cast")
	Fighter.update(fighter, 10.45)
	TestKit.equal(fighter.state, "Idle", "idle after the recovery")
	local again, why = Fighter.canStart(fighter, Abilities.spec(ember), 11)
	TestKit.falsy(again, "the same ability is on cooldown")
	TestKit.equal(why, "cooldown", "why")
	TestKit.truthy(Fighter.start(fighter, Abilities.spec(tidal), 11), "the other one is not")
	Fighter.update(fighter, 16)
	TestKit.truthy(Fighter.canStart(fighter, Abilities.spec(ember), 16), "off cooldown at 6 s")
end

suite["each ability's status exists and matches its element, so it can react"] = function()
	for _, def in AbilitiesConfig.defs do
		TestKit.truthy(def.status ~= nil, def.id .. " has no status")
		local status = Statuses[def.status :: string]
		TestKit.truthy(status ~= nil, def.id .. " names an unknown status")
		TestKit.equal(status.element, def.element, def.id .. " status element")
	end
	-- The pair must actually react, or Steam could never happen.
	TestKit.truthy(ReactionRules.find("Fire", "Water") ~= nil, "Fire and Water make Steam")
end

suite["bad numbers are rejected"] = function()
	local cases: { { any } } = {
		{ "EmberBurst", "castSeconds", 0 },
		{ "EmberBurst", "castSeconds", 0 / 0 },
		{ "EmberBurst", "castSeconds", math.huge },
		{ "EmberBurst", "recoverySeconds", -1 },
		{ "EmberBurst", "cooldownSeconds", 0.4 }, -- shorter than cast 0.25 + recovery 0.2
		{ "EmberBurst", "rangeStuds", 0 },
		{ "EmberBurst", "speedStudsPerSecond", 0 },
		{ "EmberBurst", "widthStuds", -3 },
		{ "EmberBurst", "slices", 0 },
		{ "EmberBurst", "slices", 1.5 },
		{ "EmberBurst", "damage", -1 },
		{ "EmberBurst", "damage", 0 / 0 },
		{ "TidalPulse", "stunSeconds", -0.1 },
		{ "TidalPulse", "shape", "Cone" },
		{ "TidalPulse", "element", "Earth" },
		{ "TidalPulse", "id", "Other" },
		{ "TidalPulse", "status", "Frozen" },
		{ "TidalPulse", "status", "Burning" }, -- a Water ability cannot cause Burning
	}
	for _, case in cases do
		local label = tostring(case[1]) .. "." .. tostring(case[2]) .. " = " .. tostring(case[3])
		TestKit.falsy((pcall(Abilities.check, with(case[1], case[2], case[3]))), label)
	end
end

suite["a cooldown exactly covering cast and recovery is allowed, an ability may have no status"] = function()
	local exact = with("EmberBurst", "cooldownSeconds", 0.45)
	Abilities.check(exact)
	Abilities.check(with("EmberBurst", "status", nil))
end

suite["the loadout must name known, distinct abilities that fit the slots"] = function()
	local function loadout(list: { string }): Abilities.Config
		local config = shipped()
		config.loadout = list
		return config
	end
	TestKit.falsy((pcall(Abilities.check, loadout({}))), "empty")
	TestKit.falsy((pcall(Abilities.check, loadout({ "EmberBurst", "Nope" }))), "unknown")
	TestKit.falsy(
		(pcall(Abilities.check, loadout({ [0] = "EmberBurst", [1] = "TidalPulse" }))),
		"slot 0 is unreachable"
	)
	TestKit.falsy(
		(pcall(Abilities.check, loadout({ [1] = "EmberBurst", [3] = "TidalPulse" }))),
		"a gap in the slots"
	)
	TestKit.falsy((pcall(Abilities.check, loadout({ "EmberBurst", "EmberBurst" }))), "twice")
	TestKit.falsy(
		(pcall(Abilities.check, loadout({ "EmberBurst", "TidalPulse", "EmberBurst" }))),
		"past the slots"
	)
end

suite["status data: positive duration, damage over time as a pair"] = function()
	local function status(def: any): Abilities.Config
		local config = shipped()
		config.statuses = table.clone(Statuses)
		config.statuses.Burning = def
		return config
	end
	TestKit.falsy(
		(pcall(Abilities.check, status({ element = "Fire", seconds = 0 }))),
		"no duration"
	)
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
	TestKit.falsy(
		(pcall(Abilities.check, status({ element = "Mud", seconds = 3 }))),
		"unknown element"
	)
	Abilities.check(status({ element = "Fire", seconds = 3 }))
end

return suite
