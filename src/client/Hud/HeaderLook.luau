--!strict
--[[
	What the health header draws that is a choice of the HUD, not a published value: when the bar turns to danger,
	how the fill eases and the red ghost of lost health trails it, the fill's colors, the flash a hit leaves on the
	lost stretch, the glint a heal sweeps along the fill, the low-health heartbeat, the small nudge a hit gives the
	bar, how the state tag slides in, the Awakened accent, the identity chip's gradient and its slow drift, the health
	number counting along with the fill, the status chips' fills and the pop of a new combo pip. Pure (Hud/HudStyle,
	Hud/HudMotion and Hud/HudModel only), so Lune tests it; Hud/Widgets/HealthHeader draws it.

	Every decorative motion here is scaled by MOTION.INTENSITY and gives its resting value when it is 0, so a widget
	that skips the motion then draws the same thing.
]]

local HudModel = require("./HudModel")
local HudMotion = require("./HudMotion")
local HudStyle = require("./HudStyle")

local MOTION = HudStyle.MOTION
local LIFE = HudStyle.LIFE

-- The bar's nudge on a hit, in pixels at full intensity.
local NUDGE_PIXELS = 2
-- A hit that takes this share of the maximum at once is a big one: a stronger, longer flash.
local BIG_HIT = 0.2
local FLASH_STRENGTH, BIG_FLASH_STRENGTH = 0.55, 0.85
-- A heal's glint: how long it takes to sweep the fill once, and how bright it gets at its middle.
local GLINT_TIME, GLINT_STRENGTH = 0.4, 0.55
-- The low-health heartbeat: one double beat a second, lightening the fill by at most this much. Stepped so the
-- bar is redrawn a few times a beat, and still between beats.
local HEARTBEAT_PERIOD, HEARTBEAT_DEPTH, HEARTBEAT_STEP = 1, 0.22, 1 / 40
-- How far the state tag slides in from, in pixels at full intensity.
local TAG_SLIDE = 6
-- While Awakened the accent dims by at most this share on a slow breath, in steps so it is redrawn rarely.
local SHIMMER_DEPTH, GLOW_STEP = 0.3, 0.05
-- The identity chip's gradient drifts this far either way (a share of its width), once in this many seconds, in
-- steps so it is redrawn only when it visibly moved.
local DRIFT_DEPTH, DRIFT_PERIOD, DRIFT_STEP = 0.15, 7, 0.01
-- A new combo pip grows by this share at the top of its pop.
local POP_SCALE = 0.35
-- How much darker than the fill's color its left end is (mixed toward the plate's charcoal).
local FILL_DEPTH = 0.35
-- Awakened, how far the identity chip's middle leans from base to deep.
local CHIP_DEEPEN = 0.35
-- INK on a status chip stays at least this readable (WCAG AA for small text); the spent stretch is this much paler.
local INK_CONTRAST, SPENT_TINT = 4.5, 0.45

export type Ghost = {
	-- The ghost's drawn width, 0 to 1.
	shown: number,
	-- Seconds left before it starts to drain.
	hold: number,
	-- The health fraction seen last frame.
	last: number,
}

export type StateTag = { text: string, active: boolean }

-- A hit's flash over the lost stretch: how opaque at its peak (0 none) and how long it lasts.
export type Flash = { strength: number, duration: number }

-- A heal's glint at one moment: where it is along the fill (0 left, 1 the fill's end) and how opaque.
export type Glint = { at: number, alpha: number }

-- The state tag sliding in: added transparency (0 settled, 1 gone) and offset in pixels.
export type TagIn = { fade: number, offset: number }

local HeaderLook = {}

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function stepped(value: number, size: number): number
	return math.round(value / size) * size
end

-- One frame of a drawn value closing on `target` at MOTION.APPROACH_RATE, by the same share at any frame rate; it
-- snaps to the target when it is close, when the motion is off, or when the drawn value is bad. A bad target or time
-- step leaves it where it is.
function HeaderLook.ease(shown: number, target: number, dt: number): number
	if not finite(target) then
		return if finite(shown) then shown else 0
	end
	if not finite(shown) or MOTION.INTENSITY <= 0 then
		return target
	end
	local step = if finite(dt) then math.max(0, dt) else 0
	local nextShown = shown + (target - shown) * (1 - math.exp(-MOTION.APPROACH_RATE * step))
	return if math.abs(target - nextShown) < 0.0005 then target else nextShown
end

-- The health number while the fill is drawn to `shown` of the way, so both move as one: `current` itself once the
-- fill has arrived at `fraction`, the fill's share of `maximum` (rounded up) on the way, and never 0 for a living
-- fighter. `current` and `maximum` are the whole numbers of HudModel.health.
function HeaderLook.shownHealth(
	shown: number,
	fraction: number,
	current: number,
	maximum: number
): number
	if shown == fraction or not finite(shown) then
		return current
	end
	-- The small subtraction keeps 0.55 * 100 from rounding up to 56.
	return math.clamp(math.ceil(shown * maximum - 1e-6), if fraction > 0 then 1 else 0, maximum)
