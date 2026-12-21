--!strict
--[[
	Experience to level, pure. XP is the one stored number; the level is worked out from it, so raising the cap or
	bending the curve never strands a save. A level changes looks and titles only, never a fight.

	The step from level L to L + 1 costs 80 + 6 L + 0.06 L^2 XP: about 90 at the start, 1,000 near level 80, 18,000 at
	the very top. Provisional: nobody has levelled with it.
]]

local PlayerLevel = require("./PlayerLevel")

local LevelCurve = {}

local TOTAL: { number } = table.create(PlayerLevel.MAX) -- TOTAL[L]: the XP at which level L begins

function LevelCurve.stepAt(level: number): number
	return math.floor(80 + 6 * level + 0.06 * level * level)
end

do
	local sum = 0
	for level = 1, PlayerLevel.MAX do
		TOTAL[level] = sum
		sum += LevelCurve.stepAt(level)
	end
	table.freeze(TOTAL)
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
	local value = LevelCurve.clampXp(xp)
	local low, high = 1, PlayerLevel.MAX
	while low < high do
		local middle = (low + high + 1) // 2
		if TOTAL[middle] <= value then
			low = middle
		else
			high = middle - 1
		end
	end
	return low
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
