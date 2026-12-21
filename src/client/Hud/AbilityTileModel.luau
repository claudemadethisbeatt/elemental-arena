--!strict
--[[
	How the ability tiles (Hud/Widgets/AbilityStack) are laid out and what they read, pure, so Lune checks it: the
	integrated strip of a wide box (the band, its slots and plates, the AWAKEN gem) and where each square tile sits in
	any other box (a column, a 2 x 2 phone block), when names fit, the gem's rising fill and word,
	the cooldown seconds a tile shows, and how strong its flash and breath are at a moment; when a
	finished cooldown or a lost cost fires its feedback (once), and the shape of every tile motion (press, pop,
	punch, sweep, ember burst, pulse, shake, dims, the awakened crossfade and flow) as a function of time. Presentation only: the server
	owns
	every outcome.
]]

local HudMotion = require("./HudMotion")
local HudShapes = require("./HudShapes")
local HudStyle = require("./HudStyle")

export type Slot = { x: number, y: number }

export type Layout = {
	-- The tile's side in whole pixels.
	size: number,
	-- Names under the icons: only when the tiles are one row and big enough to hold them.
	named: boolean,
	-- Each tile's top-left in whole pixels, in order.
	slots: { Slot },
}

local AbilityTileModel = {}

-- The smallest tile an ability name still fits under its icon.
AbilityTileModel.NAME_MIN_TILE = 80
-- An ability name is never drawn smaller than this; on the strip it is HudStyle.TEXT.NAME when it fits.
AbilityTileModel.NAME_MIN_TEXT = 14

AbilityTileModel.AWAKEN_LABEL = "AWAKEN"
AbilityTileModel.AWAKENED_LABEL = "AWAKENED"
AbilityTileModel.READY_LABEL = "READY"

local function finite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

-- `count` square tiles in a `width` x `height` box, the gap between them HudStyle's tile gap.
function AbilityTileModel.layout(count: number, width: number, height: number): Layout
	local grid = HudShapes.grid(count, width, height, HudStyle.SHAPE.TILE_GAP)
	local slots: { Slot } = {}
	for index = 1, count do
		local x, y = HudShapes.tile(grid, index, count, width, height)
		table.insert(slots, { x = math.floor(x), y = math.floor(y) })
	end
	return {
		size = math.floor(grid.tile),
		named = grid.columns == count and grid.tile >= AbilityTileModel.NAME_MIN_TILE,
		slots = slots,
	}
end

export type Rect = { x: number, y: number, width: number, height: number }

export type Strip = {
	-- The translucent band the slots sit on, a parallelogram leaning by LEAN of its height.
	band: Rect,
	-- Each ability's slot on the band, left to right, in whole pixels.
	cells: { Rect },
	-- The icon plate inside a slot (the same in every slot), relative to the slot's top-left.
	plate: Rect,
	-- Whether the name and cost fit to the right of the plate.
	named: boolean,
	-- The AWAKEN gem's bounding square, as tall as the box, over the band's right end; nil for a style that cannot
	-- awaken.
	gem: Rect?,
}

-- A box at least this many times as wide as it is tall (the Desktop and Minimalist dock) gets the integrated strip;
-- any other box gets square tiles.
AbilityTileModel.STRIP_RATIO = 4
-- How far a slanted shape of the abilities leans: its top edge is shifted right by this share of its height. Gentler
-- than HudStyle.SHAPE.SLANT_RATIO (made for thin bars): on a band or a plate that lean would eat the slot. It may
-- belong in HudStyle.
AbilityTileModel.LEAN = 0.3
-- Room a name and its cost need beside the plate: the longest word of a name at NAME_MIN_TEXT.
AbilityTileModel.NAME_MIN_ROOM = 80
-- The band fills the box, so the meters standing on the dock line meet it; a plate fills this share of its height, so
-- its icon is as large as the band allows, and is wide enough that its bottom edge is as long as it is tall.
local PLATE_SHARE = 0.83
local PLATE_ASPECT = 1 + AbilityTileModel.LEAN
local STRIP_PAD = 6
-- The energy cost (a small diamond and its number) and its gap from the plate.
AbilityTileModel.COST_WIDTH = 34
AbilityTileModel.COST_GAP = 6

