--!strict
--[[
	Who a melee hit reaches. Pure: positions in, ids out, so the rules are testable without Roblox and
	the server adapter only gathers positions. Debug drawing never feeds back into this.

	The volume is a wedge in front of the attacker, measured on the ground plane (y is ignored for
	range and angle) with a separate height tolerance. Positions are root to root. The choice is
	deterministic: nearest first, ties broken by id, at most maxTargets.

	Why a distance test over registered fighters and not a spatial query: the server already holds the
	few living fighters (target 8 to 12), a loop over them is cheaper than a query and cannot see
	scenery or accessories, and the result does not depend on part shapes. -- shortcut: root to root
	ignores body size; switch to a part-based overlap query if playtests show it feels wrong.
]]

export type Vec = { x: number, y: number, z: number }

export type Target = { id: number, position: Vec, alive: boolean }

export type Volume = { range: number, halfAngleDegrees: number, heightStuds: number }

local Hit = {}

-- Tolerances for floating-point error at the edges of the wedge: cosine units, and studs.
local EDGE = 1e-9
local RANGE_EDGE = 1e-6
-- Closer than this (horizontally), the angle is meaningless and the target counts as in front.
local OVERLAP = 1e-6

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

local function finiteVec(vec: Vec): boolean
	return isFinite(vec.x) and isFinite(vec.y) and isFinite(vec.z)
end

-- The ids of the targets the attack reaches, nearest first. `excludeId` is the attacker.
function Hit.select(
	origin: Vec,
	facing: Vec,
	targets: { Target },
	volume: Volume,
	maxTargets: number,
	excludeId: number
): { number }
	assert(finiteVec(origin), "origin must be finite")
	assert(maxTargets >= 1, "maxTargets must be >= 1")
	local length = math.sqrt(facing.x * facing.x + facing.z * facing.z)
	if not (isFinite(length) and length > OVERLAP) then
		return {} -- no horizontal facing, so no wedge
	end
	local fx, fz = facing.x / length, facing.z / length
	local cosLimit = math.cos(math.rad(volume.halfAngleDegrees))

	local found: { { id: number, distance: number } } = {}
	local seen: { [number]: boolean } = {}
	for _, target in targets do
		local id = target.id
		if id == excludeId or seen[id] or not target.alive or not finiteVec(target.position) then
			continue
		end
		seen[id] = true
		local dx = target.position.x - origin.x
		local dz = target.position.z - origin.z
		if math.abs(target.position.y - origin.y) > volume.heightStuds then
			continue
		end
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance > volume.range + RANGE_EDGE then
			continue
		end
		if distance > OVERLAP and (dx * fx + dz * fz) / distance < cosLimit - EDGE then
			continue
		end
		table.insert(found, { id = id, distance = distance })
	end

	table.sort(found, function(a, b)
		if a.distance ~= b.distance then
			return a.distance < b.distance
		end
		return a.id < b.id
	end)

	local ids: { number } = {}
	for index = 1, math.min(#found, maxTargets) do
		ids[index] = found[index].id
	end
	return ids
end

return table.freeze(Hit)
