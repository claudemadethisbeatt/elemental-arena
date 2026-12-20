--!strict
local FeedbackLook = require("../src/shared/FeedbackLook")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["a bigger hit flashes longer and throws more sparks, within limits"] = function()
	local small = FeedbackLook.hit(1, false)
	local medium = FeedbackLook.hit(9, false)
	local huge = FeedbackLook.hit(1000, false)
	TestKit.truthy(medium.flashSeconds > small.flashSeconds, "flash grows with the hit")
	TestKit.truthy(medium.sparks > small.sparks, "sparks grow with the hit")
	TestKit.equal(huge.sparks, 30, "sparks are capped")
	TestKit.equal(huge.flashSeconds, 0.25, "flash is capped")
	TestKit.equal(FeedbackLook.hit(0, false).sparks, 4, "a zero hit still shows something")
end

suite["a blocked hit is smaller than the same hit unblocked"] = function()
	local open = FeedbackLook.hit(12, false)
	local blocked = FeedbackLook.hit(12, true)
	TestKit.truthy(blocked.flashSeconds < open.flashSeconds, "shorter flash")
	TestKit.truthy(blocked.sparks < open.sparks, "fewer sparks")
	TestKit.truthy(FeedbackLook.hit(0, true).sparks >= 3, "never fewer than three sparks")
end

suite["travel time is range over speed, and never negative"] = function()
	TestKit.equal(FeedbackLook.travelSeconds(40, 80), 0.5, "40 studs at 80 per second")
	TestKit.equal(FeedbackLook.travelSeconds(-5, 80), 0, "a negative range takes no time")
	TestKit.falsy((pcall(FeedbackLook.travelSeconds, 10, 0)), "zero speed is a programmer error")
end

suite["a status is on only while its end is in the future"] = function()
	TestKit.truthy(FeedbackLook.statusOn(105, 100), "ends later")
	TestKit.falsy(FeedbackLook.statusOn(100, 100), "ends now")
	TestKit.falsy(FeedbackLook.statusOn(95, 100), "ended")
	TestKit.falsy(FeedbackLook.statusOn(nil, 100), "never set")
	TestKit.falsy(FeedbackLook.statusOn("105", 100), "not a number")
end

suite["the last combo stage streaks clearly heavier than the one before, and every streak is finite"] = function()
	local previous = FeedbackLook.swing(1, 4)
	for stage = 2, 3 do
		local look = FeedbackLook.swing(stage, 4)
		TestKit.truthy(look.length > previous.length, "longer each stage")
		TestKit.equal(look.sparks, 0, "no spark burst before the finisher")
		previous = look
	end
	local last = FeedbackLook.swing(4, 4)
	TestKit.truthy(last.length > previous.length * 1.4, "the finisher is much longer")
	TestKit.truthy(last.width > previous.width * 2, "the finisher is much wider")
	TestKit.truthy(last.seconds > previous.seconds, "the finisher lingers")
	TestKit.truthy(last.sparks > 0, "the finisher throws sparks")
	for _, stage in { -3, 0, 1, 2, 3, 4, 9, 2.7 } do
		local look = FeedbackLook.swing(stage, 4)
		TestKit.truthy(look.length > 0 and look.length < 10, "length stays small")
		TestKit.truthy(look.width > 0 and look.width < 2, "width stays small")
		TestKit.truthy(look.seconds > 0 and look.seconds < 0.5, "it is short")
	end
	TestKit.equal(FeedbackLook.swing(9, 4).sparks, last.sparks, "a stage past the last is the last")
	TestKit.equal(FeedbackLook.swing(-3, 4).length, FeedbackLook.swing(1, 4).length, "below 1 is 1")
	TestKit.equal(
		FeedbackLook.swing(1, 1).sparks,
		last.sparks,
		"a one-stage combo's only stage is the finisher"
	)
end

suite["a bigger hit nudges the camera more, up to the cap, and never past it"] = function()
	local last = -1
	for _, amount in { 0, 1, 5, 10, 14, 20 } do
		local bump = FeedbackLook.hurtBump(amount, false, false)
		TestKit.truthy(bump >= last, "monotonic in damage")
		TestKit.truthy(bump > 0 and bump <= 0.35, "within the cap")
		last = bump
	end
	TestKit.equal(FeedbackLook.hurtBump(1000, false, false), 0.35, "capped at 0.35 studs")
	TestKit.truthy(
		FeedbackLook.hurtBump(14, false, false) > FeedbackLook.hurtBump(6, false, false),
		"bigger hit"
	)
