--!strict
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
end

suite["screen shake: light stays small at every level, heavy is bigger, distance fades it"] = function()
	for level = 1, 500 do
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

return suite
