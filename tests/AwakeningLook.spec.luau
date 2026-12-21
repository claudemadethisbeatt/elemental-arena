--!strict

local AwakeningLook = require("../src/client/Hud/AwakeningLook")
local HudMotion = require("../src/client/Hud/HudMotion")
local HudStyle = require("../src/client/Hud/HudStyle")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function burning(intensity: number): number
	local count = 0
	for _, flame in HudMotion.flames(1.3, AwakeningLook.POOL, 1, intensity) do
		if flame.alpha > 0 then
			count += 1
		end
	end
	return count
end

suite["a few embers near empty, rising steadily to the whole pool ready and Awakened"] = function()
	TestKit.equal(AwakeningLook.intensity("charging", 0), 0, "empty")
	TestKit.equal(AwakeningLook.intensity("charging", 0 / 0), 0, "a bad meter does not burn")
	local previous = 0
	for step = 1, 99 do
		local now = AwakeningLook.intensity("charging", step / 100)
		TestKit.truthy(now > previous and now < 1, "rises with every step, below a blaze: " .. step)
		previous = now
	end
	local few = burning(AwakeningLook.intensity("charging", 0.02))
	TestKit.truthy(few >= 2 and few <= 6, "a few embers near empty: " .. few)
	local half = burning(AwakeningLook.intensity("charging", 0.5))
	local nearFull = burning(AwakeningLook.intensity("charging", 0.95))
	TestKit.truthy(few < half and half < nearFull, "denser as it builds")
	TestKit.equal(AwakeningLook.intensity("ready", 1), 1, "ready blazes")
	TestKit.equal(AwakeningLook.intensity("active", 0.1), 1, "Awakened blazes along what remains")
	TestKit.equal(burning(1), AwakeningLook.POOL, "a blaze lights the whole pool")
end

suite["height, size, speed and temperature all rise with the fire; the last stretch runs faster"] = function()
	for _, look in { AwakeningLook.lick, AwakeningLook.girth, AwakeningLook.temperature } do
		TestKit.truthy(look(0.1) < look(0.5) and look(0.5) < look(1), "rises")
		TestKit.equal(look(1), 1, "full at a blaze")
		TestKit.equal(look(0 / 0), look(0), "bad input is the lowest")
	end
	local speed = AwakeningLook.speed
	TestKit.truthy(speed("charging", false, 0.2) < speed("charging", false, 0.9), "faster")
	TestKit.equal(
		speed("active", true, 1),
		speed("active", false, 1) * AwakeningLook.URGENT_SPEED,
		"urgent"
	)
	TestKit.equal(
		speed("charging", true, 1),
		speed("charging", false, 1),
		"urgent means only Awakened"
	)
end

suite["the ready banner sweeps in, holds, fades within its time, then is gone"] = function()
	local function at(elapsed: number): (number?, number)
		return AwakeningLook.banner(elapsed)
	end
	local startLeft, startAlpha = at(0)
	TestKit.equal(startLeft, 1, "starts at the far end of the sweep")
	TestKit.equal(startAlpha, 0, "from nothing")
	local holdLeft, holdAlpha = at(1)
	TestKit.equal(holdLeft, 0, "in place")
	TestKit.equal(holdAlpha, 1, "solid")
	local _, late = at(AwakeningLook.BANNER - 0.1)
	TestKit.truthy(late > 0 and late < 1, "fading")
	TestKit.truthy(AwakeningLook.BANNER <= 2.5, "about two seconds")
	for _, bad in { -1, AwakeningLook.BANNER, 0 / 0 } do
		local left, alpha = at(bad)
		TestKit.equal(left, nil, "gone")
		TestKit.equal(alpha, 0, "gone")
	end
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

suite["the headline pops in and settles on its size, never past it"] = function()
	TestKit.truthy(AwakeningLook.pop(0) < 1, "grows in")
	local peak = 0
	for step = 0, 50 do
		peak = math.max(peak, AwakeningLook.pop(step / 50 * HudStyle.LIFE.POP))
	end
	TestKit.truthy(peak <= 1, "never wider than its box: " .. peak)
	TestKit.equal(AwakeningLook.pop(HudStyle.LIFE.POP), 1, "settled")
	TestKit.equal(AwakeningLook.pop(0 / 0), 1, "bad time draws the plain size")
end

suite["fire has flames and embers; any other element gets the simple theme as data"] = function()
	local fire = AwakeningLook.theme("Fire")
	TestKit.equal(fire.shape, "flame")
	TestKit.equal(fire.core, HudStyle.FLAME_CORE, "a hot core")
	TestKit.truthy(fire.embers > 0 and fire.embers < AwakeningLook.POOL, "a few embers in the pool")
	TestKit.truthy(fire.emberRise > fire.rise, "embers rise farther")
	local water = AwakeningLook.theme("Water")
	TestKit.equal(water.shape, "spark", "another element gets sparks or droplets")
	TestKit.equal(water.core, nil, "in its own accent")
	TestKit.equal(AwakeningLook.theme(nil).shape, "spark", "no element")
	local count = AwakeningLook.POOL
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

return suite
