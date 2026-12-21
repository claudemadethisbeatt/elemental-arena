--!strict
--[[
	The light attack combo of one fighter: which stage a request starts, when a held request starts, and
	when a stage's hit lands. Pure, with the Fighter and the clock passed in, so tests control time.

	The server keeps one Memory per Fighter (dropped with it, so a new life starts clean) and calls:
	  advanceAll(..) first, always, for every fighter: runs every timed event that is due, in time order
	                 across all of them, and hands each landed hit to a resolver (advance does the same
	                 for one fighter alone)
	  request(...)   then, for a LightAttack request
	  interrupt(..)  when the fighter is stunned or killed
	  connected(..)  for a landed hit that did damage and was not blocked: opens the cancel window
	  cancelRecovery(..) when an ability that may cut a recovery is requested (see below)
	advance and request must be given the SAME `now` (one reading of the clock per operation): a held start
	that falls between two different readings would be skipped.
	A hit is evaluated once per stage, at its hit moment, so one swing cannot hit twice. Whether a
	hit reaches anyone is Shared/Hit, and what it does to them is the server's.

	A request is refused, started, or held:
	  - Not attacking: starts the next stage if the previous swing ended less than continueWindowSeconds
	    ago (a Recovering fighter is cut short), otherwise stage 1. The Fighter decides whether it may
	    (dead, state, cooldown); the final stage starts a cooldown so the string cannot be restarted at once.
	  - Mid-swing, in the last bufferSeconds: held (one slot) and started the instant the swing ends,
	    unless the fighter was stunned or killed first. The held request is checked again when it fires.
	  - Mid-swing earlier than that, during the final stage, or with a request already held: refused.

	Cancel window (docs/DECISIONS.md D-022, Provisional). A hit of stage 1, 2 or 3 that connected opens a one-shot
	window for the rest of THAT attack's recovery: an ability that may cut a recovery then starts at once instead of
	waiting for Idle (Fighter.startFromRecovery). A miss, a blocked hit and the final stage open none: after the
	final stage a cancel would make an unavoidable link. The window is spent by its use and cleared by the next
	stage, a stun, a death, a block, a dash or any other ability (all of them call interrupt, or start a new stage),
	and a new life starts with a new Memory.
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
	-- When the recovery of the attack that connected ends, while its cancel window is open; nil otherwise.
	cancelUntil: number?,
}

export type Event = { kind: "hit", stage: number, attackId: number, at: number }

-- One fighter as the world sees it: who, its Fighter and its combo.
export type Slot = { id: number, fighter: Fighter.Fighter, combo: Memory }

export type Outcome = "started" | "held" | "refused"

-- Why a request was refused: the Fighter's reasons, plus "busy" (mid-swing, nothing to hold),
-- "early" (mid-swing, too soon to hold) and "held" (a request is already held).
export type Refusal = Fighter.Refusal | "busy" | "early" | "held"

local LightCombo = {}

local COOLDOWN_KEY = "LightCombo"
local MAX_PASSES = 64
local MAX_STEPS = 512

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
	return {
		stage = 0,
		swingEndsAt = 0,
		attackId = 0,
		hitAt = nil,
		holdUntil = nil,
		cancelUntil = nil,
	}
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
	-- The Fighter's own deadline, not a re-sum of the parts: the two can differ by a rounding error.
	local swingEndsAt = fighter.stateEndsAt
	assert(swingEndsAt ~= nil, "a started action has an end")
	memory.stage = index
	memory.attackId += 1
	memory.swingEndsAt = swingEndsAt
	memory.hitAt = startedAt + stage.startupSeconds
	memory.holdUntil = nil
	memory.cancelUntil = nil -- a new swing: the window belonged to the one before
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

-- Forget the combo and everything pending, the cancel window included: for a stun or a death, and for
-- anything else that ends the combo (a dash, a block, an ability).
function LightCombo.interrupt(memory: Memory)
	memory.stage = 0
	memory.hitAt = nil
	memory.holdUntil = nil
	memory.cancelUntil = nil
end

-- The hit `event` (from advance) connected: it did damage and no block cut it. Opens the cancel window for the
-- rest of that attack's recovery, if it was a stage before the final one and the attacker is still in that very
-- swing (a stun or a newer swing, by a trade at the same instant, opens nothing). The server decides what
-- "connected" means; a client never says it.
function LightCombo.connected(
	fighter: Fighter.Fighter,
	memory: Memory,
	config: Config,
	event: Event
)
	if
		event.stage >= #config.stages
		or event.attackId ~= memory.attackId
		or fighter.state ~= "Attacking"
	then
		return
	end
	memory.cancelUntil = memory.swingEndsAt + config.stages[event.stage].recoverySeconds
end

-- Start `spec` out of the recovery of the light attack that connected, if its window is open: the fighter is
-- Recovering from that very attack and it has not ended. The window is spent only when the cast starts, so a
-- refusal (an ability on cooldown) costs nothing. Returns whether it started. Call advance (or advanceAll) first.
function LightCombo.cancelRecovery(
	fighter: Fighter.Fighter,
	memory: Memory,
	spec: Fighter.ActionSpec,
	now: number
): boolean
	assert(isFinite(now), "now must be a finite number")
	Fighter.update(fighter, now)
	local until_ = memory.cancelUntil
	-- Recovering after update means it has not ended. stateEndsAt is the very sum connected stored, so a
	-- recovery of anything else never matches.
	if until_ == nil or fighter.state ~= "Recovering" or fighter.stateEndsAt ~= until_ then
		return false
	end
	if not Fighter.startFromRecovery(fighter, spec, now) then
		return false
	end
	-- Like any ability, the cast ends the combo; interrupt also spends the window.
	LightCombo.interrupt(memory)
	return true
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
		-- A stun or death that the caller did not report still cancels what was pending. The state is
		-- read before the clock moves: a short stun may be over by this event, and what it cancelled
		-- must stay cancelled.
		local before = fighter.state
		Fighter.update(fighter, due)
		if before == "Stunned" or fighter.state == "Stunned" or fighter.state == "Dead" then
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

type Landed = { slot: Slot, event: Event }

-- Run, in time order across all the fighters, everything due by `now`, and give each landed hit to
-- `resolve`. The fighters are brought to each moment together and the hits of that moment are then
-- resolved in id order, all of them: two fighters who hit at the same instant trade, and a hit that
-- lands earlier (a kill, a stun) cancels what the other fighter had pending for later, because
-- `resolve` may damage, stun or kill any slot and call `interrupt` for it. Fighters are not
-- advanced one after the other, which would let a later hit land before an earlier one.
-- `configOf` is each slot's own combo (its fighter's style), so fighters may have different combos.
function LightCombo.advanceAll(
	slots: { Slot },
	configOf: (slot: Slot) -> Config,
	now: number,
	resolve: (slot: Slot, event: Event) -> ()
)
	assert(isFinite(now), "now must be a finite number")
	for _ = 1, MAX_STEPS do
		local step: number? = nil
		for _, slot in slots do
			local due = LightCombo.nextEventAt(slot.fighter, slot.combo)
			if due ~= nil and due <= now and (step == nil or due < step) then
				step = due
			end
		end
		if step == nil then
			for _, slot in slots do
				Fighter.update(slot.fighter, now)
			end
			return
		end
		local landed: { Landed } = {}
		for _, slot in slots do
			for _, event in LightCombo.advance(slot.fighter, slot.combo, configOf(slot), step) do
				table.insert(landed, { slot = slot, event = event })
			end
		end
		-- One fighter lands at most one hit at a given instant, so the id alone fixes the order.
		table.sort(landed, function(a: Landed, b: Landed): boolean
			return a.slot.id < b.slot.id
		end)
		for _, hit in landed do
			resolve(hit.slot, hit.event)
		end
	end
	error("LightCombo.advanceAll made no progress")