end

-- The fill's two colors for the share drawn: a deeper shade at its left end, HudMotion.healthColor at its right.
function HeaderLook.fillColors(share: number): (string, string)
	local color = HudMotion.healthColor(share)
	return HudMotion.mix(color, HudStyle.COLOR.BG, FILL_DEPTH), color
end

-- Under HudStyle.LOW_HEALTH of the maximum the bar and the number turn to danger.
function HeaderLook.low(fraction: number): boolean
	return fraction < HudStyle.LOW_HEALTH
end

function HeaderLook.newGhost(fraction: number): Ghost
	local start = if finite(fraction) then math.clamp(fraction, 0, 1) else 0
	return { shown = start, hold = 0, last = start }
end

-- One frame of the ghost: a hit holds it where it was for MOTION.DRAIN_DELAY (a second hit restarts the wait and
-- keeps the higher width), then it eases down at MOTION.APPROACH_RATE; healing snaps it up so it never trails above
-- the fill on the way up. A bad target keeps the last one; a bad time step does not move it.
function HeaderLook.stepGhost(ghost: Ghost, target: number, dt: number): Ghost
	local goal = if finite(target) then math.clamp(target, 0, 1) else ghost.last
	local step = if finite(dt) then math.max(0, dt) else 0
	local shown = ghost.shown
	local hold = ghost.hold
	if goal < ghost.last then
		shown = math.max(shown, ghost.last)
		hold = MOTION.DRAIN_DELAY
	elseif goal > shown then
		shown = goal
		hold = 0
	end
	if shown > goal then
		if hold > 0 then
			hold = math.max(0, hold - step)
		else
			shown = goal + (shown - goal) * math.exp(-MOTION.APPROACH_RATE * step)
			if shown - goal < 0.0005 then
				shown = goal
			end
		end
	end
	return { shown = shown, hold = hold, last = goal }
end

-- The bar's horizontal offset `elapsed` seconds after a hit: whole pixels, from NUDGE_PIXELS back to 0 over
-- MOTION.FAST, scaled by MOTION.INTENSITY (decoration). Whole pixels so the bar moves only a few times.
function HeaderLook.nudge(elapsed: number): number
	if not finite(elapsed) or elapsed < 0 or elapsed >= MOTION.FAST then
		return 0
	end
	return math.round(NUDGE_PIXELS * MOTION.INTENSITY * (1 - elapsed / MOTION.FAST))
end

-- How far the ghost is drawn behind a fill drawn to `fillShown`. While health is lost and not yet drained it is the
-- ghost's own width; otherwise (after a heal, while the fill eases up to the new value) it hides behind the fill, so
-- no red ever shows past a fill that is still growing.
function HeaderLook.ghostDrawn(ghost: Ghost, fillShown: number): number
	if ghost.shown > ghost.last then
		return ghost.shown
	end
	return math.min(ghost.shown, if finite(fillShown) then math.max(0, fillShown) else 0)
end

-- The flash for a hit that took `lost` of the maximum in one frame: the bigger the hit, the longer (MOTION.FAST to
-- LIFE.GLOW), and a big one (BIG_HIT or more) is brighter. Nothing for no loss, a bad value or no motion.
function HeaderLook.flash(lost: number): Flash
	if MOTION.INTENSITY <= 0 or not finite(lost) or lost <= 0 then
		return { strength = 0, duration = 0 }
	end
	local share = math.clamp(lost / BIG_HIT, 0, 1)
	return {
		strength = (if lost >= BIG_HIT then BIG_FLASH_STRENGTH else FLASH_STRENGTH)
			* MOTION.INTENSITY,
		duration = MOTION.FAST + (LIFE.GLOW - MOTION.FAST) * share,
	}
end

-- The flash's opacity `elapsed` seconds after the hit (HudMotion.pulse: a fast rise, then it fades).
function HeaderLook.flashAlpha(flash: Flash, elapsed: number): number
	return flash.strength * HudMotion.pulse(elapsed, flash.duration)
end

-- A heal's glint `elapsed` seconds after it started: it sweeps the fill left to right once in GLINT_TIME, brightest
-- at the middle. nil once it is over (or before it, or with no motion), so a widget hides it and a new heal may
-- start another.
function HeaderLook.glint(elapsed: number): Glint?
	if MOTION.INTENSITY <= 0 or not finite(elapsed) or elapsed < 0 or elapsed >= GLINT_TIME then
		return nil
	end
	local u = elapsed / GLINT_TIME
	return { at = u, alpha = GLINT_STRENGTH * MOTION.INTENSITY * math.sin(math.pi * u) }
end

