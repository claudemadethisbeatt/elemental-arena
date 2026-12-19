--!strict
--[[
	The light attack combo of one fighter: which stage a request starts, when a held request starts, and
	when a stage's hit lands. Pure, with the Fighter and the clock passed in, so tests control time.

	The server keeps one Memory per Fighter (dropped with it, so a new life starts clean) and calls:
	  advance(...)  first, always: runs every timed event that is due and returns the hits that landed
	  request(...)  then, for a LightAttack request
	  interrupt(..) when the fighter is stunned or killed
	A hit is evaluated once per stage, at its hit moment, so one swing cannot hit twice. Whether a
	hit reaches anyone is Shared/Hit, and what it does to them is the server's.

	A request is refused, started, or held:
	  - Not attacking: starts the next stage if the previous swing ended less than continueWindowSeconds
	    ago (a Recovering fighter is cut short), otherwise stage 1. The Fighter decides whether it may
	    (dead, state, cooldown); the final stage starts a cooldown so the string cannot be restarted at once.
	  - Mid-swing, in the last bufferSeconds: held (one slot) and started the instant the swing ends,
	    unless the fighter was stunned or killed first. The held request is checked again when it fires.
	  - Mid-swing earlier than that, during the final stage, or with a request already held: refused.
]]

local Fighter = require("./Fighter")
local LightComboData = require("./Config/LightCombo")

export type Config = LightComboData.LightComboConfig

export type Memory = {
	-- The stage last started; 0 when none, and after an interrupt.
	stage: number,
	-- When that stage's swing (startup + active) ends.
	swingEndsAt: number,
	-- Counts started stages, so an event names the attack it belongs to.
	attackId: number,
	-- When the current stage's hit is evaluated; nil once it was, or if it was cancelled.
	hitAt: number?,
	-- When a held request starts; nil if none.
	holdUntil: number?,
}

export type Event = { kind: "hit", stage: number, attackId: number, at: number }

export type Outcome = "started" | "held" | "refused"

-- Why a request was refused: the Fighter's reasons, plus "busy" (mid-swing, nothing to hold),
-- "early" (mid-swing, too soon to hold) and "held" (a request is already held).
export type Refusal = Fighter.Refusal | "busy" | "early" | "held"

local LightCombo = {}

local COOLDOWN_KEY = "LightCombo"
local MAX_PASSES = 64

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

