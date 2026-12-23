--!strict
--[[
	The shape of the land, as pure maths: how high the ground is at (x, z), what it is made of, and where water
	stands. The builder writes Terrain from it and stands every tree, wall and lantern on it, so nothing floats
	and nothing is buried; the tests read the same functions.

	World space is relative to the origin the builder was given. +X is east, -Z is north, y = 0 is the shrine's
	combat floor.
]]

export type Point = { x: number, y: number, z: number }
export type Path = { name: string, width: number, points: { Point } }
export type Pool =
	{ name: string, x: number, z: number, radius: number, level: number, bed: number }

local WorldShape = {}

WorldShape.EXTENT = 960 -- the land reaches this far each way; a multiple of 64
WorldShape.PLAY_RADIUS = 576 -- the containment ring, on the distance `reach` below
WorldShape.LOBE = 120 -- how much further out the ring stands at the four diagonals, behind the corner biomes

local noise = math.noise

local function smooth(from: number, to: number, value: number): number
	local t = math.clamp((value - from) / (to - from), 0, 1)
	return t * t * (3 - 2 * t)
end
WorldShape.smooth = smooth

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- 0 along the four roads, 1 around the diagonals: where the valley opens into an outer biome.
local function lobe(x: number, z: number): number
	local squared = x * x + z * z
	if squared < 1 then
		return 0
	end
	return smooth(0.42, 0.8, 2 * math.abs(x * z) / squared)
end

-- Distance on a rounded square, less the depth of the lobes: 576 along an axis, about 828 studs out in a corner.
function WorldShape.reach(x: number, z: number): number
	local a, b = x * x, z * z
	return (a * a + b * b) ^ 0.25 - WorldShape.LOBE * lobe(x, z)
end

-- How far from the middle the containment ring stands on this bearing (radians).
function WorldShape.edge(angle: number): number
	local c, s = math.cos(angle), math.sin(angle)
	return (WorldShape.PLAY_RADIUS + WorldShape.LOBE * lobe(c * 100, s * 100))
		/ ((c ^ 4 + s ^ 4) ^ 0.25)
end

-- Flat shelves with short steep faces between them: layered, weathered rock.
local function terrace(height: number, step: number): number
	local k = height / step
	local base = math.floor(k)
	return (base + smooth(0.62, 0.98, k - base)) * step
end

local function ridged(x: number, z: number, scale: number, seed: number): number
	local a = 1 - math.abs(noise(x / scale, seed, z / scale)) * 2
	local b = 1 - math.abs(noise(x / scale * 2.3, seed + 7, z / scale * 2.3)) * 2
	return math.clamp(a * 0.72 + b * 0.28, 0, 1)
end

--------------------------------------------------------------------------------
-- Paths, river and pools
--------------------------------------------------------------------------------

local function catmull(a: number, b: number, c: number, d: number, t: number): number
	return 0.5
		* (
			2 * b
			+ (c - a) * t
			+ (2 * a - 5 * b + 4 * c - d) * t * t
			+ (3 * b - a - 3 * c + d) * t * t * t
		)
end

local function curve(controls: { Point }, samples: number): { Point }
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

