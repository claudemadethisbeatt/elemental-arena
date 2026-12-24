--!strict
--[[
	Experience to level, pure. XP is the one stored number; the level is worked out from it, so raising the cap or
	bending the curve never strands a save. A level changes looks and titles only, never a fight.

	The step from level L to L + 1 costs 80 + 6 L + 0.06 L^2 XP up to level 100: about 90 at the start, 1,280 at the end.
	From there it grows by little more than a point a level, to 2,360 at the very top, so that the road stays the same
	road: a won duel (Shared/XpRules) is about a fifth of a level at 100 and a tenth at 1,000. Provisional: nobody has
	levelled with it.

	The FIRST curve, which ended at level 500, went on steepening and asked 18,000 for its last step. Saves of that time hold
	its XP; `fromFirst` gives them the same level, and the same way into it, on this one.
]]

local PlayerLevel = require("./PlayerLevel")

local LevelCurve = {}

local EVEN = 100 -- the level from which the steps grow evenly
local RISE = 1.2 -- XP more for each step after it
local FIRST_MAX = 500 -- where the first curve ended

local function firstStep(level: number): number
	return math.floor(80 + 6 * level + 0.06 * level * level)
end

function LevelCurve.stepAt(level: number): number
	return if level <= EVEN
		then firstStep(level)
		else firstStep(EVEN) + math.floor(RISE * (level - EVEN))
end

-- [L]: the XP at which level L begins.
local function totals(most: number, step: (level: number) -> number): { number }
	local out: { number } = table.create(most)
	local sum = 0
	for level = 1, most do
		out[level] = sum
		sum += step(level)
	end
	return table.freeze(out) :: any
end
local TOTAL = totals(PlayerLevel.MAX, LevelCurve.stepAt)
local FIRST_TOTAL = totals(FIRST_MAX, firstStep)

-- The highest level that has begun at `xp`.
local function reached(begins: { number }, xp: number): number
	local low, high = 1, #begins
	while low < high do
		local middle = (low + high + 1) // 2
		if begins[middle] <= xp then
			low = middle
		else
			high = middle - 1
		end
	end
	return low
end

LevelCurve.MAX_XP = TOTAL[PlayerLevel.MAX]

-- XP as a stored value may be anything: a whole number from 0 to MAX_XP comes back.
function LevelCurve.clampXp(xp: unknown): number
	if type(xp) ~= "number" or xp ~= xp then
		return 0
	end
	return math.floor(math.clamp(xp, 0, LevelCurve.MAX_XP))
end

-- The XP at which `level` begins.
function LevelCurve.totalFor(level: unknown): number
	return TOTAL[PlayerLevel.clamp(level)]
end

function LevelCurve.levelFor(xp: unknown): number
	return reached(TOTAL, LevelCurve.clampXp(xp))
end

-- XP counted on the first curve, as XP on this one: the same level, and as far into it.
function LevelCurve.fromFirst(xp: unknown): number
	if type(xp) ~= "number" or xp ~= xp then
		return 0
	end
	local value = math.floor(math.clamp(xp, 0, FIRST_TOTAL[FIRST_MAX]))
	local level = reached(FIRST_TOTAL, value)
	local into = value - FIRST_TOTAL[level]
	return TOTAL[level] + into * LevelCurve.stepAt(level) // firstStep(level)
end

export type Progress = { level: number, into: number, needed: number }

-- How far into its level an XP total is. At the cap `needed` is 0.
function LevelCurve.progress(xp: unknown): Progress
	local value = LevelCurve.clampXp(xp)
	local level = LevelCurve.levelFor(value)
	return {
		level = level,
		into = value - TOTAL[level],
		needed = if level >= PlayerLevel.MAX then 0 else LevelCurve.stepAt(level),
	}
end

return table.freeze(LevelCurve)
