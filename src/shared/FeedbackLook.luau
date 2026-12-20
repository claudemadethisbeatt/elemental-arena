--!strict
--[[
	The numbers behind combat feedback, pure: how long a hit flashes, how many sparks it throws, how long an
	effect travels, how big a swing streak is, whether a status is still on, and how far the local camera is
	nudged. The client's Feedback controller only draws; every choice of size and timing is here so it can be
	tested and tuned in one place. All Provisional: nobody has played them.
]]

export type HitLook = {
	flashSeconds: number,
	sparks: number,
}

-- A light attack's streak, in studs and seconds. `sparks` is a burst at its end, 0 for none.
export type SwingLook = {
	length: number,
	width: number,
	seconds: number,
	sparks: number,
}

-- The local camera's nudge: `peak` studs at the last bump, `left` seconds until it is gone. The level is
-- peak * left / SHAKE_SECONDS, so a nudge fades in a straight line.
export type Shake = { peak: number, left: number }

-- Hard bounds of the camera nudge: it never moves the camera farther than this, and is gone this soon after the
-- last bump.
local SHAKE_MAX_STUDS = 0.35
local SHAKE_SECONDS = 0.15

local FeedbackLook = {}

local function clamp(value: number, low: number, high: number): number
	return math.max(low, math.min(high, value))
end

-- A bigger hit flashes longer and throws more sparks; a blocked one is a small, short flash.
function FeedbackLook.hit(amount: number, blocked: boolean): HitLook
	local sparks = clamp(math.floor(4 + amount * 1.5), 4, 30)
	local flash = clamp(0.08 + amount * 0.01, 0.1, 0.25)
	if blocked then
		return { flashSeconds = flash * 0.6, sparks = math.max(3, sparks // 2) }
	end
	return { flashSeconds = flash, sparks = sparks }
end

-- The streak of light combo stage `stage` of `stages`: a little longer each stage, and the last one clearly heavier.
function FeedbackLook.swing(stage: number, stages: number): SwingLook
	local step = clamp(math.floor(stage), 1, math.max(1, stages)) - 1
	if step + 1 >= stages then
		return { length = 7, width = 0.9, seconds = 0.3, sparks = 14 }
	end
	return { length = 4 + 0.4 * step, width = 0.3 + 0.05 * step, seconds = 0.16, sparks = 0 }
end

-- How long an effect that leaves at `speed` studs per second is on screen over `range` studs.
function FeedbackLook.travelSeconds(range: number, speed: number): number
	assert(speed > 0, "speed must be positive")
	return math.max(0, range) / speed
end

-- Is a status whose `Until` attribute is `untilTime` still on at server time `serverNow`? nil is off.
function FeedbackLook.statusOn(untilTime: unknown, serverNow: number): boolean
	return type(untilTime) == "number" and untilTime > serverNow
end

-- The camera nudge when the local fighter is hit for `amount` (health after any block): bigger with the hit, and
-- much smaller when it was blocked. `reduced` is the player's reduced-motion setting: no nudge at all.
function FeedbackLook.hurtBump(amount: number, blocked: boolean, reduced: boolean): number
	if reduced then
		return 0
	end
	local bump = clamp(0.08 + amount * 0.012, 0.08, SHAKE_MAX_STUDS)
	return if blocked then bump * 0.3 else bump
end

-- The very small nudge when the local fighter's own hit lands (never called for a blocked one).
function FeedbackLook.landBump(amount: number, reduced: boolean): number
	if reduced then
		return 0
	end
	return clamp(0.02 + amount * 0.004, 0.02, 0.06)
end

FeedbackLook.noShake = table.freeze({ peak = 0, left = 0 }) :: Shake

-- How far the camera is nudged now.
function FeedbackLook.shakeLevel(shake: Shake): number
	return shake.peak * clamp(shake.left / SHAKE_SECONDS, 0, 1)
end

-- A bump on top of what is left of the last one; the total never passes the cap, and the nudge now lasts
-- SHAKE_SECONDS from this bump.
function FeedbackLook.shakeAdd(shake: Shake, bump: number): Shake
	if not (bump > 0) then
		return shake
	end
	return {
		peak = math.min(SHAKE_MAX_STUDS, FeedbackLook.shakeLevel(shake) + bump),
		left = SHAKE_SECONDS,
	}
end

-- `seconds` later. Gone (noShake) once it has run out.
function FeedbackLook.shakeTick(shake: Shake, seconds: number): Shake
	local left = shake.left - math.max(0, seconds)
	if left <= 0 then
		return FeedbackLook.noShake
	end
	return { peak = shake.peak, left = left }
end

-- The camera offset (x, y) in studs for a nudge of `level`: its length is `level`, its direction changes with
-- `step` (count frames), so it jitters rather than drifts.
function FeedbackLook.shakeOffset(level: number, step: number): (number, number)
	local angle = step * 2.399963 -- the golden angle: consecutive steps never point the same way
	return math.cos(angle) * level, math.sin(angle) * level
end

return table.freeze(FeedbackLook)
