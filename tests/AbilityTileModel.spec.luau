--!strict
local AbilityTileModel = require("../src/client/Hud/AbilityTileModel")
local HudStyle = require("../src/client/Hud/HudStyle")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local NAN = 0 / 0

suite["a cast punches the icon past rest and it settles"] = function()
	local slow = HudStyle.MOTION.SLOW
	local low, high = 1, 1
	for i = 0, 100 do
		local s = AbilityTileModel.punch(slow * i / 100)
		low, high = math.min(low, s), math.max(high, s)
	end
	local peak = 1 + AbilityTileModel.PUNCH_LIFT * HudStyle.MOTION.INTENSITY
	TestKit.truthy(math.abs(high - peak) < 1e-3, "up to the lift")
	TestKit.truthy(low < 1 and low > 0.96, "a slight dip as it settles")
	TestKit.equal(AbilityTileModel.punch(slow), 1, "at rest after")
	for _, bad in { -0.01, NAN, math.huge } do
		TestKit.equal(AbilityTileModel.punch(bad), 1)
	end
end

suite["a wide short box of small tiles is one row, for three abilities and AWAKEN or three alone"] = function()
	local four = AbilityTileModel.layout(4, 362, 86)
	TestKit.equal(four.size, 86, "the row's height bounds the tile")
	TestKit.truthy(four.named, "one row, big tiles: names show")
	TestKit.equal(#four.slots, 4)
	for index = 2, 4 do
		TestKit.equal(
			four.slots[index].y,
			four.slots[1].y,
			"tile " .. index .. " is on the same row"
		)
		TestKit.equal(
			four.slots[index].x - four.slots[index - 1].x,
			86 + HudStyle.SHAPE.TILE_GAP,
			"tile " .. index .. " follows one gap after the last"
		)
	end
	local three = AbilityTileModel.layout(3, 362, 86)
	TestKit.truthy(three.named, "a Vanguard's row is named too")
	TestKit.truthy(three.slots[1].x > four.slots[1].x, "fewer tiles sit centered, further in")
end

suite["the Standard column is one tile wide and icon-only"] = function()
	local column = AbilityTileModel.layout(4, 80, 338)
	TestKit.equal(column.size, 80)
	TestKit.falsy(column.named, "four rows: no names")
	for index = 1, 4 do
		TestKit.equal(column.slots[index].x, 0, "tile " .. index .. " fills the width")
	end
	TestKit.truthy(column.slots[4].y + column.size <= 338, "the last tile stays in the box")
end

suite["the touch block is 2 x 2 for four tiles, icon-only, and a lone pair is a named row"] = function()
	local block = AbilityTileModel.layout(4, 186, 152)
	TestKit.falsy(block.named, "two rows: no names")
	TestKit.equal(block.slots[1].y, block.slots[2].y, "first row")
	TestKit.equal(block.slots[3].y, block.slots[4].y, "second row")
	TestKit.truthy(block.slots[3].y > block.slots[1].y, "the second row is below")
	TestKit.truthy(block.slots[4].y + block.size <= 152, "inside the box")
	local pair = AbilityTileModel.layout(2, 186, 152)
	TestKit.truthy(pair.named, "the Duo's two tiles are one row, big enough for names")
end

suite["names need room: one row of small tiles is icon-only"] = function()
	local small = AbilityTileModel.layout(4, 240, 50)
	TestKit.equal(#small.slots, 4)
	TestKit.truthy(small.size < AbilityTileModel.NAME_MIN_TILE)
	TestKit.falsy(small.named, "too small for a name")
end

suite["tenths round up, so a tile never reads 0 while it still waits"] = function()
	TestKit.equal(AbilityTileModel.tenths(2.41), 25)
	TestKit.equal(AbilityTileModel.tenths(2.4), 24, "an exact tenth stays")
	TestKit.equal(AbilityTileModel.tenths(0.01), 1, "a sliver left still reads")
	TestKit.equal(AbilityTileModel.tenths(0), 0, "ready")
	for _, bad in { -1, NAN, math.huge, -math.huge } do
		TestKit.equal(AbilityTileModel.tenths(bad), 0, "bad " .. tostring(bad))
	end
end

suite["seconds read with one decimal under ten, whole above"] = function()
	TestKit.equal(AbilityTileModel.secondsText(24), "2.4")
	TestKit.equal(AbilityTileModel.secondsText(1), "0.1")
	TestKit.equal(AbilityTileModel.secondsText(99), "9.9")
	TestKit.equal(AbilityTileModel.secondsText(100), "10")
	TestKit.equal(AbilityTileModel.secondsText(121), "13", "12.1 s left reads 13")
end

suite["the gem's one word: AWAKEN, READY, then AWAKENED, never a number"] = function()
	TestKit.equal(AbilityTileModel.awakenLabel("charging"), "AWAKEN")
	TestKit.equal(AbilityTileModel.awakenLabel("ready"), "READY")
	TestKit.equal(AbilityTileModel.awakenLabel("active"), "AWAKENED")
end

suite["a cast flash starts bright and is gone after MOTION.FAST"] = function()
	local fast = HudStyle.MOTION.FAST
	TestKit.equal(AbilityTileModel.flash(0), math.min(1, HudStyle.MOTION.INTENSITY), "at once")
	local half = AbilityTileModel.flash(fast / 2)
	TestKit.truthy(half > 0 and half < AbilityTileModel.flash(0), "fading")
	TestKit.equal(AbilityTileModel.flash(fast), 0, "gone")
	for _, bad in { -0.01, NAN, math.huge } do
		TestKit.equal(AbilityTileModel.flash(bad), 0, "no flash for " .. tostring(bad))
	end
end

suite["a ready AWAKEN tile breathes once, then is still"] = function()
	local period = HudStyle.MOTION.READY_PERIOD
	TestKit.equal(AbilityTileModel.breath(0), 0, "starts from rest")
	TestKit.truthy(
		AbilityTileModel.breath(period / 2) > 0.99 * HudStyle.MOTION.INTENSITY,
		"peaks mid-way"
	)
	TestKit.equal(AbilityTileModel.breath(period), 0, "one breath only")
	TestKit.equal(AbilityTileModel.breath(period * 3.5), 0, "no continuous pulse")
	TestKit.equal(AbilityTileModel.breath(NAN), 0)
	TestKit.equal(AbilityTileModel.breath(-1), 0)
end

suite["a finished cooldown and a lost cost fire once, on the turn, never on a tile's first frame"] = function()
	TestKit.truthy(AbilityTileModel.rose(false, true), "the cooldown just finished")
	TestKit.falsy(AbilityTileModel.rose(true, true), "still ready: no second pop")
	TestKit.falsy(AbilityTileModel.rose(nil, true), "a tile built ready does not pop")
	TestKit.falsy(AbilityTileModel.rose(false, false), "still waiting")
	TestKit.falsy(AbilityTileModel.rose(true, false), "going on cooldown is not a finish")
end

suite["a dim and the awakened look come in over their time, both ways, and stop on the target"] = function()
	local base = HudStyle.MOTION.BASE
	local half = AbilityTileModel.toward(0, 1, base / 2, base)
	TestKit.truthy(math.abs(half - 0.5) < 1e-9, "half-way after half the time")
	TestKit.equal(
		AbilityTileModel.toward(half, 1, base, base),
		1,
		"lands on the target, no further"
	)
	TestKit.truthy(
		math.abs(AbilityTileModel.toward(1, 0, base / 4, base) - 0.75) < 1e-9,
		"and back"
	)
	TestKit.equal(AbilityTileModel.toward(0.3, 0.3, 1, base), 0.3, "nothing to do")
	TestKit.equal(AbilityTileModel.toward(0.4, 1, -1, base), 0.4, "time never runs back")
	TestKit.equal(AbilityTileModel.toward(0.4, 1, NAN, base), 1, "a bad frame snaps")
end

suite["a cast presses the tile down and back with a slight overshoot; a finish pops it up"] = function()
	local intensity = HudStyle.MOTION.INTENSITY
	local never = math.huge
	TestKit.equal(AbilityTileModel.scale(never, never), 1, "at rest")
	local low, high = 1, 1
	for i = 0, 100 do
		local s = AbilityTileModel.scale(HudStyle.MOTION.BASE * i / 100, never)
		low, high = math.min(low, s), math.max(high, s)
	end
	TestKit.truthy(
		math.abs(low - (1 - AbilityTileModel.PRESS_DEPTH * intensity)) < 1e-6,
		"down to the press depth"
	)
	TestKit.truthy(high > 1 and high < 1 + 0.02, "a slight overshoot, not a bounce")
	TestKit.equal(AbilityTileModel.scale(HudStyle.MOTION.BASE, never), 1, "back at rest")
	local pop = AbilityTileModel.scale(never, HudStyle.LIFE.POP * 0.15)
	TestKit.truthy(
		math.abs(pop - (1 + AbilityTileModel.POP_LIFT * intensity)) < 1e-6,
		"a finish pops up"
	)
	TestKit.equal(AbilityTileModel.scale(never, HudStyle.LIFE.POP), 1, "and settles")
	TestKit.equal(AbilityTileModel.scale(NAN, NAN), 1, "bad times do nothing")
end

suite["the cast pulse spreads out and fades within its window"] = function()
	local glow = HudStyle.LIFE.GLOW
	local spread0, alpha0 = AbilityTileModel.ring(0)
	TestKit.equal(spread0, 0, "starts at the tile")
	TestKit.equal(alpha0, 0, "rises from nothing")
	local spreadA, alphaA = AbilityTileModel.ring(glow * 0.15)
	local spreadB, alphaB = AbilityTileModel.ring(glow * 0.7)
	TestKit.truthy(spreadB > spreadA, "keeps spreading")
	TestKit.truthy(alphaA > alphaB and alphaB > 0, "fades as it spreads")
	local spreadEnd, alphaEnd = AbilityTileModel.ring(glow)
	TestKit.equal(spreadEnd, 0, "gone")
	TestKit.equal(alphaEnd, 0, "gone")
	local _, alphaBad = AbilityTileModel.ring(NAN)
	TestKit.equal(alphaBad, 0, "a bad time draws nothing")
end

suite["a lost cost shakes a few whole pixels both ways, then is still"] = function()
	local pop = HudStyle.LIFE.POP
	local left, right = 0, 0
	for i = 0, 100 do
		local dx = AbilityTileModel.shake(pop * i / 100)
		TestKit.equal(dx, math.round(dx), "whole pixels")
		left, right = math.min(left, dx), math.max(right, dx)
	end
	TestKit.truthy(left < 0 and right > 0, "both ways")
	TestKit.truthy(
		right <= AbilityTileModel.SHAKE_PIXELS and -left <= AbilityTileModel.SHAKE_PIXELS,
		"small"
	)
	TestKit.equal(AbilityTileModel.shake(pop), 0, "still after")
	TestKit.equal(AbilityTileModel.shake(-0.01), 0, "nothing before")
	TestKit.equal(AbilityTileModel.shake(NAN), 0)
end

suite["a name crossfades: the old one fades out, the new one fades in from half-way"] = function()
	local shows0, vis0 = AbilityTileModel.crossfade(0)
	TestKit.falsy(shows0, "the old name at the start")
	TestKit.equal(vis0, 1, "fully visible")
	local _, visMid = AbilityTileModel.crossfade(0.5)
	TestKit.equal(visMid, 0, "invisible at the switch")
	local shows1, vis1 = AbilityTileModel.crossfade(1)
	TestKit.truthy(shows1, "the new name at the end")
	TestKit.equal(vis1, 1)
	local showsBad, visBad = AbilityTileModel.crossfade(NAN)
	TestKit.falsy(showsBad, "a bad progress shows the ordinary name")
	TestKit.equal(visBad, 1)
end

suite["the cast pulse never spreads past half the tile gap"] = function()
	local gap = HudStyle.SHAPE.TILE_GAP
	for _, size in { 40, 60, 86, 120 } do
		local widest = AbilityTileModel.ringSide(size, 1) * math.sqrt(2)
		TestKit.truthy(
			widest <= size + gap + 1e-6,
			"a turned diamond stays within the gap at " .. size
		)
		TestKit.truthy(widest > size, "and still reaches past the tile edge at " .. size)
		TestKit.truthy(
			AbilityTileModel.ringSide(size, 0) * math.sqrt(2) < size,
			"it starts inside the tile at " .. size
		)
	end
	TestKit.equal(
		AbilityTileModel.ringSide(86, 2),
		AbilityTileModel.ringSide(86, 1),
		"spread is capped"
	)
	TestKit.equal(AbilityTileModel.ringSide(0 / 0, 1), 0, "a bad size draws nothing")
end

return suite
