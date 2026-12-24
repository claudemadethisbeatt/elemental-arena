--!strict
local TestKit = require("./TestKit")
local UltRules = require("../src/shared/UltRules")

local suite: TestKit.Suite = {}

suite["environment tiers: 1-99 local, 100 sky, 250 domain"] = function()
	TestKit.equal(UltRules.environmentTier(1), "Local")
	TestKit.equal(UltRules.environmentTier(99), "Local")
	TestKit.equal(UltRules.environmentTier(100), "Sky")
	TestKit.equal(UltRules.environmentTier(249), "Sky")
	TestKit.equal(UltRules.environmentTier(250), "Domain")
	TestKit.equal(UltRules.environmentTier(9999), "Domain", "levels clamp to the maximum")
end

suite["malformed levels default safely to level 1"] = function()
	for _, bad in { "x", 0 / 0, -5, false } do
		TestKit.equal(UltRules.clampLevel(bad), 1)
		TestKit.equal(UltRules.environmentTier(bad), "Local")
	end
end

suite["screen shake grows with the level, stays bounded, and distance fades it"] = function()
	local last = 0
	for level = 1, 1000 do
		local now = UltRules.shakeIntensity(level)
		TestKit.truthy(now >= last and now <= 1.7, "level " .. level .. ": " .. now)
		last = now
	end
	local near = UltRules.shakeIntensity(250, 0)
	local far = UltRules.shakeIntensity(250, 400)
	TestKit.truthy(far < near * 0.2, "distant players feel much less")
	TestKit.truthy(far > 0, "but never exactly zero")
	TestKit.truthy(
		UltRules.shakeIntensity(250, 0) > UltRules.shakeIntensity(1, 0),
		"stronger casters shake the world harder"
	)
	TestKit.equal(
		UltRules.shakeIntensity(1, 0 / 0),
		UltRules.shakeIntensity(1),
		"NaN distance ignored"
	)
end

suite["radius and duration grow with tier"] = function()
	TestKit.equal(UltRules.radius(250), 300)
	TestKit.truthy(UltRules.radius(100) > UltRules.radius(99) * 2)
	TestKit.truthy(UltRules.durationSeconds(250) > UltRules.durationSeconds(100))
end

return suite