end

suite["a blocked hit nudges less than the same hit open, and reduced motion nudges nothing"] = function()
	for _, amount in { 0, 6, 12, 1000 } do
		local open = FeedbackLook.hurtBump(amount, false, false)
		local blocked = FeedbackLook.hurtBump(amount, true, false)
		TestKit.truthy(blocked > 0 and blocked < open, "blocked is a smaller bump, not none")
		TestKit.equal(FeedbackLook.hurtBump(amount, false, true), 0, "reduced: open")
		TestKit.equal(FeedbackLook.hurtBump(amount, true, true), 0, "reduced: blocked")
		TestKit.equal(FeedbackLook.landBump(amount, true), 0, "reduced: landing")
	end
end

suite["landing your own hit is a very small nudge, below any hit you take"] = function()
	local last = 0
	for _, amount in { 0, 6, 10, 30, 1000 } do
		local bump = FeedbackLook.landBump(amount, false)
		TestKit.truthy(bump >= last, "monotonic in damage")
		TestKit.truthy(bump > 0 and bump <= 0.06, "very small")
		last = bump
	end
	TestKit.truthy(
		FeedbackLook.landBump(1000, false) < FeedbackLook.hurtBump(0, false, false),
		"below the smallest hit taken"
	)
end

suite["bumps never add up past the cap, and a nudge is gone 0.15 s after the last bump"] = function()
	local shake = FeedbackLook.noShake
	TestKit.equal(FeedbackLook.shakeLevel(shake), 0, "nothing at rest")
	for _ = 1, 20 do
		shake = FeedbackLook.shakeAdd(shake, 0.3)
		TestKit.truthy(FeedbackLook.shakeLevel(shake) <= 0.35, "the level stays under the cap")
	end
	TestKit.equal(FeedbackLook.shakeLevel(shake), 0.35, "twenty bumps are the cap, not more")
	local before = FeedbackLook.shakeLevel(shake)
	shake = FeedbackLook.shakeTick(shake, 0.05)
	TestKit.truthy(FeedbackLook.shakeLevel(shake) < before, "it fades")
	shake = FeedbackLook.shakeAdd(shake, 0.1)
	TestKit.truthy(
		FeedbackLook.shakeLevel(shake) <= 0.35,
		"a bump on a fading nudge is still capped"
	)
	shake = FeedbackLook.shakeTick(shake, 0.1)
	TestKit.truthy(FeedbackLook.shakeLevel(shake) > 0, "still moving 0.1 s after the last bump")
	shake = FeedbackLook.shakeTick(shake, 0.05)
	TestKit.equal(shake, FeedbackLook.noShake, "gone 0.15 s after the last bump")
	TestKit.equal(FeedbackLook.shakeLevel(shake), 0, "and at rest")
end

suite["a bump of nothing, NaN or less changes nothing, and time never runs backwards"] = function()
	local shake = FeedbackLook.shakeAdd(FeedbackLook.noShake, 0.2)
	TestKit.equal(FeedbackLook.shakeAdd(shake, 0), shake, "zero")
	TestKit.equal(FeedbackLook.shakeAdd(shake, -1), shake, "negative")
	TestKit.equal(FeedbackLook.shakeAdd(shake, 0 / 0), shake, "NaN")
	TestKit.equal(FeedbackLook.shakeTick(shake, -5).left, shake.left, "negative time is no time")
end

suite["the offset has the length of the level and does not point the same way twice in a row"] = function()
	for step = 1, 30 do
		local x, y = FeedbackLook.shakeOffset(0.35, step)
		TestKit.truthy(math.abs(math.sqrt(x * x + y * y) - 0.35) < 1e-9, "length is the level")
		local nextX, nextY = FeedbackLook.shakeOffset(0.35, step + 1)
		TestKit.truthy(
			math.abs(x - nextX) > 1e-6 or math.abs(y - nextY) > 1e-6,
			"direction changes"
		)
	end
	local x, y = FeedbackLook.shakeOffset(0, 7)
	TestKit.equal(x, 0, "no level, no x")
	TestKit.equal(y, 0, "no level, no y")
end

return suite
