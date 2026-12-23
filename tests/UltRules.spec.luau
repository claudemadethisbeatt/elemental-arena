--!strict
local ShockReaction = require("../src/shared/ShockReaction")
local TestKit = require("./TestKit")
local UltRules = require("../src/shared/UltRules")

local suite: TestKit.Suite = {}

suite["environment tiers: 1-99 local, 100 sky, 250 heavy domain, light never domains"] = function()
	TestKit.equal(UltRules.environmentTier(1, "Heavy"), "Local")
	TestKit.equal(UltRules.environmentTier(99, "Heavy"), "Local")
	TestKit.equal(UltRules.environmentTier(100, "Heavy"), "Sky")
	TestKit.equal(UltRules.environmentTier(249, "Heavy"), "Sky")
	TestKit.equal(UltRules.environmentTier(250, "Heavy"), "Domain")
	TestKit.equal(UltRules.environmentTier(250, "Light"), "Sky", "light ults cap at the sky tier")
	TestKit.equal(UltRules.environmentTier(9999, "Heavy"), "Domain", "levels clamp to the maximum")
end

suite["malformed levels default safely to level 1"] = function()
	for _, bad in { "x", 0 / 0, -5, false } do
		TestKit.equal(UltRules.clampLevel(bad), 1)
		TestKit.equal(UltRules.environmentTier(bad, "Heavy"), "Local")
	end
	TestKit.truthy(UltRules.cooldownSeconds("Heavy", nil) > 0, "cooldown stays positive")
end

suite["heavy ults cost far more time and charge than light ults, and both grow with level"] = function()
	local lastCd, lastCharge = 0, 0
	for level = 1, 250 do
		TestKit.truthy(
			UltRules.cooldownSeconds("Heavy", level) > UltRules.cooldownSeconds("Light", level) * 3,
			"heavy cooldown is much longer at level " .. level
		)
		TestKit.truthy(
			UltRules.chargeRequired("Heavy", level) > UltRules.chargeRequired("Light", level),
			"heavy charge costs more at level " .. level
		)
		local cd = UltRules.cooldownSeconds("Heavy", level)
		local charge = UltRules.chargeRequired("Heavy", level)
		TestKit.truthy(
			cd >= lastCd and charge >= lastCharge,
			"never gets easier at level " .. level
		)
		lastCd, lastCharge = cd, charge
	end
	TestKit.equal(UltRules.gainScale("Heavy", 1), 1, "heavy level 1 matches today's meter gain")
	TestKit.truthy(
		UltRules.chargeRequired("Heavy", 250) >= UltRules.chargeRequired("Heavy", 1) * 3.5,
		"level 250 heavy ult takes at least 3.5x the charge"
	)
	TestKit.truthy(
		UltRules.gainScale("Light", 1) > 1,
		"light ults charge faster than the reference"
	)
end

suite["screen shake: light stays small at every level, heavy is bigger, distance fades it"] = function()
	for level = 1, 250 do
		TestKit.truthy(
			UltRules.shakeIntensity("Light", level) <= 0.55,
			"light capped at level " .. level
		)
		TestKit.truthy(
			UltRules.shakeIntensity("Heavy", level) > UltRules.shakeIntensity("Light", level) * 1.7,
			"heavy shakes harder at level " .. level
		)
	end
	local near = UltRules.shakeIntensity("Heavy", 250, 0)
	local far = UltRules.shakeIntensity("Heavy", 250, 400)
	TestKit.truthy(far < near * 0.2, "distant players feel much less")
	TestKit.truthy(far > 0, "but never exactly zero")
	TestKit.truthy(
		UltRules.shakeIntensity("Heavy", 250, 0) > UltRules.shakeIntensity("Heavy", 1, 0),
		"stronger casters shake the world harder"
	)
	TestKit.equal(
		UltRules.shakeIntensity("Heavy", 1, 0 / 0),
		UltRules.shakeIntensity("Heavy", 1),
		"NaN distance ignored"
	)
end

suite["radius and duration grow with tier; light footprint stays smaller"] = function()
	TestKit.equal(UltRules.radius("Heavy", 250), 300)
	TestKit.truthy(UltRules.radius("Heavy", 100) > UltRules.radius("Heavy", 99) * 2)
	TestKit.truthy(UltRules.radius("Light", 250) < UltRules.radius("Heavy", 250))
	TestKit.truthy(UltRules.durationSeconds("Heavy", 250) > UltRules.durationSeconds("Heavy", 100))
	TestKit.truthy(
		UltRules.environmentStrength("Light", "Sky") < UltRules.environmentStrength("Heavy", "Sky")
	)
end

suite["shock reaction: low levels slide, mid levels brace, high levels push through"] = function()
	TestKit.equal(ShockReaction.choose(1, 250, "Heavy").kind, "Slide")
	TestKit.truthy(ShockReaction.choose(1, 250, "Heavy").pushStuds > 20, "pushed back hard")
	TestKit.equal(ShockReaction.choose(250, 1, "Light").kind, "WalkThrough")
	local top = ShockReaction.choose(250, 250, "Heavy")
	TestKit.truthy(
		top.kind == "Resist" or top.kind == "WalkThrough",
		"a max-level target still resists a max-level heavy ult"
	)
	TestKit.truthy(top.forwardSpeed > 0, "and keeps moving forward")
	TestKit.equal(ShockReaction.choose(140, 100, "Heavy").kind, "Brace")
end

suite["shock reaction never gets worse as the target levels up"] = function()
	local rank = { Slide = 1, Brace = 2, Resist = 3, WalkThrough = 4 }
	for _, weight in { "Light", "Heavy" } do
		for _, caster in { 1, 100, 250 } do
			local last = 0
			for level = 1, 250 do
				local r = rank[ShockReaction.choose(level, caster, weight :: any).kind]
				TestKit.truthy(r >= last, "regressed at level " .. level)
				last = r
			end
		end
	end
	TestKit.equal(ShockReaction.choose("x", nil, "Heavy").kind, "Slide", "bad input is level 1")
end

return suite
