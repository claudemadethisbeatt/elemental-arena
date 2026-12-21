--!strict

local EnergyLook = require("../src/client/Hud/EnergyLook")
local HudMotion = require("../src/client/Hud/HudMotion")
local HudStyle = require("../src/client/Hud/HudStyle")
local TestKit = require("./TestKit")

local LIFE = HudStyle.LIFE
local MOTION = HudStyle.MOTION

local suite: TestKit.Suite = {}

suite["the first value seen is no change, and moves under a whole point are not events"] = function()
	local track = EnergyLook.new()
	TestKit.equal(EnergyLook.step(track, 40, 0.016), nil, "first sight")
	TestKit.equal(EnergyLook.step(track, 40.6, 0.016), nil, "regeneration under a point")
	TestKit.equal(EnergyLook.step(track, 39.4, 0.016), nil, "the estimate settling down a little")
	TestKit.equal(EnergyLook.glow(track), 0, "no glow")
	TestKit.equal(EnergyLook.ghost(track), nil, "no ghost")
end

suite["a whole point up is a gain, a whole point down is a spend"] = function()
	local track = EnergyLook.new()
	EnergyLook.step(track, 40, 0.016)
	TestKit.equal(EnergyLook.step(track, 41, 0.016), "gain", "one point up")
	TestKit.equal(EnergyLook.step(track, 41.5, 0.016), nil, "counted from the last gain")
	TestKit.equal(EnergyLook.step(track, 42, 0.016), "gain", "the next point")
	TestKit.equal(EnergyLook.step(track, 17, 0.016), "spend", "a cast's cost")
end

suite["nothing published resets, and the value seen next is no change again"] = function()
	local track = EnergyLook.new()
	EnergyLook.step(track, 80, 0.016)
	TestKit.equal(EnergyLook.step(track, nil, 0.016), nil, "unpublished")
	TestKit.equal(EnergyLook.step(track, 0, 0.016), nil, "a respawn's empty bar is not a spend")
	TestKit.equal(EnergyLook.step(track, 0 / 0, 0.016), nil, "NaN is not a value")
	TestKit.equal(EnergyLook.step(track, 30, 0.016), nil, "and resets like nil")
end

suite["forgetting ends a running glow and ghost, so a new life shows neither"] = function()
	local track = EnergyLook.new()
	EnergyLook.step(track, 50, 0.016)
	EnergyLook.step(track, 60, 0.016)
	EnergyLook.step(track, 40, 0.016)
	TestKit.truthy(track.glow < 1 and track.spend < 1, "a gain and a spend are running")
	EnergyLook.forget(track)
	TestKit.equal(track.glow, math.huge, "the glow is over")
	TestKit.equal(track.spend, math.huge, "the ghost is over")
	TestKit.equal(EnergyLook.step(track, 90, 0.016), nil, "the next value is a first value")
	EnergyLook.step(track, 90, 0.016)
	EnergyLook.step(track, nil, 0.016)
	TestKit.equal(track.glow, math.huge, "nothing published ends them too")
end

suite["a gain flashes a short glow that fades out"] = function()
	local track = EnergyLook.new()
	EnergyLook.step(track, 10, 0.016)
	EnergyLook.step(track, 11, 0.016)
	TestKit.equal(EnergyLook.glow(track), 0, "a fresh pulse starts dark")
	EnergyLook.step(track, 11, LIFE.GLOW * 0.15)
	TestKit.truthy(EnergyLook.glow(track) > 0.95, "at its peak after the rise")
	EnergyLook.step(track, 11, LIFE.GLOW)
	TestKit.equal(EnergyLook.glow(track), 0, "gone after GLOW")
end

suite["steady charging merges into a steady soft glow, never back to dark"] = function()
	local track = EnergyLook.new()
	local value = 0
	EnergyLook.step(track, value, 0.016)
	local lowest = 1
	for frame = 1, 120 do
		-- One point every other frame, like a fast charge.
		if frame % 2 == 0 then
			value += 1
		end
		EnergyLook.step(track, value, 0.016)
		if frame > 10 then
			lowest = math.min(lowest, EnergyLook.glow(track))
		end
	end
	TestKit.truthy(lowest > 0.4, "never falls far under the soft level: " .. lowest)
	TestKit.truthy(EnergyLook.glow(track) < 0.6, "held soft, not at the peak")
end

