--!strict
local ReactionRules = require("../src/shared/ReactionRules")
local Status = require("../src/shared/Status")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local DEFINITIONS: { [string]: ReactionRules.StatusDef } = {
	Burning = { element = "Fire", seconds = 3 },
	Soaked = { element = "Water", seconds = 4 },
}

suite["a hit on a clean victim applies its own status"] = function()
	local s = Status.new()
	local o = ReactionRules.applyHit(s, DEFINITIONS, "Fire", "Burning", true, 10)
	TestKit.equal(o.reaction, nil, "no reaction")
	TestKit.equal(o.applied, "Burning", "applied")
	TestKit.equal(Status.nextEndAt(s), 13, "for its duration")
end

suite["Fire on a Soaked victim reacts, uses Soaked up and applies nothing"] = function()
	local s = Status.new()
	Status.apply(s, "Soaked", 10, 4)
	local o = ReactionRules.applyHit(s, DEFINITIONS, "Fire", "Burning", true, 11)
	TestKit.equal(o.reaction and o.reaction.id, "Steam", "Steam")
	TestKit.equal(o.consumed, "Soaked", "consumed")
	TestKit.equal(o.applied, nil, "Burning was not applied")
	TestKit.falsy(Status.isActive(s, "Soaked", 11), "Soaked is gone")
	TestKit.falsy(Status.isActive(s, "Burning", 11), "and Burning never started")
end

suite["Water on a Burning victim reacts the same way"] = function()
	local s = Status.new()
	Status.apply(s, "Burning", 10, 3)
	local o = ReactionRules.applyHit(s, DEFINITIONS, "Water", "Soaked", true, 11)
	TestKit.equal(o.consumed, "Burning", "consumed")
	TestKit.equal(o.applied, nil, "Soaked was not applied")
	TestKit.falsy(Status.isActive(s, "Soaked", 11), "so Soaked never erased Burning first")
end

suite["a lethal hit still reacts, and applies no status"] = function()
	local s = Status.new()
	Status.apply(s, "Soaked", 10, 4)
	local o = ReactionRules.applyHit(s, DEFINITIONS, "Fire", "Burning", false, 11)
	TestKit.equal(o.reaction and o.reaction.id, "Steam", "Steam where the fighter fell")
	local s2 = Status.new()
	local o2 = ReactionRules.applyHit(s2, DEFINITIONS, "Fire", "Burning", false, 11)
	TestKit.equal(o2.applied, nil, "a dead victim gets no status")
	TestKit.equal(Status.nextEndAt(s2), nil, "nothing recorded")
end

suite["the same element again refreshes and never reacts"] = function()
	local s = Status.new()
	Status.apply(s, "Burning", 10, 3)
	local o = ReactionRules.applyHit(s, DEFINITIONS, "Fire", "Burning", true, 12)
	TestKit.equal(o.reaction, nil, "no reaction")
	TestKit.equal(o.applied, "Burning", "refreshed")
	TestKit.equal(Status.nextEndAt(s), 15, "to the full duration")
end

suite["an expired status does not react"] = function()
	local s = Status.new()
	Status.apply(s, "Soaked", 10, 4)
	local o = ReactionRules.applyHit(s, DEFINITIONS, "Fire", "Burning", true, 14)
	TestKit.equal(o.reaction, nil, "ended at 14")
	TestKit.equal(o.applied, "Burning", "an ordinary hit")
end

suite["a hit with no status still reacts and applies nothing"] = function()
	local s = Status.new()
	Status.apply(s, "Soaked", 10, 4)
	local o = ReactionRules.applyHit(s, DEFINITIONS, "Fire", nil, true, 11)
	TestKit.equal(o.consumed, "Soaked", "still consumes")
	local o2 = ReactionRules.applyHit(Status.new(), DEFINITIONS, "Fire", nil, true, 11)
	TestKit.equal(o2.applied, nil, "nothing to apply")
end

suite["an unknown status is a programmer error, an unknown victim status is ignored"] = function()
	TestKit.falsy(
		(pcall(ReactionRules.applyHit, Status.new(), DEFINITIONS, "Fire", "Frozen", true, 0)),
		"unknown own status"
	)
	local s = Status.new()
	Status.apply(s, "Frozen", 0, 5)
	local o = ReactionRules.applyHit(s, DEFINITIONS, "Fire", "Burning", true, 1)
	TestKit.equal(o.applied, "Burning", "a status with no definition cannot react")
end

return suite
