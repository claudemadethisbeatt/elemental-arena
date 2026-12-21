--!strict
local AbilityTileModel = require("../src/client/Hud/AbilityTileModel")
local HudStyle = require("../src/client/Hud/HudStyle")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local NAN = 0 / 0

suite["the dock's wide box is a strip: slots on the band, in order, clear of the gem"] = function()
	local strip = AbilityTileModel.strip(3, true, 600, 64)
	assert(strip, "600 x 64 is a strip")
	local gem = strip.gem
	assert(gem, "a style that awakens has its gem")
	TestKit.equal(#strip.cells, 3)
	TestKit.truthy(strip.named, "names fit beside the plates")
	local slant = strip.band.height * AbilityTileModel.LEAN
	TestKit.truthy(strip.cells[1].x >= slant, "the first slot starts inside the band's slanted end")
	for index = 2, 3 do
		local before = strip.cells[index - 1]
		TestKit.truthy(
			before.x + before.width <= strip.cells[index].x,
			"slot " .. index .. " follows"
		)
	end
	local lastCell = strip.cells[3]
	TestKit.truthy(lastCell.x + lastCell.width <= gem.x, "the slots stop before the gem")
	TestKit.truthy(
		gem.x + gem.width <= 600 and gem.y >= 0 and gem.y + gem.height <= 64,
		"gem in the box"
	)
	TestKit.equal(strip.band.y, 0, "the band starts at the box's top, where the meters stand")
	TestKit.equal(gem.height, strip.band.height, "the gem is as tall as the band")
	TestKit.truthy(gem.x < strip.band.width, "the gem covers the band's right end")
	local plate = strip.plate
	TestKit.truthy(
		plate.y >= 0 and plate.y + plate.height + 5 <= strip.band.height,
		"the plate and its underline sit on the band"
	)
	-- The strip's keycap sits 2 pixels above the plate's top-left corner.
	TestKit.truthy(plate.y >= 2, "the keycap stays in the box")
	TestKit.truthy(
		plate.width - plate.height * AbilityTileModel.LEAN >= plate.height - 1,
		"a square icon fits the plate"
	)
end

suite["on the dock's 700 x 72 strip the plates are large and a name keeps room for its longest word"] = function()
	local strip = AbilityTileModel.strip(3, true, 700, 72)
	assert(strip, "the dock is a strip")
	local plate = strip.plate
	TestKit.truthy(strip.named)
	TestKit.truthy(plate.height >= 60, "the icon gets most of the band")
	local room = strip.cells[1].width - plate.x - plate.width - AbilityTileModel.COST_GAP - 2
	-- "INFERNAL" and "CRUSHING", bold at TEXT.NAME, are under 100 pixels.
	TestKit.truthy(room >= 100, "room for a word at full size: " .. room)
	TestKit.truthy(HudStyle.TEXT.NAME >= AbilityTileModel.NAME_MIN_TEXT)
	TestKit.truthy(AbilityTileModel.NAME_MIN_TEXT >= 14)
	-- The icon's punch at its peak stays inside the box, which clips it.
	local half = plate.height * 0.94 * (1 + AbilityTileModel.PUNCH_LIFT) / 2
	local middle = plate.y + plate.height / 2
	TestKit.truthy(middle - half >= 0 and middle + half <= 72, "the punch is not cut")
end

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

suite["a sweep crosses the whole plate, from off one end to off the other, and fades"] = function()
	local from, to, strength = AbilityTileModel.sweep(0, 0.35, 0.4)
	TestKit.truthy(math.abs(from + 0.4) < 1e-9 and math.abs(to) < 1e-9, "starts off the left")
	TestKit.truthy(strength > 0)
	local middle, _, middleStrength = AbilityTileModel.sweep(0.175, 0.35, 0.4)
	TestKit.truthy(middle > from and middleStrength < strength, "moves and fades")
	local last = AbilityTileModel.sweep(0.349, 0.35, 0.4)
	TestKit.truthy(last > 0.99, "leaves off the right")
	for _, at in { 0.35, -0.01, NAN } do
		local _, _, gone = AbilityTileModel.sweep(at, 0.35, 0.4)
		TestKit.equal(gone, 0)
	end
end

suite["a cast's embers fly out from the icon, stay near the plate and are gone after MOTION.SLOW"] = function()
	local slow = HudStyle.MOTION.SLOW
	for index = 1, 7 do
		local x0, y0 = AbilityTileModel.spark(index, 7, 0)
		local x1, y1, size, alpha = AbilityTileModel.spark(index, 7, slow / 2)
		TestKit.truthy(math.sqrt(x1 * x1 + y1 * y1) > math.sqrt(x0 * x0 + y0 * y0) - 0.2, "outward")
		TestKit.truthy(size > 0 and alpha > 0 and alpha < 1)
		for i = 0, 20 do
			local x, y = AbilityTileModel.spark(index, 7, slow * i / 20)
			TestKit.truthy(math.abs(x) <= 1 and math.abs(y) <= 1.2, "near")
		end
		local _, _, _, over = AbilityTileModel.spark(index, 7, slow)
		TestKit.equal(over, 0, "gone")
	end
	local _, _, _, bad = AbilityTileModel.spark(1, 0, 0)
	TestKit.equal(bad, 0, "no pool, no embers")
end

suite["the resting shine passes once in a while and parks off the rule between"] = function()
	local period, pass = AbilityTileModel.SHINE_PERIOD, AbilityTileModel.SHINE_PASS
	TestKit.truthy(math.abs(AbilityTileModel.shine(0) + AbilityTileModel.FLOW_BAND) < 1e-9)
	TestKit.truthy(AbilityTileModel.shine(pass / 2) < 1, "on its way")
	TestKit.equal(AbilityTileModel.shine(pass), 1, "parked")
	TestKit.equal(AbilityTileModel.shine(period * 0.99), 1, "still parked")
	TestKit.truthy(math.abs(AbilityTileModel.shine(period) - AbilityTileModel.shine(0)) < 1e-9)
	TestKit.equal(AbilityTileModel.shine(NAN), 1)
end

suite["a strip without AWAKEN runs the band the whole width; square boxes are not strips"] = function()
	local strip = AbilityTileModel.strip(3, false, 600, 64)
	assert(strip, "still a strip")
	TestKit.equal(strip.gem, nil, "no gem")
	TestKit.equal(strip.band.width, 600)
	local lastCell = strip.cells[3]
	TestKit.truthy(
		lastCell.x + lastCell.width <= 600 - strip.band.height * AbilityTileModel.LEAN,
		"inside"
	)
	TestKit.equal(AbilityTileModel.strip(3, true, 186, 152), nil, "the 2 x 2 block")
	TestKit.equal(AbilityTileModel.strip(3, true, 80, 338), nil, "the column")
	TestKit.equal(AbilityTileModel.strip(0, true, 600, 64), nil, "nothing to show")
	TestKit.equal(AbilityTileModel.strip(3, true, NAN, 84), nil, "a bad box")
	TestKit.equal(
		AbilityTileModel.strip(8, true, 600, 64),
		nil,
		"eight slots are too narrow for a plate and a cost: square tiles instead"
	)
	for count = 1, 5 do
		local each = AbilityTileModel.strip(count, true, 600, 64)
		if each then
			local plate = each.plate
			TestKit.truthy(
				plate.x + plate.width + AbilityTileModel.COST_GAP + AbilityTileModel.COST_WIDTH
					<= each.cells[1].width,
				count .. " slots: the plate and the cost fit each slot"
			)
		end
	end
	TestKit.truthy(
		AbilityTileModel.strip(4, true, 600, 64) ~= nil,
		"a four-ability style still gets the strip"
	)
end

suite["a touch tile's plate leaves room for the keycap, the underline, and the name when named"] = function()
	local under = AbilityTileModel.UNDERLINE_GAP + AbilityTileModel.UNDERLINE
	for _, size in { 60, 73, 80, 90 } do
		local plain = AbilityTileModel.tilePlate(size, false)
		TestKit.truthy(plain.y + plain.height + under <= size, "underline fits at " .. size)
		local named = AbilityTileModel.tilePlate(size, true)
		TestKit.truthy(
			named.y
					+ named.height
					+ under
					+ AbilityTileModel.NAME_GAP
					+ AbilityTileModel.NAME_HEIGHT
				<= size,
			"the name fits at " .. size
		)
		-- The keycap is centered on the plate's top edge.
		TestKit.truthy(
			plain.y >= HudStyle.SHAPE.KEYCAP / 2,
			"the keycap is inside the tile at " .. size
		)
		TestKit.equal(plain.width, size, "the plate spans the tile")
	end
end

suite["the gem's fill is solid up to the level with a hard step, and its keypoints are in order"] = function()
	local function check(level: number, solidAt: number?, clearAt: number?)
		local steps = AbilityTileModel.riseSteps(level)
		TestKit.equal(steps[1][1], 0, "starts at time 0")
		TestKit.equal(steps[#steps][1], 1, "ends at time 1")
		for index = 2, #steps do
			TestKit.truthy(steps[index][1] > steps[index - 1][1], "times strictly increase")
		end
		local function at(time: number): number
			for index = 2, #steps do
				local a, b = steps[index - 1], steps[index]
				if time <= b[1] then
					return a[2] + (b[2] - a[2]) * (time - a[1]) / (b[1] - a[1])
				end
			end
			return steps[#steps][2]
		end
		if solidAt then
			TestKit.equal(at(solidAt), 0, "solid at " .. solidAt .. " for " .. level)
		end
		if clearAt then
			TestKit.equal(at(clearAt), 1, "clear at " .. clearAt .. " for " .. level)
		end
	end
	check(0.4, 0.39, 0.42)
	check(0.7, 0.69, 0.72)
	check(0, nil, 0)
	check(1, 1, nil)
	check(0.0001, nil, 0.01)
	check(0.9999, 0.99, nil)
	check(NAN, nil, 0.5)
	check(2, 0.5, nil)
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

suite["the awakened band slides along the rule, off one end to off the other, and repeats"] = function()
	local band = AbilityTileModel.FLOW_BAND
	local period = AbilityTileModel.FLOW_PERIOD
	TestKit.truthy(math.abs(AbilityTileModel.flow(0) + band) < 1e-9, "enters from off the left")
	TestKit.truthy(
		AbilityTileModel.flow(period * 0.5) > AbilityTileModel.flow(period * 0.25),
		"moves right"
	)
	TestKit.truthy(AbilityTileModel.flow(period * 0.999) > 0.99, "leaves off the right")
	TestKit.truthy(
		math.abs(AbilityTileModel.flow(period * 2.25) - AbilityTileModel.flow(period * 0.25)) < 1e-9,
		"repeats"
	)
	TestKit.equal(AbilityTileModel.flow(NAN), -band, "a bad time parks it off the rule")
end

suite["the Awakened line's glow rises and falls slowly, within 0 to 1"] = function()
	local period = HudStyle.MOTION.READY_PERIOD
	TestKit.equal(AbilityTileModel.glow(0), 0, "starts dark")
	TestKit.truthy(AbilityTileModel.glow(period / 2) > 0.99 * HudStyle.MOTION.INTENSITY, "peaks")
	TestKit.truthy(AbilityTileModel.glow(period) < 1e-9, "and falls back")
	TestKit.equal(AbilityTileModel.glow(NAN), 0)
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