local PATHS: { Path } = {
	{
		name = "North",
		width = 13,
		points = curve({
			{ x = 0, y = 9.8, z = -112 },
			{ x = 13, y = 11.5, z = -136 },
			{ x = -9, y = 13.5, z = -164 },
			{ x = 0, y = 14, z = -192 },
		}, 6),
	},
	{
		name = "West",
		width = 13,
		points = curve({
			{ x = -112, y = 9.8, z = 0 },
			{ x = -140, y = 12, z = 15 },
			{ x = -168, y = 14.5, z = 5 },
			{ x = -200, y = 15, z = 0 },
		}, 6),
	},
	{
		name = "East",
		width = 13,
		points = curve({
			{ x = 112, y = 9.8, z = 0 },
			{ x = 138, y = 11.5, z = -17 },
			{ x = 172, y = 13, z = -30 },
			{ x = 214, y = 13, z = -46 },
			{ x = 246, y = 13.2, z = -52 },
		}, 6),
	},
	{
		name = "South",
		width = 13,
		points = curve({
			{ x = 0, y = 9.8, z = 112 },
			{ x = -15, y = 11.5, z = 136 },
			{ x = -3, y = 13, z = 158 },
			{ x = -10, y = 13, z = 178 },
		}, 6),
	},
	-- the outer trail: the realms are joined to each other, not only to the shrine
	{
		name = "TrailNorthWest",
		width = 8,
		points = curve({
			{ x = -182, y = 14.8, z = -12 },
			{ x = -172, y = 16, z = -70 },
			{ x = -132, y = 15, z = -128 },
			{ x = -72, y = 14, z = -168 },
			{ x = -6, y = 14, z = -174 },
		}, 6),
	},
	{
		name = "TrailNorthEast",
		width = 8,
		points = curve({
			{ x = 6, y = 14, z = -174 },
			{ x = 70, y = 14, z = -164 },
			{ x = 122, y = 15, z = -122 },
			{ x = 160, y = 14, z = -78 },
			{ x = 178, y = 13, z = -34 },
		}, 6),
	},
	{
		name = "TrailSouthEast",
		width = 8,
		points = curve({
			{ x = 4, y = 13, z = 160 },
			{ x = 58, y = 14, z = 160 },
			{ x = 108, y = 14, z = 122 },
			{ x = 148, y = 12.6, z = 70 },
			{ x = 150, y = 11.6, z = 55 },
		}, 6),
	},
	{
		name = "TrailSouthWest",
		width = 8,
		points = curve({
			{ x = -14, y = 13, z = 158 },
			{ x = -72, y = 14, z = 156 },
			{ x = -128, y = 15, z = 118 },
			{ x = -166, y = 15.5, z = 62 },
			{ x = -168, y = 14.5, z = 8 },
		}, 6),
	},
	-- the four side roads, from the outer trail into the corner biomes
	{
		name = "RoadFrost",
		width = 10,
		points = curve({
			{ x = 118, y = 15, z = -126 },
			{ x = 168, y = 17, z = -176 },
			{ x = 222, y = 20, z = -232 },
			{ x = 268, y = 21, z = -274 },
		}, 6),
	},
	{
		name = "RoadFen",
		width = 10,
		points = curve({
			{ x = 112, y = 14, z = 118 },
			{ x = 162, y = 13.4, z = 176 },
			{ x = 216, y = 12, z = 236 },
			{ x = 262, y = 11, z = 278 },
		}, 6),
	},
	{
		name = "RoadDunes",
		width = 10,
		points = curve({
			{ x = -124, y = 15, z = 120 },
			{ x = -172, y = 16, z = 178 },
			{ x = -228, y = 17, z = 232 },
			{ x = -276, y = 15, z = 286 },
		}, 6),
	},
	{
		name = "RoadHollow",
		width = 10,
		points = curve({
			{ x = -130, y = 15, z = -130 },
			{ x = -170, y = 15, z = -178 },
			{ x = -206, y = 15, z = -214 },
			{ x = -238, y = 15, z = -238 },
		}, 6),
	},
	-- the ring road: from each corner biome round to the two outlands beside it
	{
		name = "RingMoorEast",
		width = 9,
		points = curve({
			{ x = 226, y = 20, z = -236 },
			{ x = 206, y = 19, z = -302 },
			{ x = 172, y = 20, z = -372 },
			{ x = 118, y = 27, z = -440 },
			{ x = 34, y = 32, z = -470 },
		}, 6),
	},
	{
		name = "RingMoorWest",
		width = 9,
		points = curve({
			{ x = -200, y = 15, z = -208 },
			{ x = -200, y = 16, z = -296 },
			{ x = -166, y = 19, z = -372 },
			{ x = -118, y = 27, z = -440 },
			{ x = -34, y = 32, z = -470 },
		}, 6),
	},
	{
		name = "RingMereNorth",
		width = 9,
		points = curve({
			{ x = 226, y = 20, z = -236 },
			{ x = 302, y = 18, z = -204 },
			{ x = 376, y = 17, z = -172 },
			{ x = 446, y = 15.6, z = -128 },
			{ x = 486, y = 15, z = -72 },
		}, 6),
	},
	{
		name = "RingMereSouth",
		width = 9,
		points = curve({
			{ x = 220, y = 12, z = 240 },
			{ x = 300, y = 13, z = 204 },
			{ x = 376, y = 14, z = 172 },
			{ x = 446, y = 15, z = 128 },
			{ x = 486, y = 15, z = 72 },
		}, 6),
	},
	{
		name = "RingValeEast",
		width = 9,
		points = curve({
			{ x = 220, y = 12, z = 240 },
			{ x = 196, y = 13, z = 306 },
			{ x = 156, y = 14, z = 384 },
			{ x = 104, y = 15.4, z = 446 },
			{ x = 34, y = 17, z = 478 },
		}, 6),
	},
	{
		name = "RingValeWest",
		width = 9,
		points = curve({
			{ x = -222, y = 16.9, z = 226 },
			{ x = -198, y = 16, z = 304 },
			{ x = -160, y = 15, z = 384 },
			{ x = -104, y = 15.4, z = 446 },
			{ x = -34, y = 17, z = 478 },
		}, 6),
	},
	{
		name = "RingFlatsSouth",
		width = 9,
		points = curve({
			{ x = -222, y = 16.9, z = 226 },
			{ x = -304, y = 17, z = 200 },
			{ x = -380, y = 18, z = 172 },
			{ x = -448, y = 18.6, z = 128 },
			{ x = -486, y = 18, z = 72 },
			{ x = -486, y = 9, z = 22 },
		}, 6),
	},
	{
		name = "RingFlatsNorth",
		width = 9,
		points = curve({
			{ x = -200, y = 15, z = -208 },
			{ x = -300, y = 16, z = -198 },
			{ x = -380, y = 18, z = -172 },
			{ x = -448, y = 18.6, z = -128 },
			{ x = -486, y = 18, z = -72 },
			{ x = -486, y = 9, z = -22 },
		}, 6),
	},
}
WorldShape.PATHS = PATHS

