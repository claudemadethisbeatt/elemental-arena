--!strict
--[[
	The curves and noises the land is made of (Shared/World/Realms and WorldShape), as pure maths.
]]

export type Point = { x: number, y: number, z: number }
export type Path = { name: string, width: number, points: { Point } }

local LandMath = {}

local noise = math.noise

function LandMath.smooth(from: number, to: number, value: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end
local smooth = LandMath.smooth

function LandMath.mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end
local mix = LandMath.mix

-- Flat shelves with short steep faces between them: layered, weathered rock.
function LandMath.terrace(height: number, step: number): number
	local k = height / step
	local base = math.floor(k)
	return (base + smooth(0.62, 0.98, k - base)) * step
end

function LandMath.ridged(x: number, z: number, scale: number, seed: number): number
	local a = 1 - math.abs(noise(x / scale, seed, z / scale)) * 2
	local b = 1 - math.abs(noise(x / scale * 2.3, seed + 7, z / scale * 2.3)) * 2
	return math.clamp(a * 0.72 + b * 0.28, 0, 1)
end

local function catmull(a: number, b: number, c: number, d: number, t: number): number
	return 0.5
		* (
			2 * b
			+ (c - a) * t
			+ (2 * a - 5 * b + 4 * c - d) * t * t
			+ (3 * b - a - 3 * c + d) * t * t * t
		)
end

-- A smooth line through the control points, `samples` points to each stretch.
function LandMath.curve(controls: { Point }, samples: number): { Point }
	local out: { Point } = {}
	for i = 1, #controls - 1 do
		local p0 = controls[math.max(1, i - 1)]
		local p1, p2 = controls[i], controls[i + 1]
		local p3 = controls[math.min(#controls, i + 2)]
		for s = 0, samples - 1 do
			local t = s / samples
			table.insert(out, {
				x = catmull(p0.x, p1.x, p2.x, p3.x, t),
				y = mix(p1.y, p2.y, smooth(0, 1, t)),
				z = catmull(p0.z, p1.z, p2.z, p3.z, t),
			})
		end
	end
	table.insert(out, controls[#controls])
	return out
end

type Box = { minX: number, maxX: number, minZ: number, maxZ: number }
local BOUNDS: { [Path]: Box } = {}
local function boundsOf(path: Path): Box
	local known = BOUNDS[path]
	if known then
		return known
	end
	local box = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge }
	for _, point in path.points do
		box.minX, box.maxX = math.min(box.minX, point.x), math.max(box.maxX, point.x)
		box.minZ, box.maxZ = math.min(box.minZ, point.z), math.max(box.maxZ, point.z)
	end
	BOUNDS[path] = box
	return box
end

-- Distance from (x, z) to a path's centre line and the path's height there; huge when further than `within`.
function LandMath.nearest(path: Path, x: number, z: number, within: number): (number, number)
	local box = boundsOf(path)
	if
		x < box.minX - within
		or x > box.maxX + within
		or z < box.minZ - within
		or z > box.maxZ + within
	then
		return math.huge, 0
	end
	local best, height = math.huge, 0
	local points = path.points
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local dx, dz = b.x - a.x, b.z - a.z
		local t = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / (dx * dx + dz * dz + 1e-6), 0, 1)
		local ex, ez = a.x + dx * t - x, a.z + dz * t - z
		local squared = ex * ex + ez * ez
		if squared < best then
			best, height = squared, mix(a.y, b.y, t)
		end
	end
	return math.sqrt(best), height
end

return table.freeze(LandMath)
