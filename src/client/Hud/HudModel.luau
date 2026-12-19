--!strict
--[[
	Display model of the combat HUD: turns the three replicated attributes (CombatHealth,
	CombatMaxHealth, CombatState) into what the HUD shows. Pure: no Roblox APIs, so Lune tests it.
	It decides nothing about gameplay; it only formats what the server published (D-010).

	Every input is untrusted from the HUD's point of view: attributes can be missing (before the
	first publish, between lives) or malformed. Bad input never errors, it yields the
	"unavailable" view, so the HUD can never show a made-up value.
	Status: PROVISIONAL presentation (docs/HUD_SPEC.md). The nine state names come from
	Shared/CombatState; the icon and label wording are proposals.
]]

export type HealthView = {
	available: boolean,
	text: string, -- "84 / 100", or "-- / --" when unavailable
	fraction: number, -- 0 to 1, drives the bar width
	low: boolean, -- at or below LOW_FRACTION: needs a cue that does not depend on color
}

export type StateView = {
	known: boolean,
	icon: string, -- ASCII shape cue, so a state reads without color
	label: string,
}

local LOW_FRACTION = 0.25

local STATES: { [string]: StateView } = {
	Idle = { known = true, icon = "[.]", label = "IDLE" },
	Attacking = { known = true, icon = "[/]", label = "ATTACKING" },
	Recovering = { known = true, icon = "[~]", label = "RECOVERING" },
	Blocking = { known = true, icon = "[#]", label = "BLOCKING" },
	Dodging = { known = true, icon = "[<>]", label = "DODGING" },
	Dashing = { known = true, icon = "[>>]", label = "DASHING" },
	Casting = { known = true, icon = "[*]", label = "CASTING" },
	Stunned = { known = true, icon = "[!]", label = "STUNNED" },
	Dead = { known = true, icon = "[X]", label = "DEFEATED" },
}
for _, view in STATES do
	table.freeze(view)
end
table.freeze(STATES)

local UNKNOWN_STATE: StateView = table.freeze({ known = false, icon = "[?]", label = "--" })

local UNAVAILABLE_HEALTH: HealthView =
	table.freeze({ available = false, text = "-- / --", fraction = 0, low = false })

local HudModel = {}

HudModel.LOW_FRACTION = LOW_FRACTION

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function HudModel.health(health: unknown, maxHealth: unknown): HealthView
	if not (isFinite(health) and isFinite(maxHealth)) then
		return UNAVAILABLE_HEALTH
	end
	local current = health :: number
	local maximum = maxHealth :: number
	if maximum < 1 then
		return UNAVAILABLE_HEALTH
	end
	current = math.clamp(current, 0, maximum)
	local fraction = current / maximum
	return {
		available = true,
		-- Round up so a living fighter never reads "0".
		text = string.format("%d / %d", math.ceil(current), math.ceil(maximum)),
		fraction = fraction,
		low = fraction <= LOW_FRACTION,
	}
end

function HudModel.state(name: unknown): StateView
	if type(name) == "string" then
		local view = STATES[name]
		if view then
			return view
		end
	end
	return UNKNOWN_STATE
end

return table.freeze(HudModel)