local RIVER: Path = {
	name = "River",
	width = 13,
	points = curve({
		{ x = 194, y = 4, z = 16 },
		{ x = 168, y = 4, z = 34 },
		{ x = 142, y = 4, z = 43 },
		{ x = 116, y = 4, z = 40 },
	}, 6),
}
WorldShape.RIVER = RIVER
WorldShape.RIVER_LEVEL = 9

local POOLS: { Pool } = {
	{ name = "Spirit", x = 224, z = 4, radius = 33, level = 9, bed = 2 },
	{ name = "Middle", x = 279.5, z = -4, radius = 16, level = 25.4, bed = 20 },
	{ name = "High", x = 320, z = -8, radius = 15, level = 43.4, bed = 38 },
	{ name = "Source", x = 352, z = -12, radius = 11, level = 63.4, bed = 58 },
	{ name = "Oasis", x = -400, z = 372, radius = 19, level = 13, bed = 7.5 },
	-- knee-deep everywhere, like the fen: a fight on the mere never turns into a swim
	{ name = "Mere", x = 486, z = 0, radius = 62, level = 12, bed = 9.5 },
}
WorldShape.POOLS = POOLS

-- The corner biomes: a centre and the radius that is wholly theirs. Zone builders read these.
export type Corner = { x: number, z: number, radius: number }
local FROST: Corner = { x = 330, z = -330, radius = 118 }
local FEN: Corner = { x = 324, z = 330, radius = 118 }
local DUNES: Corner = { x = -330, z = 330, radius = 122 }
local HOLLOW: Corner = { x = -322, z = -322, radius = 118 }
WorldShape.CORNERS = table.freeze(
	{ Frost = FROST, Fen = FEN, Dunes = DUNES, Hollow = HOLLOW } :: { [string]: Corner }
)

-- The outlands: behind each of the four cardinal realms, half as wide again along the ring as they are deep.
export type Outland = { x: number, z: number, radius: number }
local MOOR: Outland = { x = 0, z = -486, radius = 78 }
local MERE: Outland = { x = 486, z = 0, radius = 78 }
local VALE: Outland = { x = 0, z = 486, radius = 78 }
local FLATS: Outland = { x = -486, z = 0, radius = 78 }
WorldShape.OUTLANDS =
	table.freeze({ Moor = MOOR, Mere = MERE, Vale = VALE, Flats = FLATS } :: { [string]: Outland })

-- A round piece of made ground: level inside its radius. Zone builders stand things on these.
export type Mound = { x: number, z: number, radius: number, top: number }
-- the moor's three tors and the ring of standing stones between them
WorldShape.TORS = table.freeze({
	{ x = -84, z = -482, radius = 17, top = 60 },
	{ x = 80, z = -494, radius = 19, top = 74 },
	{ x = 2, z = -534, radius = 15, top = 52 },
} :: { Mound })
WorldShape.STONE_RING = table.freeze({ x = 0, z = -470, radius = 26, top = 32 }) :: Mound
-- the mere's islands: the pagoda's, and two that have to be waded to
WorldShape.ISLES = table.freeze({
	{ x = 486, z = 0, radius = 25, top = 16 },
	{ x = 524, z = -34, radius = 8, top = 14.4 },
	{ x = 450, z = 30, radius = 8, top = 14.4 },
} :: { Mound })
-- the lantern village's green, and the hill of the old ginkgo above it
WorldShape.GREEN = table.freeze({ x = 0, z = 478, radius = 27, top = 17 }) :: Mound
WorldShape.GINKGO_HILL = table.freeze({ x = 0, z = 540, radius = 13, top = 34 }) :: Mound
-- the crater the glass flats are named for: floor, crest of its rim, and where the land is level again
WorldShape.CRATER =
	table.freeze({ x = -486, z = 0, radius = 30, floor = 9, crest = 46, rim = 27, foot = 68 })

-- The frozen lake, the marsh's still water, the buried court, and the cavern under the Hollow's hill.
WorldShape.LAKE = table.freeze({ x = 318, z = -318, radius = 46, level = 20 })
WorldShape.FEN_LEVEL = 8
WorldShape.TEMPLE = table.freeze({ x = -318, z = 322, radius = 40, floor = 11 })
WorldShape.CAVE = table.freeze({
	x = -334,
	z = -334,
	radius = 40, -- of the chamber
	floor = 15,
	roof = 50, -- inside, at the middle
	hill = 84, -- top of the hill over it
	mouth = 104, -- how far from the middle the tunnel opens, toward the valley
	width = 17, -- of the tunnel
})

WorldShape.MOAT = table.freeze({ inner = 62, outer = 78, level = -1.2, bed = -7 })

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
local function nearest(path: Path, x: number, z: number, within: number): (number, number)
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

function WorldShape.pathDistance(x: number, z: number): number
	local best = math.huge
	for _, path in PATHS do
		local distance = nearest(path, x, z, 40)
		best = math.min(best, distance - path.width / 2)
	end
	return best
end

