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
	-- A dash that would end past an edge no more than this far stops on it instead; one that goes well past is a leap.
	edgeKeepStuds: number,
	-- Ground that falls away by more than this within one look ahead (groundStepStuds) is an edge.
	edgeDropStuds: number,
	groundStepStuds: number,
	-- A dash on the ground is held to the slope it runs along by up to this much force for each unit of the body's mass,
	-- so a rise cannot throw it into the air.
	holdPerMass: number,
	-- The server pulls a character back if it ended farther than the dash allowed plus this.
	overshootToleranceStuds: number,
}

local DashConfig: DashConfig = {
	distanceStuds = 22,
	durationSeconds = 0.32,
	exitSeconds = 0.07, -- short: it stops, it does not coast
	recoverySeconds = 0.12,
	-- short on purpose: what limits a chain of dashes is its rising stamina cost (Config/Stamina)
	cooldownSeconds = 0.55,
	minDistanceStuds = 1.5,
	wallSkinStuds = 0.5,
	bodyWidthStuds = 2.4,
	bodyHeightStuds = 4,
	forceRampSeconds = 0.04,
	edgeKeepStuds = 7,
	edgeDropStuds = 5,
	groundStepStuds = 2,
	holdPerMass = 360,
	overshootToleranceStuds = 4,
}

return table.freeze(DashConfig)
