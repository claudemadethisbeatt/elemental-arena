--!strict
--[[
	Which locomotion animation a body plays, pure: from how fast it moves, whether it is in the air, whether it
	is Awakened and whether it fought a moment ago, to an animation key (Config/Animations). The client's
	Animation/LocomotionPlayer feeds it from the Humanoid and plays the result. Presentation only: it reads the
	body's real speed and never changes it, so no movement, timing or damage number is touched.

	The numbers (thresholds, reference speeds) are the style's: Config/Style `locomotion`.
]]

local Style = require("./Config/Style")

export type Config = Style.LocomotionConfig
export type Air = "Ground" | "Jumping" | "Falling"

export type Motion = {
	-- Horizontal speed in studs per second.
	speed: number,
	air: Air,
	awakened: boolean,
	-- The fighter did something in combat a moment ago (Config/Style combatIdleSeconds).
	combat: boolean,
}

-- Every key the body-following player owns. Land is a one-shot on top of the others, not a stance.
local STANCES = table.freeze({
	"Idle",
	"CombatIdle",
	"Walk",
	"Run",
	"Jump",
	"Fall",
	"AwakenedIdle",
	"AwakenedWalk",
	"AwakenedRun",
})
local KEYS = table.freeze({
	"Idle",
	"CombatIdle",
	"Walk",
	"Run",
	"Jump",
	"Fall",
	"Land",
	"AwakenedIdle",
	"AwakenedWalk",
	"AwakenedRun",
})

-- What Roblox's own Animate script covers. Only a style that supplies all of these takes over from it: a
-- partial set would leave a body standing still while it moves.
local REQUIRED = table.freeze({ "Idle", "Walk", "Run", "Jump", "Fall" })

local Locomotion = {}

Locomotion.stances = STANCES
Locomotion.keys = KEYS

function Locomotion.isLocomotion(key: string): boolean
	return table.find(KEYS, key) ~= nil
end

-- The stance for `motion`. A non-finite or negative speed counts as standing still.
function Locomotion.key(config: Config, motion: Motion): string
	if motion.air == "Jumping" then
		return "Jump"
	elseif motion.air == "Falling" then
		return "Fall"
	end
	local speed = motion.speed
	local base: string
	if not (speed >= config.moveAbove and speed < math.huge) then
		base = if motion.combat and not motion.awakened then "CombatIdle" else "Idle"
	elseif speed >= config.runAbove then
		base = "Run"
	else
		base = "Walk"
	end
	return if motion.awakened then "Awakened" .. base else base
end

-- How fast `key` plays: walking and running follow the body, everything else plays as authored.
function Locomotion.rate(config: Config, key: string, speed: number): number
	local reference: number
	if key == "Walk" or key == "AwakenedWalk" then
		reference = config.walkReference
	elseif key == "Run" or key == "AwakenedRun" then
		reference = config.runReference
	else
		return 1
	end
	if not (speed >= 0 and speed < math.huge) then
		return 1
	end
	return math.clamp(speed / reference, config.rateMin, config.rateMax)
end

-- The dash clip for a dash along (forward, right) of the way the body faces: the stronger axis wins, and
-- a tie goes to forward/back. A zero or non-finite direction plays the plain Dash.
function Locomotion.dashKey(forward: number, right: number): string
	local f, r = math.abs(forward), math.abs(right)
	if not (f < math.huge and r < math.huge) or (f == 0 and r == 0) then
		return "Dash"
	end
	if f >= r then
		return if forward >= 0 then "DashForward" else "DashBack"
	end
	return if right >= 0 then "DashRight" else "DashLeft"
end

function Locomotion.lands(config: Config, fallSeconds: number): boolean
	return fallSeconds >= config.landAfterFallSeconds
end

-- True when `has` finds a playable animation for every key Roblox's Animate script would have played.
function Locomotion.complete(has: (key: string) -> boolean): boolean
	for _, key in REQUIRED do
		if not has(key) then
			return false
		end
	end
	return true
end

return table.freeze(Locomotion)
