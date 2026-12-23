--!strict
--[[
	A tornado, pure: where its foot is at a moment, and what it does to a body near it. The path follows from the seed, the
	place and the time alone, so the server that pulls and the clients that draw agree without a message.

	Far out it is a wind one can run from; close in it carries a body round and inward; at the core it throws it up and
	away, always back toward the middle of the map. It hurts nobody.
]]

export type Path = { x: number, z: number, seed: number, startedAt: number }
export type Effect = { kind: "none" | "pull" | "throw", vx: number, vy: number, vz: number }

local TornadoRules = {}

TornadoRules.CORE = 11
TornadoRules.REACH = 88
TornadoRules.HEIGHT = 130
TornadoRules.ROAM = 95 -- how far its foot strays from where it was called
TornadoRules.BOUND = 500 -- and never further than this from the middle of the map
TornadoRules.PULL_MOST = 30 -- studs/s next to the core; a walk is slower, a dash is faster
TornadoRules.THROW_UP = 92
TornadoRules.THROW_OUT = 46

local NONE: Effect = table.freeze({ kind = "none", vx = 0, vy = 0, vz = 0 }) :: any

function TornadoRules.at(path: Path, now: number): (number, number)
	local t = math.max(0, now - path.startedAt)
	local grown = math.min(1, t / 6) -- it begins where it was called
	local a, b = path.seed % 97 * 0.31, path.seed % 53 * 0.47
	local dx = math.sin(t * 0.11 + a) * 0.62 + math.sin(t * 0.047 + b) * 0.38
	local dz = math.cos(t * 0.093 + b) * 0.62 + math.sin(t * 0.059 + a) * 0.38
	local x = path.x + dx * TornadoRules.ROAM * grown
	local z = path.z + dz * TornadoRules.ROAM * grown
	local far = math.sqrt(x * x + z * z)
	if far > TornadoRules.BOUND then
		x, z = x / far * TornadoRules.BOUND, z / far * TornadoRules.BOUND
	end
	return x, z
end

-- What it does to a body at (x, y, z) when its foot is at (fx, fy, fz).
function TornadoRules.effect(
	x: number,
	y: number,
	z: number,
	fx: number,
	fy: number,
	fz: number
): Effect
	local dx, dz = fx - x, fz - z
	local far = math.sqrt(dx * dx + dz * dz)
	if far > TornadoRules.REACH or y < fy - 40 or y > fy + TornadoRules.HEIGHT then
		return NONE
	end
	local nx, nz = 1, 0
	if far > 0.01 then
		nx, nz = dx / far, dz / far
	end
	if far < TornadoRules.CORE then
		-- away over the middle of the map, never over its edge
		local home = math.sqrt(x * x + z * z)
		local hx, hz = 1, 0
		if home > 1 then
			hx, hz = -x / home, -z / home
		end
		return {
			kind = "throw",
			vx = hx * TornadoRules.THROW_OUT,
			vy = TornadoRules.THROW_UP,
			vz = hz * TornadoRules.THROW_OUT,
		}
	end
	local close = 1 - (far - TornadoRules.CORE) / (TornadoRules.REACH - TornadoRules.CORE)
	local speed = TornadoRules.PULL_MOST * close * close
	-- inward, and round with it
	return {
		kind = "pull",
		vx = (nx * 0.8 - nz * 0.6) * speed,
		vy = 0,
		vz = (nz * 0.8 + nx * 0.6) * speed,
	}
end

return table.freeze(TornadoRules)
