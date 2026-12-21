--!strict
--[[
	What the energy bar draws that is a choice of the HUD, not a published value: when the shown energy counts as a
	gain or a spend, how the gain glow merges so steady charging is a soft steady glow and not a strobe, how the spent
	stretch trails the fill, which cost mark just went out of reach, how fast and bright the stripes flow, the number
	counting with the fill, and where the mark, label, value and rail sit in the layout's box. Pure
	(Hud/HudStyle and Hud/HudMotion only), so Lune tests it; Hud/Widgets/EnergyBar draws it. Every decision reads the
	energy the server published (plus its unpublished regeneration, HudFeed.energyLook); nothing here decides a cast.
]]

local HudMotion = require("./HudMotion")
local HudStyle = require("./HudStyle")

local LIFE = HudStyle.LIFE
local MOTION = HudStyle.MOTION

-- Whole energy points the shown value must move before it counts as a gain or a spend: smaller moves are the
-- regeneration estimate settling on a new published value, not an event.
local STEP = 1
-- The strength a merged glow holds at while gains keep coming.
local SOFT = 0.5
-- The share of a pulse spent rising (HudMotion.pulse's attack).
local ATTACK = 0.15
-- The spent stretch holds this long before it shrinks away; the whole trail lasts MOTION.SLOW.
local SPEND_HOLD = 0.1
-- The sheen's offset runs from -SHEEN_REACH to SHEEN_REACH (its band has then left the fill), in SHEEN_STEP steps.
local SHEEN_REACH = 0.7
local SHEEN_STEP = 0.02

export type Track = {
	-- The value at the last gain or spend (nil until a value is known).
	base: number?,
	-- Seconds into the gain glow (math.huge: off).
	glow: number,
	-- Seconds since the last spend (math.huge: none yet).
	spend: number,
	-- The spent stretch, in points: from `ghostTo` (what is left) up to `ghostFrom` (what there was).
	ghostFrom: number,
	ghostTo: number,
}

export type Change = "gain" | "spend"

local EnergyLook = {}

-- Seconds for the sheen to cross the fill at rest: two stripe periods, so one clock drives both without a jump.
EnergyLook.SHEEN_PERIOD = 2 * LIFE.STRIPE_PERIOD

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function EnergyLook.new(): Track
	return { base = nil, glow = math.huge, spend = math.huge, ghostFrom = 0, ghostTo = 0 }
end

-- Where a glow `elapsed` seconds in goes on a new gain: a quiet bar starts a fresh pulse (0); a glow still rising or
-- still above SOFT keeps going; a fading one is lifted back to SOFT on its fall, never restarted from dark.
function EnergyLook.mergeGlow(elapsed: number): number
	local duration = LIFE.GLOW
	local strength = HudMotion.pulse(elapsed, duration)
	if strength <= 0 then
		return 0
	end
	if elapsed < ATTACK * duration or strength >= SOFT then
		return elapsed
	end
	-- HudMotion.pulse's fall is (1 - d)^2: the point of the fall where it equals SOFT.
	local fall = 1 - math.sqrt(SOFT)
	return (ATTACK + fall * (1 - ATTACK)) * duration
end

-- How far the spent stretch reaches, in points, `elapsed` seconds after the spend: held at what there was, then
-- shrinking (eased) to what is left by MOTION.SLOW.
local function ghostTop(track: Track): number
	local elapsed = track.spend
	if elapsed < SPEND_HOLD then
		return track.ghostFrom
	end
	local u = math.clamp((elapsed - SPEND_HOLD) / (MOTION.SLOW - SPEND_HOLD), 0, 1)
	return track.ghostTo + (track.ghostFrom - track.ghostTo) * (1 - u) * (1 - u)
end

-- Forget the last value and end any glow or ghost: nothing is published, or a new life began.
function EnergyLook.forget(track: Track)
	track.base = nil
	track.glow = math.huge
	track.spend = math.huge
end

-- One frame: `value` is the shown energy in points (nil while nothing is published), `dt` the frame's seconds.
-- Returns "gain" when the value grew by STEP or more since the last change, "spend" when it fell by STEP or more,
-- else nil. The first value seen is no change (a respawn or a joining player does not glow).
function EnergyLook.step(track: Track, value: number?, dt: number): Change?
	local step = if finite(dt) then math.max(0, dt) else 0
	track.glow += step
	track.spend += step
	if value == nil or not finite(value) then
		EnergyLook.forget(track)
		return nil
	end
	local base = track.base
	if base == nil then
		track.base = value
		return nil
	end
	if value >= base + STEP then
		track.base = value
		track.glow = EnergyLook.mergeGlow(track.glow)
		return "gain"
	end
	if value <= base - STEP then
		-- A second spend while the first still trails keeps the higher top, so the trail never jumps down.
		local top = if EnergyLook.ghost(track) ~= nil then math.max(ghostTop(track), base) else base
		track.ghostFrom = top
		track.ghostTo = value
		track.spend = 0
		track.base = value
		return "spend"
	end
	return nil
end

-- The gain glow's strength, 0 (off) to 1.
function EnergyLook.glow(track: Track): number
	return HudMotion.pulse(track.glow, LIFE.GLOW)
end

-- The top of the spent stretch in points while it shows, else nil.
function EnergyLook.ghost(track: Track): number?
	if track.spend >= MOTION.SLOW then
		return nil
	end
	return ghostTop(track)
end

-- The number's flash after a spend, 0 to 1.
function EnergyLook.flash(track: Track): number
	return HudMotion.pulse(track.spend, LIFE.POP)
end

-- Whether a cost mark just went out of reach: it was affordable last frame and is not now. A mark seen for the first
-- time (`was` nil) has not changed.
function EnergyLook.lost(was: boolean?, now: boolean): boolean
	return was == true and not now
end

-- How fast (stripes per STRIPE_PERIOD) and how strongly (0 to 1, before MOTION.INTENSITY) the stripes flow: slow and
-- light at rest, faster and brighter while charging, a little faster while Awakened.
function EnergyLook.flow(charging: boolean, awakened: boolean): (number, number)
	local speed = if charging then 2.5 else 1
	local alpha = if charging then 0.55 else 0.3
	if awakened then
		speed *= 1.3
		alpha += 0.1
	end
	return speed, alpha
end

-- Stripe `index` of `count`, spaced evenly along a bar `span` pixels long and drifted `phase` (0 to 1 of one
-- spacing), clipped to the fill's `reach`: its left edge and its width in whole pixels (width 0: hidden).
function EnergyLook.stripe(
	index: number,
	count: number,
	phase: number,
	span: number,
	reach: number,
	width: number
): (number, number)
	if not (finite(phase) and finite(span) and finite(reach)) or count <= 0 or span <= 0 then
		return 0, 0
	end
	local pitch = span / count
	local left = math.floor(((index - 1) + phase) * pitch)
	local length = math.floor(math.min(width, reach - left))
	if length <= 0 then
		return 0, 0
	end
	return left, length
end

-- The whole number shown while the fill (`shown`, a fraction) eases to `target`: it counts along with the fill, and
-- is exactly `value` once the fill is within half a point, so it never rests on a rounded guess.
function EnergyLook.count(shown: number, target: number, value: number, max: number): number
	if math.abs(target - shown) * max < 0.5 then
		return math.floor(value)
	end
	return math.floor(shown * max + 0.5)
end

-- The sheen's gradient offset at `clock` (seconds, wrapping at SHEEN_PERIOD): from just left of the fill to just
-- right of it, in steps of SHEEN_STEP so it is written only when it visibly moves.
function EnergyLook.sheen(clock: number): number
	local phase = ((if finite(clock) then clock else 0) / EnergyLook.SHEEN_PERIOD) % 1
	return math.floor((phase * 2 - 1) * SHEEN_REACH / SHEEN_STEP + 0.5) * SHEEN_STEP
end

export type Box = {
	-- The row above the rail: every text stands on its bottom edge.
	row: number,
	-- The spark mark's side, at the box's left.
	mark: number,
	labelSize: number,
	labelX: number,
	labelWidth: number,
	-- The charging cue between the label and the value: the word where it fits, else chevrons.
	chargeSize: number,
	chargeX: number,
	chargeWidth: number,
	chargeText: string,
	-- The value's right-aligned slot, then the small "/max" ending at the box's right.
	number: number,
	numberX: number,
	numberWidth: number,
	maxSize: number,
	maxX: number,
	maxWidth: number,
	-- The rail spans the whole width on the box's bottom edge.
	railY: number,
	railWidth: number,
	railHeight: number,
	-- A cost mark's height and center: its bottom on the rail's, the rest standing above it.
	tickHeight: number,
	tickY: number,
	-- How many flow stripes fit along the rail.
	stripes: number,
}

-- Widest advance of a character as a share of the text size, rounded up so a slot is never short.
local DIGIT_EM = 0.6
local LETTER_EM = 0.68
-- The value's largest text size, and how far the cost marks stand above the rail.
local NUMBER_MAX = 28
local TICK_OVER = 2
-- Room kept at the right edge for the text's outline (the widget's CanvasGroup would cut it).
local EDGE_PAD = 2
-- Pixels between flow stripes.
local STRIPE_PITCH = 28

