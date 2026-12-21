--!strict

local AwakeningLook = require("../src/client/Hud/AwakeningLook")
local HudMotion = require("../src/client/Hud/HudMotion")
local HudStyle = require("../src/client/Hud/HudStyle")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function burning(intensity: number): number
	local count = 0
	for _, flame in HudMotion.flames(1.3, HudStyle.LIFE.FLAMES, 1, intensity) do
		if flame.alpha > 0 then
			count += 1
		end
	end
	return count
end

suite["no flames under the start share, a few licks at half, a lively row near full, a blaze ready and Awakened"] = function()
	TestKit.equal(AwakeningLook.intensity("charging", 0), 0, "empty")
	TestKit.equal(
		AwakeningLook.intensity("charging", AwakeningLook.CHARGE_START - 0.01),
		0,
		"just under"
	)
	TestKit.equal(AwakeningLook.intensity("charging", 0 / 0), 0, "a bad meter does not burn")
	local half = AwakeningLook.intensity("charging", 0.5)
	local nearFull = AwakeningLook.intensity("charging", 0.9)
	TestKit.truthy(
		half > 0 and half < nearFull and nearFull < 1,
		"rises with the meter, below a blaze"
	)
	local few = burning(half)
	TestKit.truthy(few >= 2 and few <= 6, "a few licks at half: " .. few)
	TestKit.truthy(burning(nearFull) > few, "more near full")
	TestKit.equal(AwakeningLook.intensity("ready", 1), 1, "ready blazes")
	TestKit.equal(AwakeningLook.intensity("active", 0.1), 1, "Awakened blazes along what remains")
	TestKit.equal(burning(1), HudStyle.LIFE.FLAMES, "a blaze lights the whole pool")
end

suite["flames lick low at a low intensity and full at a blaze; only the last stretch runs faster"] = function()
	TestKit.truthy(AwakeningLook.lick(0.15) < AwakeningLook.lick(1), "lower licks")
	TestKit.equal(AwakeningLook.lick(1), 1, "full rise at a blaze")
	TestKit.equal(AwakeningLook.lick(0 / 0), AwakeningLook.lick(0), "bad input is the lowest lick")
	TestKit.equal(AwakeningLook.speed("active", true), AwakeningLook.URGENT_SPEED, "urgent")
	TestKit.equal(AwakeningLook.speed("active", false), 1, "Awakened, not urgent")
	TestKit.equal(AwakeningLook.speed("charging", true), 1, "urgent means only Awakened")
end

suite["the ready sweep fires once, when the meter fills; the slab pops on ready and on Awakening"] = function()
	local fill = AwakeningLook.events("charging", "ready")
	TestKit.truthy(fill.sweep and fill.pop, "the meter filled")
	TestKit.falsy(fill.dieDown, "nothing ended")
	local still = AwakeningLook.events("ready", "ready")
	TestKit.falsy(still.sweep or still.pop or still.dieDown, "staying ready starts nothing")
	local seen = AwakeningLook.events(nil, "ready")
	TestKit.falsy(seen.sweep or seen.pop, "a HUD that first sees a full meter does not celebrate")
	local awaken = AwakeningLook.events("ready", "active")
	TestKit.truthy(awaken.pop, "the Awakening starts")
	TestKit.falsy(awaken.sweep, "no sweep on activation")
	TestKit.falsy(AwakeningLook.events(nil, "active").pop, "first seen Awakened: no pop")
	TestKit.falsy(AwakeningLook.events("active", "active").pop, "staying Awakened")
end

suite["the flames die down when an Awakening ends, not between lives"] = function()
	TestKit.truthy(AwakeningLook.events("active", "charging").dieDown, "ended")
	TestKit.falsy(
		AwakeningLook.events("active", nil).dieDown,
		"the fighter is gone: nothing to draw"
	)
	TestKit.falsy(AwakeningLook.events("charging", "ready").dieDown, "not on ready")
	local start, reach = AwakeningLook.afterglow(0)
	TestKit.equal(start, 1, "a full blaze when it ends")
	TestKit.truthy(reach > 0, "still over part of the gauge")
	local mid = AwakeningLook.afterglow(AwakeningLook.DIE_DOWN / 2)
	TestKit.truthy(mid > 0 and mid < 1, "dying down")
	TestKit.equal(AwakeningLook.afterglow(AwakeningLook.DIE_DOWN), 0, "out by the end")
	TestKit.equal(AwakeningLook.afterglow(-1), 0, "not before it starts")
	TestKit.equal(AwakeningLook.afterglow(0 / 0), 0, "bad time")
