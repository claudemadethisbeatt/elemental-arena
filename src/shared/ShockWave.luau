--!strict
--[[
	Pure server-side shockwave resolution: which players an ult shoves, how each reacts, and the push
	velocity, clamped so nobody is flung out of the map. The server calls resolve(); each victim's own
	client applies the (re-clamped) velocity, because the client owns its character's physics.
	Reactions come from ShockReaction: low levels slide, mid levels brace, high levels walk through.
]]

local ShockReaction = require("./ShockReaction")
local UltRules = require("./UltRules")

export type Candidate = { id: number, x: number, y: number, z: number, level: number }

export type Hit = {
	id: number,
	reaction: ShockReaction.Reaction,
	distance: number,
	dirX: number, -- unit horizontal direction away from the caster
	dirZ: number,
	strength: number, -- 0.5..1, weaker at the edge of the wave
}

local ShockWave = {}

ShockWave.MAX_HORIZONTAL_SPEED = 70 -- studs/s
ShockWave.MAX_UPWARD_SPEED = 14

function ShockWave.resolve(
	origin: { x: number, y: number, z: number },
	casterId: number,
	casterLevel: unknown,
	weight: UltRules.Weight,
	candidates: { Candidate }
): { Hit }
	local radius = UltRules.shockRadius(weight, casterLevel)
	local hits: { Hit } = {}
	for _, c in candidates do
		if c.id ~= casterId then
			local dx, dz = c.x - origin.x, c.z - origin.z
			local flat = math.sqrt(dx * dx + dz * dz)
			local dy = c.y - origin.y
			local distance = math.sqrt(flat * flat + dy * dy)
			if distance == distance and distance <= radius then
				local dirX, dirZ = 0, 1 -- standing exactly on the caster: shove along +Z
				if flat > 1e-3 then
					dirX, dirZ = dx / flat, dz / flat
				end
				table.insert(hits, {
					id = c.id,
					reaction = ShockReaction.choose(c.level, casterLevel, weight),
					distance = distance,
					dirX = dirX,
					dirZ = dirZ,
					strength = 1 - 0.5 * distance / radius,
				})
			end
		end
	end
	return hits
end

-- Clamp any velocity: never NaN, never faster than the limits. Used by the server and again by the
-- victim's client, so a bad number can't launch anyone.
function ShockWave.clampVelocity(vx: number, vy: number, vz: number): (number, number, number)
	local function finite(n: number): number
		return if n ~= n or n == math.huge or n == -math.huge then 0 else n
	end
	local x, y, z = finite(vx), finite(vy), finite(vz)
	local flat = math.sqrt(x * x + z * z)
	if flat > ShockWave.MAX_HORIZONTAL_SPEED then
		local k = ShockWave.MAX_HORIZONTAL_SPEED / flat
		x, z = x * k, z * k
	end
	return x, math.clamp(y, 0, ShockWave.MAX_UPWARD_SPEED), z
end

-- Push velocity for a hit: only Slide and Brace actually move the victim.
function ShockWave.velocity(hit: Hit): (number, number, number)
	local push = hit.reaction.pushStuds
	if push <= 0 then
		return 0, 0, 0
	end
	local speed = push * 2.2 * hit.strength
	local lift = if hit.reaction.kind == "Slide" then 8 else 0
	return ShockWave.clampVelocity(hit.dirX * speed, lift, hit.dirZ * speed)
end

return ShockWave