--------------------------------------------------------------------------------
-- The realms
--------------------------------------------------------------------------------

local function valley(x: number, z: number): number
	return 13 + 3.6 * noise(x / 92, 1.7, z / 92) + 1.3 * noise(x / 33, 9.1, z / 33)
end

local function mountains(x: number, z: number, height: number): number
	local d = WorldShape.reach(x, z) - WorldShape.PLAY_RADIUS -- studs past the ring
	if d < -48 then
		return height
	end
	local near = smooth(-48, 90, d) * (44 + 122 * ridged(x, z, 165, 2.3))
	local dip = smooth(90, 156, d) * 34
	local far = smooth(136, 262, d) * (62 + 150 * ridged(x, z, 210, 11.9))
	local raw = near - dip + far
	return height + mix(raw, terrace(raw, 15), 0.55)
end

local function caldera(x: number, z: number, height: number): number
	local side = math.abs(z)
	local w = smooth(-136, -176, x) * (1 - smooth(122, 168, side))
	if w <= 0 then
		return height
	end
	local warp = 7 * noise(x / 44, 3.1, z / 44)
	-- the shelves are straight where the stairs climb them, ragged everywhere else
	local px = x + warp * smooth(12, 34, side)
	local ground = 15 + 13 * smooth(-268, -275, px) + 15 * smooth(-306, -313, px)
	local wall = smooth(66, 100, side + warp)
	local crag = 26 + 34 * ridged(x, z, 60, 5.5)
	ground += wall * terrace(crag, 8)
	for _, fissure in { { 1, 36 }, { -1, 40 } } do
		local centre = fissure[1] * (fissure[2] + 7 * math.sin(x / 23 + fissure[1]))
		local depth = smooth(8.5, 3.5, math.abs(z - centre))
			* smooth(-170, -184, x)
			* smooth(-318, -300, x)
		ground -= 11 * depth
	end
	-- west of the last shelf the land falls away to the glass flats
	return mix(height, ground, w * smooth(-418, -378, x))
end

local function cascades(x: number, z: number, height: number): number
	local side = math.abs(z + 5)
	local w = smooth(152, 196, x) * (1 - smooth(108, 156, side)) * smooth(440, 392, x)
	if w <= 0 then
		return height
	end
	local warp = 6 * noise(x / 40, 6.4, z / 40)
	-- the shelf edges are straight where stairs climb them and where water falls over them
	local straight = smooth(9, 22, math.abs(z + 52)) * smooth(9, 22, math.abs(z - 36))
	local px = x + warp * smooth(16, 40, side) * straight
	local ground = 13
		+ 13 * smooth(256, 262, px)
		+ 18 * smooth(297, 303, px)
		+ 20 * smooth(336, 343, px)
	ground += smooth(84, 112, side + warp) * terrace(16 + 24 * ridged(x, z, 55, 4.2), 7)
	return mix(height, math.max(ground, if x > 330 then height else 0), w)
end

local function skybreak(x: number, z: number, height: number): number
	local side = math.abs(x)
	local w = smooth(-166, -192, z) * (1 - smooth(100, 142, side)) * smooth(-428, -388, z)
	if w <= 0 then
		return height
	end
	-- ragged buttresses, but straight behind the climbing ledges in the middle
	local warp = 9 * noise(x / 34, 8.8, z / 34) + 4 * noise(x / 11, 3.3, z / 19)
	local pz = z + warp * smooth(32, 52, side)
	local ground = 14
		+ 26 * smooth(-207, -212, pz)
		+ 27 * smooth(-245, -250, pz)
		+ 28 * smooth(-283, -288, pz)
	ground += 2.2 * noise(x / 17, 2.2, z / 17) * smooth(-207, -214, pz)
	-- the plateau is flat under the duel court
	local court = math.sqrt(x * x + (z + 330) ^ 2)
	ground = mix(93.5, ground, smooth(40, 52, court))
	return mix(height, math.max(ground, if z < -340 then height else 0), w)
end

WorldShape.COLOSSEUM = table.freeze({ x = -10, z = 250, floor = 4 })

local function colosseum(x: number, z: number, height: number): number
	local dx, dz = x + 10, z - 250
	local r = math.sqrt(dx * dx + dz * dz)
	local ground = height
	if r < 102 then
		ground = mix(9, ground, smooth(76, 102, r))
		ground = mix(1.6, ground, smooth(44, 48, r))
	end
	local lane = 1 - smooth(9, 14, math.abs(dx))
	-- north ramp from the road down to the sand; south passage on to the vault
	if z > 172 and z < 252 then
		ground = mix(ground, mix(12.6, 1.6, smooth(180, 206, z)), lane)
	elseif z >= 252 and z < 326 then
		ground = mix(ground, 1.6, lane)
	end
	local vault = (1 - smooth(30, 38, math.abs(dx))) * smooth(312, 319, z) * smooth(380, 372, z)
	ground = mix(ground, 1.6, vault)
	local hidden = math.sqrt((x + 106) ^ 2 + (z - 262) ^ 2)
	return mix(12.4, ground, smooth(17, 30, hidden))
