--!strict
--[[
	Pure, frozen-config progression & Cooldown Reduction (CDR) model.
	Zero Roblox APIs, safe to require under Lune and unit-test directly.

	Base cooldowns are tightened for snappy Desktop + Mobile combat pacing.
	CDR scales smoothly with player level and is strictly capped at 45% reduction
	(cdrMultiplier >= 0.55) so effective cooldowns are always positive and bounded.
]]

export type ProgressionState = {
	level: number,
	xp: number,
}

local MAX_LEVEL = 50
local MAX_CDR_REDUCTION = 0.45 -- 45% max reduction -> multiplier floor 0.55
local CDR_PER_LEVEL = 0.015 -- +1.5% CDR per level above 1 (caps at level 31)
local MIN_EFFECTIVE_COOLDOWN = 0.05

local BASE_COOLDOWNS = table.freeze({
	LightAttack = 0.28,
	Dash = 1.6,
	Ability1 = 3.5, -- Ignition Fist (tightened from 6.0s)
	Ability2 = 4.2, -- Crimson Rush (tightened from 7.0s)
	Ability3 = 5.5, -- Infernal Roar (tightened from 9.0s)
	Awakening = 28.0, -- Inferno Awakening (tightened from 45.0s)
})

local ProgressionModel = {}

ProgressionModel.MAX_LEVEL = MAX_LEVEL
ProgressionModel.MAX_CDR_REDUCTION = MAX_CDR_REDUCTION
ProgressionModel.CDR_PER_LEVEL = CDR_PER_LEVEL
ProgressionModel.MIN_EFFECTIVE_COOLDOWN = MIN_EFFECTIVE_COOLDOWN
ProgressionModel.AWAKENING_READY_THRESHOLD = 75
ProgressionModel.BASE_COOLDOWNS = BASE_COOLDOWNS

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function ProgressionModel.clampLevel(level: unknown): number
	if not isFinite(level) then
		return 1
	end
	return math.clamp(math.floor(level :: number), 1, MAX_LEVEL)
end

-- XP required to advance from `level` to `level + 1`.
function ProgressionModel.xpForNextLevel(level: unknown): number
	local lvl = ProgressionModel.clampLevel(level)
	if lvl >= MAX_LEVEL then
		return 0
	end
	return math.floor(100 * (lvl ^ 1.25))
end

function ProgressionModel.new(level: unknown?, xp: unknown?): ProgressionState
	local lvl = ProgressionModel.clampLevel(level)
	local cleanXp = if isFinite(xp) and (xp :: number) > 0 then math.floor(xp :: number) else 0
	local req = ProgressionModel.xpForNextLevel(lvl)
	if lvl >= MAX_LEVEL then
		cleanXp = 0
	elseif cleanXp >= req then
		cleanXp = math.max(0, req - 1)
	end
	return {
		level = lvl,
		xp = cleanXp,
	}
end

-- Returns CDR fraction in [0, MAX_CDR_REDUCTION] (e.g. 0.15 means 15% shorter cooldowns).
function ProgressionModel.cdrReductionForLevel(level: unknown): number
	local lvl = ProgressionModel.clampLevel(level)
	return math.clamp((lvl - 1) * CDR_PER_LEVEL, 0, MAX_CDR_REDUCTION)
end

-- Returns multiplier in [1 - MAX_CDR_REDUCTION, 1.0]. Never <= 0.
function ProgressionModel.cdrMultiplier(state: ProgressionState): number
	return 1 - ProgressionModel.cdrReductionForLevel(state.level)
end

-- Effective cooldown = max(MIN_EFFECTIVE_COOLDOWN, baseCooldown * cdrMultiplier).
function ProgressionModel.effectiveCooldown(baseCooldown: unknown, state: ProgressionState): number
	if not isFinite(baseCooldown) or (baseCooldown :: number) <= 0 then
		return MIN_EFFECTIVE_COOLDOWN
	end
	local scaled = (baseCooldown :: number) * ProgressionModel.cdrMultiplier(state)
	return math.max(MIN_EFFECTIVE_COOLDOWN, scaled)
end

-- Grants non-negative finite XP, handling multi-level-ups and capping cleanly at MAX_LEVEL.
function ProgressionModel.addXp(state: ProgressionState, amount: unknown): number
	if not isFinite(amount) or (amount :: number) <= 0 then
		return 0
	end
	if state.level >= MAX_LEVEL then
		state.xp = 0
		return 0
	end
	local gainedLevels = 0
	local remaining = state.xp + math.floor(amount :: number)
	while state.level < MAX_LEVEL do
		local req = ProgressionModel.xpForNextLevel(state.level)
		if remaining >= req then
			remaining -= req
			state.level += 1
			gainedLevels += 1
		else
			break
		end
	end
	state.xp = if state.level >= MAX_LEVEL then 0 else remaining
	return gainedLevels
end

-- Returns true only when AwakeningMeter is a finite number >= AWAKENING_READY_THRESHOLD.
function ProgressionModel.isAwakeningReady(meterValue: unknown): boolean
	if not isFinite(meterValue) then
		return false
	end
	return (meterValue :: number) >= ProgressionModel.AWAKENING_READY_THRESHOLD
end

-- Compact non-overlapping HUD label for Desktop & Mobile.
function ProgressionModel.formatHudBadge(state: ProgressionState): string
	local cdrPct = math.floor(ProgressionModel.cdrReductionForLevel(state.level) * 100 + 0.5)
	return string.format("LV%d • CDR %d%%", state.level, cdrPct)
end

return table.freeze(ProgressionModel)