suite["a merged gain lifts a fading glow to the soft level, keeps a bright one"] = function()
	local fading = LIFE.GLOW * 0.8
	TestKit.truthy(HudMotion.pulse(fading, LIFE.GLOW) < 0.5, "the test point is under SOFT")
	local lifted = EnergyLook.mergeGlow(fading)
	TestKit.truthy(
		math.abs(HudMotion.pulse(lifted, LIFE.GLOW) - 0.5) < 1e-6,
		"lifted to exactly SOFT"
	)
	TestKit.equal(
		EnergyLook.mergeGlow(LIFE.GLOW * 0.2),
		LIFE.GLOW * 0.2,
		"a bright glow keeps going"
	)
	TestKit.equal(
		EnergyLook.mergeGlow(LIFE.GLOW * 0.05),
		LIFE.GLOW * 0.05,
		"a rising glow keeps rising"
	)
	TestKit.equal(EnergyLook.mergeGlow(math.huge), 0, "a quiet bar starts fresh")
end

suite["a spend leaves the spent stretch, which holds, then shrinks away by SLOW"] = function()
	local track = EnergyLook.new()
	EnergyLook.step(track, 60, 0.016)
	EnergyLook.step(track, 25, 0.016)
	TestKit.equal(EnergyLook.ghost(track), 60, "held at what there was")
	TestKit.truthy(EnergyLook.flash(track) < 0.01, "the number's flash starts")
	EnergyLook.step(track, 25, 0.05)
	TestKit.equal(EnergyLook.ghost(track), 60, "still held")
	TestKit.truthy(EnergyLook.flash(track) > 0.5, "the number flashes")
	EnergyLook.step(track, 25, 0.15)
	local mid = EnergyLook.ghost(track) :: number
	TestKit.truthy(mid < 60 and mid > 25, "shrinking: " .. mid)
	EnergyLook.step(track, 25, MOTION.SLOW)
	TestKit.equal(EnergyLook.ghost(track), nil, "gone")
	TestKit.equal(EnergyLook.flash(track), 0, "the flash is over")
end

suite["a second spend while the first trails keeps the higher top"] = function()
	local track = EnergyLook.new()
	EnergyLook.step(track, 90, 0.016)
	EnergyLook.step(track, 60, 0.016)
	EnergyLook.step(track, 30, 0.02)
	TestKit.equal(EnergyLook.ghost(track), 90, "the trail starts from the first top")
end

suite["a cost mark is lost only when it goes from affordable to not"] = function()
	TestKit.truthy(EnergyLook.lost(true, false), "went out of reach")
	TestKit.falsy(EnergyLook.lost(nil, false), "first seen")
	TestKit.falsy(EnergyLook.lost(false, false), "was already out of reach")
	TestKit.falsy(EnergyLook.lost(false, true), "came into reach")
	TestKit.falsy(EnergyLook.lost(true, true), "still in reach")
end

suite["the flow is faster and brighter while charging, a little more while Awakened"] = function()
	local restSpeed, restAlpha = EnergyLook.flow(false, false)
	local chargeSpeed, chargeAlpha = EnergyLook.flow(true, false)
	local awakeSpeed, awakeAlpha = EnergyLook.flow(false, true)
	TestKit.truthy(chargeSpeed > restSpeed and chargeAlpha > restAlpha, "charging")
	TestKit.truthy(awakeSpeed > restSpeed and awakeAlpha > restAlpha, "Awakened")
	TestKit.truthy(restAlpha < 0.35, "light at rest")
end

suite["the layout keeps the rail low and every part inside the box"] = function()
	for _, box in { { 350, 48 }, { 180, 26 }, { 120, 20 }, { 40, 12 } } do
		local width, height = box[1], box[2]
		local look = EnergyLook.layout(width, height, 100)
		local where = `{width} x {height}`
		TestKit.truthy(
			look.tickY - look.tickHeight / 2 >= 0,
			`marks start inside the box at {where}`
		)
		TestKit.truthy(
			look.tickY + look.tickHeight / 2 <= height,
			`marks end inside the box at {where}`
		)
		TestKit.equal(look.railWidth, width, `the rail spans the box at {where}`)
		TestKit.equal(look.railY + look.railHeight, height, `the rail on the strip at {where}`)
		TestKit.truthy(look.stripes >= 2, `stripes at {where}`)
		TestKit.truthy(look.tickHeight > look.railHeight, `marks taller than the rail at {where}`)
		TestKit.truthy(look.row <= height - look.tickHeight, `text above the marks at {where}`)
	end
	local broken = EnergyLook.layout(0 / 0, math.huge, 100)
	TestKit.truthy(broken.railWidth >= 1 and broken.number >= 1, "a broken box still draws")
end