-- How the bar fills a `width` x `height` box for a resource of `max` points: a spark mark and a large ENERGY label at
-- the left, the value big at the right with "/max" after it, and the thick rail below them on the box's bottom edge,
-- so it meets the ability strip under the dock line. The cost marks end inside the box.
function EnergyLook.layout(width: number, height: number, max: number): Box
	local w = if finite(width) then math.max(1, width) else 1
	local h = if finite(height) then math.max(1, height) else 1
	local digits = #tostring(max)
	local rail = math.clamp(math.floor(h * 0.2 + 0.5), 3, 10)
	local tickHeight = rail + TICK_OVER
	local row = math.max(1, h - rail - TICK_OVER)
	local number = math.min(NUMBER_MAX, row)
	local labelSize = math.min(row, math.clamp(math.floor(h * 0.375 + 0.5), 12, 18))
	local mark = math.max(1, labelSize - 2)
	local labelX = mark + 4
	local labelWidth = math.ceil(#"ENERGY" * LETTER_EM * labelSize)
	local maxSize = math.clamp(math.floor(number / 2), 10, 14)
	local maxWidth = math.ceil((digits + 1) * DIGIT_EM * maxSize)
	local maxX = w - maxWidth - EDGE_PAD
	local numberWidth = math.ceil(digits * DIGIT_EM * number)
	local numberX = maxX - numberWidth - 1
	local chargeSize = math.clamp(math.floor(labelSize * 0.65 + 0.5), 10, 12)
	local chargeX = labelX + labelWidth + 8
	local chargeWidth = math.max(0, numberX - chargeX - 6)
	local word = "CHARGING >>>"
	return {
		row = row,
		mark = mark,
		labelSize = labelSize,
		labelX = labelX,
		labelWidth = labelWidth,
		chargeSize = chargeSize,
		chargeX = chargeX,
		chargeWidth = chargeWidth,
		chargeText = if chargeWidth >= math.ceil(#word * LETTER_EM * chargeSize)
			then word
			else ">>>",
		number = number,
		numberX = numberX,
		numberWidth = numberWidth,
		maxSize = maxSize,
		maxX = maxX,
		maxWidth = maxWidth,
		railY = math.max(0, h - rail),
		railWidth = w,
		railHeight = rail,
		tickHeight = tickHeight,
		tickY = h - tickHeight / 2,
		stripes = math.max(2, math.floor(w / STRIPE_PITCH)),
	}
end

-- Whether the fighter is Awakened: the published end time is still ahead of the server clock.
function EnergyLook.awakened(untilAt: unknown, serverNow: number): boolean
	return finite(untilAt) and finite(serverNow) and (untilAt :: number) > serverNow
end

return table.freeze(EnergyLook)
