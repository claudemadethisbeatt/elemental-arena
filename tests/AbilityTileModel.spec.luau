--!strict
local AbilityTileModel = require("../src/client/Hud/AbilityTileModel")
local HudStyle = require("../src/client/Hud/HudStyle")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local NAN = 0 / 0

suite["the Desktop hotbar is one row of named tiles, for three abilities and AWAKEN or three alone"] = function()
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

suite["the meter percent never reads 100% early and survives bad input"] = function()
	TestKit.equal(AbilityTileModel.percent(0.6), "60%")
	TestKit.equal(AbilityTileModel.percent(0.999), "99%")
	TestKit.equal(AbilityTileModel.percent(1), "100%")
	TestKit.equal(AbilityTileModel.percent(0), "0%")
	TestKit.equal(AbilityTileModel.percent(2), "100%", "clamped")
	TestKit.equal(AbilityTileModel.percent(NAN), "0%")
end

suite["the AWAKEN tile says AWAKENED only while Awakened"] = function()
	TestKit.equal(AbilityTileModel.awakenLabel("charging"), "AWAKEN")
	TestKit.equal(AbilityTileModel.awakenLabel("ready"), "AWAKEN")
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

return suite