suite["the row fits the label, the value and its maximum on both boxes"] = function()
	for _, box in { { 350, 48 }, { 180, 26 } } do
		local look = EnergyLook.layout(box[1], box[2], 100)
		local where = `{box[1]} x {box[2]}`
		-- Three digits and "/100" at 0.6 of the text size a character.
		TestKit.truthy(look.numberWidth >= 3 * 0.6 * look.number, `"100" fits at {where}`)
		TestKit.truthy(look.maxWidth >= 4 * 0.6 * look.maxSize, `"/100" fits at {where}`)
		TestKit.truthy(look.maxX + look.maxWidth < box[1], `ends inside the box at {where}`)
		TestKit.truthy(look.numberX + look.numberWidth <= look.maxX, `no overlap at {where}`)
		TestKit.truthy(look.labelX + look.labelWidth < look.chargeX, `cue after label at {where}`)
		TestKit.truthy(
			look.chargeX + look.chargeWidth < look.numberX,
			`cue before value at {where}`
		)
		TestKit.truthy(look.mark < look.labelX, `mark before label at {where}`)
		TestKit.truthy(look.maxSize < look.number, `a small maximum at {where}`)
		TestKit.truthy(look.number <= look.row and look.labelSize <= look.row, `rows at {where}`)
	end
	local desktop = EnergyLook.layout(350, 48, 100)
	TestKit.equal(desktop.railHeight, 10, "a thick rail on the dock")
	TestKit.truthy(desktop.labelSize >= 16, "a large label")
	TestKit.equal(desktop.number, 28, "a big value")
	TestKit.equal(desktop.chargeText, "CHARGING >>>", "the word where it fits")
	TestKit.equal(EnergyLook.layout(180, 26, 100).chargeText, ">>>", "chevrons where it does not")
end

suite["the number counts with the fill and is exact at rest"] = function()
	TestKit.equal(EnergyLook.count(1, 0.85, 85, 100), 100, "still where the fill is")
	TestKit.equal(EnergyLook.count(0.904, 0.85, 85, 100), 90, "on the way down")
	TestKit.equal(EnergyLook.count(0.853, 0.85, 85, 100), 85, "arrived")
	TestKit.equal(EnergyLook.count(0.29, 0.29, 29, 100), 29, "no float error at rest")
	TestKit.equal(EnergyLook.count(0.4, 0.407, 40.7, 100), 40, "never over what there is")
end

suite["the sheen crosses the fill in whole steps and wraps"] = function()
	local start = EnergyLook.sheen(0)
	local middle = EnergyLook.sheen(EnergyLook.SHEEN_PERIOD / 2)
	TestKit.truthy(start < -0.65, "starts off the fill")
	TestKit.truthy(math.abs(middle) < 0.02, "halfway")
	TestKit.truthy(EnergyLook.sheen(EnergyLook.SHEEN_PERIOD * 0.999) > 0.65, "leaves the fill")
	TestKit.equal(EnergyLook.sheen(EnergyLook.SHEEN_PERIOD), start, "wraps")
	TestKit.equal(EnergyLook.sheen(0.001), start, "no write under a step")
	TestKit.equal(EnergyLook.sheen(0 / 0), EnergyLook.sheen(0), "a bad clock")
end

suite["stripes are spaced along the bar and clipped to the fill"] = function()
	local left, width = EnergyLook.stripe(1, 5, 0, 100, 100, 3)
	TestKit.equal(left, 0, "the first at the start")
	TestKit.equal(width, 3, "full width inside the fill")
	left, width = EnergyLook.stripe(3, 5, 0.5, 100, 100, 3)
	TestKit.equal(left, 50, "spacing and drift")
	left, width = EnergyLook.stripe(3, 5, 0.5, 100, 51, 3)
	TestKit.equal(width, 1, "cut at the fill's end")
	left, width = EnergyLook.stripe(4, 5, 0, 100, 30, 3)
	TestKit.equal(width, 0, "past the fill: hidden")
	left, width = EnergyLook.stripe(1, 5, 0 / 0, 100, 30, 3)
	TestKit.equal(width, 0, "a bad phase: hidden")
end

suite["Awakened only while the published end is ahead"] = function()
	TestKit.truthy(EnergyLook.awakened(110, 100), "ahead")
	TestKit.falsy(EnergyLook.awakened(90, 100), "past")
	TestKit.falsy(EnergyLook.awakened(nil, 100), "unpublished")
	TestKit.falsy(EnergyLook.awakened("110", 100), "malformed")
	TestKit.falsy(EnergyLook.awakened(math.huge, 100), "infinite")
end

return suite