-- How much the fill is lightened at time `t` (any steady clock, seconds) for the health share `fraction`: under
-- the low-health share, a slow double beat once a HEARTBEAT_PERIOD, then stillness until the next; 0 above it, at
-- 0 health (defeated), for bad input and with no motion. Stepped, so the bar is redrawn a few times a beat.
function HeaderLook.heartbeat(t: number, fraction: number): number
	if
		MOTION.INTENSITY <= 0
		or not finite(t)
		or not finite(fraction)
		or fraction <= 0
		or not HeaderLook.low(fraction)
	then
		return 0
	end
	local u = t % HEARTBEAT_PERIOD
	local beat = math.max(HudMotion.pulse(u, 0.22), 0.6 * HudMotion.pulse(u - 0.26, 0.24))
	return stepped(beat * HEARTBEAT_DEPTH * MOTION.INTENSITY, HEARTBEAT_STEP)
end

-- The state tag `elapsed` seconds after its word changed: it fades in and slides in from the left over MOTION.BASE,
-- easing out. Settled at once with no motion.
function HeaderLook.tagIn(elapsed: number): TagIn
	if MOTION.INTENSITY <= 0 or not finite(elapsed) or elapsed >= MOTION.BASE then
		return { fade = 0, offset = 0 }
	end
	local u = math.max(0, elapsed) / MOTION.BASE
	local left = (1 - u) * (1 - u)
	return { fade = left, offset = -math.round(TAG_SLIDE * MOTION.INTENSITY * left) }
end

-- Whether the fighter is Awakened: a published CombatAwakeningUntil still ahead of the server clock (the rule
-- Shared/HudFeed.awakening uses for its "active" state).
function HeaderLook.awakened(untilAt: unknown, serverNow: number): boolean
	return finite(untilAt) and finite(serverNow) and (untilAt :: number) > serverNow
end

-- How strongly the header shows the Awakening (0 not at all, 1 full accent) for `mix` (the eased 0 to 1 of being
-- Awakened) at time `t`: while Awakened the accent breathes slowly a little dimmer and back, once a READY_PERIOD.
-- Stepped, so it is redrawn a few times a breath.
function HeaderLook.awakenGlow(mix: number, t: number): number
	local amount = if finite(mix) then math.clamp(mix, 0, 1) else 0
	if amount <= 0 then
		return 0
	end
	local shimmer = 0
	if MOTION.INTENSITY > 0 and finite(t) then
		shimmer = SHIMMER_DEPTH
			* MOTION.INTENSITY
			* (0.5 - 0.5 * math.cos(2 * math.pi * t / MOTION.READY_PERIOD))
	end
	return stepped(amount * (1 - shimmer), GLOW_STEP)
end

-- The identity chip's three gradient stops (left, CHIP_MIDDLE, right) for the style's accent at an Awakened `glow`
-- (0 to 1, HeaderLook.awakenGlow): at rest deep, base, highlight; Awakened it deepens (the middle leans to deep) and
-- heats (the right end turns hot), so the breath of the glow shimmers along it.
function HeaderLook.chipColors(accent: HudStyle.Accent, glow: number): (string, string, string)
	local heat = if finite(glow) then math.clamp(glow, 0, 1) else 0
	return accent.deep,
		HudMotion.mix(accent.base, HudMotion.mix(accent.base, accent.deep, CHIP_DEEPEN), heat),
		HudMotion.mix(accent.highlight, accent.hot, heat)
end

-- The identity chip's gradient offset at time `t`: a slow sway, 0 with no motion or a bad clock.
function HeaderLook.chipDrift(t: number): number
	if MOTION.INTENSITY <= 0 or not finite(t) then
		return 0
	end
	local sway = math.sin(2 * math.pi * t / DRIFT_PERIOD)
	return stepped(DRIFT_DEPTH * MOTION.INTENSITY * sway, DRIFT_STEP)
end

-- A status chip's two fills for its element's color: the time left (the color, lightened only as far as INK text on
-- it needs to stay readable) and the time spent (paler still), so the drain shows by shade under the same ink.
function HeaderLook.statusFill(color: string): (string, string)
	local fill = color
	for step = 1, 10 do
		if HudStyle.contrast(fill, HudStyle.COLOR.INK) >= INK_CONTRAST then
			break
		end
		fill = HudMotion.mix(color, HudStyle.COLOR.TEXT, step / 10)
	end
	return fill, HudMotion.mix(fill, HudStyle.COLOR.TEXT, SPENT_TINT)
end

-- The pip that pops when the lit count goes from `before` to `after`: the newest one when the count grew, nil
-- otherwise (a combo ending or restarting at nothing pops nothing).
function HeaderLook.newPip(before: number, after: number): number?
	if after > before and after >= 1 then
		return after
	end
	return nil
end

-- A popping pip's scale `elapsed` seconds into its pop (LIFE.POP long): a quick grow, then back to 1.
function HeaderLook.pipScale(elapsed: number): number
	if MOTION.INTENSITY <= 0 then
		return 1
	end
	return 1 + POP_SCALE * MOTION.INTENSITY * HudMotion.pulse(elapsed, LIFE.POP)
end

-- The state tag: the state's word ("--" for a missing or unknown one), lit for every known state but Idle.
function HeaderLook.stateTag(name: unknown): StateTag
	local state = HudModel.state(name)
	return { text = state.label, active = state.known and state.label ~= "IDLE" }
end

return HeaderLook
