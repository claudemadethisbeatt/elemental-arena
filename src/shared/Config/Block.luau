--!strict
--[[
	Blocking, as data. Every number is a Temporary agent default (docs/DECISIONS.md): nobody has played it.
	Shared/Block holds the rules and Server/Combat applies them when a hit lands. A block is held, not timed:
	the player presses to raise it and lets go to lower it; maxHoldSeconds only exists so that a release which
	never arrives (a dropped packet, a crashed client) cannot hold a guard up forever.

	A guard raised at most parryWindowMs before the blow is a parry: nothing gets through, and an attacker who struck
	with their own body is stunned for parryStunMs. A guard that runs out of stamina (Config/Stamina) breaks: the blow
	is still cut, and the defender is stunned for guardBreakMs.
]]

export type BlockConfig = {
	-- A hit is blocked if the attacker is within this many degrees of the direction the defender faces
	-- (on the ground plane). 80 guards the front 160 degrees.
	halfAngleDegrees: number,
	-- A blocked hit deals this fraction of its damage: 0 prevents it, 1 does nothing.
	damageMultiplier: number,
	-- Whether a blocked hit's stun is ignored.
	blocksStun: boolean,
	-- The longest a block stays up without a release.
	maxHoldSeconds: number,
	-- From the start of a block to the next one: a tap cannot be repeated faster than this.
	cooldownSeconds: number,
	parryWindowMs: number,
	parryStunMs: number,
	guardBreakMs: number,
}

local BlockConfig: BlockConfig = {
	halfAngleDegrees = 80,
	damageMultiplier = 0.25,
	blocksStun = true,
	maxHoldSeconds = 5,
	cooldownSeconds = 0.6,
	parryWindowMs = 180,
	parryStunMs = 750,
	guardBreakMs = 1100,
}

return table.freeze(BlockConfig)