end

local function shrine(x: number, z: number, height: number): number
	local r = math.sqrt(x * x + z * z)
	if r >= 158 then
		return height
	end
	if r >= 113 then
		return mix(9.6, height, smooth(119, 158, r))
	end
	if r >= 101 then
		return 8
	elseif r >= 90 then
		return 4.5
	elseif r >= WorldShape.MOAT.outer then
		return 1
	elseif r >= WorldShape.MOAT.inner then
		return WorldShape.MOAT.bed
	end
	return -3
end

-- The one ramp that leads into the arena: a single paved slope from the road (`top`, at z = `from`) down to the
-- sand (`foot`, at z = `to`). The land under it is cut away, so the paving is all anybody ever walks on.
WorldShape.ENTRY =
	table.freeze({ x = -10, half = 9.6, from = 176, to = 207, top = 13.05, foot = 4.03 })

local function entry(x: number, z: number, height: number): number
	local ramp = WorldShape.ENTRY
	local across = math.abs(x - ramp.x)
	if across > ramp.half + 3 or z < ramp.from - 8 or z > ramp.to + 4 then
		return height
	end
	local t = math.clamp((z - ramp.from) / (ramp.to - ramp.from), 0, 1)
	local under = mix(ramp.top, ramp.foot, t) - 1.6
	return mix(math.min(height, under), height, smooth(ramp.half, ramp.half + 3, across))
end

-- How much of (x, z) belongs to a corner biome: 1 inside its radius, 0 well outside.
local function claim(corner: Corner, x: number, z: number): (number, number)
	local dx, dz = x - corner.x, z - corner.z
	local distance = math.sqrt(dx * dx + dz * dz)
	return 1 - smooth(corner.radius, corner.radius + 52, distance), distance
end

local function frost(x: number, z: number, height: number): number
	local w = claim(FROST, x, z)
	if w <= 0 then
		return height
	end
	local drift = 2.4 * noise(x / 37, 4.4, z / 37) + 1.1 * noise(x / 15, 8.2, z / 15)
	-- two snowfields step up toward the far corner; the way up is a broad ramp in the middle
	local out = (x - z) / 2 - 330 -- studs past the centre, along the diagonal
	local side = math.abs(x + z) / 2
	local ramp = 1 - smooth(12, 24, side)
	local step = mix(smooth(44, 50, out), smooth(26, 66, out), ramp)
	local ground = 21 + drift + 17 * step
	local lake = WorldShape.LAKE
	local r = math.sqrt((x - lake.x) ^ 2 + (z - lake.z) ^ 2)
	ground = mix(lake.level, ground, smooth(lake.radius, lake.radius + 9, r))
	return mix(height, ground, w)
end

local function fen(x: number, z: number, height: number): number
	local w = claim(FEN, x, z)
	if w <= 0 then
		return height
	end
	-- hummocks and shallow channels: knee-deep at worst, so a fight never turns into a swim
	local mound = noise(x / 27, 3.7, z / 27) * 3.4 + noise(x / 11, 7.9, z / 11) * 1
	return mix(height, math.max(WorldShape.FEN_LEVEL - 1.9, 8.1 + mound), w)
end

local function dunes(x: number, z: number, height: number): number
	local w = claim(DUNES, x, z)
	if w <= 0 then
		return height
	end
	local wave = math.sin((x * 0.8 + z * 0.6) / 17 + 1.6 * noise(x / 60, 2.2, z / 60))
	local crest = (0.5 + 0.5 * wave) ^ 1.6
	local ground = 14 + 8 * crest + 2 * noise(x / 40, 6.1, z / 40)
	-- three mesas with sheer sides and flat tops
	for _, mesa in { { -392, 296, 17, 40 }, { -300, 412, 20, 46 }, { -262, 372, 12, 32 } } do
		local r = math.sqrt((x - mesa[1]) ^ 2 + (z - mesa[2]) ^ 2) + 3 * noise(x / 9, 1.3, z / 9)
		ground = mix(mesa[4], ground, smooth(mesa[3], mesa[3] + 6, r))
	end
	-- the shore of the oasis
	local ox, oz = x + 400, z - 372
	ground = mix(14.2, ground, smooth(32, 46, math.sqrt(ox * ox + oz * oz)))
	local temple = WorldShape.TEMPLE
	local r = math.sqrt((x - temple.x) ^ 2 + (z - temple.z) ^ 2)
	ground = mix(temple.floor - 1, ground, smooth(temple.radius, temple.radius + 14, r))
	-- the apse behind the court, dug out of the same dune
	local ax, az = x - temple.x + 37, z - temple.z - 37
	ground = mix(temple.floor - 1, ground, smooth(14, 22, math.sqrt(ax * ax + az * az)))
	return mix(height, ground, w)
end

