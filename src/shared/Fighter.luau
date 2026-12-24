--!strict
--[[
	The combat state of one fighter: health, the current action state, its timers and cooldowns.
	Pure: no Roblox APIs and no clock of its own. Every function that depends on time takes `now`
	in seconds from any monotonic source (the server passes os.clock()), so tests control time.

	The server holds one Fighter per living character. A new life is a new Fighter, so nothing from
	the previous life can survive (docs/ARCHITECTURE.md, "Combat state").

	Time rules. Functions that take `now` first settle every timer that has elapsed, so a read never
	sees a stale state. Settling is idempotent. `now` never runs backwards: an earlier value is
	treated as the latest one already seen.

	This module decides only what the state model allows. It invents no gameplay numbers: durations
	and cooldowns arrive in an ActionSpec built from Config data. It does not check combo windows;
	that is Shared/LightCombo.
]]

local CombatState = require("./CombatState")

export type State = CombatState.State

-- The time an action costs. Only the timed action states can be started this way: Attacking,
-- Dodging, Dashing, Casting, Blocking, Charging and Sliding. A block's "active" time is the longest it can be held (a
-- release that never arrives must not hold a guard forever), and its recovery is 0: releasing it, or
-- holding it that long, returns straight to Idle.
export type ActionSpec = {
	state: State,
	activeSeconds: number,
	recoverySeconds: number,
	-- A cooldown starts when the action starts. Both fields are set, or neither.
	cooldownKey: string?,
	cooldownSeconds: number?,
}

export type Refusal = "dead" | "state" | "cooldown"

export type Fighter = {
	health: number,
	maxHealth: number,
	state: State,
	-- When the current timed state ends. nil in Idle and Dead.
	stateEndsAt: number?,
	-- Time spent in Recovering after the current action's active phase ends. Only read during
	-- that phase; every start sets it, so a stale value elsewhere is never used.
	recoverySeconds: number,
	cooldownEnds: { [string]: number },
	-- The latest `now` seen.
	at: number,
}

local ACTION_STATES: { [State]: boolean } = table.freeze({
	Attacking = true,
	Dodging = true,
	Dashing = true,
	Casting = true,
	Blocking = true,
	Charging = true,
	Sliding = true,
})

local Fighter = {}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function checkSpec(spec: ActionSpec)
	assert(ACTION_STATES[spec.state], "not a timed action state: " .. tostring(spec.state))
	assert(isFinite(spec.activeSeconds) and spec.activeSeconds > 0, "activeSeconds must be > 0")
	assert(
		isFinite(spec.recoverySeconds) and spec.recoverySeconds >= 0,
		"recoverySeconds must be >= 0"
	)
	assert(
		spec.state ~= "Blocking" or spec.recoverySeconds == 0,
		"a block has no recovery: the table sends Blocking to Idle, never to Recovering"
	)
	assert(
		spec.state ~= "Sliding" or spec.recoverySeconds == 0,
		"a slide has no recovery: the table sends Sliding to Idle, never to Recovering"
	)
	assert(
		(spec.cooldownKey == nil) == (spec.cooldownSeconds == nil),
		"cooldownKey and cooldownSeconds go together"
	)
	if spec.cooldownKey ~= nil then
		assert(
			type(spec.cooldownKey) == "string" and spec.cooldownKey ~= "",
			"cooldownKey must be a non-empty string"
		)
	end
	if spec.cooldownSeconds ~= nil then
		assert(
			isFinite(spec.cooldownSeconds) and spec.cooldownSeconds >= 0,
			"cooldownSeconds must be >= 0"
		)
	end
end

function Fighter.new(maxHealth: number): Fighter
	assert(isFinite(maxHealth) and maxHealth >= 1, "maxHealth must be a finite number >= 1")
	return {
		health = maxHealth,
		maxHealth = maxHealth,
		state = "Idle",
		stateEndsAt = nil,
		recoverySeconds = 0,
		cooldownEnds = {},
		at = 0,
	}
end

-- Settle every timer that ended by `now`: an action's active phase becomes Recovering (measured
-- from the real end, so a late call does not stretch recovery), then Recovering or Stunned
-- becomes Idle. Dead never changes here.
function Fighter.update(fighter: Fighter, now: number)
	assert(isFinite(now), "now must be a finite number")
	now = math.max(now, fighter.at)
	fighter.at = now
	while true do
		local endsAt = fighter.stateEndsAt
		if endsAt == nil or endsAt > now then
			return
		end
		local state: State = fighter.state
		if ACTION_STATES[state] then
			fighter.state = "Recovering"
			fighter.stateEndsAt = endsAt + fighter.recoverySeconds
		else
			assert(state == "Recovering" or state == "Stunned", "timer on a state that has none")
			fighter.state = "Idle"
			fighter.stateEndsAt = nil
		end
	end
end

