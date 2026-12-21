--!strict
--[[
	What the health header draws that is a choice of the HUD, not a published value: when the bar turns to danger,
	how the red ghost of lost health trails the fill, the small nudge a hit gives the bar, and the state tag. Pure
	(Hud/HudStyle and Hud/HudModel only), so Lune tests it; Hud/Widgets/HealthHeader draws it.
]]

local HudModel = require("./HudModel")
local HudStyle = require("./HudStyle")

local MOTION = HudStyle.MOTION

-- The bar's nudge on a hit, in pixels at full intensity.
local NUDGE_PIXELS = 2

export type Ghost = {
	-- The ghost's drawn width, 0 to 1.
	shown: number,
	-- Seconds left before it starts to drain.
	hold: number,
	-- The health fraction seen last frame.
	last: number,
}

export type StateTag = { text: string, active: boolean }

local HeaderLook = {}

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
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

-- The state tag: the state's word ("--" for a missing or unknown one), lit for every known state but Idle.
function HeaderLook.stateTag(name: unknown): StateTag
	local state = HudModel.state(name)
	return { text = state.label, active = state.known and state.label ~= "IDLE" }
end

return HeaderLook
