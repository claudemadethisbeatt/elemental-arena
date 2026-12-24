--!strict
--[[
	The one place that decides "what level is this player". Every reader (HUD, nametags, ult
	presentation, ult rules, debug tools) goes through here so a stray attribute name can never leave one
	system at level 1 while another reads 1,000.

	Order: the `PlayerLevel` attribute, then the older `Level` attribute, then 1. A value that is not a
	finite number is skipped. The result is floored and clamped to 1..MAX.

	A level is progression and looks only. No combat rule may read it (tests/LevelParity.spec).
]]

-- A Player, Model or anything with GetAttribute/SetAttribute (typed any so tests can pass tables)
export type AttributeHolder = any

local MAX = 1000

local PlayerLevel = {}

PlayerLevel.MAX = MAX
-- The levels that are told louder than others (client Hud/LevelToast, Vfx/LevelFx).
PlayerLevel.MILESTONES = table.freeze({ 50, 100, 250, 500, 750, 1000 })
PlayerLevel.PRIMARY_ATTRIBUTE = "PlayerLevel"
PlayerLevel.FALLBACK_ATTRIBUTE = "Level"

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function PlayerLevel.clamp(level: unknown): number
	if not isFinite(level) then
		return 1
	end
	return math.clamp(math.floor(level :: number), 1, MAX)
end

-- primary (PlayerLevel) wins, then fallback (Level), else 1
function PlayerLevel.fromValues(primary: unknown, fallback: unknown): number
	if isFinite(primary) then
		return PlayerLevel.clamp(primary)
	end
	return PlayerLevel.clamp(fallback)
end

function PlayerLevel.get(holder: AttributeHolder?): number
	if holder == nil then
		return 1
	end
	return PlayerLevel.fromValues(
		holder:GetAttribute(PlayerLevel.PRIMARY_ATTRIBUTE),
		holder:GetAttribute(PlayerLevel.FALLBACK_ATTRIBUTE)
	)
end

-- True when either attribute holds a usable level (so the server/debug tool owns progression)
function PlayerLevel.isPublished(holder: AttributeHolder?): boolean
	if holder == nil then
		return false
	end
	return isFinite(holder:GetAttribute(PlayerLevel.PRIMARY_ATTRIBUTE))
		or isFinite(holder:GetAttribute(PlayerLevel.FALLBACK_ATTRIBUTE))
end

-- Write BOTH attributes with the clamped level. Returns the level written.
function PlayerLevel.set(holder: AttributeHolder, level: unknown): number
	local clamped = PlayerLevel.clamp(level)
	holder:SetAttribute(PlayerLevel.PRIMARY_ATTRIBUTE, clamped)
	holder:SetAttribute(PlayerLevel.FALLBACK_ATTRIBUTE, clamped)
	return clamped
end

return PlayerLevel
