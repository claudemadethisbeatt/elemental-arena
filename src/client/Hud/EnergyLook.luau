--!strict
--[[
	What the energy bar draws that is a choice of the HUD, not a published value: when the shown energy counts as a
	gain or a spend, how the gain glow merges so steady charging is a soft steady glow and not a strobe, how the spent
	stretch trails the fill, which cost mark just went out of reach, how fast and bright the stripes flow, and where the
	value, its label and the rail sit in the layout's box. Pure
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

export type Box = {
	-- The value's text size, and the width of its right-aligned slot at the box's left.
	number: number,
	numberWidth: number,
	-- Where the ENERGY label starts.
	labelX: number,
	-- The rail: its top-left, size, and the height of a cost mark centered on it.
	railX: number,
	railY: number,
	railWidth: number,
	railHeight: number,
	tickHeight: number,
	-- The marks' center: their bottom on the rail's, the rest standing above it.
	tickY: number,
	-- How many flow stripes fit along the rail.
	stripes: number,
}

-- The ENERGY label's width at HudStyle.TEXT.LABEL, and the gaps around it.
local LABEL_W = 36
local LABEL_GAP = 4
local RAIL_GAP = 8
-- Pixels between flow stripes.
local STRIPE_PITCH = 28

-- How the bar fills a `width` x `height` box: the value big at the left, its label beside it, then the thin rail to the
-- right edge, on the box's bottom edge so it meets the ability strip under the dock line. The cost marks stand up out
-- of the rail and end inside the box (the widget's CanvasGroup would cut them).
function EnergyLook.layout(width: number, height: number): Box
	local w = if finite(width) then math.max(1, width) else 1
	local h = if finite(height) then math.max(1, height) else 1
	local rail = math.clamp(math.floor(h * 0.18 + 0.5), 3, 7)
	local over = math.max(2, math.floor(rail / 2))
	local number = math.max(1, math.floor(h * 0.7))
	local numberWidth = math.ceil(number * 1.5)
	local labelX = numberWidth + LABEL_GAP
	local railX = math.min(labelX + LABEL_W + RAIL_GAP, w - 1)
	local railWidth = math.max(1, w - railX)
	return {
		number = number,
		numberWidth = numberWidth,
		labelX = labelX,
		railX = railX,
		railY = math.max(0, h - rail),
		railWidth = railWidth,
		railHeight = rail,
		tickHeight = rail + 2 * over,
		tickY = math.max(0, h - rail) + rail - (rail + 2 * over) / 2,
		stripes = math.max(2, math.floor(railWidth / STRIPE_PITCH)),
	}
end

-- Whether the fighter is Awakened: the published end time is still ahead of the server clock.
function EnergyLook.awakened(untilAt: unknown, serverNow: number): boolean
	return finite(untilAt) and finite(serverNow) and (untilAt :: number) > serverNow
end

return table.freeze(EnergyLook)
