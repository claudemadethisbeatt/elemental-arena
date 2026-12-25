--!strict
--[[
	The combat action state of one character, and which changes between states are legal.
	Pure: no Roblox APIs. The server owns the real state; clients may predict but never decide.

	Action states are mutually exclusive: a character is in exactly one.
	Moving and Airborne are NOT action states. They are independent properties read from the
	Humanoid, so an airborne character can attack and a moving character can block.
	Rationale and the full transition rules: docs/ARCHITECTURE.md, "Combat state".
	The model is an agent Recommendation; the transition details are PROVISIONAL until a human
	reviews them (docs/DECISIONS.md D-006). Phase 2 tunes cancels and buffering.
]]

export type State =
	"Idle"
	| "Attacking"
	| "Recovering"
	| "Blocking"
	| "Dodging"
	| "Dashing"
	| "Casting"
	| "Charging"
	| "Sliding"
	| "Stunned"
	| "Dead"

local CombatState = {}

-- from -> set of legal next states. Anything missing is illegal.
local TRANSITIONS: { [State]: { [State]: true } } = {
	Idle = {
		Attacking = true,
		Blocking = true,
		Dodging = true,
		Dashing = true,
		Casting = true,
		Charging = true,
		Sliding = true,
		Stunned = true,
		Dead = true,
	},
	-- Attacking -> Attacking is the next hit of a combo.
	Attacking = { Attacking = true, Recovering = true, Stunned = true, Dead = true },
	-- Recovering -> Attacking is a buffered combo continuation; the server checks the window. Recovering -> Casting
	-- is NOT a transition: the one cast that may cut a recovery (Ignition Fist, D-022) goes through
	-- Fighter.startFromRecovery inside LightCombo's cancel window, which leaves this table unchanged.
	Recovering = { Idle = true, Attacking = true, Stunned = true, Dead = true },
	Blocking = { Idle = true, Stunned = true, Dead = true },
	-- A dodge cannot be interrupted by a stun: that is what a dodge is for.
	Dodging = { Recovering = true, Dead = true },
	-- Dashing -> Sliding: down out of a dash, with its speed. Nothing else cuts one short.
	Dashing = { Recovering = true, Sliding = true, Stunned = true, Dead = true },
	Casting = { Recovering = true, Stunned = true, Dead = true },
	-- Holding R for Elemental Energy (Shared/Energy). Letting go, a full bar or the time limit end it in
	-- Recovering; a damaging hit stuns it out.
	Charging = { Recovering = true, Stunned = true, Dead = true },
	-- A slide has no recovery: it runs out into Idle, and may be left at any moment for a strike, a guard, a dash or a
	-- cast. (A jump is no state: the server sees the body rise and ends the slide.) A charge has to wait: it is planted.
	Sliding = {
		Idle = true,
		Attacking = true,
		Blocking = true,
		Dashing = true,
		Casting = true,
		Stunned = true,
		Dead = true,
	},
	-- Stunned -> Stunned refreshes a stun.
	Stunned = { Idle = true, Stunned = true, Dead = true },
	-- Only respawn leaves Dead, and it always lands in Idle.
	Dead = { Idle = true },
}

for _, targets in TRANSITIONS do
	table.freeze(targets)
end
CombatState.TRANSITIONS = table.freeze(TRANSITIONS)

function CombatState.isState(value: unknown): boolean
	return type(value) == "string" and TRANSITIONS[value :: any] ~= nil
end

function CombatState.canTransition(from: State, to: State): boolean
	local allowed = TRANSITIONS[from]
	return allowed ~= nil and allowed[to] == true
end

return table.freeze(CombatState)
