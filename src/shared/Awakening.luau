--!strict
--[[
	Inferno Awakening's rules, pure: a meter that hits fill, a state it buys, and what defeat does to both.
	Time is a parameter, like Shared/Status. One State per player, kept by the server across lives.
	The numbers are Config/Awakening (Provisional); the design is docs/AWAKENING_AND_INTERACTIONS.md.
]]

local AwakeningConfig = require("./Config/Awakening")

type Config = AwakeningConfig.AwakeningConfig

export type State = {
	meter: number,
	-- Meter gained lately, newest last, for the cap per window.
	gains: { { at: number, amount: number } },
	-- When the Awakened state ends; nil when not Awakened.
	activeUntil: number?,
}

local Awakening = {}

local function finite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

function Awakening.check(config: Config)
	for name, value in config :: any do
		if type(value) == "number" then
			assert(finite(value) and value >= 0, name .. " must be a finite number >= 0")
		end
	end
	assert(config.meterMax > 0, "meterMax must be > 0")
	assert(config.windowSeconds > 0 and config.durationSeconds > 0, "times must be > 0")
	assert(config.defeatCap <= config.meterMax, "defeatCap is above the meter")
	assert(config.publicStep > 0, "publicStep must be > 0")
	assert(config.cast.awakens == true, "the cast must be the awakening one")
	assert(
		config.damageMultiplier >= 1 and config.burnMultiplier >= 1,
		"a bonus cannot be a penalty"
	)
end

function Awakening.new(): State
	return { meter = 0, gains = {}, activeUntil = nil }
end

function Awakening.isActive(state: State, now: number): boolean
	return state.activeUntil ~= nil and state.activeUntil > now
end

-- Add meter for a hit: nothing while Awakened, no more than the cap per window, never past the top. Returns
-- what was added.
function Awakening.gain(state: State, amount: number, now: number, config: Config): number
	if not (finite(amount) and amount > 0) or Awakening.isActive(state, now) then
		return 0
	end
	-- Gains can arrive a little out of order (a late frame resolves melee before an elemental hit that landed
	-- earlier), so a gain stamped after `now` still counts, and history is kept for two windows, not one.
	local newest = now
	local recent: { { at: number, amount: number } } = {}
	local used = 0
	for _, gain in state.gains do
		newest = math.max(newest, gain.at)
	end
	for _, gain in state.gains do
		if gain.at > newest - 2 * config.windowSeconds then
			table.insert(recent, gain)
			if gain.at > now - config.windowSeconds then
				used += gain.amount
			end
		end
	end
	local added = math.min(amount, config.windowCap - used, config.meterMax - state.meter)
	if added <= 0 then
		state.gains = recent
		return 0
	end
	table.insert(recent, { at = now, amount = added })
	state.gains = recent
	state.meter += added
	return added
end

-- Meter from standing and charging (Config/Energy), which nothing caps but the top: time is its price. Returns what was added.
function Awakening.focus(state: State, amount: number, now: number, config: Config): number
	if not (finite(amount) and amount > 0) or Awakening.isActive(state, now) then
		return 0
	end
	local before = state.meter
	state.meter = math.min(config.meterMax, before + amount)
	-- a full charge ends at the very top: no float dust may keep the last point back
	if config.meterMax - state.meter < 1e-6 then
		state.meter = config.meterMax
	end
	return state.meter - before
end

function Awakening.canActivate(state: State, now: number, config: Config): boolean
	return state.meter >= config.meterMax and not Awakening.isActive(state, now)
end

-- Spend the meter and start the state at `now`. Returns whether it started.
function Awakening.activate(state: State, now: number, config: Config): boolean
	if not Awakening.canActivate(state, now, config) then
		return false
	end
	state.meter = 0
	state.gains = {}
	state.activeUntil = now + config.durationSeconds
	return true
end

-- Defeat ends the state and keeps part of the meter. Safe to call again for the same defeat.
function Awakening.onDefeat(state: State, config: Config)
	state.meter = math.min(state.meter, config.defeatCap)
	state.activeUntil = nil
end

-- The damage multiplier of a fighter's hits at `now`.
function Awakening.damageScale(state: State, now: number, config: Config): number
	return if Awakening.isActive(state, now) then config.damageMultiplier else 1
end

function Awakening.burnScale(state: State, now: number, config: Config): number
	return if Awakening.isActive(state, now) then config.burnMultiplier else 1
end

-- The meter other fighters may see: whole steps only, so it changes at most a few times per fill.
function Awakening.publicMeter(state: State, config: Config): number
	return math.floor(state.meter / config.publicStep) * config.publicStep
end

return table.freeze(Awakening)