-- The strip for `count` abilities (and the gem when `awaken`) in a `width` x `height` box, or nil when the box is not
-- a wide strip (the touch presets' blocks and columns use `layout`).
function AbilityTileModel.strip(
	count: number,
	awaken: boolean,
	width: number,
	height: number
): Strip?
	if
		count < 1
		or not (finite(width) and finite(height))
		or height <= 0
		or width < height * AbilityTileModel.STRIP_RATIO
	then
		return nil
	end
	local bandY = 0
	local bandHeight = height
	local slant = bandHeight * AbilityTileModel.LEAN
	local gem: Rect? = if awaken
		then { x = width - height, y = 0, width = height, height = height }
		else nil
	-- With a gem, the band runs under its left half, so the gem covers the band's right end.
	local bandWidth = if gem then gem.x + gem.width / 2 else width
	local first = slant + STRIP_PAD
	-- The slots stop at the gem's left tip; without one, before the band's slanted end.
	local last = if gem then gem.x - STRIP_PAD / 2 else bandWidth - slant - STRIP_PAD
	local each = math.max(0, math.floor((last - first) / count))
	local cells: { Rect } = {}
	for index = 1, count do
		table.insert(cells, {
			x = math.floor(first + (index - 1) * each),
			y = bandY,
			width = each,
			height = bandHeight,
		})
	end
	local plateHeight = math.floor(bandHeight * PLATE_SHARE + 0.5)
	local plate: Rect = {
		x = 2,
		-- A little above the middle: the ready underline sits under the plate.
		y = math.max(0, math.floor((bandHeight - plateHeight) / 2) - 2),
		width = math.floor(plateHeight * PLATE_ASPECT + 0.5),
		height = plateHeight,
	}
	-- On the strip the cost sits beside the plate; a slot too narrow for both is no strip (the box gets square tiles).
	if plate.x + plate.width + AbilityTileModel.COST_GAP + AbilityTileModel.COST_WIDTH > each then
		return nil
	end
	return {
		band = { x = 0, y = bandY, width = bandWidth, height = bandHeight },
		cells = cells,
		plate = plate,
		named = each - plate.x - plate.width - 8 >= AbilityTileModel.NAME_MIN_ROOM,
		gem = gem,
	}
end

-- What a touch tile stacks under its plate: the ready underline (after a gap) and, when named, the name.
AbilityTileModel.UNDERLINE = 2
AbilityTileModel.UNDERLINE_GAP = 3
AbilityTileModel.NAME_GAP = 2
-- Two lines of the smallest name, for a name of two words.
AbilityTileModel.NAME_HEIGHT = 2 * AbilityTileModel.NAME_MIN_TEXT + 2

-- The icon plate inside a square touch tile of `size` pixels: the tile's width, low enough that the keycap centered
-- on its top edge stays inside the tile (the widget's CanvasGroup would cut it), and short enough to leave the
-- underline, and the name too when `named`, under it.
function AbilityTileModel.tilePlate(size: number, named: boolean): Rect
	local top = math.ceil(HudStyle.SHAPE.KEYCAP / 2)
	local under = AbilityTileModel.UNDERLINE_GAP
		+ AbilityTileModel.UNDERLINE
		+ (if named then AbilityTileModel.NAME_GAP + AbilityTileModel.NAME_HEIGHT else 0)
	return {
		x = 0,
		y = top,
		width = size,
		height = math.max(1, math.min(math.floor(size * 0.76), size - top - under)),
	}
end

-- The transparency keypoints ({ time, value }) of the AWAKEN gem's fill, whose gradient runs from the gem's bottom
-- tip (time 0) to its top tip (time 1): solid up to `level` (0 to 1), clear above, with a hard step between. Every
-- time is distinct and in order, as a NumberSequence needs.
function AbilityTileModel.riseSteps(level: number): { { number } }
	local step = 0.001
	local fill = if finite(level) then math.clamp(level, 0, 1) else 0
	if fill <= 0 then
		return { { 0, 1 }, { 1, 1 } }
	elseif fill >= 1 then
		return { { 0, 0 }, { 1, 0 } }
	end
	local cut = math.clamp(fill, step, 1 - 2 * step)
	return { { 0, 0 }, { cut, 0 }, { cut + step, 1 }, { 1, 1 } }
end

-- The cooldown left in tenths of a second, rounded up so a tile never reads 0 while it still waits: the widget
-- formats the text only when this changes. 0 when nothing is left (or the time is malformed).
function AbilityTileModel.tenths(remaining: number): number
	if not finite(remaining) or remaining <= 0 then
		return 0
	end
	return math.ceil(remaining * 10 - 1e-9)
end

-- The seconds a tile reads for `tenths`: one decimal under ten seconds ("2.4"), whole seconds above ("12").
function AbilityTileModel.secondsText(tenths: number): string
	if tenths < 100 then
		return string.format("%.1f", tenths / 10)
	end
	return tostring(math.ceil(tenths / 10))
end

-- The gem's one word. It shows no percent and no seconds: the Awakening gauge beside it does.
function AbilityTileModel.awakenLabel(state: string): string
	return if state == "active"
		then AbilityTileModel.AWAKENED_LABEL
		elseif state == "ready" then AbilityTileModel.READY_LABEL
		else AbilityTileModel.AWAKEN_LABEL
end

-- The activation flash `elapsed` seconds after a cast: 1 at once, gone after MOTION.FAST, times MOTION.INTENSITY.
function AbilityTileModel.flash(elapsed: number): number
	local fast = HudStyle.MOTION.FAST
	if not finite(elapsed) or elapsed < 0 or elapsed >= fast then
		return 0
	end
	return math.clamp((1 - elapsed / fast) * HudStyle.MOTION.INTENSITY, 0, 1)
end

-- One slow breath of a ready AWAKEN tile, `elapsed` seconds after it became ready: up to 1 and back to 0 over
-- MOTION.READY_PERIOD, then still (no continuous pulse), times MOTION.INTENSITY.
function AbilityTileModel.breath(elapsed: number): number
	local period = HudStyle.MOTION.READY_PERIOD
	if not finite(elapsed) or elapsed < 0 or elapsed >= period then
		return 0
	end
	return math.clamp(math.sin(math.pi * elapsed / period) * HudStyle.MOTION.INTENSITY, 0, 1)
end

-- How far a cast presses the tile down (to 0.92), and how far a finished cooldown pops it up.
AbilityTileModel.PRESS_DEPTH = 0.08
AbilityTileModel.POP_LIFT = 0.06
-- A cast's icon punch, and how far its embers drift up (a share of their reach).
AbilityTileModel.PUNCH_LIFT = 0.18
AbilityTileModel.SPARK_RISE = 0.2
-- The resting shine on the strip's top rule: seconds between passes, and one pass.
AbilityTileModel.SHINE_PERIOD = 5
AbilityTileModel.SHINE_PASS = 2.4
-- Seconds the awakened look takes to come in or go out (names, rules, edges).
AbilityTileModel.AWAKEN_FADE = HudStyle.MOTION.SLOW
-- The bright band sliding along an awakened card's top rule: its width as a share of the rule, and one pass.
AbilityTileModel.FLOW_BAND = 0.35
AbilityTileModel.FLOW_PERIOD = 1.8
-- How far the cost slides on each side when an ability becomes unaffordable.
AbilityTileModel.SHAKE_PIXELS = 3

-- Whether a flag just turned on: a known false before, true now. The first frame of a tile (nil before) never
-- counts, so a tile built ready or poor does not pop or shake. Used for "the cooldown just finished" (fires once)
-- and "the ability just became unaffordable".
function AbilityTileModel.rose(previous: boolean?, now: boolean): boolean
	return previous == false and now
end

-- `current` moved toward `target` (both 0 to 1) by `dt` of a change that takes `duration` end to end: a dim or the
-- awakened look comes in over a set time instead of snapping. Reduced motion (INTENSITY 0) and a bad `dt` snap.
function AbilityTileModel.toward(
	current: number,
	target: number,
	dt: number,
	duration: number
): number
	if HudStyle.MOTION.INTENSITY <= 0 or not finite(dt) or not (duration > 0) then
		return target
	end
	local step = math.max(dt, 0) / duration
	if current < target then
		return math.min(target, current + step)
	end
	return math.max(target, current - step)
end

-- The press of a cast `elapsed` seconds in: 0 at rest, down to -1 fast, then back with a slight overshoot above 0
-- (a back ease), over `duration`.
local function press(elapsed: number, duration: number): number
	if not finite(elapsed) or elapsed < 0 or elapsed >= duration then
		return 0
	end
	local u = elapsed / duration
	local down = 0.3
	if u < down then
		return -u / down
	end
	local w = (u - down) / (1 - down) - 1
	local overshoot = 1.70158
	return (overshoot + 1) * w * w * w + overshoot * w * w
end

-- The tile's scale `sinceCast` seconds after the local fighter cast it and `sinceDone` after its cooldown finished:
-- 1 at rest, about 0.92 at the bottom of a press, about 1.06 at the top of a pop. Times MOTION.INTENSITY.
function AbilityTileModel.scale(sinceCast: number, sinceDone: number): number
	local offset = AbilityTileModel.PRESS_DEPTH * press(sinceCast, HudStyle.MOTION.BASE)
		+ AbilityTileModel.POP_LIFT * HudMotion.pulse(sinceDone, HudStyle.LIFE.POP)
	return 1 + offset * HudStyle.MOTION.INTENSITY
end

-- The icon's punch `elapsed` seconds after a cast, over MOTION.SLOW: from 1 up to 1 + PUNCH_LIFT, then settling
-- with a slight dip under 1. Times MOTION.INTENSITY.
function AbilityTileModel.punch(elapsed: number): number
	local shape = -press(elapsed, HudStyle.MOTION.SLOW)
	return 1 + AbilityTileModel.PUNCH_LIFT * shape * HudStyle.MOTION.INTENSITY
end

-- A bright stripe `band` wide (a share of the plate) crossing it once, `elapsed` seconds into a `duration`: the
-- stretch it covers (`from`, `to`, which run off both ends; the drawing clips them) and its strength (0 to 1, times
-- MOTION.INTENSITY). All 0 outside its window.
function AbilityTileModel.sweep(
	elapsed: number,
	duration: number,
	band: number
): (number, number, number)
	if not (finite(elapsed) and duration > 0) or elapsed < 0 or elapsed >= duration then
		return 0, 0, 0
	end
	local u = elapsed / duration
	local from = -band + (1 - (1 - u) * (1 - u)) * (1 + band)
	return from, from + band, math.clamp((1 - u * u) * HudStyle.MOTION.INTENSITY, 0, 1)
end

-- Ember `index` of a cast's burst of `count`, `elapsed` seconds in, over MOTION.SLOW: its offset from the plate's
-- middle (shares of the burst's reach, x within -1 to 1, y rising a little past it), its size and its strength (0 to
-- 1). Fixed directions, so the burst is the same every cast; all 0 outside its window.
function AbilityTileModel.spark(
	index: number,
	count: number,
	elapsed: number
): (number, number, number, number)
	local duration = HudStyle.MOTION.SLOW
	if count < 1 or not finite(elapsed) or elapsed < 0 or elapsed >= duration then
		return 0, 0, 0, 0
	end
	local u = elapsed / duration
	local out = 1 - (1 - u) * (1 - u)
	local angle = 2 * math.pi * (index - 0.6) / count
	-- Every other ember flies a little shorter, so the burst is not a ring.
	local far = if index % 2 == 0 then 1 else 0.75
	-- It starts outside the icon's middle, not on it.
	local distance = (0.5 + 0.5 * out) * far
	local alpha = math.clamp((1 - u) * HudStyle.MOTION.INTENSITY, 0, 1)
	return math.cos(angle) * distance,
		math.sin(angle) * distance - AbilityTileModel.SPARK_RISE * out,
		1 - 0.6 * u,
		alpha
end

-- Where the strip's resting shine starts on its rule at time `t`, as a share of the rule: one slow pass in every
-- SHINE_PERIOD, then parked off the right end (1), so nothing moves between passes.
function AbilityTileModel.shine(t: number): number
	local band = AbilityTileModel.FLOW_BAND
	if not finite(t) then
		return 1
	end
	local pass = (t % AbilityTileModel.SHINE_PERIOD) / AbilityTileModel.SHINE_PASS
	return if pass >= 1 then 1 else -band + pass * (1 + band)
end

-- The elemental pulse of a cast, `elapsed` seconds in, over LIFE.GLOW: how far it has spread (0 to 1, easing out)
-- and how strong it is (0 to 1, times MOTION.INTENSITY). Nothing outside its window.
function AbilityTileModel.ring(elapsed: number): (number, number)
	local duration = HudStyle.LIFE.GLOW
	if not finite(elapsed) or elapsed < 0 or elapsed >= duration then
		return 0, 0
	end
	local u = elapsed / duration
	return 1 - (1 - u) * (1 - u), HudMotion.pulse(elapsed, duration) * HudStyle.MOTION.INTENSITY
end

-- The side of the cast pulse's diamond for a tile of `tileSize` pixels at `spread` (0 to 1). The diamond is a square
-- turned 45 degrees, so its box is the side times sqrt 2: it starts well inside the tile and stops at half the tile gap
-- past its edges, so it never reaches a neighbouring tile or the widget beside the hotbar.
function AbilityTileModel.ringSide(tileSize: number, spread: number): number
	if not finite(tileSize) or tileSize <= 0 then
		return 0
	end
	local amount = if finite(spread) then math.clamp(spread, 0, 1) else 0
	local largest = (tileSize + HudStyle.SHAPE.TILE_GAP) / math.sqrt(2)
	return largest * (0.55 + 0.45 * amount)
end

-- The cost's sideways shake `elapsed` seconds after its ability became unaffordable, in whole pixels (so it moves
-- only a few times): three quick swings that die out over LIFE.POP. Times MOTION.INTENSITY.
function AbilityTileModel.shake(elapsed: number): number
	local duration = HudStyle.LIFE.POP
	if not finite(elapsed) or elapsed < 0 or elapsed >= duration then
		return 0
	end
	local u = elapsed / duration
	return math.round(
		AbilityTileModel.SHAKE_PIXELS
			* HudStyle.MOTION.INTENSITY
			* (1 - u)
			* math.sin(u * math.pi * 6)
	)
end

-- A name crossfading to another as `progress` runs 0 to 1: whether the new name shows yet (from half-way), and how
-- visible the name is (1 at both ends, 0 at the switch).
function AbilityTileModel.crossfade(progress: number): (boolean, number)
	local p = if finite(progress) then math.clamp(progress, 0, 1) else 0
	return p >= 0.5, math.abs(2 * p - 1)
end

-- Where the band on an awakened rule starts at time `t`, as a share of the rule: from just off the left end
-- (-FLOW_BAND) to just off the right (1), once every FLOW_PERIOD, then again.
function AbilityTileModel.flow(t: number): number
	local band = AbilityTileModel.FLOW_BAND
	if not finite(t) then
		return -band
	end
	local phase = t / AbilityTileModel.FLOW_PERIOD
	return -band + (phase - math.floor(phase)) * (1 + band)
end

-- The soft, slow glow of the Awakened time-left line at time `t`: 0 to 1 and back once every READY_PERIOD, times
-- MOTION.INTENSITY.
function AbilityTileModel.glow(t: number): number
	if not finite(t) then
		return 0
	end
	local wave = 0.5 - 0.5 * math.cos(2 * math.pi * t / HudStyle.MOTION.READY_PERIOD)
	return math.clamp(wave * HudStyle.MOTION.INTENSITY, 0, 1)
end

return table.freeze(AbilityTileModel)
