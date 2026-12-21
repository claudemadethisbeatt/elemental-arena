--!strict

local HudShapes = require("../src/client/Hud/HudShapes")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function near(actual: number, expected: number, message: string)
	TestKit.truthy(
		math.abs(actual - expected) < 1e-6,
		string.format("%s: expected %.4f, got %.4f", message, expected, actual)
	)
end

-- Where the left and right sides of a rotated slab cross the horizontal line at height `y` (screen coordinates, y
-- down, rotation clockwise): the edges a viewer sees once the bar's CanvasGroup clips the rest.
local function edgesAt(slab: HudShapes.Slab, y: number): (number, number)
	local angle = math.rad(slab.rotation)
	local cos, sin = math.cos(angle), math.sin(angle)
	local function sideX(sign: number): number
		-- A point on the side: center + sign * half width along the frame's x axis, then along its y axis.
		local baseX = slab.x + sign * (slab.width / 2) * cos
		local baseY = slab.y + sign * (slab.width / 2) * sin
		local t = (y - baseY) / cos
		return baseX - t * sin
	end
	return sideX(-1), sideX(1)
end

suite["a slab's sides are the bar's slanted ends: the bottom spans [left, left+span], the top is shifted by the slant"] = function()
	for _, case in { { 14, 8, 0, 200 }, { 8, 5, 30, 50 }, { 24, 14, 12.5, 300 } } do
		local height, slant, left, span = case[1], case[2], case[3], case[4]
		local slab = HudShapes.slab(height, slant, left, span)
		local bottomL, bottomR = edgesAt(slab, height)
		near(bottomL, left, "bottom left")
		near(bottomR, left + span, "bottom right")
		local topL, topR = edgesAt(slab, 0)
		near(topL, left + slant, "top left")
		near(topR, left + span + slant, "top right")
	end
end

suite["a slab is tall enough that its short ends never show inside the bar"] = function()
	local height, slant = 14, 8.4
	local slab = HudShapes.slab(height, slant, 0, 300)
	local angle = math.rad(slab.rotation)
	-- The lowest point of the top short end, above the center, must be at or above the bar's top (y = 0).
	local lowest = slab.y - (slab.height / 2) * math.cos(angle) + (slab.width / 2) * math.sin(angle)
	TestKit.truthy(lowest <= 0, "the top end is clipped away")
end

suite["no slant is a plain rectangle, and no span draws nothing"] = function()
	local flat = HudShapes.slab(10, 0, 5, 40)
	near(flat.rotation, 0, "upright")
	near(flat.width, 40, "full width")
	near(flat.x, 25, "centered on the stretch")
	TestKit.equal(HudShapes.slab(10, 6, 0, 0).width, 0, "empty")
	TestKit.equal(HudShapes.slab(10, 6, 0, -5).width, 0, "a negative span is empty, not inverted")
	near(HudShapes.span(100, 8), 92, "the slant takes its share of the width")
	TestKit.equal(HudShapes.span(5, 8), 0, "never negative")
end

suite["cells divide the span evenly with the gaps between them"] = function()
	local cells = HudShapes.cells(100, 10, 2)
	TestKit.equal(#cells, 10, "ten cells")
	near(cells[1].left, 0, "the first starts at the start")
	near(cells[1].span, 8.2, "each is (100 - 9 gaps of 2) / 10")
	near(cells[2].left - (cells[1].left + cells[1].span), 2, "one gap apart")
	near(cells[10].left + cells[10].span, 100, "the last ends at the end")
	TestKit.equal(#HudShapes.cells(50, 1, 4), 1, "one cell is the whole bar")
	near(HudShapes.cells(50, 1, 4)[1].span, 50, "and spans it")
end

suite["a grid picks the arrangement with the largest square tile"] = function()
	local row = HudShapes.grid(4, 362, 86, 6)
	TestKit.equal(row.columns, 4, "a hotbar box is one row")
	near(row.tile, 86, "tiles as tall as the bar")
	local block = HudShapes.grid(4, 186, 152, 6)
	TestKit.equal(block.columns, 2, "a squarish box is 2 x 2")
	TestKit.equal(block.rows, 2, "two rows")
	near(block.tile, 73, "(152 - 6) / 2")
	local column = HudShapes.grid(4, 80, 338, 6)
	TestKit.equal(column.columns, 1, "a tall box is one column")
	near(column.tile, 80, "as wide as the box")
	local three = HudShapes.grid(3, 186, 152, 6)
	TestKit.equal(three.columns, 2, "three tiles in a squarish box: two and one")
	near(block.width, 2 * 73 + 6, "the block's own width")
end

suite["tiles sit inside the box, centered, and a short last row is centered"] = function()
	local width, height = 186, 152
	local grid = HudShapes.grid(3, width, height, 6)
	for index = 1, 3 do
		local x, y = HudShapes.tile(grid, index, 3, width, height)
		TestKit.truthy(
			x >= -1e-9 and x + grid.tile <= width + 1e-9,
			"inside horizontally " .. index
		)
		TestKit.truthy(y >= -1e-9 and y + grid.tile <= height + 1e-9, "inside vertically " .. index)
	end
	local x1 = HudShapes.tile(grid, 1, 3, width, height)
	local x2 = HudShapes.tile(grid, 2, 3, width, height)
	local x3 = HudShapes.tile(grid, 3, 3, width, height)
	near(x2 - x1, grid.tile + 6, "neighbours one gap apart")
	near(x3 + grid.tile / 2, width / 2, "the lone tile of the last row is centered")
end

return suite