end

suite["the sweep crosses the gauge left to right, then stops"] = function()
	TestKit.equal(AwakeningLook.sweep(-0.01), nil, "not yet")
	TestKit.equal(AwakeningLook.sweep(AwakeningLook.SWEEP), nil, "done")
	TestKit.equal(AwakeningLook.sweep(0 / 0), nil, "bad time")
	local early = AwakeningLook.sweep(AwakeningLook.SWEEP * 0.2) :: AwakeningLook.Sweep
	local late = AwakeningLook.sweep(AwakeningLook.SWEEP * 0.8) :: AwakeningLook.Sweep
	TestKit.truthy(early.to < late.to and early.from < late.from, "moves right")
	TestKit.truthy(early.to > early.from, "a band, not a line")
	TestKit.truthy(late.strength < early.strength and late.strength > 0, "fades as it goes")
	local last = AwakeningLook.sweep(AwakeningLook.SWEEP * 0.999) :: AwakeningLook.Sweep
	TestKit.truthy(last.from > 0.99, "has left the gauge by the end")
end

suite["the slab pops in with a small overshoot and settles on its size"] = function()
	TestKit.truthy(AwakeningLook.pop(0) < 1, "grows in")
	local peak = 0
	for step = 0, 50 do
		peak = math.max(peak, AwakeningLook.pop(step / 50 * HudStyle.LIFE.POP))
	end
	TestKit.truthy(peak > 1.03 and peak < 1.15, "a small overshoot: " .. peak)
	TestKit.equal(AwakeningLook.pop(HudStyle.LIFE.POP), 1, "settled")
	TestKit.equal(AwakeningLook.pop(0 / 0), 1, "bad time draws the plain size")
end

suite["the cells warm as the meter builds, in steps, and cool to deep in the last stretch"] = function()
	TestKit.equal(AwakeningLook.heat("charging", 0.2, false), 0, "plain under the start share")
	local half = AwakeningLook.heat("charging", 0.5, false)
	local nearFull = AwakeningLook.heat("charging", 0.9, false)
	TestKit.truthy(half > 0 and half < nearFull and nearFull < 1, "warmer as it builds")
	TestKit.equal(
		AwakeningLook.heat("charging", 0.5, false),
		AwakeningLook.heat("charging", 0.51, false),
		"steps"
	)
	TestKit.equal(AwakeningLook.heat("ready", 1, false), 1, "ready")
	TestKit.equal(AwakeningLook.heat("active", 0.6, false), 1, "Awakened")
	TestKit.truthy(AwakeningLook.heat("active", 0.1, true) < 1, "the last stretch is less bright")
	TestKit.equal(AwakeningLook.heat("charging", 0 / 0, false), 0, "bad meter")
end

suite["the shimmer drifts slowly in steps, stronger with heat, and is still when cold"] = function()
	TestKit.equal(AwakeningLook.shimmer(0.6, 0), 0, "cold is still")
	TestKit.equal(AwakeningLook.shimmer(0 / 0, 1), 0, "bad time")
	local strongest, weak = 0, 0
	for step = 0, 48 do
		local t = step * 0.05
		local hot = AwakeningLook.shimmer(t, 1)
		local q = hot / AwakeningLook.SHIMMER_STEP
		TestKit.truthy(math.abs(q - math.floor(q + 0.5)) < 1e-6, "on a step")
		strongest = math.max(strongest, math.abs(hot))
		weak = math.max(weak, math.abs(AwakeningLook.shimmer(t, 0.3)))
	end
	TestKit.truthy(strongest > weak and weak > 0, "stronger with heat")
	TestKit.truthy(strongest <= 0.2, "subtle")
end

