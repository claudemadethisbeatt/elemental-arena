--!strict
--[[
	The directional dash, as data. Every number is a Temporary agent default (docs/DECISIONS.md): nobody has
	played it, and the right numbers come from playtests, not from here. Shared/Dash holds the rules, the
	server's Movement moves the character, and none of them contains a number of its own.

	How a dash is built from these: it lasts durationSeconds (the Fighter is Dashing for that long, then
	Recovering for recoverySeconds). The character moves at a constant speed until the last exitSeconds, then
	slows to a stop, covering distanceStuds in all if nothing is in the way. The cooldown runs from the
	start of the dash.
]]

export type DashConfig = {
	-- How far a free dash travels.
	distanceStuds: number,
	-- How long the Fighter stays Dashing, including the exit.
	durationSeconds: number,
	-- The last part of the dash, in which the speed falls to zero. At most durationSeconds.
	exitSeconds: number,
	recoverySeconds: number,
	-- From the start of the dash to the next one.
	cooldownSeconds: number,
	-- A wall that would shorten the dash below this refuses it (no state, no cooldown).
	minDistanceStuds: number,
	-- The dash stops this far before a wall.
	wallSkinStuds: number,
	-- The box swept ahead to find walls: roughly the character's body.
	bodyWidthStuds: number,
	bodyHeightStuds: number,
	-- The force that drives the dash is bounded to mass * speed / this: reaching full speed takes at least
	-- this long, and nothing is ever pushed with more.
	forceRampSeconds: number,
	-- The server pulls a character back if it ended farther than the dash allowed plus this.
	overshootToleranceStuds: number,
}

local DashConfig: DashConfig = {
	distanceStuds = 14,
	durationSeconds = 0.25,
	exitSeconds = 0.08,
	recoverySeconds = 0.15,
	-- short on purpose: what limits a chain of dashes is its rising stamina cost (Config/Stamina)
	cooldownSeconds = 0.45,
	minDistanceStuds = 1.5,
	wallSkinStuds = 0.5,
	bodyWidthStuds = 2.4,
	bodyHeightStuds = 4,
	forceRampSeconds = 0.05,
	overshootToleranceStuds = 4,
}

return table.freeze(DashConfig)