-- Errors on a configuration that could not work (a programmer error). Call it at startup and in tests.
function LightCombo.check(config: Config)
	assert(#config.stages >= 1, "a combo needs at least one stage")
	assert(
		isFinite(config.continueWindowSeconds) and config.continueWindowSeconds > 0,
		"continueWindowSeconds must be > 0"
	)
	assert(
		isFinite(config.bufferSeconds) and config.bufferSeconds >= 0,
		"bufferSeconds must be >= 0"
	)
	assert(
		isFinite(config.finalCooldownSeconds) and config.finalCooldownSeconds >= 0,
		"finalCooldownSeconds must be >= 0"
	)
	assert(
		config.maxTargets >= 1 and config.maxTargets % 1 == 0,
		"maxTargets must be an integer >= 1"
	)
	for index, stage in config.stages do
		local where = "stage " .. index .. ": "
		assert(isFinite(stage.damage) and stage.damage >= 0, where .. "damage must be >= 0")
		assert(
			isFinite(stage.startupSeconds) and stage.startupSeconds >= 0,
			where .. "startupSeconds must be >= 0"
		)
		assert(
			isFinite(stage.activeSeconds) and stage.activeSeconds > 0,
			where .. "activeSeconds must be > 0"
		)
		assert(
			isFinite(stage.recoverySeconds) and stage.recoverySeconds >= 0,
			where .. "recoverySeconds must be >= 0"
		)
		assert(
			isFinite(stage.stunSeconds) and stage.stunSeconds >= 0,
			where .. "stunSeconds must be >= 0"
		)
		assert(isFinite(stage.range) and stage.range > 0, where .. "range must be > 0")
		assert(
			isFinite(stage.halfAngleDegrees)
				and stage.halfAngleDegrees > 0
				and stage.halfAngleDegrees <= 180,
			where .. "halfAngleDegrees must be in (0, 180]"
		)
		assert(
			isFinite(stage.heightStuds) and stage.heightStuds >= 0,
			where .. "heightStuds must be >= 0"
		)
		-- A continuation skips recovery. If recovery outlasted the window, a fighter whose combo ended
		-- would still be recovering and a stage 1 request would cut that recovery short.
		if index < #config.stages then
			assert(
				stage.recoverySeconds <= config.continueWindowSeconds,
				where .. "recoverySeconds must not exceed continueWindowSeconds"
			)
		end
	end
end

function LightCombo.new(): Memory
	return { stage = 0, swingEndsAt = 0, attackId = 0, hitAt = nil, holdUntil = nil }
end

local function specFor(config: Config, index: number): Fighter.ActionSpec
	local stage = config.stages[index]
	local swing = stage.startupSeconds + stage.activeSeconds
	-- Every stage checks and sets the same cooldown key. It is zero for all but the last stage, whose
	-- cooldown outlasts the swing and the recovery by finalCooldownSeconds.
	local cooldown = 0
	if index == #config.stages then
		cooldown = swing + stage.recoverySeconds + config.finalCooldownSeconds
	end
	return {
		state = "Attacking",
		activeSeconds = swing,
		recoverySeconds = stage.recoverySeconds,
		cooldownKey = COOLDOWN_KEY,
		cooldownSeconds = cooldown,
	}
end

-- Start stage `index` if the Fighter allows it.
local function begin(
	fighter: Fighter.Fighter,
	memory: Memory,
	config: Config,
	index: number,
	now: number
): (boolean, Fighter.Refusal?)
	local spec = specFor(config, index)
	local allowed: boolean, refusal: Fighter.Refusal? = Fighter.canStart(fighter, spec, now)
	if not allowed then
		return false, refusal
	end
	Fighter.start(fighter, spec, now)
	local stage = config.stages[index]
	local startedAt = fighter.at
	memory.stage = index
	memory.attackId += 1
	memory.swingEndsAt = startedAt + stage.startupSeconds + stage.activeSeconds
	memory.hitAt = startedAt + stage.startupSeconds
	memory.holdUntil = nil
	return true, nil
end

-- The stage a request starts when the fighter is not mid-swing.
local function nextStage(memory: Memory, config: Config, now: number): number
	if
		memory.stage > 0
		and memory.stage < #config.stages
		and now <= memory.swingEndsAt + config.continueWindowSeconds
	then
		return memory.stage + 1
	end
	return 1
end

-- Forget the combo and everything pending: for a stun or a death.
function LightCombo.interrupt(memory: Memory)
	memory.stage = 0
	memory.hitAt = nil
	memory.holdUntil = nil
end

-- The next time anything is due: a state ending, a hit landing or a held request starting.
function LightCombo.nextEventAt(fighter: Fighter.Fighter, memory: Memory): number?
	local soonest = fighter.stateEndsAt
	local hitAt, holdUntil = memory.hitAt, memory.holdUntil
	if hitAt ~= nil and (soonest == nil or hitAt < soonest) then
		soonest = hitAt
	end
	if holdUntil ~= nil and (soonest == nil or holdUntil < soonest) then
		soonest = holdUntil
	end
	return soonest
end

-- Run, in time order, everything due by `now`, so each event sees the state as it was at its time.
-- Returns the hits that landed. Call it before anything else touches the fighter.
function LightCombo.advance(
	fighter: Fighter.Fighter,
	memory: Memory,
	config: Config,
	now: number
): { Event }
	assert(isFinite(now), "now must be a finite number")
	local events: { Event } = {}
	-- Each pass consumes one event, and a combo has a handful per advance (a state end, a hit, a held
	-- start, the next stage's hit...). The bound turns a bug that stops progress into an error instead
	-- of a server that never returns.
	for _ = 1, MAX_PASSES do
		local due = LightCombo.nextEventAt(fighter, memory)
		if due == nil or due > now then
			Fighter.update(fighter, now)
			return events
		end
		Fighter.update(fighter, due)
		-- A stun or death that the caller did not report still cancels what was pending.
		if fighter.state == "Stunned" or fighter.state == "Dead" then
			LightCombo.interrupt(memory)
		end
		local hitAt = memory.hitAt
		if hitAt ~= nil and hitAt <= fighter.at then
			memory.hitAt = nil
			-- The hit moment falls inside the swing, so the fighter is still attacking unless it was
			-- stunned or killed, and that cancelled the hit above.
			table.insert(
				events,
				{ kind = "hit", stage = memory.stage, attackId = memory.attackId, at = hitAt }
			)
		end
		local holdUntil = memory.holdUntil
		if holdUntil ~= nil and holdUntil <= fighter.at then
			memory.holdUntil = nil
			-- Checked again now: the fighter may no longer be allowed to attack.
			begin(fighter, memory, config, memory.stage + 1, fighter.at)
		end
	end
	error("LightCombo.advance made no progress")
end

-- A LightAttack request. Call advance first. Returns the outcome and, when refused, why.
function LightCombo.request(
	fighter: Fighter.Fighter,
	memory: Memory,
	config: Config,
	now: number
): (Outcome, Refusal?)
	assert(isFinite(now), "now must be a finite number")
	Fighter.update(fighter, now)
	if fighter.state == "Attacking" then
		if
			memory.stage == 0
			or fighter.at >= memory.swingEndsAt
			or memory.stage >= #config.stages
		then
			return "refused", "busy"
		elseif memory.holdUntil ~= nil then
			return "refused", "held"
		elseif memory.swingEndsAt - fighter.at > config.bufferSeconds then
			return "refused", "early"
		end
		memory.holdUntil = memory.swingEndsAt
		return "held", nil
	end
	local started: boolean, refusal: Fighter.Refusal? =
		begin(fighter, memory, config, nextStage(memory, config, now), now)
	if started then
		return "started", nil
	end
	return "refused", refusal
end

return table.freeze(LightCombo)
