--!strict
--[[
	How the bars move, pure. The pale trail behind the health bar holds a moment after a hit, then drains to the new value. A
	bar that fills by the clock settles on what the server says without a jump back.
]]

export type DrainState = {
	shownFraction: number, -- trailing yellow/gold bar width (0..1)
	holdRemaining: number, -- pause before trailing bar begins draining
	lastFraction: number, -- last observed health fraction
}

local DRAIN_HOLD_SECONDS = 0.28
local DRAIN_RATE_PER_SECOND = 0.65
-- The screen runs a bar on until it hears that its charge is over, so what it hears then is a little less than it shows.
local SLIP = 0.05 -- a step back no longer than this is that, and no price paid: a share of the bar
local SLIP_BACK = 0.03 -- of the bar a second

local HudPolishModel = {}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function clamp01(value: unknown, fallback: number): number
	if not isFinite(value) then
		return fallback
	end
	return math.clamp(value :: number, 0, 1)
end

function HudPolishModel.newDrain(initialFraction: number): DrainState
	local clamped = clamp01(initialFraction, 0)
	return {
		shownFraction = clamped,
		holdRemaining = 0,
		lastFraction = clamped,
	}
end

-- What a bar that fills by the clock shows, given what it showed and what it should: a gain and a price at once, a small step
-- back so slowly that it is no jump. Shares of the bar.
function HudPolishModel.settle(shown: number, target: number, dt: number): number
	local goal = clamp01(target, 0)
	if goal < shown and shown - goal <= SLIP and isFinite(dt) then
		return math.max(goal, shown - SLIP_BACK * math.max(0, dt))
	end
	return goal
end

-- Advance the trailing damage-drain bar toward targetFraction over dt seconds.
-- Handles 0 HP, overheal (>1), rapid multi-hit combos, and NaN/inf inputs safely.
function HudPolishModel.stepDrain(state: DrainState, targetFraction: number, dt: number): DrainState
	local target = clamp01(targetFraction, state.lastFraction)
	local deltaTime = if isFinite(dt) then math.max(0, dt) else 0
	local shown = clamp01(state.shownFraction, target)
	local hold = if isFinite(state.holdRemaining) then math.max(0, state.holdRemaining) else 0

	if target < state.lastFraction then
		-- Damage landed (including rapid multi-hit): hold trailing bar at highest shown/prior width.
		shown = math.max(shown, clamp01(state.lastFraction, target))
		hold = DRAIN_HOLD_SECONDS
	elseif target > shown then
		-- Healed or respawned: snap trailing bar up immediately so it never lags behind.
		shown = target
		hold = 0
	end

	if target < shown then
		if hold > 0 then
			hold = math.max(0, hold - deltaTime)
		else
			shown = math.max(target, shown - DRAIN_RATE_PER_SECOND * deltaTime)
		end
	end

	return {
		shownFraction = shown,
		holdRemaining = hold,
		lastFraction = target,
	}
end

return table.freeze(HudPolishModel)
