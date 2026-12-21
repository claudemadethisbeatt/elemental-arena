--!strict
--[[
	The pale trail behind the health bar, pure: it holds a moment after a hit, then drains to the new value.
]]

export type DrainState = {
	shownFraction: number, -- trailing yellow/gold bar width (0..1)
	holdRemaining: number, -- pause before trailing bar begins draining
	lastFraction: number, -- last observed health fraction
}

local DRAIN_HOLD_SECONDS = 0.28
local DRAIN_RATE_PER_SECOND = 0.65
local HudPolishModel = {}

HudPolishModel.DRAIN_HOLD_SECONDS = DRAIN_HOLD_SECONDS
HudPolishModel.DRAIN_RATE_PER_SECOND = DRAIN_RATE_PER_SECOND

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
