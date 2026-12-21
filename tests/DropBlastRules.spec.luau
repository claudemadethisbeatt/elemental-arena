--!strict
local DropBlastRules = require("../src/shared/DropBlastRules")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function fires(
	state: unknown,
	seq: unknown,
	landedAt: unknown,
	now: number,
	lastToken: number?,
	lastAt: number?
)
	return (DropBlastRules.canFire(state, seq, landedAt, now, lastToken, lastAt))
end

suite["a blast is allowed while diving and for the window after landing, never otherwise"] = function()
	TestKit.truthy(fires("Diving", 1, nil, 100, nil, nil), "mid-dive")
	TestKit.truthy(fires("Landed", 1, 100, 100.5, nil, nil), "just landed")
	TestKit.truthy(fires("Landed", 1, 100, 102.1, nil, nil), "late in the window")
	TestKit.falsy(fires("Landed", 1, 100, 102.3, nil, nil), "window closed")
	TestKit.falsy(fires("Landed", 1, 100, 99, nil, nil), "a landing time in the future is forged")
	TestKit.falsy(fires("Landed", 1, nil, 100, nil, nil), "landed with no landing time")
	for _, state in { "", "Idle", "Dead", 5, true } do
		TestKit.falsy(fires(state, 1, 100, 100, nil, nil), "state " .. tostring(state))
	end
	TestKit.falsy(fires(nil, 1, 100, 100, nil, nil), "no state at all")
end

suite["one blast per drop, and a cooldown across drops"] = function()
	TestKit.falsy(fires("Diving", 7, nil, 100, 7, 99), "the same drop twice is refused")
	local ok, why = DropBlastRules.canFire("Diving", 8, nil, 101, 7, 100)
	TestKit.falsy(ok)
	TestKit.equal(why, "cooldown", "a new drop inside the cooldown")
	TestKit.truthy(fires("Diving", 8, nil, 103.1, 7, 100), "a new drop after the cooldown")
end

suite["junk drop data never fires"] = function()
	for _, bad in { 0 / 0, math.huge, "1", true } do
		TestKit.falsy(fires("Diving", bad, nil, 100, nil, nil), "seq " .. tostring(bad))
	end
	TestKit.falsy(fires("Diving", 1, nil, 0 / 0, nil, nil), "NaN clock")
	TestKit.falsy(fires("Landed", 1, 0 / 0, 100, nil, nil), "NaN landing time")
end

suite["radius and damage grow with level within their bounds, and clamp junk levels"] = function()
	TestKit.equal(DropBlastRules.radius(1), DropBlastRules.MIN_RADIUS)
	TestKit.equal(DropBlastRules.radius(250), DropBlastRules.MAX_RADIUS)
	TestKit.truthy(DropBlastRules.radius(100) > DropBlastRules.radius(10))
	TestKit.equal(DropBlastRules.damage(1), DropBlastRules.MIN_DAMAGE)
	TestKit.equal(DropBlastRules.damage(250), DropBlastRules.MAX_DAMAGE)
	TestKit.equal(DropBlastRules.radius(99999), DropBlastRules.MAX_RADIUS)
	for _, junk in { 0 / 0, "x", -4 } do
		TestKit.truthy(
			DropBlastRules.radius(junk) >= DropBlastRules.MIN_RADIUS,
			"radius " .. tostring(junk)
		)
	end
end

