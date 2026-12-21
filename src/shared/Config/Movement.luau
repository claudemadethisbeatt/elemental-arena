--!strict
--[[
	How fast a fighter goes on foot, as data. The server alone writes WalkSpeed (Server/Combat, through Shared/Stride);
	nothing here depends on level, style or class. Speeds are studs per second, times are milliseconds. All Provisional:
	nobody has played them. Roblox's own default walk is 16.
]]

export type MovementConfig = {
	walk: number,
	sprint: number,
	-- A raised guard walks, slowly: it can turn and close in, not chase.
	guard: number,
	-- From one pace to another takes this long at the full difference between walk and sprint, less for less.
	rampMs: number,
	rampStepMs: number, -- how often the server moves the pace along while it changes

	-- The server's check on how far a body may move by itself (Shared/MotionRules).
	checkMs: number,
	toleranceShare: number, -- over the pace it was given: latency, slopes, physics settling
	slackStuds: number, -- the budget a standing fighter always has in hand
	budgetSeconds: number, -- how much unspent travel can be saved up, in seconds of its own pace
	flightSpeed: number, -- what a knock, a throw or a leap may carry sideways while its grant lasts
	strikesToCorrect: number, -- checks over budget in a row before the body is put back
}

local Movement: MovementConfig = {
	walk = 20,
	sprint = 29,
	guard = 9,
	rampMs = 180,
	rampStepMs = 33,

	checkMs = 250,
	toleranceShare = 0.35,
	slackStuds = 10,
	budgetSeconds = 1.2,
	flightSpeed = 95,
	strikesToCorrect = 3,
}

return table.freeze(Movement)
