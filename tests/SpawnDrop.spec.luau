--!strict
local SpawnDropRules = require("../src/shared/SpawnDropRules")
local TestKit = require("./TestKit")
local UltRules = require("../src/shared/UltRules")

local suite: TestKit.Suite = {}

suite["open sky drops from the full height, inside the 140-180 stud window"] = function()
	local h = SpawnDropRules.dropHeight(nil)
	TestKit.equal(h, SpawnDropRules.DROP_HEIGHT)
	TestKit.truthy(h ~= nil and h >= 140 and h <= 180, "drop height window")
	TestKit.equal(SpawnDropRules.dropHeight(math.huge), SpawnDropRules.DROP_HEIGHT)
end

suite["a ceiling shortens the drop, keeps a margin below it, and skips it when there is no room"] = function()
	TestKit.equal(SpawnDropRules.dropHeight(100), 100 - SpawnDropRules.CEILING_MARGIN)
	TestKit.equal(
		SpawnDropRules.dropHeight(
			SpawnDropRules.MIN_DROP_HEIGHT + SpawnDropRules.CEILING_MARGIN - 1
		),
		nil
	)
	TestKit.equal(SpawnDropRules.dropHeight(5), nil, "an indoor spawn does not drop")
	TestKit.equal(
		SpawnDropRules.dropHeight(0 / 0),
		SpawnDropRules.DROP_HEIGHT,
		"NaN reads as unknown: open"
	)
end

suite["the fall cap is the steady dive speed up high and rises smoothly to the slam speed at the ground"] = function()
	TestKit.equal(SpawnDropRules.fallCap(160), SpawnDropRules.DIVE_FALL_SPEED)
	TestKit.equal(
		SpawnDropRules.fallCap(SpawnDropRules.SLAM_RAMP_HEIGHT),
		SpawnDropRules.DIVE_FALL_SPEED
	)
	TestKit.equal(SpawnDropRules.fallCap(0), SpawnDropRules.SLAM_FALL_SPEED)
	TestKit.equal(
		SpawnDropRules.fallCap(-5),
		SpawnDropRules.SLAM_FALL_SPEED,
		"below the ground clamps"
	)
	local previous = SpawnDropRules.fallCap(SpawnDropRules.SLAM_RAMP_HEIGHT)
	for height = SpawnDropRules.SLAM_RAMP_HEIGHT - 1, 0, -1 do
		local cap = SpawnDropRules.fallCap(height)
		TestKit.truthy(cap >= previous, "never slows on the way down at " .. height)
		previous = cap
	end
	TestKit.truthy(
		SpawnDropRules.fallCap(35)
			< (SpawnDropRules.DIVE_FALL_SPEED + SpawnDropRules.SLAM_FALL_SPEED) / 2,
		"ease-in: most of the extra speed comes late"
	)
	TestKit.equal(SpawnDropRules.fallCap(nil), SpawnDropRules.DIVE_FALL_SPEED, "no ground found")
	TestKit.equal(SpawnDropRules.fallCap(0 / 0), SpawnDropRules.DIVE_FALL_SPEED)
end

suite["the slam amount runs 0 at the steady dive speed to 1 at slam speed and survives junk"] = function()
	TestKit.equal(SpawnDropRules.slamAmount(SpawnDropRules.DIVE_FALL_SPEED), 0)
	TestKit.equal(SpawnDropRules.slamAmount(SpawnDropRules.SLAM_FALL_SPEED), 1)
	TestKit.equal(SpawnDropRules.slamAmount(500), 1)
	TestKit.equal(SpawnDropRules.slamAmount(-10), 0)
	TestKit.equal(SpawnDropRules.slamAmount(0 / 0), 0)
	TestKit.truthy(SpawnDropRules.slamAmount(100) > 0 and SpawnDropRules.slamAmount(100) < 1)
end