end

-- A LightAttack request. Call advance (or advanceAll) first. Returns the outcome and, when refused, why.
function LightCombo.request(
	fighter: Fighter.Fighter,
	memory: Memory,
	config: Config,
	now: number
): (Outcome, Refusal?)
	assert(isFinite(now), "now must be a finite number")
	Fighter.update(fighter, now)
	-- The Fighter's own clock, which never runs backwards: a request stamped earlier than the last one
	-- must not reopen a window that has closed.
	local at = fighter.at
	if fighter.state == "Attacking" then
		if memory.stage == 0 or at >= memory.swingEndsAt or memory.stage >= #config.stages then
			return "refused", "busy"
		elseif memory.holdUntil ~= nil then
			return "refused", "held"
		elseif at < memory.swingEndsAt - config.bufferSeconds then
			-- Compared as times, not as a remaining duration: that subtraction can land a rounding
			-- error on the wrong side of the buffer's first instant.
			return "refused", "early"
		end
		memory.holdUntil = memory.swingEndsAt
		return "held", nil
	end
	local started: boolean, refusal: Fighter.Refusal? =
		begin(fighter, memory, config, nextStage(memory, config, at), at)
	if started then
		return "started", nil
	end
	return "refused", refusal
end

return table.freeze(LightCombo)
