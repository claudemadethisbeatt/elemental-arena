--!strict
--[[
	The decisions behind the HUD's ability stack (Hud/Widgets/AbilityStack), pure, so they are tested without Roblox:
	which cards a style shows, what total a cooldown wipe is measured against, and when a card flashes. The widget
	draws what these say; nothing here decides an outcome (the server owns cooldowns, cost and Awakening).

	Time is server time (workspace:GetServerTimeNow()). The two pulse lengths and pops are presentation timing,
	not gameplay numbers.
]]

local AwakeningConfig = require("./Config/Awakening")
local HudFeed = require("./HudFeed")
local StylesConfig = require("./Config/Styles")

export type Stack = {
	-- The style the cards belong to: the key the widget compares to know it must rebuild.
	styleId: string,
	cards: { HudFeed.Card },
	-- Whether the stack also holds the Awaken card.
	awaken: boolean,
	awakenName: string,
}

-- What the wipe of one cooldown is measured against: the time `readyAt` named when it last changed.
export type Note = { readyAt: number?, total: number? }

export type Pulse = { wasOnCooldown: boolean?, castUntil: number, readyUntil: number }

local CAST_PULSE_SECONDS = 0.28
local READY_PULSE_SECONDS = 0.38
local CAST_POP = 0.45
local READY_POP = 0.3

local AbilityCards = {}

AbilityCards.AWAKENED_NAME = "Awakened"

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

-- The style to draw this frame: the published one when it is a real style, else the one already shown (between lives,
-- or before the attribute replicates), and nothing at all before the first real one, rather than another style's cards.
function AbilityCards.settle(published: unknown, shown: string?): string?
	if type(published) == "string" and StylesConfig.defs[published] ~= nil then
		return published
	end
	return shown
end

function AbilityCards.stack(styleId: unknown): Stack
	local key = AbilityCards.styleKey(styleId)
	return {
		styleId = key,
		cards = HudFeed.cards(key),
		awaken = HudFeed.canAwaken(key),
		awakenName = AwakeningConfig.cast.displayName,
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

function AbilityCards.newPulse(): Pulse
	return { wasOnCooldown = nil, castUntil = 0, readyUntil = 0 }
end

-- Start a pulse when a card changes between ready and not (a cast, a cooldown coming off). The first look at a card
-- starts none: it did not just change.
function AbilityCards.stepPulse(pulse: Pulse, onCooldown: boolean, serverNow: number): Pulse
	if pulse.wasOnCooldown == onCooldown then
		return pulse
	end
	local castUntil, readyUntil = pulse.castUntil, pulse.readyUntil
	if pulse.wasOnCooldown ~= nil and finite(serverNow) then
		if onCooldown then
			castUntil = serverNow + CAST_PULSE_SECONDS
		else
			readyUntil = serverNow + READY_PULSE_SECONDS
		end
	end
	return { wasOnCooldown = onCooldown, castUntil = castUntil, readyUntil = readyUntil }
end

-- The key's scale (a pop that settles to 1) and how bright the flare is (1 to 0), from the pulses still running.
function AbilityCards.pulseView(pulse: Pulse, serverNow: number): (number, number)
	if not finite(serverNow) then
		return 1, 0
	end
	local cast = math.clamp((pulse.castUntil - serverNow) / CAST_PULSE_SECONDS, 0, 1)
	local ready = math.clamp((pulse.readyUntil - serverNow) / READY_PULSE_SECONDS, 0, 1)
	return math.max(1 + CAST_POP * cast * cast, 1 + READY_POP * ready * ready),
		math.max(cast, ready)
end

return table.freeze(AbilityCards)