suite["pick returns the nearest targets inside the radius, away from the blast, capped"] = function()
	local origin = { x = 0, y = 0, z = 0 }
	local hits = DropBlastRules.pick(origin, 20, {
		{ id = "far", x = 30, y = 0, z = 0 },
		{ id = "mid", x = 0, y = 0, z = -10 },
		{ id = "near", x = 3, y = 0, z = 0 },
		{ id = "high", x = 0, y = 40, z = 0 },
	})
	TestKit.equal(#hits, 2, "far and high are outside")
	TestKit.equal(hits[1].id, "near")
	TestKit.equal(hits[2].id, "mid")
	TestKit.equal(hits[1].dirX, 1)
	TestKit.equal(hits[2].dirZ, -1)
	TestKit.truthy(hits[1].strength > hits[2].strength, "stronger up close")
	TestKit.truthy(hits[2].strength >= 0.5)

	local crowd = {}
	for i = 1, 20 do
		table.insert(crowd, { id = i, x = i * 0.5, y = 0, z = 0 })
	end
	TestKit.equal(#DropBlastRules.pick(origin, 50, crowd), DropBlastRules.MAX_TARGETS)
end

suite["pick handles a target on top of the blast and ignores bad numbers"] = function()
	local origin = { x = 5, y = 5, z = 5 }
	local hits = DropBlastRules.pick(origin, 10, {
		{ id = "on", x = 5, y = 5, z = 5 },
		{ id = "nan", x = 0 / 0, y = 0, z = 0 },
		{ id = "inf", x = math.huge, y = 0, z = 0 },
	})
	TestKit.equal(#hits, 1)
	TestKit.equal(hits[1].dirZ, 1, "pushed along +Z when exactly on top")
	TestKit.equal(#DropBlastRules.pick(origin, 0, { { id = 1, x = 5, y = 5, z = 5 } }), 0)
	TestKit.equal(#DropBlastRules.pick(origin, 0 / 0, { { id = 1, x = 5, y = 5, z = 5 } }), 0)
end

suite["the drop window is the dive plus the short time after landing, and M1 is suppressed exactly there"] = function()
	local now = 100
	TestKit.truthy(DropBlastRules.inWindow("Diving", nil, now), "diving, no landing time yet")
	TestKit.truthy(DropBlastRules.inWindow("Landed", 99, now), "1 s after landing")
	TestKit.truthy(DropBlastRules.inWindow("Landed", 100, now), "the instant of landing")
	TestKit.falsy(DropBlastRules.inWindow("Landed", 90, now), "long after landing")
	TestKit.falsy(DropBlastRules.inWindow("Landed", 101, now), "a landing time in the future")
	TestKit.falsy(DropBlastRules.inWindow("Landed", nil, now), "landed without a time")
	TestKit.falsy(DropBlastRules.inWindow(nil, nil, now), "no drop at all: normal fighting")
	TestKit.falsy(DropBlastRules.inWindow("", 99, now))
	TestKit.falsy(DropBlastRules.inWindow("Landed", 99, 0 / 0), "NaN clock")
	TestKit.falsy(DropBlastRules.inWindow("Landed", math.huge, now))
end

suite["canFire needs the window: a window that closed refuses even a fresh drop"] = function()
	local ok, why = DropBlastRules.canFire("Landed", 3, 90, 100, nil, nil)
	TestKit.falsy(ok)
	TestKit.equal(why, "not in the drop window")
end

local NUMBER_FIELDS = {
	"rings",
	"ringScale",
	"scorchScale",
	"crackScale",
	"branches",
	"chunks",
	"sparks",
	"flash",
	"fovKick",
	"shakeIntensity",
	"shakeSeconds",
	"shakeRadius",
	"pillarHeight",
	"pillarWidth",
	"pillarSeconds",
	"debrisReach",
	"aftershock",
}

suite["the impact profile hits the Lv 1 tremor, Lv 100 slam and Lv 250 earthquake anchors"] = function()
	local one = DropBlastRules.impactProfile(1)
	TestKit.equal(one.rings, 1)
	TestKit.equal(one.branches, 0)
	TestKit.truthy(one.chunks >= 2 and one.chunks <= 4, "2-4 small chips")
	TestKit.truthy(one.shakeRadius >= 20 and one.shakeRadius <= 30, "shake only close by")
	TestKit.equal(one.aftershock, 0)
	TestKit.truthy(one.shakeSeconds < 0.5, "short")

	local hundred = DropBlastRules.impactProfile(100)
	TestKit.truthy(hundred.rings >= 2, "multi-ring")
	TestKit.truthy(hundred.chunks >= 6 and hundred.chunks <= 10)
	TestKit.truthy(hundred.shakeRadius >= 55 and hundred.shakeRadius <= 65, "mid-range rumble")
	TestKit.equal(hundred.aftershock, 0, "no aftershock below the earthquake tier")

	local max = DropBlastRules.impactProfile(250)
	TestKit.equal(max.rings, 3)
	TestKit.truthy(max.chunks >= 12 and max.chunks <= 14)
	TestKit.truthy(max.chunks <= 36, "inside the live-chunk cap")
	TestKit.truthy(max.shakeRadius >= 110 and max.shakeRadius <= 140, "felt far away")
	TestKit.equal(max.aftershock, 1)
	TestKit.truthy(
		max.aftershockDelay >= 0.1 and max.aftershockDelay <= 0.2,
		"hits right behind the landing"
	)
	TestKit.truthy(max.shakeSeconds > 2, "sustained")
	TestKit.truthy(max.fovKick <= 2, "within what the camera model accepts")
end

suite["every impact stat grows with level and never shrinks"] = function()
	local previous = DropBlastRules.impactProfile(1)
	for level = 2, 250 do
		local current = DropBlastRules.impactProfile(level)
		for _, field in NUMBER_FIELDS do
			local before, after = (previous :: any)[field], (current :: any)[field]
			TestKit.truthy(after >= before, field .. " shrank at Lv " .. level)
		end
		previous = current
	end
	local one, hundred, max =
		DropBlastRules.impactProfile(1),
		DropBlastRules.impactProfile(100),
		DropBlastRules.impactProfile(250)
	for _, field in
		{
			"ringScale",
			"scorchScale",
			"crackScale",
			"sparks",
			"flash",
			"fovKick",
			"shakeIntensity",
			"shakeSeconds",
			"shakeRadius",
			"chunks",
		}
	do
		TestKit.truthy((one :: any)[field] < (hundred :: any)[field], field .. " Lv1 < Lv100")
		TestKit.truthy((hundred :: any)[field] < (max :: any)[field], field .. " Lv100 < Lv250")
	end
end

suite["the vertical column is a short stub at Lv 1, a real pillar at Lv 100 and a towering one at Lv 250"] = function()
	local one, hundred, max =
		DropBlastRules.impactProfile(1),
		DropBlastRules.impactProfile(100),
		DropBlastRules.impactProfile(250)
	TestKit.truthy(one.pillarHeight <= 20, "Lv 1 stays a light puff")
	TestKit.truthy(hundred.pillarHeight >= 40 and hundred.pillarHeight <= 60)
	TestKit.truthy(max.pillarHeight >= 100, "Lv 250 towers")
	TestKit.truthy(max.pillarWidth >= 10)
	TestKit.truthy(max.debrisReach > hundred.debrisReach and hundred.debrisReach > one.debrisReach)
	TestKit.truthy(max.pillarSeconds <= 1.2, "it collapses quickly, it is not a lingering beam")
	TestKit.truthy(max.shakeIntensity <= 1.5, "inside the camera trauma ceiling")
end

suite["counts are whole numbers, and levels clamp to 1-250"] = function()
	for _, level in { 1, 17, 63, 100, 133, 249, 250 } do
		local p = DropBlastRules.impactProfile(level)
		for _, field in { "rings", "branches", "chunks", "sparks" } do
			local v = (p :: any)[field]
			TestKit.equal(v, math.floor(v), field .. " whole at Lv " .. level)
		end
	end
	TestKit.equal(
		DropBlastRules.impactProfile(-50).shakeRadius,
		DropBlastRules.impactProfile(1).shakeRadius
	)
	TestKit.equal(DropBlastRules.impactProfile(0).level, 1)
	TestKit.equal(
		DropBlastRules.impactProfile(9999).shakeRadius,
		DropBlastRules.impactProfile(250).shakeRadius
	)
	TestKit.equal(DropBlastRules.impactProfile(9999).level, 250)
end

suite["junk levels fall back to the Lv 1 tremor and never error"] = function()
	local base = DropBlastRules.impactProfile(1)
	for _, junk in { 0 / 0, math.huge, -math.huge, "250", true, {} } do
		local p = DropBlastRules.impactProfile(junk)
		TestKit.equal(p.level, 1, "level for " .. tostring(junk))
		TestKit.equal(p.shakeRadius, base.shakeRadius)
	end
	TestKit.equal(DropBlastRules.impactProfile(nil).chunks, base.chunks)
end

suite["shake strength fades from full at the landing to nothing at the shake radius"] = function()
	local p = DropBlastRules.impactProfile(250)
	TestKit.equal(DropBlastRules.shakeStrength(p, 0), p.shakeIntensity)
	TestKit.truthy(DropBlastRules.shakeStrength(p, 30) > DropBlastRules.shakeStrength(p, 80))
	TestKit.truthy(DropBlastRules.shakeStrength(p, 80) > 0, "still felt far away at Lv 250")
	TestKit.equal(DropBlastRules.shakeStrength(p, p.shakeRadius), 0)
	TestKit.equal(DropBlastRules.shakeStrength(p, p.shakeRadius + 50), 0)
	local tremor = DropBlastRules.impactProfile(1)
	TestKit.equal(
		DropBlastRules.shakeStrength(tremor, 60),
		0,
		"a Lv 1 landing is not felt 60 studs away"
	)
	TestKit.truthy(DropBlastRules.shakeStrength(p, 60) > 0, "a Lv 250 landing is")
	for _, bad in { 0 / 0, -5, math.huge } do
		TestKit.equal(DropBlastRules.shakeStrength(p, bad), 0, "distance " .. tostring(bad))
	end
end

return suite
