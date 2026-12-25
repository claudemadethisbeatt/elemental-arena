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
-- `grade`: the rise per stud along the way, for a dash that stays on the ground; nil in the air and for a leap off an edge.
export type Plan = { distance: number, speed: number, grade: number? }

local Dash = {}

Dash.MOST_GRADE = 1.2 -- steeper than this is a wall or a fall, not a slope to follow

local COOLDOWN_KEY = "Dash"
-- An aim shorter than this is no aim: the stick is at rest, or the client sent nothing useful.
local MIN_AIM = 0.1
-- A horizontal facing shorter than this is straight up or down.
local MIN_FACING = 1e-6
-- The most WorldRoot:Blockcast takes, from Roblox's documentation: a side of the shape, and the length of
-- the cast.
local MAX_SHAPE_STUDS = 512
local MAX_REACH_STUDS = 1024
-- Vector3 components are single-precision numbers. The force limit is mass * this, and no character weighs
-- more than a few thousand, so a larger number here could overflow to infinity when it becomes a Vector3,
-- which would make the limit unbounded.
local MAX_FORCE_PER_MASS = 1e30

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

-- The sweep for walls: where it starts, behind the character by this much, and how long it is. It starts
-- behind because Blockcast ignores what the box already overlaps at its start, which would let a dash
-- begin against a wall that only touches the front of the box; from behind, that wall is found.
function Dash.sweep(config: Config): (number, number)
	local pullBack = config.bodyWidthStuds
	return pullBack, pullBack + config.distanceStuds + config.wallSkinStuds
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
	assert(
		isFinite(config.edgeKeepStuds) and config.edgeKeepStuds >= 0,
		"edgeKeepStuds must be >= 0"
	)
	assert(isFinite(config.edgeDropStuds) and config.edgeDropStuds > 0, "edgeDropStuds must be > 0")
	assert(
		isFinite(config.groundStepStuds) and config.groundStepStuds >= 0.5,
		"groundStepStuds must be at least half a stud"
	)
	assert(
		isFinite(config.holdPerMass)
			and config.holdPerMass >= 0
			and config.holdPerMass <= MAX_FORCE_PER_MASS,
		"holdPerMass is not a usable number"
	)
	assert(
		config.bodyWidthStuds <= MAX_SHAPE_STUDS and config.bodyHeightStuds <= MAX_SHAPE_STUDS,
		"the sweep box is larger than Blockcast takes"
	)
	local _, reach = Dash.sweep(config)
	assert(reach <= MAX_REACH_STUDS, "the sweep is longer than Blockcast takes")
	-- What the numbers above add up to must still be numbers: a tiny duration makes an infinite speed.
	local speed = Dash.maxSpeed(config)
	assert(
		isFinite(speed) and speed / config.forceRampSeconds <= MAX_FORCE_PER_MASS,
		"the dash's speed or force is not a usable number"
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

-- The speed of a dash that goes the full distance: the fastest any dash is planned. The server bounds its
-- driving force by this for every dash (Server/Movement), not by the dash's own, lower speed: a dash that
-- stops short of a wall has a low target speed, and a force bounded by that speed is weaker than the
-- character's own ground friction, so the dash barely moves (measured in Studio: a dash planned for 3.3
-- studs moved 0.5).
function Dash.maxSpeed(config: Config): number
	return config.distanceStuds / (config.durationSeconds - config.exitSeconds / 2)
end

-- The most force the dash's constraint may use on the horizontal axes for a character of this mass: enough
-- to reach maxSpeed within forceRampSeconds, whatever this dash's own speed (see maxSpeed).
function Dash.maxForce(config: Config, mass: number): number
	return mass * Dash.maxSpeed(config) / config.forceRampSeconds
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

-- Fit a plan to the ground under it. `ground(d)` is the height of the ground `d` studs along the way, or nil where there is
-- none in reach. A dash that starts in the air, or that carries well past an edge, is left as it is; one that would end just
-- past an edge stops on it; and one that stays on the ground gets the grade it runs along.
function Dash.footing(config: Config, plan: Plan, ground: (d: number) -> number?): Plan
	local from = ground(0)
	if from == nil then
		return plan
	end
	local reached, last = 0, from
	while reached < plan.distance do
		local at = math.min(plan.distance, reached + config.groundStepStuds)
		local height = ground(at)
		if height == nil or last - height > config.edgeDropStuds then
			if
				plan.distance - reached > config.edgeKeepStuds
				or reached < config.minDistanceStuds
			then
				return plan
			end
			break
		end
		reached, last = at, height
	end
	return {
		distance = reached,
		speed = reached / (config.durationSeconds - config.exitSeconds / 2),
		grade = math.clamp((last - from) / reached, -Dash.MOST_GRADE, Dash.MOST_GRADE),
	}
end

-- Where to put a character back if it ended a dash somewhere the dash could not have taken it, or nil if it
-- is fine: (x, z) is the dash's unit direction. More than the tolerance beyond the planned distance, behind
-- the start, or to either side of the line all count. The correction is a point on the planned line, which
-- the sweep found clear when the sweep saw the wall (it does not see one that overlaps the start box, see
-- Server/Movement), never one along the displacement it is correcting (that could lie in a wall). It looks
-- once: a character that is moved after the server looked is not seen (a general anti-exploit pass is later
-- work), and a legitimate collision that displaces the character beyond the tolerance is corrected too.
function Dash.overshoot(
	start: Vec,
	finish: Vec,
	x: number,
	z: number,
	plan: Plan,
	config: Config
): Vec?
	local dx, dz = finish.x - start.x, finish.z - start.z
	local along = dx * x + dz * z
	local across = math.abs(dx * z - dz * x)
	if not (isFinite(along) and isFinite(across) and isFinite(finish.y)) then
		return { x = start.x, y = start.y, z = start.z }
	end
	local tolerance = config.overshootToleranceStuds
	if along <= plan.distance + tolerance and along >= -tolerance and across <= tolerance then
		return nil
	end
	local travelled = math.clamp(along, 0, plan.distance)
	return { x = start.x + x * travelled, y = finish.y, z = start.z + z * travelled }
end

return table.freeze(Dash)
