--!strict
--[[
	The rules of the directional dash. Pure: positions and numbers in, numbers out, so they are testable
	without Roblox. What the server does with them (the sweep for walls, the constraint that moves the
	character, putting it back if it overshot) is Server/Movement; whether a dash may start at all is the
	Fighter (state, cooldown, death), which Dash.spec describes.

	The dash is authoritative on the server: the client only says which way it is pointing, and the server
	normalizes that, finds how far it may go, and decides everything else. Nothing here reads a client's
	claim about distance or time.
]]

local DashData = require("./Config/Dash")
local Fighter = require("./Fighter")

export type Config = DashData.DashConfig

export type Vec = { x: number, y: number, z: number }

-- How far the dash goes and how fast it must move to cover that in its duration.
export type Plan = { distance: number, speed: number }

local Dash = {}

local COOLDOWN_KEY = "Dash"
-- An aim shorter than this is no aim: the stick is at rest, or the client sent nothing useful.
local MIN_AIM = 0.1
-- A horizontal facing shorter than this is straight up or down.
local MIN_FACING = 1e-6

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function unit(x: number, z: number, minLength: number): (number?, number?)
	local length = math.sqrt(x * x + z * z)
	if not isFinite(length) or length < minLength then
		return nil, nil
	end
	return x / length, z / length
end

-- Errors on a configuration that could not work (a programmer error). Call it at startup and in tests.
function Dash.check(config: Config)
	assert(isFinite(config.distanceStuds) and config.distanceStuds > 0, "distanceStuds must be > 0")
	assert(
		isFinite(config.durationSeconds) and config.durationSeconds > 0,
		"durationSeconds must be > 0"
	)
	assert(
		isFinite(config.exitSeconds)
			and config.exitSeconds >= 0
			and config.exitSeconds <= config.durationSeconds,
		"exitSeconds must be in [0, durationSeconds]"
	)
	assert(
		isFinite(config.recoverySeconds) and config.recoverySeconds >= 0,
		"recoverySeconds must be >= 0"
	)
	assert(
		isFinite(config.cooldownSeconds) and config.cooldownSeconds >= 0,
		"cooldownSeconds must be >= 0"
	)
	assert(
		isFinite(config.minDistanceStuds)
			and config.minDistanceStuds > 0
			and config.minDistanceStuds <= config.distanceStuds,
		"minDistanceStuds must be in (0, distanceStuds]"
	)
	assert(
		isFinite(config.wallSkinStuds) and config.wallSkinStuds >= 0,
		"wallSkinStuds must be >= 0"
	)
	assert(
		isFinite(config.bodyWidthStuds) and config.bodyWidthStuds > 0,
		"bodyWidthStuds must be > 0"
	)
	assert(
		isFinite(config.bodyHeightStuds) and config.bodyHeightStuds > 0,
		"bodyHeightStuds must be > 0"
	)
	assert(
		isFinite(config.forceRampSeconds) and config.forceRampSeconds > 0,
		"forceRampSeconds must be > 0"
	)
	assert(
		isFinite(config.overshootToleranceStuds) and config.overshootToleranceStuds >= 0,
		"overshootToleranceStuds must be >= 0"
	)
end

-- The Fighter action of a dash: Dashing for the duration, then Recovering, on its own cooldown.
function Dash.spec(config: Config): Fighter.ActionSpec
	return {
		state = "Dashing",
		activeSeconds = config.durationSeconds,
		recoverySeconds = config.recoverySeconds,
		cooldownKey = COOLDOWN_KEY,
		cooldownSeconds = config.cooldownSeconds,
	}
end

-- The unit direction on the ground plane (x, z) of a dash: the client's aim if it sent a usable one, else
-- the way the character faces. nil if neither points anywhere (facing straight up or down, no aim).
-- The aim has already passed the Contract's checks; this still never trusts it.
function Dash.direction(aimX: number?, aimZ: number?, facing: Vec): (number?, number?)
	if aimX ~= nil and aimZ ~= nil then
		local x, z = unit(aimX, aimZ, MIN_AIM)
		if x ~= nil and z ~= nil then
			return x, z
		end
	end
	return unit(facing.x, facing.z, MIN_FACING)
end

-- How far a dash goes and how fast, given how far the way ahead is clear (math.huge if nothing is
-- there). nil if a wall leaves less than minDistanceStuds: the dash does not start.
function Dash.plan(config: Config, clearDistance: number): Plan?
	if clearDistance ~= clearDistance then
		return nil
	end
	local distance = math.min(config.distanceStuds, clearDistance - config.wallSkinStuds)
	if distance < config.minDistanceStuds then
		return nil
	end
	-- Constant speed, then a linear fall to zero over exitSeconds, which covers half of what the same time
	-- at full speed would: so distance = speed * (duration - exit / 2).
	return {
		distance = distance,
		speed = distance / (config.durationSeconds - config.exitSeconds / 2),
	}
end

-- Where to put a character back if it ended a dash farther from where it started than the dash allowed
-- (plus the tolerance), or nil if it is fine. The server's view lags the client's, so this can only miss a
-- cheat for a moment, never punish a clean dash.
function Dash.overshoot(start: Vec, finish: Vec, plan: Plan, config: Config): Vec?
	local dx, dz = finish.x - start.x, finish.z - start.z
	local length = math.sqrt(dx * dx + dz * dz)
	if not isFinite(length) or not isFinite(finish.y) then
		return { x = start.x, y = start.y, z = start.z }
	end
	if length <= plan.distance + config.overshootToleranceStuds then
		return nil
	end
	local scale = plan.distance / length
	return { x = start.x + dx * scale, y = finish.y, z = start.z + dz * scale }
end

return table.freeze(Dash)
