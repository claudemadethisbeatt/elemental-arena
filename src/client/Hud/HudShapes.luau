--!strict
--[[
	The geometry behind the HUD's shapes, without a screen, so Lune can check it.

	Roblox UI has no skew, so a slanted bar (a parallelogram, the HUD's signature shape) is drawn as a tall frame,
	rotated a little, inside a CanvasGroup that clips it to the bar's height: the rotated frame's long sides become the
	bar's slanted ends. `slab` gives that frame's center, size and rotation for any stretch of the bar, so a track, a
	fill and the cells of a gauge are all the same call. `grid` picks how a set of square tiles fills a box (a hotbar
	row, a 2 x 2 phone block, a column).
]]

export type Slab = {
	-- Center of the rotated frame, in pixels from the bar's top-left (set AnchorPoint to 0.5, 0.5).
	x: number,
	y: number,
	width: number,
	height: number,
	-- Degrees, clockwise (Roblox's Rotation).
	rotation: number,
}

export type Grid = {
	columns: number,
	rows: number,
	tile: number,
	gap: number,
	width: number,
	height: number,
}

local HudShapes = {}

-- The frame that draws the stretch [left, left + span] (pixels along the bar's bottom edge) of a bar `height` tall
-- whose top edge is shifted right by `slant` pixels. The stretch's top runs from left + slant to left + slant + span.
-- A span of 0 or less gives a frame of no width (nothing drawn).
function HudShapes.slab(height: number, slant: number, left: number, span: number): Slab
	assert(height > 0, "a slanted bar needs a height")
	local angle = math.atan(slant / height)
	local cos, sin = math.cos(angle), math.sin(angle)
	local width = math.max(0, span) * cos
	return {
		x = left + slant / 2 + math.max(0, span) / 2,
		y = height / 2,
		width = width,
		-- Long enough that the frame's short ends stay outside the clip at every point of its width.
		height = (height + width * sin) / cos + 2,
		rotation = math.deg(angle),
	}
end

-- The usable length of a bar `width` wide: its slanted ends need `slant` pixels between them.
function HudShapes.span(width: number, slant: number): number
	return math.max(0, width - slant)
end

-- `count` equal cells along a bar, `gap` pixels apart: the left edge and span of each, for `slab`.
function HudShapes.cells(
	span: number,
	count: number,
	gap: number
): { { left: number, span: number } }
	assert(count >= 1 and count == math.floor(count), "a gauge needs a whole number of cells")
	local each = math.max(0, (span - gap * (count - 1)) / count)
	local out = {}
	for index = 1, count do
		table.insert(out, { left = (index - 1) * (each + gap), span = each })
	end
	return out
end

-- How `count` square tiles fill a `width` x `height` box with `gap` between them: the column count that gives the
-- largest tile (the fewer rows on a tie), and the size the block takes (center it in the box).
function HudShapes.grid(count: number, width: number, height: number, gap: number): Grid
	assert(count >= 1 and count == math.floor(count), "a grid needs a whole number of tiles")
	local best: Grid = { columns = count, rows = 1, tile = 0, gap = gap, width = 0, height = 0 }
	for columns = 1, count do
		local rows = math.ceil(count / columns)
		local tile =
			math.min((width - gap * (columns - 1)) / columns, (height - gap * (rows - 1)) / rows)
		if tile > best.tile + 1e-9 then
			best = {
				columns = columns,
				rows = rows,
				tile = tile,
				gap = gap,
				width = columns * tile + (columns - 1) * gap,
				height = rows * tile + (rows - 1) * gap,
			}
		end
	end
	best.tile = math.max(0, best.tile)
	return best
end

-- The top-left of tile `index` (1 up, row by row) in a grid centered in a `width` x `height` box. A last row with
-- fewer tiles is centered too, so three tiles in a 2 x 2 block sit as two and one, the one in the middle.
function HudShapes.tile(
	grid: Grid,
	index: number,
	count: number,
	width: number,
	height: number
): (number, number)
	local row = math.floor((index - 1) / grid.columns)
	local column = (index - 1) % grid.columns
	local inRow = math.min(grid.columns, count - row * grid.columns)
	local step = grid.tile + grid.gap
	local rowWidth = inRow * grid.tile + (inRow - 1) * grid.gap
	local x = (width - rowWidth) / 2 + column * step
	local y = (height - grid.height) / 2 + row * step
	return x, y
end

return table.freeze(HudShapes)
