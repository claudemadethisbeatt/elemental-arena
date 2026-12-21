--!strict

local HudMotion = require("../src/client/Hud/HudMotion")
local HudStyle = require("../src/client/Hud/HudStyle")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["flames are a fixed pool, inside the lit part of the gauge, and the same at the same time"] = function()
	for _, t in { 0, 0.3, 1.7, 12.25, 300 } do
		local flames = HudMotion.flames(t, 14, 0.6, 1)
		TestKit.equal(#flames, 14, "always the whole pool")
		for _, flame in flames do
			TestKit.truthy(flame.x >= 0 and flame.x <= 0.6 + 1e-9, "only over the lit part")
			TestKit.truthy(flame.rise >= 0 and flame.rise < 1, "rises within its height")
			TestKit.truthy(flame.alpha >= 0 and flame.alpha <= 1, "a real transparency")
			TestKit.truthy(flame.size > 0 and flame.size <= 1, "a real size")
		end
		local again = HudMotion.flames(t, 14, 0.6, 1)
		for index, flame in flames do
			TestKit.equal(again[index].x, flame.x, "deterministic")
			TestKit.equal(again[index].alpha, flame.alpha, "deterministic")
		end
	end
end

local function burning(flames: { HudMotion.Flame }): number
	local count = 0
	for _, flame in flames do
		if flame.alpha > 0 then
			count += 1
		end
	end
	return count
end

suite["flames filled in place reuse the same table and records, and match a fresh call"] = function()
	local into = HudMotion.flames(0.4, 14, 0.8, 1)
	local first = into[3]
	local again = HudMotion.flames(2.9, 14, 0.5, 0.6, into)
	TestKit.equal(again, into, "the same table comes back")
	TestKit.equal(again[3], first, "the same record is reused")
	local fresh = HudMotion.flames(2.9, 14, 0.5, 0.6)
	for index, flame in fresh do
		TestKit.equal(again[index].x, flame.x, "same place")
		TestKit.equal(again[index].alpha, flame.alpha, "same alpha")
		TestKit.equal(again[index].size, flame.size, "same size")
	end
	TestKit.equal(#HudMotion.flames(1, 4, 1, 1, into), 4, "a smaller pool drops the extra records")
end

suite["no flames on an empty gauge or at no intensity, more as the intensity rises"] = function()
	TestKit.equal(burning(HudMotion.flames(1.3, 14, 0, 1)), 0, "an empty gauge does not burn")
	TestKit.equal(burning(HudMotion.flames(1.3, 14, 1, 0)), 0, "no intensity, no flames")
	TestKit.equal(burning(HudMotion.flames(1.3, 14, 0 / 0, 0 / 0)), 0, "bad input, no flames")
	local low, high = 0, 0
	for step = 0, 40 do
		low += burning(HudMotion.flames(step * 0.05, 14, 1, 0.3))
		high += burning(HudMotion.flames(step * 0.05, 14, 1, 1))
	end
	TestKit.truthy(high > low, "a full blaze burns more than a low one")
end

suite["flames move: the same flame is somewhere else a moment later"] = function()
	local a = HudMotion.flames(2, 14, 1, 1)
	local b = HudMotion.flames(2.2, 14, 1, 1)
	local moved = 0
	for index in a do
		if math.abs(a[index].rise - b[index].rise) > 1e-6 then
			moved += 1
		end
	end
	TestKit.equal(moved, 14, "every flame rose or was reborn")
end

suite["a pulse rises fast, eases out, and is nothing outside its time"] = function()
	TestKit.equal(HudMotion.pulse(-0.1, 0.4), 0, "before")
	TestKit.equal(HudMotion.pulse(0.4, 0.4), 0, "after")
	TestKit.equal(HudMotion.pulse(0.1, 0), 0, "no duration")
	TestKit.equal(HudMotion.pulse(0 / 0, 0.4), 0, "bad time")
	TestKit.truthy(math.abs(HudMotion.pulse(0.06, 0.4) - 1) < 1e-9, "the peak at 15 %")
	TestKit.truthy(HudMotion.pulse(0.3, 0.4) < HudMotion.pulse(0.15, 0.4), "fading")
	TestKit.truthy(HudMotion.pulse(0.02, 0.4) < HudMotion.pulse(0.05, 0.4), "rising")
end

suite["health runs from mint to amber to red, and red at the low line"] = function()
	local H = HudStyle.HEALTH
	TestKit.equal(HudMotion.healthColor(1), H.HIGH, "full")
	TestKit.equal(HudMotion.healthColor(H.MID_AT), H.MID, "the middle stop")
	TestKit.equal(HudMotion.healthColor(HudStyle.LOW_HEALTH), H.LOW, "at the low line")
	TestKit.equal(HudMotion.healthColor(0.1), H.LOW, "under it")
	TestKit.equal(HudMotion.healthColor(0 / 0), H.LOW, "bad input")
	local between = HudMotion.healthColor(0.8)
	TestKit.truthy(between ~= H.HIGH and between ~= H.MID, "a blend between the stops")
	TestKit.truthy(string.match(between, "^#%x%x%x%x%x%x$") ~= nil, "a hex color")
end

suite["mix blends channel by channel and clamps"] = function()
	TestKit.equal(HudMotion.mix("#000000", "#FFFFFF", 0.5), "#808080", "half way")
	TestKit.equal(HudMotion.mix("#102030", "#FFFFFF", 0), "#102030", "start")
	TestKit.equal(HudMotion.mix("#102030", "#FFFFFF", 2), "#FFFFFF", "clamped")
end

suite["stripes drift one stripe per period"] = function()
	local period = HudStyle.LIFE.STRIPE_PERIOD
	TestKit.truthy(math.abs(HudMotion.stripe(period / 2) - 0.5) < 1e-9, "half a stripe")
	TestKit.truthy(math.abs(HudMotion.stripe(period * 3 + period / 4) - 0.25) < 1e-9, "wraps")
	TestKit.equal(HudMotion.stripe(0 / 0), 0, "bad time")
end

return suite