local function hollow(x: number, z: number, height: number): number
	local w = claim(HOLLOW, x, z)
	if w <= 0 then
		return height
	end
	local cave = WorldShape.CAVE
	local dx, dz = x - cave.x, z - cave.z
	local r = math.sqrt(dx * dx + dz * dz)
	local ground = 15 + 1.6 * noise(x / 24, 5.3, z / 24)
	local rough = 7 * noise(x / 21, 9.4, z / 21)
	ground = mix(cave.hill + rough, ground, smooth(64, 100, r))
	-- the cutting that leads to the cave's mouth, toward the valley's middle
	local along, across = (dx + dz) * 0.7071, math.abs(dx - dz) * 0.7071
	if along > 0 then
		local cut = (1 - smooth(cave.width / 2 + 1, cave.width / 2 + 10, across))
			* smooth(cave.mouth - 26, cave.mouth - 14, along)
		ground = mix(ground, cave.floor, cut)
	end
	return mix(height, ground, w)
end

-- How much of (x, z) belongs to an outland: 1 inside, 0 well outside. The distance is measured in its own shape.
local function apart(land: Outland, x: number, z: number): number
	local dx, dz = x - land.x, z - land.z
	if land.x == 0 then
		dx /= 1.5
	else
		dz /= 1.5
	end
	return math.sqrt(dx * dx + dz * dz)
end

local function within(land: Outland, x: number, z: number): number
	return 1 - smooth(land.radius, land.radius + 44, apart(land, x, z))
end

local function raise(ground: number, mound: Mound, x: number, z: number, edge: number): number
	local r = math.sqrt((x - mound.x) ^ 2 + (z - mound.z) ^ 2)
	return if r < mound.radius + edge
		then mix(mound.top, ground, smooth(mound.radius, mound.radius + edge, r))
		else ground
end

local function moor(x: number, z: number, height: number): number
	local w = within(MOOR, x, z)
	if w <= 0 then
		return height
	end
	local ground = 32 + 3.6 * noise(x / 46, 2.9, z / 46) + 1.3 * noise(x / 17, 7.7, z / 17)
	ground = raise(ground, WorldShape.STONE_RING, x, z, 12)
	for _, tor in WorldShape.TORS do
		-- sheer and ragged, but level right to the edge on top
		ground = raise(ground, tor, x + 2 * noise(x / 8, 1.9, z / 8), z, 7)
	end
	return mix(height, ground, w)
end

local function mere(x: number, z: number, height: number): number
	local w = within(MERE, x, z)
	if w <= 0 then
		return height
	end
	return mix(height, 15.2 + 1.8 * noise(x / 38, 4.1, z / 38), w)
end

local function vale(x: number, z: number, height: number): number
	local w = within(VALE, x, z)
	if w <= 0 then
		return height
	end
	-- broad field terraces that climb away from the valley, each edge gentle enough to walk
	local ground = 13 + terrace(math.clamp((z - 420) / 9, 0, 15), 4)
	ground += 0.7 * noise(x / 30, 3.3, z / 30)
	ground = raise(ground, WorldShape.GREEN, x, z, 12)
	return mix(height, raise(ground, WorldShape.GINKGO_HILL, x, z, 17), w)
end

-- Is (x, z) on one of the glowing cracks that run out from the crater?
local function crack(x: number, z: number): boolean
	local crater = WorldShape.CRATER
	local dx, dz = x - crater.x, z - crater.z
	local r = math.sqrt(dx * dx + dz * dz)
	if r < crater.foot - 4 or r > 126 then
		return false
	end
	local angle = math.atan2(dz, dx) + 0.22 * noise(r / 19, 6.6)
	local gap = (angle + 0.45) % (math.pi / 3.5) - math.pi / 7
	return math.abs(gap) * r < 2.6 * (1.25 - r / 126)
end

local function flats(x: number, z: number, height: number): number
	local w = within(FLATS, x, z)
	if w <= 0 then
		return height
	end
	local crater = WorldShape.CRATER
	local r = math.sqrt((x - crater.x) ^ 2 + (z - crater.z) ^ 2)
	local ground = 18 + 1.6 * noise(x / 33, 5.9, z / 33)
	local rim = crater.rim + 3 * noise(x / 12, 2.4, z / 12)
	ground = mix(rim, ground, smooth(crater.crest, crater.foot, r))
	ground = mix(crater.floor, ground, smooth(crater.radius, crater.crest, r))
	return mix(height, ground, w)
end

-- Is this point inside the cavern or its tunnel?
function WorldShape.inCave(x: number, y: number, z: number): boolean
	local cave = WorldShape.CAVE
	local dx, dz = x - cave.x, z - cave.z
	if y < cave.floor - 4 or y > cave.roof + 4 then
		return false
	end
	if dx * dx + dz * dz < (cave.radius + 2) ^ 2 then
		return true
	end
	local along, across = (dx + dz) * 0.7071, math.abs(dx - dz) * 0.7071
	return along > 0 and along < cave.mouth - 14 and across < cave.width / 2 + 1
end

