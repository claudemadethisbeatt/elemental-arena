--!strict
local HudThemeModel = require("../src/client/Hud/HudThemeModel")
local PlayerLevel = require("../src/shared/PlayerLevel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["server tier badges: NOVICE, SKY and DOMAIN in any case and spacing; junk shows no badge"] = function()
	TestKit.equal((HudThemeModel.tierBadge("Novice") :: any).label, "NOVICE")
	TestKit.equal((HudThemeModel.tierBadge("sky") :: any).label, "SKY")
	TestKit.equal((HudThemeModel.tierBadge("  DOMAIN ") :: any).label, "DOMAIN")
	for _, junk in { "", "Heaven", 5, true } do
		TestKit.equal(HudThemeModel.tierBadge(junk), nil, tostring(junk))
	end
	TestKit.equal(HudThemeModel.tierBadge(nil), nil)
end

suite["the awakened view counts down over the full Awakening and goes urgent in the last seconds"] = function()
	local full = HudThemeModel.awakenedView(25, 25, 0)
	TestKit.equal(full.fraction, 1)
	TestKit.equal(full.label, "25.0s")
	TestKit.falsy(full.urgent, "plenty of time")
	local half = HudThemeModel.awakenedView(12.5, 25, 0)
	TestKit.equal(half.fraction, 0.5)
	TestKit.truthy(HudThemeModel.awakenedView(4.9, 25, 0).urgent, "under 5 s")
	TestKit.falsy(HudThemeModel.awakenedView(5.1, 25, 0).urgent, "just over 5 s")
	local unknown = HudThemeModel.awakenedView(nil, 25, 0)
	TestKit.equal(unknown.label, "ACTIVE")
	TestKit.equal(unknown.fraction, 1, "unknown time shows a full bar")
end

suite["the awakened view survives NaN, infinity and negative input and the glow stays 0..1"] = function()
	for _, bad in { 0 / 0, math.huge, -math.huge, -5 } do
		local v = HudThemeModel.awakenedView(bad, 25, bad)
		TestKit.truthy(v.fraction >= 0 and v.fraction <= 1, "fraction for " .. tostring(bad))
		TestKit.truthy(v.glow >= 0 and v.glow <= 1, "glow for " .. tostring(bad))
	end
	TestKit.equal(
		HudThemeModel.awakenedView(10, 0 / 0, 0).fraction,
		1,
		"a broken total reads as 1 s span, clamped"
	)
	for i = 0, 200 do
		local g = HudThemeModel.awakenedView(3, 25, i * 0.1).glow
		TestKit.truthy(g >= 0 and g <= 1, "glow range")
	end
end

suite["combo pips light the stages already thrown, fade with the window, and vanish after it"] = function()
	local fresh = HudThemeModel.comboView(2, 0.1, 0.95) -- M1 just thrown, next is stage 2
	TestKit.equal(fresh.lit, 1)
	TestKit.equal(fresh.alpha, 1)
	TestKit.falsy(fresh.finisher)
	TestKit.equal(HudThemeModel.comboView(4, 0.1, 0.95).lit, 3)
	local done = HudThemeModel.comboView(1, 0.1, 0.95) -- the step wrapped: the finisher was just thrown
	TestKit.equal(done.lit, 4)
	TestKit.truthy(done.finisher)
	local fading = HudThemeModel.comboView(3, 0.8, 0.95)
	TestKit.truthy(fading.alpha > 0 and fading.alpha < 1, "fading late in the window")
	TestKit.equal(HudThemeModel.comboView(3, 0.95, 0.95).alpha, 0, "gone when the window closes")
	TestKit.equal(HudThemeModel.comboView(3, 5, 0.95).lit, 0)
end

suite["combo pips never error on junk"] = function()
	for _, bad in { 0 / 0, math.huge, -1 } do
		local v = HudThemeModel.comboView(bad, bad, bad)
		TestKit.equal(v.lit, 0)
		TestKit.equal(v.alpha, 0)
	end
	TestKit.equal(HudThemeModel.comboView(2, 0.1, 0).alpha, 0, "a zero window hides it")
	TestKit.equal(HudThemeModel.comboView(99, 0.1, 0.95).lit, 3, "an out-of-range stage clamps")
end

suite["damage numbers grow with the hit, turn gold on the finisher and crimson on a kill, within bounds"] = function()
	local light = HudThemeModel.damageStyle(5, 1, false)
	local heavy = HudThemeModel.damageStyle(30, 2, false)
	TestKit.truthy(heavy.size > light.size, "bigger for a heavier hit")
	TestKit.equal(light.colorHex, "#FFFFFF")
	local finisher = HudThemeModel.damageStyle(14, 4, false)
	local kill = HudThemeModel.damageStyle(14, 4, true)
	TestKit.equal(finisher.edgeHex, "#FF8A1F", "gold-to-orange on a finisher")
	TestKit.equal(kill.edgeHex, "#D7263D", "crimson on a kill")
	TestKit.truthy(
		kill.pop > finisher.pop and finisher.pop > light.pop,
		"bigger pop for bigger moments"
	)
	for _, damage in { 0, 1, 1000, 0 / 0, math.huge, -5 } do
		local s = HudThemeModel.damageStyle(damage, 4, true)
		TestKit.truthy(s.size >= 18 and s.size <= 48, "size bounded for " .. tostring(damage))
		TestKit.truthy(s.seconds > 0 and s.rise > 0)
	end
end

suite["the crest is amber below Lv 100, blazing orange to Lv 249, molten at 250, and glows harder with level"] = function()
	TestKit.equal(HudThemeModel.emblem(1).name, "AMBER")
	TestKit.equal(HudThemeModel.emblem(99).name, "AMBER")
	TestKit.equal(HudThemeModel.emblem(100).name, "BLAZE")
	TestKit.equal(HudThemeModel.emblem(249).name, "BLAZE")
	TestKit.equal(HudThemeModel.emblem(250).name, "MOLTEN")
	TestKit.equal(HudThemeModel.LEVEL_CAP, PlayerLevel.MAX, "the crest knows the real cap")
	TestKit.equal(HudThemeModel.emblem(PlayerLevel.MAX).intensity, 1)
	TestKit.truthy(HudThemeModel.emblem(1).intensity < HudThemeModel.emblem(120).intensity)
	TestKit.truthy(HudThemeModel.emblem(120).intensity < HudThemeModel.emblem(250).intensity)
	for _, junk in { 0 / 0, math.huge, -3, "5", false } do
		local e = HudThemeModel.emblem(junk)
		TestKit.truthy(
			e.intensity >= 0.25 and e.intensity <= 1,
			"intensity bounded for " .. tostring(junk)
		)
	end
	TestKit.equal(HudThemeModel.emblem(9999).name, "MOLTEN", "above the cap clamps to the cap")
end

suite["a pop starts big, settles to 1, and ignores junk"] = function()
	TestKit.equal(HudThemeModel.pop(0.3, 0.3, 0.5), 1.5)
	TestKit.equal(HudThemeModel.pop(0, 0.3, 0.5), 1)
	TestKit.truthy(HudThemeModel.pop(0.15, 0.3, 0.5) < HudThemeModel.pop(0.2, 0.3, 0.5))
	TestKit.equal(HudThemeModel.pop(-1, 0.3, 0.5), 1)
	TestKit.equal(HudThemeModel.pop(5, 0.3, 0.5), 1.5, "an overlong remaining clamps to the peak")
	for _, bad in { 0 / 0, math.huge } do
		TestKit.equal(HudThemeModel.pop(bad, 0.3, 0.5), 1)
		TestKit.equal(HudThemeModel.pop(0.1, bad, 0.5), 1)
	end
	TestKit.equal(HudThemeModel.pop(0.1, 0, 0.5), 1, "a zero duration is no pop")
end

return suite
