--!strict
--[[
	The single light attack T1.2 uses so the request path can be seen end to end: data only.
	Every number is Temporary (docs/DECISIONS.md D-019 style): nobody has playtested them. The cooldown
	equals active + recovery, so a second request is refused until the fighter is Idle again; without
	it, Attacking -> Attacking (legal for combos) would let a player restart the attack at will.
	T1.3 replaces this file with the light combo configuration.
]]

local Fighter = require("../Fighter")

local LightAttack: Fighter.ActionSpec = {
	state = "Attacking",
	activeSeconds = 0.3,
	recoverySeconds = 0.4,
	cooldownKey = "LightAttack",
	cooldownSeconds = 0.7,
}

return table.freeze(LightAttack)