-- Ground height at (x, z). Over the cavern it is the hill's, not the cave floor.
function WorldShape.height(x: number, z: number): number
	local h = mountains(x, z, valley(x, z))
	h = moor(x, z, h)
	h = mere(x, z, h)
	h = vale(x, z, h)
	h = flats(x, z, h)
	h = caldera(x, z, h)
	h = cascades(x, z, h)
	h = skybreak(x, z, h)
	h = colosseum(x, z, h)
	h = frost(x, z, h)
	h = fen(x, z, h)
	h = dunes(x, z, h)
	h = hollow(x, z, h)
	for _, path in PATHS do
		local distance, y = nearest(path, x, z, 24)
		if distance < 24 then
			local half = path.width / 2
			h = mix(y, h, smooth(half + 1, half + 13, distance))
		end
	end
	local bank, bed = nearest(RIVER, x, z, 22)
	if bank < 22 then
		h = mix(math.min(h, 11.5), h, smooth(9, 22, bank))
		h = mix(bed, h, smooth(4, 9, bank))
	end
	for _, pool in POOLS do
		local dx, dz = x - pool.x, z - pool.z
		local r = math.sqrt(dx * dx + dz * dz)
		if r < pool.radius + 8 then
			local edge = pool.radius + 2.5 * noise(x / 13, 4.4, z / 13)
			h = mix(pool.bed, h, smooth(edge - 7, edge, r))
		end
	end
	for _, isle in WorldShape.ISLES do
		h = raise(h, isle, x, z, 6)
	end
	return shrine(x, z, entry(x, z, h))
end

-- The still-water level over (x, z), or nil where no water stands. Water fills up to it from the ground.
function WorldShape.waterLevel(x: number, z: number): number?
	local r = math.sqrt(x * x + z * z)
	if r < 113 then
		local moat = WorldShape.MOAT
		return if r > moat.inner - 2 and r < moat.outer + 2 then moat.level else nil
	end
	for _, pool in POOLS do
		local dx, dz = x - pool.x, z - pool.z
		if dx * dx + dz * dz < (pool.radius + 3) ^ 2 then
			return pool.level
		end
	end
	local bank = nearest(RIVER, x, z, 12)
	if bank < 10 then
		return WorldShape.RIVER_LEVEL
	end
	return if claim(FEN, x, z) >= 1 then WorldShape.FEN_LEVEL else nil
end

-- Rise per stud, from the ground around the point.
function WorldShape.slope(x: number, z: number): number
	local dx = WorldShape.height(x + 3, z) - WorldShape.height(x - 3, z)
	local dz = WorldShape.height(x, z + 3) - WorldShape.height(x, z - 3)
	return math.sqrt(dx * dx + dz * dz) / 6
end

export type Realm =
	"Shrine"
	| "Caldera"
	| "Cascades"
	| "Skybreak"
	| "Colosseum"
	| "Frost"
	| "Fen"
	| "Dunes"
	| "Hollow"
	| "Moor"
	| "Mere"
	| "Vale"
	| "Flats"
	| "Valley"
	| "Vista"

function WorldShape.realm(x: number, z: number): Realm
	if x * x + z * z < 118 * 118 then
		return "Shrine"
	elseif WorldShape.reach(x, z) > WorldShape.PLAY_RADIUS then
		return "Vista"
	end
	for name, land in WorldShape.OUTLANDS do
		if apart(land, x, z) < land.radius + 10 then
			return name :: any
		end
	end
	if x < -152 and x > -410 and math.abs(z) < 150 then
		return "Caldera"
	elseif x > 158 and x < 420 and math.abs(z + 5) < 140 then
		return "Cascades"
	elseif z < -172 and z > -410 and math.abs(x) < 142 then
		return "Skybreak"
	elseif
		(x + 10) ^ 2 + (z - 250) ^ 2 < 112 * 112
		or (z > 300 and z < 396 and math.abs(x + 10) < 60)
	then
		return "Colosseum"
	end
	for name, corner in WorldShape.CORNERS do
		if (x - corner.x) ^ 2 + (z - corner.z) ^ 2 < (corner.radius + 30) ^ 2 then
			return name :: any
		end
	end
	return "Valley"
end

