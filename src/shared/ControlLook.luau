--!strict
--[[
	What the on-screen action buttons show, pure so Lune tests it: which combat state lights which button, when a
	button is unavailable, how each of those states paints it, and the seconds a cooldown shows
	(Client/Hud/Widgets/ControlButtons draws it).
	Presentation only: the server decides every outcome, and a value that is missing, malformed or a moment late
	shows the quiet state (not lit, available, ready), never an error.
]]

local CombatState = require("./CombatState")

local ControlLook = {}

-- The combat state that lights each button: the one the server holds while that action is going on.
local LIT_BY: { [string]: CombatState.State } = {
	LightAttack = "Attacking",
	Block = "Blocking",
	Dash = "Dashing",
	Charge = "Charging",
}
table.freeze(LIT_BY)

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- Whether the published combat state lights this action's button. An unknown action or state lights nothing.
function ControlLook.lit(action: string, state: unknown): boolean
	return type(state) == "string" and LIT_BY[action] == state
end

-- Whether the Charge button is only a hint: energy is full, so charging gains nothing. The server still decides
-- what a press does, so this dims and never blocks. `energyFraction` is HudFeed.energy's, 0 to 1.
function ControlLook.dimmed(action: string, energyFraction: unknown): boolean
	return action == "Charge" and finite(energyFraction) and (energyFraction :: number) >= 1
end

-- Whether the whole button dims: the fighter is dead (every action is refused), or `dimmed` says so. A hint, never
-- a block: a press still goes to the server.
function ControlLook.unavailable(action: string, state: unknown, energyFraction: unknown): boolean
	return state == "Dead" or ControlLook.dimmed(action, energyFraction)
end

-- What a button is drawn from: the finger, the published state, and the two hints above.
export type State = {
	pressed: boolean,
	lit: boolean,
	cooling: boolean,
	unavailable: boolean,
}

-- How a button is painted, by name (the widget turns names into colors, so this stays pure):
-- `fill` "Gradient" is the main button's style gradient and "Bright" its hotter one under a finger; "Surface" is the
-- translucent wine disc of the others and "Accent" their solid style color under a finger.
-- `ring` and `icon` name a color; a wide ring and the pulse say "going on" by shape and motion, not only by color.
-- `fade` dims the disc and ring; `iconFade` the icon, which is always at least as faint, so an unavailable button
-- reads as such without its color.
export type Paint = {
	fill: "Gradient" | "Bright" | "Surface" | "Accent",
	ring: "None" | "Base" | "Hot" | "Energy",
	wide: boolean,
	icon: "Ink" | "Text" | "Energy",
	fade: number,
	iconFade: number,
	pulse: boolean,
}

-- The button a thumb rests on: filled with the style's colors, the others are washes with a ring.
ControlLook.MAIN = "LightAttack"
ControlLook.UNAVAILABLE_FADE = 0.55
ControlLook.UNAVAILABLE_ICON_FADE = 0.75
ControlLook.COOLING_ICON_FADE = 0.7

function ControlLook.paint(action: string, state: State): Paint
	local main = action == ControlLook.MAIN
	-- Charging takes over even under the finger that holds it: the energy color is what the hold is doing.
	local charging = action == "Charge" and state.lit
	-- A press answers on the finger whatever else is going on.
	local dim = state.unavailable and not state.pressed
	local iconFade = 0
	if not state.pressed then
		iconFade = math.max(
			if dim then ControlLook.UNAVAILABLE_ICON_FADE else 0,
			if state.cooling then ControlLook.COOLING_ICON_FADE else 0
		)
	end
	local fill: "Gradient" | "Bright" | "Surface" | "Accent"
	if main then
		fill = if state.pressed then "Bright" else "Gradient"
	else
		fill = if state.pressed and not charging then "Accent" else "Surface"
	end
	return {
		fill = fill,
		ring = if charging
			then "Energy"
			elseif state.lit then "Hot"
			elseif main then "None"
			else "Base",
		wide = state.lit,
		icon = if charging then "Energy" elseif main or state.pressed then "Ink" else "Text",
		fade = if dim then ControlLook.UNAVAILABLE_FADE else 0,
		iconFade = iconFade,
		pulse = charging,
	}
end

-- The seconds left of a cooldown in whole tenths, rounded up so the last moment reads 0.1, not 0.0. The widget
-- redraws the number only when this changes. 0 is ready; a malformed value is ready too.
function ControlLook.tenths(remaining: unknown): number
	if not finite(remaining) or (remaining :: number) <= 0 then
		return 0
	end
	-- The small step keeps float noise (1.3 * 10 is 13.000000000000002) from adding a tenth.
	return math.max(1, math.ceil((remaining :: number) * 10 - 1e-9))
end

-- The number a cooldown shows for `tenths` ("1.3"), or nothing when it is ready.
function ControlLook.secondsText(tenths: number): string
	if tenths <= 0 then
		return ""
	end
	return string.format("%.1f", tenths / 10)
end

return table.freeze(ControlLook)
