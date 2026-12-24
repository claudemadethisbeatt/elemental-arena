--!strict
--[[
	Display model of the combat HUD: turns the three replicated attributes (CombatHealth,
	CombatMaxHealth, CombatState) into what the HUD shows. Pure: no Roblox APIs, so Lune tests it.
	It decides nothing about gameplay; it only formats what the server published (D-010).

	Every input is untrusted from the HUD's point of view: attributes can be missing (before the
	first publish, between lives) or malformed. Bad input never errors, it yields the
	"unavailable" view, so the HUD can never show a made-up value.
	Status: PROVISIONAL presentation. Replicated attribute contracts live in
	docs/INTEGRATION_CONTRACTS.md (on main); layout/icon proposals live in docs/HUD_SPEC.md (pending
	in PR #15). The nine state names come from Shared/CombatState.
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
local CLUSTER_WIDTH = 360
local CLUSTER_HEIGHT = 74
local HORIZONTAL_MARGIN = 24
local REFERENCE_HEIGHT = 1080
local MIN_SCALE = 0.85
local MAX_SCALE = 1.25

local STATES: { [string]: StateView } = {
	Idle = { known = true, icon = "[.]", label = "IDLE" },
	Attacking = { known = true, icon = "[/]", label = "ATTACKING" },
	Recovering = { known = true, icon = "[~]", label = "RECOVERING" },
	Blocking = { known = true, icon = "[#]", label = "BLOCKING" },
	Dodging = { known = true, icon = "[<>]", label = "DODGING" },
	Dashing = { known = true, icon = "[>>]", label = "DASHING" },
	Sliding = { known = true, icon = "[_]", label = "SLIDING" },
	Casting = { known = true, icon = "[*]", label = "CASTING" },
	-- Added by Developer 1 with the Charging state (Elemental Energy); Developer 2 owns the final icon and label.
	Charging = { known = true, icon = "[^]", label = "CHARGING" },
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

HudModel.CLUSTER_WIDTH = CLUSTER_WIDTH
HudModel.CLUSTER_HEIGHT = CLUSTER_HEIGHT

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

-- Computes UIScale from viewport width and height so the 360-wide cluster never clips horizontally
-- on narrow touch viewports while keeping 1080p as the 1.0 reference scale.
-- If width is malformed or non-positive, falls back to the height-based scale when height is valid.
function HudModel.scale(viewportWidth: unknown, viewportHeight: unknown): number
	if not isFinite(viewportHeight) then
		return 1
	end
	local height = viewportHeight :: number
	if height <= 0 then
		return 1
	end
	local heightScale = math.clamp(height / REFERENCE_HEIGHT, MIN_SCALE, MAX_SCALE)
	if not isFinite(viewportWidth) then
		return heightScale
	end
	local width = viewportWidth :: number
	if width <= 0 then
		return heightScale
	end
	local widthScale =
		math.clamp(math.max(0, width - HORIZONTAL_MARGIN) / CLUSTER_WIDTH, 0, MAX_SCALE)
	return math.min(heightScale, widthScale)
end

return table.freeze(HudModel)