suite["landing is ground contact only, and no ground below never counts"] = function()
	TestKit.truthy(SpawnDropRules.hasLanded(3.0), "standing")
	TestKit.truthy(
		SpawnDropRules.hasLanded(SpawnDropRules.GROUND_CONTACT_HEIGHT),
		"at the contact height"
	)
	TestKit.falsy(SpawnDropRules.hasLanded(40), "still in the air")
	TestKit.falsy(SpawnDropRules.hasLanded(nil), "no ground found")
end

suite["the timings keep the dive safe: timeout bounds the invulnerability and the landing pose holds 0.65-0.9 s"] = function()
	TestKit.truthy(
		SpawnDropRules.INVULNERABLE_DIVE_SECONDS > SpawnDropRules.DIVE_TIMEOUT_SECONDS,
		"covers the whole dive"
	)
	TestKit.truthy(
		SpawnDropRules.LANDING_HOLD_SECONDS >= 0.65 and SpawnDropRules.LANDING_HOLD_SECONDS <= 0.9,
		"hold"
	)
	local fallSeconds = SpawnDropRules.DROP_HEIGHT / SpawnDropRules.DIVE_FALL_SPEED
	TestKit.truthy(
		fallSeconds < SpawnDropRules.DIVE_TIMEOUT_SECONDS,
		"a normal dive finishes well before the timeout"
	)
end

suite["aura tier follows level: Lv1/99 burst, Lv100/249 vortex, Lv250 boss, junk is burst"] = function()
	TestKit.equal(SpawnDropRules.auraTier(1), "Burst")
	TestKit.equal(SpawnDropRules.auraTier(99), "Burst")
	TestKit.equal(SpawnDropRules.auraTier(100), "Vortex")
	TestKit.equal(SpawnDropRules.auraTier(249), "Vortex")
	TestKit.equal(SpawnDropRules.auraTier(250), "Boss")
	TestKit.equal(SpawnDropRules.auraTier("junk"), "Burst")
end

suite["the FOV pull-back widens with speed and stays within 0-14 degrees"] = function()
	TestKit.equal(SpawnDropRules.fovPullback(0), 0)
	TestKit.truthy(SpawnDropRules.fovPullback(50) < SpawnDropRules.fovPullback(100), "monotonic")
	TestKit.equal(SpawnDropRules.fovPullback(1e6), 14)
	TestKit.equal(SpawnDropRules.fovPullback(0 / 0), 0)
	TestKit.equal(SpawnDropRules.fovPullback(-30), 0)
end

suite["the shockwave arrives after the beam is released, later with distance, and never before the charge"] = function()
	for _, weight in { "Heavy", "Light" } do
		local w: UltRules.Weight = if weight == "Heavy" then "Heavy" else "Light"
		TestKit.equal(UltRules.shockDelay(w, 0), UltRules.chargeSeconds(w))
		TestKit.truthy(
			UltRules.shockDelay(w, 60) > UltRules.shockDelay(w, 10),
			"farther victims react later"
		)
		TestKit.equal(
			UltRules.shockDelay(w, -5),
			UltRules.chargeSeconds(w),
			"negative distance clamps"
		)
		TestKit.equal(
			UltRules.shockDelay(w, 0 / 0),
			UltRules.chargeSeconds(w),
			"NaN distance clamps"
		)
	end
	TestKit.truthy(
		UltRules.chargeSeconds("Heavy") > UltRules.chargeSeconds("Light"),
		"Heavy charges longer"
	)
end

suite["the first drop is only for a fighter who has not joined in"] = function()
	local may = SpawnDropRules.mayStillDrop
	TestKit.truthy(may(nil, nil, nil, 0), "before Combat published anything")
	TestKit.truthy(may("Idle", 100, 100, SpawnDropRules.PENDING_LEASH_STUDS))
	TestKit.falsy(may("Attacking", 100, 100, 0), "swinging")
	TestKit.falsy(may("Stunned", 100, 100, 0), "hit")
	TestKit.falsy(may("Idle", 99, 100, 0), "hurt")
	TestKit.falsy(may("Idle", 100, 100, SpawnDropRules.PENDING_LEASH_STUDS + 1), "walked off")
	TestKit.falsy(may("Idle", 100, 100, 0 / 0), "a bad distance")
end

return suite
