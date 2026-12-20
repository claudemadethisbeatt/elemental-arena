--!strict
local Animations = require("../src/shared/Config/Animations")
local Locomotion = require("../src/shared/Locomotion")
local Style = require("../src/shared/Config/Style")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local config = Style.profile.locomotion

local function key(
	speed: number,
	air: Locomotion.Air?,
	awakened: boolean?,
	combat: boolean?
): string
	return Locomotion.key(config, {
		speed = speed,
		air = air or "Ground",
		awakened = awakened or false,
		combat = combat or false,
	})
end

suite["standing, walking and running follow the speed thresholds"] = function()
	TestKit.equal(key(0), "Idle", "still")
	TestKit.equal(key(config.moveAbove - 0.01), "Idle", "just below moving")
	TestKit.equal(key(config.moveAbove), "Walk", "just moving")
	TestKit.equal(key(config.runAbove - 0.01), "Walk", "just below running")
	TestKit.equal(key(config.runAbove), "Run", "running")
	TestKit.equal(key(16), "Run", "the normal WalkSpeed runs")
end

suite["the air beats the ground, and combat only changes standing still"] = function()
	TestKit.equal(key(16, "Jumping"), "Jump", "a jump")
	TestKit.equal(key(0, "Falling", true, true), "Fall", "a fall, however Awakened")
	TestKit.equal(key(0, "Ground", false, true), "CombatIdle", "combat stance")
	TestKit.equal(key(16, "Ground", false, true), "Run", "running is the same in combat")
end

suite["an Awakened body plays the Awakened stances"] = function()
	TestKit.equal(key(0, "Ground", true), "AwakenedIdle", "idle")
	TestKit.equal(
		key(0, "Ground", true, true),
		"AwakenedIdle",
		"Awakened already stands aggressive"
	)
	TestKit.equal(key(5, "Ground", true), "AwakenedWalk", "walk")
	TestKit.equal(key(16, "Ground", true), "AwakenedRun", "run")
end

suite["a bad speed counts as standing still"] = function()
	TestKit.equal(key(0 / 0), "Idle", "NaN")
	TestKit.equal(key(math.huge), "Idle", "infinity")
	TestKit.equal(key(-5), "Idle", "negative")
end

suite["walk and run follow the body inside the rate limits, the rest play as authored"] = function()
	TestKit.equal(Locomotion.rate(config, "Run", config.runReference), 1, "reference speed")
	TestKit.equal(Locomotion.rate(config, "Walk", config.walkReference), 1, "reference speed")
	TestKit.equal(
		Locomotion.rate(config, "AwakenedRun", config.runReference * 10),
		config.rateMax,
		"capped"
	)
	TestKit.equal(Locomotion.rate(config, "Walk", 0.6), config.rateMin, "floored")
	TestKit.equal(Locomotion.rate(config, "Idle", 12), 1, "idle")
	TestKit.equal(Locomotion.rate(config, "Run", 0 / 0), 1, "NaN")
end

suite["dash keys follow the stronger axis, ties go to forward and back"] = function()
	TestKit.equal(Locomotion.dashKey(1, 0), "DashForward", "forward")
	TestKit.equal(Locomotion.dashKey(-1, 0), "DashBack", "back")
	TestKit.equal(Locomotion.dashKey(0.1, 0.9), "DashRight", "right")
	TestKit.equal(Locomotion.dashKey(-0.1, -0.9), "DashLeft", "left")
	TestKit.equal(Locomotion.dashKey(0.7, 0.7), "DashForward", "a diagonal tie")
	TestKit.equal(Locomotion.dashKey(0, 0), "Dash", "no direction")
	TestKit.equal(Locomotion.dashKey(0 / 0, 1), "Dash", "NaN")
	TestKit.equal(Locomotion.dashKey(math.huge, 1), "Dash", "infinity")
end

suite["a fall lands only when it was long enough"] = function()
	TestKit.falsy(Locomotion.lands(config, config.landAfterFallSeconds - 0.01), "a hop")
	TestKit.truthy(Locomotion.lands(config, config.landAfterFallSeconds), "a fall")
end

suite["the custom set replaces Roblox's only when it is whole"] = function()
	local ids = { Idle = true, Walk = true, Run = true, Jump = true, Fall = true }
	TestKit.truthy(
		Locomotion.complete(function(k)
			return ids[k] == true
		end),
		"all five"
	)
	for missing in ids do
		TestKit.falsy(
			Locomotion.complete(function(k)
				return ids[k] == true and k ~= missing
			end),
			"without " .. missing
		)
	end
end

suite["every locomotion key has an animation entry and the stances are a subset"] = function()
	for _, k in Locomotion.keys do
		TestKit.truthy(Animations.moves[k] ~= nil, k .. " has an animation entry")
		TestKit.truthy(Locomotion.isLocomotion(k), k .. " is locomotion")
	end
	for _, k in Locomotion.stances do
		TestKit.truthy(table.find(Locomotion.keys, k) ~= nil, k .. " is a key")
	end
	TestKit.falsy(Locomotion.isLocomotion("Dash"), "Dash is a move")
	for _, base in { "Idle", "Walk", "Run" } do
		TestKit.equal(Animations.moves["Awakened" .. base].fallback, base, "Awakened" .. base)
	end
end

suite["the style's locomotion numbers are sane"] = function()
	TestKit.truthy(
		config.moveAbove > 0 and config.moveAbove < config.runAbove,
		"thresholds ordered"
	)
	TestKit.truthy(config.walkReference > 0 and config.runReference > 0, "references")
	TestKit.truthy(config.rateMin > 0 and config.rateMin < 1 and config.rateMax > 1, "rate bounds")
	TestKit.truthy(config.rateStep > 0 and config.combatIdleSeconds > 0, "steps")
end

return suite
