--!strict
--[[
	Pure rules for the Studio-only "enter at the level cap" playtest preview: everything there is to wear and the full
	earthquake impact the moment PLAY drops you in, without typing /lvl 1000. It is off unless it is asked for, so that Studio
	shows what players see: every class at the level it has really reached. It holds for the class that presses PLAY only.

	Gating, all of it required:
	  - RunService:IsStudio() must be true (the server passes it in). A live server NEVER gets a preview level,
	    whatever the attribute or the default says.
	  - it is on when ENABLED_BY_DEFAULT below is true, or when workspace attribute StudioPreviewLevel is set (true = the
	    level cap, or a number from 1 to it).
	  - workspace attribute StudioPreviewLevel = false (or 0, or any junk number) turns it off again, even when
	    the default is on.
]]

local PlayerLevel = require("./PlayerLevel")

local StudioPreviewRules = {}

StudioPreviewRules.ATTRIBUTE = "StudioPreviewLevel"
StudioPreviewRules.ENABLED_BY_DEFAULT = false

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- The level to give a player who just pressed PLAY, or nil for "leave their level alone".
function StudioPreviewRules.level(
	isStudio: boolean,
	enabledByDefault: boolean,
	attribute: unknown
): number?
	if not isStudio then
		return nil
	end
	if attribute == nil then
		return if enabledByDefault then PlayerLevel.MAX else nil
	end
	if attribute == true then
		return PlayerLevel.MAX
	end
	if isFinite(attribute) and (attribute :: number) >= 1 then
		return PlayerLevel.clamp(attribute)
	end
	return nil
end

return StudioPreviewRules
