--!strict
--[[
	What the on-screen action buttons add to a cooldown wipe, pure so Lune tests it: which combat state lights which
	button, when a Charge button is only a hint, and the total a wipe is measured against (Client/Hud/Widgets/
	ControlButtons draws it). Presentation only: the server decides every outcome, and a value that is missing,
	malformed or a moment late shows the quiet state (not lit, not dimmed, ready), never an error.
]]

local CombatState = require("./CombatState")

-- What the last frame saw of one cooldown: the published ReadyAt and how long the cooldown was when it appeared.
export type Note = { readyAt: number?, total: number? }

local ControlLook = {}

-- The combat state that lights each button: the one the server holds while that action is going on.
local LIT_BY: { [string]: CombatState.State } = {
	LightAttack = "Attacking",
	Block = "Blocking",
	Dash = "Dashing",
	Charge = "Charging",
}
table.freeze(LIT_BY)

local NO_NOTE: Note = table.freeze({})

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

-- The total a cooldown wipe is measured against is how long the cooldown was at the moment its published ReadyAt
-- changed (HudFeed.cooldown takes it as an argument). Call once a frame with the note you kept and the attribute's
-- current value; keep what comes back. Absent or malformed ReadyAt forgets the note, so a new life starts from ready.
-- shortcut: a cooldown already running when this first sees it (joining mid-fight) measures from what is left then,
-- so its wipe starts full; the server publishes no total to do better.
function ControlLook.noteCooldown(note: Note, readyAt: unknown, serverNow: number): Note
	if not finite(readyAt) then
		return NO_NOTE
	end
	if note.readyAt == readyAt or not finite(serverNow) then
		return note
	end
	return { readyAt = readyAt :: number, total = (readyAt :: number) - serverNow }
end

return table.freeze(ControlLook)
