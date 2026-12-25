--!strict
--[[
	How far a body may have moved since the server last looked, pure. Roblox lets each client simulate its own character,
	so the server cannot prevent a speed cheat; it can notice travel no honest body makes and put the body back.

	A budget, not a speed limit. Every check adds what the fighter could have run at the fastest pace it had, plus a
	tolerance, up to a small reserve; the distance it covered is taken off. Dashes, knocks, throws, dives and teleports are
	the server's own doing and are granted: while a grant lasts the budget grows at Config/Movement.flightSpeed. Only a
	body over budget several checks in a row is corrected, so lag, a respawn or a burst of late packets never is.
	Sideways travel only: falling and rising are gravity's.
]]

local Config = require("./Config/Movement")

export type Config = Config.MovementConfig

export type Watch = {
	budget: number,
	strikes: number,
	grantUntil: number,
	-- the last place that was within budget
	safeX: number,
	safeY: number,
	safeZ: number,
	x: number,
	z: number,
	at: number,
}

export type Verdict = "ok" | "over" | "correct"

local MotionRules = {}

function MotionRules.new(config: Config, x: number, y: number, z: number, now: number): Watch
	return {
		budget = config.slackStuds,
		strikes = 0,
		grantUntil = -math.huge,
		safeX = x,
		safeY = y,
		safeZ = z,
		x = x,
		z = z,
		at = now,
	}
end

-- The server is about to move this body itself, for `seconds`.
function MotionRules.grant(watch: Watch, seconds: number, now: number)
	watch.grantUntil = math.max(watch.grantUntil, now + seconds)
end

-- The server moved this body to a new place at once: start again from there.
function MotionRules.rebase(
	watch: Watch,
	config: Config,
	x: number,
	y: number,
	z: number,
	now: number
)
	watch.budget = config.slackStuds
	watch.strikes = 0
	watch.x, watch.z, watch.at = x, z, now
	watch.safeX, watch.safeY, watch.safeZ = x, y, z
end

-- The fastest a body may go just now: its pace with the tolerance, or what a grant allows while it lasts.
function MotionRules.fastest(watch: Watch, config: Config, pace: number, now: number): number
	return if watch.grantUntil > now
		then math.max(config.flightSpeed, pace)
		else pace * (1 + config.toleranceShare)
end

-- Look at the body. `pace` is the fastest WalkSpeed it had since the last look.
function MotionRules.check(
	watch: Watch,
	config: Config,
	x: number,
	y: number,
	z: number,
	pace: number,
	now: number
): Verdict
	local seconds = now - watch.at
	if seconds <= 0 or x ~= x or z ~= z then
		return "ok"
	end
	-- a grant that covered any part of the interval covers it all
	local speed = MotionRules.fastest(watch, config, pace, watch.at)
	local reserve = config.slackStuds + pace * config.budgetSeconds
	watch.budget = math.min(watch.budget, reserve) + speed * seconds
	local dx, dz = x - watch.x, z - watch.z
	watch.budget -= math.sqrt(dx * dx + dz * dz)
	watch.x, watch.z, watch.at = x, z, now
	if watch.budget >= 0 then
		watch.strikes = 0
		watch.safeX, watch.safeY, watch.safeZ = x, y, z
		return "ok"
	end
	watch.strikes += 1
	return if watch.strikes >= config.strikesToCorrect then "correct" else "over"
end

return table.freeze(MotionRules)
