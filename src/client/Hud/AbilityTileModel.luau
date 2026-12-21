--!strict
--[[
	How the ability tiles (Hud/Widgets/AbilityStack) are laid out and what they read, pure, so Lune checks it: where
	each square tile sits in the box the layout gives (a hotbar row, a column, a 2 x 2 phone block), when names fit,
	the cooldown seconds and meter percent a tile shows, and how strong its flash and breath are at a moment; when a
	finished cooldown or a lost cost fires its feedback (once), and the shape of every tile motion (press, pop,
	pulse, shake, dims, the awakened crossfade and flow) as a function of time. Presentation only: the server owns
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
AbilityTileModel.NAME_MIN_TILE = 64

AbilityTileModel.AWAKEN_LABEL = "AWAKEN"
AbilityTileModel.AWAKENED_LABEL = "AWAKENED"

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

-- The Awakening meter as the AWAKEN tile reads it while charging ("60%"), never 100% before it is full.
function AbilityTileModel.percent(fraction: number): string
	local share = if finite(fraction) then math.clamp(fraction, 0, 1) else 0
	return string.format("%d%%", math.floor(share * 100 + 1e-9))
end

function AbilityTileModel.awakenLabel(state: string): string
	return if state == "active"
		then AbilityTileModel.AWAKENED_LABEL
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
-- (a back ease), over MOTION.BASE.
local function press(elapsed: number): number
	local duration = HudStyle.MOTION.BASE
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
	local offset = AbilityTileModel.PRESS_DEPTH * press(sinceCast)
		+ AbilityTileModel.POP_LIFT * HudMotion.pulse(sinceDone, HudStyle.LIFE.POP)
	return 1 + offset * HudStyle.MOTION.INTENSITY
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
