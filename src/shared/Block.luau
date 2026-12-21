--!strict
--[[
	The rules of blocking. Pure: states and positions in, numbers out. Whether a block may be raised is the
	Fighter's decision (Idle only, off cooldown, alive), which Block.spec describes; this module decides
	whether a block stops a given hit and what it leaves of it. Server/Combat calls it when a hit lands.

	A block is directional: it guards the arc in front of the defender and nothing behind or beside. Whoever
	is hit from there takes full damage and the full stun. Raised just before the blow it is a parry (isParry). It is
	raised the moment the server accepts the
	request, so a press that reaches the server after a hit's moment does not block that hit. The arc is
	on the ground plane; whether the hit reaches the victim at all (including its height) is Shared/Hit.
]]

local BlockData = require("./Config/Block")
local Fighter = require("./Fighter")
local LightCombo = require("./LightCombo")

export type Config = BlockData.BlockConfig

export type Vec = { x: number, y: number, z: number }

local Block = {}

local COOLDOWN_KEY = "Block"
-- Floating-point slack at the edge of the arc, in cosine units.
local EDGE = 1e-9
-- Closer than this (horizontally), the angle is meaningless and the attacker counts as in front.
local OVERLAP = 1e-6

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function finiteVec(vec: Vec): boolean
	return isFinite(vec.x) and isFinite(vec.y) and isFinite(vec.z)
end

-- Errors on a configuration that could not work (a programmer error). Call it at startup and in tests.
function Block.check(config: Config)
	assert(
		isFinite(config.halfAngleDegrees)
			and config.halfAngleDegrees > 0
			and config.halfAngleDegrees <= 180,
		"halfAngleDegrees must be in (0, 180]"
	)
	assert(
		isFinite(config.damageMultiplier)
			and config.damageMultiplier >= 0
			and config.damageMultiplier <= 1,
		"damageMultiplier must be in [0, 1]"
	)
	assert(type(config.blocksStun) == "boolean", "blocksStun must be a boolean")
	assert(
		isFinite(config.maxHoldSeconds) and config.maxHoldSeconds > 0,
		"maxHoldSeconds must be > 0"
	)
	assert(
		isFinite(config.cooldownSeconds) and config.cooldownSeconds >= 0,
		"cooldownSeconds must be >= 0"
	)
	for _, name in { "parryWindowMs", "parryStunMs", "guardBreakMs" } do
		local value = (config :: any)[name]
		assert(isFinite(value) and value > 0, name .. " must be > 0")
	end
	assert(
		config.parryWindowMs <= config.cooldownSeconds * 1000,
		"a parry window longer than the cooldown could be held open by tapping"
	)
end

-- Was a guard raised at `raisedAt` a parry against a blow at `at`? Both on the same clock, in seconds.
function Block.isParry(config: Config, raisedAt: number, at: number): boolean
	local since = (at - raisedAt) * 1000
	return since >= 0 and since <= config.parryWindowMs + EDGE
end

-- The Fighter action of a block: Blocking for at most maxHoldSeconds, straight back to Idle, with a cooldown
-- from its start.
function Block.spec(config: Config): Fighter.ActionSpec
	return {
		state = "Blocking",
		activeSeconds = config.maxHoldSeconds,
		recoverySeconds = 0,
		cooldownKey = COOLDOWN_KEY,
		cooldownSeconds = config.cooldownSeconds,
	}
end

-- Raise a block: the Fighter decides whether it may start (alive, Idle, off cooldown), and a block that
-- started ends the combo the fighter was in, like a dash. Returns whether it was raised. Server/Combat calls
-- this, so the rule is the one the tests run.
function Block.raise(
	fighter: Fighter.Fighter,
	combo: LightCombo.Memory,
	config: Config,
	now: number
): boolean
	local raised = Fighter.start(fighter, Block.spec(config), now)
	if raised then
		LightCombo.interrupt(combo)
	end
	return raised
end

-- Whether a defender in `state`, standing at `defender` and facing `facing`, blocks a hit from `attacker`.
-- Anything not finite is not blocked: a broken position gets no benefit of the doubt.
function Block.blocks(
	state: string,
	defender: Vec,
	facing: Vec,
	attacker: Vec,
	config: Config
): boolean
	if
		state ~= "Blocking"
		or not (finiteVec(defender) and finiteVec(facing) and finiteVec(attacker))
	then
		return false
	end
	local length = math.sqrt(facing.x * facing.x + facing.z * facing.z)
	if length <= OVERLAP then
		return false -- no horizontal facing, so no front
	end
	local dx, dz = attacker.x - defender.x, attacker.z - defender.z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance <= OVERLAP then
		return true
	end
	local cosine = (dx * facing.x + dz * facing.z) / (distance * length)
	return cosine >= math.cos(math.rad(config.halfAngleDegrees)) - EDGE
end

-- What is left of a blocked hit: its damage and its stun.
function Block.mitigate(config: Config, damage: number, stunSeconds: number): (number, number)
	return damage * config.damageMultiplier, if config.blocksStun then 0 else stunSeconds
end

-- What a hit does to the defender once a block is taken into account: the damage and stun it brings in,
-- reduced if `blocks` says this block stops it. Server/Combat calls this when a hit lands, so the rule is
-- the one the tests run.
function Block.resolve(
	state: string,
	defender: Vec,
	facing: Vec,
	attacker: Vec,
	config: Config,
	damage: number,
	stunSeconds: number
): (number, number)
	if Block.blocks(state, defender, facing, attacker, config) then
		return Block.mitigate(config, damage, stunSeconds)
	end
	return damage, stunSeconds
end

return table.freeze(Block)
