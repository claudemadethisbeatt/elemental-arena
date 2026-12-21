--!strict
--[[
	The decisions behind the HUD's ability tiles (Hud/Widgets/AbilityStack), pure, so they are tested without Roblox:
	which tiles a style shows, what total a cooldown shade is measured against, and when a fighter's abilities are
	out of reach. The widget draws what these say; nothing here decides an outcome (the server owns cooldowns, cost
	and Awakening).

	Time is server time (workspace:GetServerTimeNow()).
]]

local HudFeed = require("./HudFeed")
local StylesConfig = require("./Config/Styles")

export type Stack = {
	-- The style the tiles belong to: the key the widget compares to know it must rebuild.
	styleId: string,
	cards: { HudFeed.Card },
	-- Whether the stack also holds the AWAKEN tile.
	awaken: boolean,
}

-- What the shade of one cooldown is measured against: the time `readyAt` named when it last changed.
export type Note = { readyAt: number?, total: number? }

local AbilityCards = {}

-- The combat states (Shared/CombatState) in which no ability can start, so every tile dims.
local OUT_OF_REACH: { [string]: boolean } = table.freeze({ Dead = true, Stunned = true })

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- The style a published id means: an unknown one, or none yet (the attribute has not replicated), is the default.
function AbilityCards.styleKey(styleId: unknown): string
	if type(styleId) == "string" and StylesConfig.defs[styleId] ~= nil then
		return styleId
	end
	return StylesConfig.default
end

-- The style to draw this frame: the published one when it is a real style; else, for the same live character whose
-- attribute is briefly missing, the one already shown; else nothing, never another style's cards. No character (between
-- lives) and a new character (which may be another style) keep nothing until their own style is published.
function AbilityCards.settle(published: unknown, shown: string?, sameCharacter: boolean): string?
	if type(published) == "string" and StylesConfig.defs[published] ~= nil then
		return published
	end
	return if sameCharacter then shown else nil
end

function AbilityCards.stack(styleId: unknown): Stack
	local key = AbilityCards.styleKey(styleId)
	return {
		styleId = key,
		cards = HudFeed.cards(key),
		awaken = HudFeed.canAwaken(key),
	}
end

-- Keep the note of a cooldown, or start a new one when the published `readyAt` changed: the total is how long it
-- still has to run at that moment. Absent, past and malformed times note no total (the card is ready).
function AbilityCards.note(previous: Note?, readyAt: unknown, serverNow: number): Note
	local published = if finite(readyAt) then readyAt :: number else nil
	if previous ~= nil and previous.readyAt == published then
		return previous
	end
	local remaining = HudFeed.secondsLeft(published, serverNow)
	return { readyAt = published, total = if remaining > 0 then remaining else nil }
end

-- Whether the published `CombatState` keeps every ability out of reach (defeated or stunned): a hint to dim the
-- tiles. The server refuses the cast whatever this says; an absent or unknown state dims nothing.
function AbilityCards.unavailable(state: unknown): boolean
	return type(state) == "string" and OUT_OF_REACH[state] == true
end

return table.freeze(AbilityCards)
