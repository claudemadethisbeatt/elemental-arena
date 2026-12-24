--!strict
--[[
	Stamina: what sprinting, dashing and guarding cost, as data. It is not Elemental Energy (Config/Energy), which only
	abilities spend; the two never touch. Every fighter has the same amount whatever their level (tests/LevelParity).
	Times are milliseconds. All Provisional: nobody has played them.

	Dashes come fast (Config/Dash cooldown) and pay for it: each dash within `fatigueMs` of the one before costs
	`dashFatigue` more. From full, that is four dashes in a row; spaced out, they cost little more than they regenerate.
	A guard pauses regeneration while it is up and pays for every blow it takes. At nothing it breaks.
]]

export type StaminaConfig = {
	max: number,
	regenPerSecond: number,
	regenDelayMs: number, -- after anything is spent
	exhaustedMs: number, -- the longer pause after it runs out
	sprintPerSecond: number,
	sprintLeast: number, -- needed to begin a sprint
	dashCost: number,
	slideCost: number, -- a slide belongs to no burst of dashes: its cooldown is its rhythm
	dashFatigue: number, -- added for each dash of the same burst
	fatigueMs: number, -- a dash this soon after the last belongs to its burst
	guardLeast: number, -- needed to raise a guard
	guardHoldPerSecond: number, -- a raised guard also tires, a little
	absorbFlat: number, -- per blocked blow
	absorbPerDamage: number, -- and for each point of damage it would have done
	parryRefund: number, -- a parry gives this back
}

local Stamina: StaminaConfig = {
	max = 100,
	regenPerSecond = 30,
	regenDelayMs = 600,
	exhaustedMs = 1100,
	sprintPerSecond = 7,
	sprintLeast = 10,
	dashCost = 14,
	slideCost = 12,
	dashFatigue = 7,
	fatigueMs = 1300,
	guardLeast = 8,
	guardHoldPerSecond = 3,
	absorbFlat = 6,
	absorbPerDamage = 1.5,
	parryRefund = 18,
}

return table.freeze(Stamina)