-- The terrain material's name at a column, from its realm, height and steepness.
function WorldShape.material(x: number, z: number, height: number, slope: number): string
	local grain = noise(x / 14, 5.7, z / 14)
	local realm = WorldShape.realm(x, z) :: string
	local onPath = WorldShape.pathDistance(x, z)
	if realm == "Caldera" then
		if x > -320 and x < -168 then
			for _, sign in { 1, -1 } do
				local centre = sign * ((if sign > 0 then 36 else 40) + 7 * math.sin(x / 23 + sign))
				if math.abs(z - centre) < 5.2 then
					return "CrackedLava"
				end
			end
		end
		if onPath < 0 then
			return "Cobblestone"
		end
		return if slope > 0.55 or grain > -0.12 then "Basalt" else "Slate"
	end
	if realm == "Shrine" then
		return if height < -4 then "Sand" else "Ground"
	end
	if realm == "Frost" then
		local lake = WorldShape.LAKE
		if (x - lake.x) ^ 2 + (z - lake.z) ^ 2 < (lake.radius + 2) ^ 2 then
			return if grain > 0.3 then "Glacier" else "Ice"
		end
		if slope > 0.8 then
			return if grain > 0 then "Glacier" else "Rock"
		end
		return if onPath < 0 then "Slate" else "Snow"
	elseif realm == "Dunes" then
		if onPath < 0 then
			return "Sandstone"
		end
		return if slope > 0.9 or height > 30 then "Sandstone" else "Sand"
	elseif realm == "Hollow" then
		if onPath < 0 then
			return "Ground"
		end
		if slope > 0.85 then
			return if grain > 0.1 then "Rock" else "Slate"
		end
		return if grain > -0.2 then "LeafyGrass" else "Mud"
	elseif realm == "Fen" then
		if onPath < 0 then
			return "Ground"
		end
		return if height > 9 and grain > -0.1 then "LeafyGrass" else "Mud"
	elseif realm == "Flats" then
		if onPath < 0 then
			return "Cobblestone"
		elseif crack(x, z) then
			return "CrackedLava"
		end
		return if slope > 0.5 or grain > 0.1 then "Basalt" else "Slate"
	elseif realm == "Moor" and onPath >= 0 then
		if slope > 0.7 then
			return if grain > 0.1 then "Limestone" else "Rock"
		end
		return if grain > 0.24 then "Slate" elseif grain > -0.2 then "Grass" else "LeafyGrass"
	elseif realm == "Vale" and onPath >= 0 then
		-- ploughed earth and standing green in long rows across the terraces
		return if slope > 0.24 or (x / 13) % 2 < 1.3 then "LeafyGrass" else "Ground"
	end
	local level = WorldShape.waterLevel(x, z)
	if level and height < level - 0.6 then
		return if grain > 0.1 then "Sand" else "Mud"
	end
	if height > 205 + 26 * grain and slope < 1.5 then
		return "Snow"
	end
	if onPath < 0.4 and WorldShape.reach(x, z) < WorldShape.PLAY_RADIUS then
		return if grain > 0.05 then "Pavement" else "Ground"
	end
	if realm == "Colosseum" then
		if slope > 0.7 then
			return "Rock"
		end
		return if grain > 0.22 then "LeafyGrass" elseif grain > -0.1 then "Ground" else "Slate"
	end
	if realm == "Skybreak" then
		if slope > 0.6 then
			return if grain > 0.2 then "Limestone" else "Rock"
		end
		return if grain > -0.18 then "Grass" else "Slate"
	end
	if slope > (if realm == "Vista" then 0.95 else 0.75) then
		return "Rock"
	end
	if realm == "Cascades" then
		return if grain > -0.3 then "LeafyGrass" else "Mud"
	end
	if height > 120 then
		return if grain > 0 then "Rock" else "Slate"
	end
	return if grain > -0.25 then "LeafyGrass" else "Grass"
end

-- The outlands' level places, which belong to what is built on them.
local COURTS: { { x: number, z: number, radius: number } } = {
	WorldShape.STONE_RING,
	WorldShape.GREEN,
	WorldShape.GINKGO_HILL,
	{ x = WorldShape.CRATER.x, z = WorldShape.CRATER.z, radius = WorldShape.CRATER.crest },
}
for _, tor in WorldShape.TORS do
	table.insert(COURTS, tor)
end
for _, isle in WorldShape.ISLES do
	table.insert(COURTS, isle)
end

-- May scenery (trees, shrubs, loose rocks) stand here? Keeps paths, water, courts and steep faces clear.
function WorldShape.isOpenGround(x: number, z: number, clearance: number): boolean
	local r = math.sqrt(x * x + z * z)
	if r < 122 + clearance or WorldShape.pathDistance(x, z) < clearance then
		return false
	end
	local level = WorldShape.waterLevel(x, z)
	if level and WorldShape.height(x, z) < level + 0.8 then
		return false
	end
	for _, court in COURTS do
		if (x - court.x) ^ 2 + (z - court.z) ^ 2 < (court.radius + clearance) ^ 2 then
			return false
		end
	end
	local realm = WorldShape.realm(x, z) :: string
	if realm == "Colosseum" then
		local dx, dz = x + 10, z - 250
		if dx * dx + dz * dz < 84 * 84 or (math.abs(dx) < 44 and z > 170) then
			return false
		end
		if (x + 106) ^ 2 + (z - 262) ^ 2 < 24 * 24 then
			return false
		end
	elseif realm == "Skybreak" and x * x + (z + 330) ^ 2 < 46 * 46 then
		return false
	elseif realm == "Frost" then
		local lake = WorldShape.LAKE
		if (x - lake.x) ^ 2 + (z - lake.z) ^ 2 < (lake.radius + 8 + clearance) ^ 2 then
			return false
		end
	elseif realm == "Dunes" then
		local temple = WorldShape.TEMPLE
		if (x - temple.x) ^ 2 + (z - temple.z) ^ 2 < (temple.radius + 10 + clearance) ^ 2 then
			return false
		end
	elseif realm == "Hollow" and WorldShape.inCave(x, WorldShape.CAVE.floor, z) then
		return false
	end
	return WorldShape.slope(x, z) < 0.7
end

return table.freeze(WorldShape)