-- Whether the action may start now, and if not, why. Refusals are checked in the order
-- dead, state, cooldown. Never changes the fighter except by settling elapsed timers.
function Fighter.canStart(fighter: Fighter, spec: ActionSpec, now: number): (boolean, Refusal?)
	checkSpec(spec)
	Fighter.update(fighter, now)
	if fighter.state == "Dead" then
		return false, "dead"
	end
	if not CombatState.canTransition(fighter.state, spec.state) then
		return false, "state"
	end
	local key = spec.cooldownKey
	if key ~= nil and (fighter.cooldownEnds[key] or 0) > fighter.at then
		return false, "cooldown"
	end
	return true, nil
end

-- Start the action if it is allowed. Returns whether it started.
function Fighter.start(fighter: Fighter, spec: ActionSpec, now: number): boolean
	if not Fighter.canStart(fighter, spec, now) then
		return false
	end
	fighter.state = spec.state
	fighter.stateEndsAt = fighter.at + spec.activeSeconds
	fighter.recoverySeconds = spec.recoverySeconds
	if spec.cooldownKey ~= nil then
		fighter.cooldownEnds[spec.cooldownKey] = fighter.at + (spec.cooldownSeconds :: number)
	end
	return true
end

-- Start the action straight out of Recovering, skipping what is left of the recovery. Every other rule of
-- `start` holds (the spec, the cooldown). The transition table does not allow it (Recovering never goes to
-- Casting): whoever calls this has already decided that a cancel is legal, which is Shared/LightCombo's
-- window. Returns whether it started; on false the fighter is exactly as it was.
function Fighter.startFromRecovery(fighter: Fighter, spec: ActionSpec, now: number): boolean
	Fighter.update(fighter, now)
	if fighter.state ~= "Recovering" then
		return false
	end
	-- Asked of a copy that is already Idle, so the real fighter changes only once the start is certain.
	local idle = table.clone(fighter)
	idle.state = "Idle"
	idle.stateEndsAt = nil
	if not Fighter.canStart(idle, spec, now) then
		return false
	end
	fighter.state = "Idle"
	fighter.stateEndsAt = nil
	return Fighter.start(fighter, spec, now)
end

-- End a held action early (the player let go): a block goes straight to Idle, a charge to its recovery, and a slide that
-- was jumped out of to Idle.
-- Returns whether the fighter was holding `state`. Any other state is left alone: a release that arrives
-- late, twice, or after a stun changes nothing.
function Fighter.release(fighter: Fighter, now: number, state: State?): boolean
	Fighter.update(fighter, now)
	local held = state or "Blocking"
	if
		fighter.state ~= held or (held ~= "Blocking" and held ~= "Charging" and held ~= "Sliding")
	then
		return false
	end
	if held == "Charging" then
		fighter.state = "Recovering"
		fighter.stateEndsAt = fighter.at + fighter.recoverySeconds
	else
		fighter.state = "Idle"
		fighter.stateEndsAt = nil
	end
	return true
end

-- Leave a charge at once, with no recovery: the fighter does something else instead. Returns whether it was charging.
function Fighter.breakCharge(fighter: Fighter, now: number): boolean
	Fighter.update(fighter, now)
	if fighter.state ~= "Charging" then
		return false
	end
	fighter.state = "Idle"
	fighter.stateEndsAt = nil
	return true
end

-- Interrupt into Stunned for `seconds`. Cancels the current action and its recovery. A stun on an
-- already stunned fighter extends it and never shortens it. Returns false when the state model
-- does not allow it (a dodge cannot be stunned, and the dead stay dead).
function Fighter.stun(fighter: Fighter, seconds: number, now: number): boolean
	assert(isFinite(seconds) and seconds > 0, "stun seconds must be > 0")
	Fighter.update(fighter, now)
	if not CombatState.canTransition(fighter.state, "Stunned") then
		return false
	end
	local endsAt = fighter.at + seconds
	if fighter.state == "Stunned" then
		endsAt = math.max(endsAt, fighter.stateEndsAt :: number)
	end
	fighter.state = "Stunned"
	fighter.stateEndsAt = endsAt
	return true
end

-- End the fighter's life from any state: timers and cooldowns are dropped and nothing
-- brings it back. Returns false if it was already dead.
function Fighter.kill(fighter: Fighter): boolean
	if fighter.state == "Dead" then
		return false
	end
	fighter.health = 0
	fighter.state = "Dead"
	fighter.stateEndsAt = nil
	table.clear(fighter.cooldownEnds)
	return true
end

-- Remove health. Returns the health actually removed and whether this hit killed the fighter.
-- The dead take no damage.
function Fighter.damage(fighter: Fighter, amount: number): (number, boolean)
	assert(isFinite(amount) and amount >= 0, "damage must be a finite number >= 0")
	if fighter.state == "Dead" then
		return 0, false
	end
	local applied = math.min(amount, fighter.health)
	fighter.health -= applied
	-- Scaled damage (Awakening's 10%) leaves float dust: 100 minus a sum that is exactly 100 on paper can be 3e-15.
	if fighter.health < 1e-9 then
		fighter.health = 0
		Fighter.kill(fighter)
		return applied, true
	end
	return applied, false
end

return table.freeze(Fighter)