suite["fire has flames and embers; any other element gets the simple theme as data"] = function()
	local fire = AwakeningLook.theme("Fire")
	TestKit.equal(fire.shape, "flame")
	TestKit.equal(fire.core, HudStyle.FLAME_CORE, "a hot core")
	TestKit.truthy(
		fire.embers > 0 and fire.embers < HudStyle.LIFE.FLAMES,
		"a few embers in the pool"
	)
	TestKit.truthy(fire.emberRise > fire.rise, "embers rise farther")
	local water = AwakeningLook.theme("Water")
	TestKit.equal(water.shape, "spark", "another element gets sparks or droplets")
	TestKit.equal(water.core, nil, "in its own accent")
	TestKit.equal(AwakeningLook.theme(nil).shape, "spark", "no element")
	local count = HudStyle.LIFE.FLAMES
	TestKit.falsy(AwakeningLook.isEmber(fire, 1, count), "the first motes are flames")
	TestKit.truthy(AwakeningLook.isEmber(fire, count, count), "the last are embers")
	TestKit.falsy(AwakeningLook.isEmber(water, count, count), "no embers without them in the theme")
end

suite["the stage tells empty, building, near, ready, Awakened and the last stretch apart"] = function()
	TestKit.equal(AwakeningLook.stage("charging", 0, false), "empty")
	TestKit.equal(AwakeningLook.stage("charging", 0 / 0, false), "empty", "a bad meter")
	TestKit.equal(AwakeningLook.stage("charging", 0.4, false), "building")
	TestKit.equal(
		AwakeningLook.stage("charging", AwakeningLook.NEAR_READY - 0.01, false),
		"building"
	)
	TestKit.equal(AwakeningLook.stage("charging", AwakeningLook.NEAR_READY, false), "near")
	TestKit.equal(AwakeningLook.stage("ready", 1, false), "ready")
	TestKit.equal(AwakeningLook.stage("active", 0.6, false), "active")
	TestKit.equal(AwakeningLook.stage("active", 0.1, true), "urgent")
	TestKit.equal(
		AwakeningLook.stage("charging", 0.5, true),
		"building",
		"urgent means only Awakened"
	)
end

suite["the percent is whole, clamped, and unknown until the server publishes a meter"] = function()
	TestKit.equal(AwakeningLook.percent(0.7), "70%")
	TestKit.equal(AwakeningLook.percent(0.999), "99%", "never rounds up to a full meter")
	TestKit.equal(AwakeningLook.percent(1), "100%")
	TestKit.equal(AwakeningLook.percent(1.5), "100%")
	TestKit.equal(AwakeningLook.percent(-0.2), "0%")
	TestKit.equal(AwakeningLook.percent(nil), "--%")
	TestKit.equal(AwakeningLook.percent(0 / 0), "--%")
end

suite["tracked labels space letters and words apart"] = function()
	TestKit.equal(AwakeningLook.tracked("PRESS G"), "P R E S S   G")
	TestKit.equal(AwakeningLook.tracked("AWAKENING"), "A W A K E N I N G")
	TestKit.equal(AwakeningLook.tracked(""), "")
end

suite["the sizes fit the box: a thin gauge at the bottom, the ready headline biggest"] = function()
	for _, height in { 40, 26, 40 * 0.84 } do
		local m = AwakeningLook.metrics(height)
		TestKit.truthy(m.gauge >= 3 and m.gauge < height / 2, "a thin gauge at " .. height)
		TestKit.equal(
			m.gaugeTop + m.gauge,
			height,
			"the gauge sits on the box's bottom edge, on the strip"
		)
		TestKit.truthy(m.band > 0 and m.band < m.gaugeTop, "the band sits over the gauge")
		TestKit.truthy(m.headline <= m.band, "the headline fits the band")
		TestKit.truthy(
			m.headline > m.title and m.title > m.percent and m.percentNear > m.percent,
			"ready biggest, then Awakened, then the charging line; the percent grows near ready"
		)
		TestKit.truthy(m.label <= m.percent, "the label is the smallest text")
	end
	local bad = AwakeningLook.metrics(0 / 0)
	TestKit.truthy(bad.gauge >= 1 and bad.band >= 1, "a bad height still draws something")
end

return suite
