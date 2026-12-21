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
	for _, box in { { 300, 40 }, { 180, 26 }, { 120, 20 }, { 40, 12 } } do
		local width, height = box[1], box[2]
		local look = EnergyLook.layout(width, height)
		local where = `{width} x {height}`
		local over = (look.tickHeight - look.railHeight) / 2
		TestKit.truthy(look.railY - over >= 0, `marks start inside the box at {where}`)
		TestKit.truthy(
			look.railY + look.railHeight + over <= height,
			`marks end inside the box at {where}`
		)
		TestKit.truthy(look.railX + look.railWidth <= width, `the rail ends at the edge at {where}`)
		TestKit.truthy(look.railWidth >= 1 and look.stripes >= 2, `a rail to draw at {where}`)
		TestKit.truthy(look.tickHeight > look.railHeight, `marks taller than the rail at {where}`)
	end
	local desktop = EnergyLook.layout(300, 40)
	TestKit.equal(desktop.railHeight, 7, "a thin rail on the dock")
	TestKit.truthy(desktop.railY + desktop.railHeight >= 40 - 5, "the rail sits low, on the strip")
	TestKit.truthy(desktop.railX > desktop.labelX, "the label sits between the value and the rail")
	TestKit.truthy(
		desktop.number > EnergyLook.layout(180, 26).number,
		"a bigger value on a bigger box"
	)
	local broken = EnergyLook.layout(0 / 0, math.huge)
	TestKit.truthy(broken.railWidth >= 1 and broken.number >= 1, "a broken box still draws")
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
