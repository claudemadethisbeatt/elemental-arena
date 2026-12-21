--!strict
--[[
	Ballistics of a wind pad, pure. The pad holds the character at its launch velocity for `hold` seconds (a
	constraint, so gravity does not act), then lets go; the rest is free fall. The horizontal speed is held for
	the whole flight, because a Humanoid in the air otherwise brakes to its own walking speed.
]]

export type Launch = {
	vx: number,
	vy: number,
	vz: number,
	hold: number, -- seconds the upward push lasts
	flight: number, -- seconds from the start to the landing, hold included
}

local LaunchMath = {}

LaunchMath.HOLD = 0.12

-- From one root position to another; `arc` is how far the throw rises above the higher of the two ends.
function LaunchMath.solve(
	dx: number,
	rise: number,
	dz: number,
	arc: number,
	gravity: number
): Launch
	local hold = LaunchMath.HOLD
	local apex = math.max(rise, 0) + math.max(arc, 1)
	-- apex = vy * hold + vy^2 / (2 g)
	local vy = gravity * (math.sqrt(hold * hold + 2 * apex / gravity) - hold)
	local fall = (vy + math.sqrt(math.max(0, vy * vy + 2 * gravity * (vy * hold - rise)))) / gravity
	local flight = hold + fall
	return { vx = dx / flight, vy = vy, vz = dz / flight, hold = hold, flight = flight }
end

-- Where the launch is `t` seconds in, relative to its start.
function LaunchMath.at(launch: Launch, t: number, gravity: number): (number, number, number)
	local free = math.max(0, t - launch.hold)
	return launch.vx * t, launch.vy * t - 0.5 * gravity * free * free, launch.vz * t
end

return table.freeze(LaunchMath)
