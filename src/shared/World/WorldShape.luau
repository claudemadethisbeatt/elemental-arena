--!strict
--[[
	The shape of the land as it stands, as pure maths: how high the ground is at (x, z), what it is made of, and where water
	stands. The builder writes Terrain from it and stands every tree, wall and lantern on it, so nothing floats
	and nothing is buried; the tests read the same functions.

	World space is relative to the origin the builder was given. +X is east, -Z is north, y = 0 is the shrine's
	combat floor. The shrine crowns a hill in the middle of the valley: from its terraces the ground goes down in three broad
	steps, with a road of stairs on each side, to a valley floor some fifty studs below. The realms round it are drawn in
	Shared/World/Realms and set in here, each in its place.
]]

local LandMath = require("./LandMath")
local Realms = require("./Realms")

type Point = LandMath.Point
type Path = LandMath.Path
export type Pool = Realms.Pool

local WorldShape = {}

WorldShape.EXTENT = 1024 -- the land reaches this far each way; a multiple of 64
WorldShape.PLAY_RADIUS = 672 -- the containment ring, on the distance `reach` below
WorldShape.LOBE = 120 -- how much further out the ring stands at the four diagonals, behind the corner biomes

local noise = math.noise
local smooth, mix, ridged = LandMath.smooth, LandMath.mix, LandMath.ridged
local curve, nearest = LandMath.curve, LandMath.nearest
local DROP = Realms.DROP

-- 0 along the four roads, 1 around the diagonals: where the valley opens into an outer biome.
local function lobe(x: number, z: number): number
	local squared = x * x + z * z
	if squared < 1 then
		return 0
	end
	return smooth(0.42, 0.8, 2 * math.abs(x * z) / squared)
end

-- Distance on a rounded square, less the depth of the lobes: 672 along an axis, about 940 studs out in a corner.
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

--------------------------------------------------------------------------------
-- The shrine's hill
--------------------------------------------------------------------------------

WorldShape.MOAT = table.freeze({ inner = 62, outer = 78, level = -1.2, bed = -7 })

-- Past the lowest terrace a level shoulder runs out to `top`; from there the hill goes down in `steps` broad benches until
-- it is one with the valley at `foot`. `flight` is the part of each step that a road's stairs take up.
WorldShape.HILL = table.freeze({ top = 126, foot = 250, shoulder = -7.4, steps = 3, flight = 0.7 })

-- The ground under the shrine's own masonry: a little below each terrace.
local function shrine(r: number): number
	if r >= 113 then
		return WorldShape.HILL.shoulder
	elseif r >= 101 then
		return -9
	elseif r >= 90 then
		return -5.5
	elseif r >= WorldShape.MOAT.outer then
		return -2
	elseif r >= WorldShape.MOAT.inner then
		return WorldShape.MOAT.bed
	end
	return -3
end

-- The hill beside its roads, down to `low`, the valley's own ground there: worn banks between grassy benches, never quite
-- round. The benches lie level with the landings of the stairs.
local function hillside(x: number, z: number, r: number, low: number): number
	local hill = WorldShape.HILL
	local t = (r - hill.top) / (hill.foot - hill.top)
	if t >= 1 then
		return low
	end
	local ragged = 0.075 * noise(x / 41, 6.2, z / 41) + 0.03 * noise(x / 13, 2.8, z / 13)
	local k = math.clamp(t + ragged * smooth(0, 0.12, t) * smooth(1, 0.8, t), 0, 1) * hill.steps
	local step = math.min(hill.steps - 1, math.floor(k))
	local down = (step + smooth(0.08, 0.6, k - step)) / hill.steps
	return mix(hill.shoulder, low, down) + 0.8 * noise(x / 19, 8.4, z / 19) * smooth(0, 0.1, t)
end

--------------------------------------------------------------------------------
-- The roads
--------------------------------------------------------------------------------

-- The way down from the shrine along one axis: a flight, a landing, a flight... to `foot`, the height of the valley there.
local function descent(dx: number, dz: number, foot: number): { Point }
	local hill = WorldShape.HILL
	local function at(r: number, y: number): Point
		return { x = dx * r, y = y, z = dz * r }
	end
	local points = { at(112, hill.shoulder) }
	local long = (hill.foot - hill.top) / hill.steps
	local rise = (hill.shoulder - foot) / hill.steps
	for step = 0, hill.steps - 1 do
		local from, y = hill.top + step * long, hill.shoulder - step * rise
		table.insert(points, at(from, y))
		table.insert(points, at(from + long * hill.flight, y - rise))
	end
	return points
end

-- A road that leaves the shrine along an axis, and goes on through `controls` from the foot of the hill.
local function road(name: string, dx: number, dz: number, controls: { Point }): Path
	local points = descent(dx, dz, controls[1].y)
	for _, point in curve(controls, 6) do
		table.insert(points, point)
	end
	return { name = name, width = 13, points = points }
end

local PATHS: { Path } = {
	road("North", 0, -1, {
		{ x = 0, y = -50, z = -250 },
		{ x = 0, y = -50, z = -270 },
		{ x = 0, y = -50, z = -288 },
	}),
	road("West", -1, 0, {
		{ x = -250, y = -49.4, z = 0 },
		{ x = -272, y = -49.2, z = 3 },
		{ x = -296, y = -49, z = 0 },
	}),
	road("East", 1, 0, {
		{ x = 250, y = -51, z = 0 },
		{ x = 261, y = -51, z = -15 },
		{ x = 283, y = -51, z = -35 },
		{ x = 310, y = -51, z = -46 },
		{ x = 342, y = -50.8, z = -52 },
	}),
	road("South", 0, 1, {
		{ x = 0, y = -51, z = 250 },
		{ x = -6, y = -51, z = 262 },
		{ x = -10, y = -51, z = 274 },
	}),
	-- the outer trail, round the foot of the hill: the realms are joined to each other, not only to the shrine
	{
		name = "TrailNorthWest",
		width = 8,
		points = curve({
			{ x = -278, y = -49.2, z = -12 },
			{ x = -262, y = -48, z = -84 },
			{ x = -196, y = -49, z = -186 },
			{ x = -92, y = -50, z = -256 },
			{ x = -6, y = -50, z = -270 },
		}, 6),
	},
	{
		name = "TrailNorthEast",
		width = 8,
		points = curve({
			{ x = 6, y = -50, z = -270 },
			{ x = 92, y = -50, z = -256 },
			{ x = 190, y = -49, z = -190 },
			{ x = 252, y = -50, z = -96 },
			{ x = 253, y = -51, z = -24 },
		}, 6),
	},
	{
		name = "TrailSouthEast",
		width = 8,
		points = curve({
			{ x = -2, y = -51, z = 264 },
			{ x = 70, y = -50, z = 262 },
			{ x = 170, y = -50, z = 208 },
			{ x = 228, y = -51.4, z = 136 },
			{ x = 256, y = -52.4, z = 70 },
		}, 6),
	},
	{
		name = "TrailSouthWest",
		width = 8,
		points = curve({
			{ x = -8, y = -51, z = 264 },
			{ x = -80, y = -50, z = 256 },
			{ x = -184, y = -49, z = 194 },
			{ x = -252, y = -48.5, z = 88 },
			{ x = -268, y = -49.4, z = 8 },
		}, 6),
	},
	-- the four side roads, from the outer trail into the corner biomes
	{
		name = "RoadFrost",
		width = 10,
		points = curve({
			{ x = 186, y = -49, z = -194 },
			{ x = 240, y = -47, z = -250 },
			{ x = 298, y = -44, z = -308 },
			{ x = 344, y = -43, z = -350 },
		}, 6),
	},
	{
		name = "RoadFen",
		width = 10,
		points = curve({
			{ x = 170, y = -50, z = 208 },
			{ x = 230, y = -50.6, z = 256 },
			{ x = 292, y = -52, z = 312 },
			{ x = 338, y = -53, z = 354 },
		}, 6),
	},
	{
		name = "RoadDunes",
		width = 10,
		points = curve({
			{ x = -182, y = -49, z = 196 },
			{ x = -240, y = -48, z = 256 },
			{ x = -304, y = -47, z = 308 },
			{ x = -352, y = -49, z = 362 },
		}, 6),
	},
	{
		name = "RoadHollow",
		width = 10,
		points = curve({
			{ x = -192, y = -49, z = -190 },
			{ x = -238, y = -49, z = -244 },
			{ x = -282, y = -49, z = -290 },
			{ x = -314, y = -49, z = -314 },
		}, 6),
	},
	-- the ring road: from each corner biome round to the two outlands beside it
	{
		name = "RingMoorEast",
		width = 9,
		points = curve({
			{ x = 302, y = -44, z = -312 },
			{ x = 272, y = -45, z = -388 },
			{ x = 206, y = -44, z = -464 },
			{ x = 118, y = -37, z = -536 },
			{ x = 34, y = -32, z = -566 },
		}, 6),
	},
	{
		name = "RingMoorWest",
		width = 9,
		points = curve({
			{ x = -276, y = -49, z = -284 },
			{ x = -266, y = -48, z = -382 },
			{ x = -204, y = -45, z = -464 },
			{ x = -118, y = -37, z = -536 },
			{ x = -34, y = -32, z = -566 },
		}, 6),
	},
	{
		name = "RingMereNorth",
		width = 9,
		points = curve({
			{ x = 302, y = -44, z = -312 },
			{ x = 388, y = -46, z = -270 },
			{ x = 470, y = -47, z = -212 },
			{ x = 542, y = -48.4, z = -128 },
			{ x = 582, y = -49, z = -72 },
		}, 6),
	},
	{
		name = "RingMereSouth",
		width = 9,
		points = curve({
			{ x = 296, y = -52, z = 316 },
			{ x = 386, y = -51, z = 270 },
			{ x = 470, y = -50, z = 212 },
			{ x = 542, y = -49, z = 128 },
			{ x = 582, y = -49, z = 72 },
		}, 6),
	},
	{
		name = "RingValeEast",
		width = 9,
		points = curve({
			{ x = 296, y = -52, z = 316 },
			{ x = 264, y = -51, z = 392 },
			{ x = 198, y = -50, z = 472 },
			{ x = 104, y = -48.6, z = 542 },
			{ x = 34, y = -47, z = 574 },
		}, 6),
	},
	{
		name = "RingValeWest",
		width = 9,
		points = curve({
			{ x = -298, y = -47.1, z = 302 },
			{ x = -268, y = -48, z = 390 },
			{ x = -202, y = -49, z = 472 },
			{ x = -104, y = -48.6, z = 542 },
			{ x = -34, y = -47, z = 574 },
		}, 6),
	},
	{
		name = "RingFlatsSouth",
		width = 9,
		points = curve({
			{ x = -298, y = -47.1, z = 302 },
			{ x = -388, y = -47, z = 266 },
			{ x = -470, y = -46, z = 212 },
			{ x = -544, y = -45.4, z = 128 },
			{ x = -582, y = -46, z = 72 },
			{ x = -582, y = -55, z = 22 },
		}, 6),
	},
	{
		name = "RingFlatsNorth",
		width = 9,
		points = curve({
			{ x = -276, y = -49, z = -284 },
			{ x = -384, y = -48, z = -262 },
			{ x = -470, y = -46, z = -212 },
			{ x = -544, y = -45.4, z = -128 },
			{ x = -582, y = -46, z = -72 },
			{ x = -582, y = -55, z = -22 },
		}, 6),
	},
}
WorldShape.PATHS = PATHS

function WorldShape.pathDistance(x: number, z: number): number
	local best = math.huge
	for _, path in PATHS do
		local distance = nearest(path, x, z, 40)
		best = math.min(best, distance - path.width / 2)
	end
	return best
end

--------------------------------------------------------------------------------
-- What the realms have, where it stands
--------------------------------------------------------------------------------

local PLACE = Realms.PLACE

local function placed<T>(realm: string, thing: T): T
	local copy: any = table.clone(thing :: any)
	copy.x = copy.x + PLACE[realm].x
	copy.z = copy.z + PLACE[realm].z
	return table.freeze(copy) :: any
end

local CORNERS: { [string]: Realms.Corner } = {}
for name, corner in Realms.CORNERS do
	CORNERS[name] = placed(name, corner)
end
WorldShape.CORNERS = table.freeze(CORNERS)

local OUTLANDS: { [string]: Realms.Outland } = {}
for name, land in Realms.OUTLANDS do
	OUTLANDS[name] = placed(name, land)
end
WorldShape.OUTLANDS = table.freeze(OUTLANDS)

local POOLS: { Pool } = {}
for realm, list in Realms.POOLS do
	for _, pool in list do
		local copy = table.clone(placed(realm, pool))
		copy.level -= DROP
		copy.bed -= DROP
		table.insert(POOLS, table.freeze(copy))
	end
end
WorldShape.POOLS = table.freeze(POOLS)

WorldShape.ENTRY = table.freeze({
	x = Realms.ENTRY.x + PLACE.Colosseum.x,
	half = Realms.ENTRY.half,
	from = Realms.ENTRY.from + PLACE.Colosseum.z,
	to = Realms.ENTRY.to + PLACE.Colosseum.z,
	top = Realms.ENTRY.top - DROP,
	foot = Realms.ENTRY.foot - DROP,
})

WorldShape.CAVE = table.freeze({
	x = Realms.CAVE.x + PLACE.Hollow.x,
	z = Realms.CAVE.z + PLACE.Hollow.z,
	radius = Realms.CAVE.radius,
	floor = Realms.CAVE.floor - DROP,
	roof = Realms.CAVE.roof - DROP,
	mouth = Realms.CAVE.mouth,
	width = Realms.CAVE.width,
})

-- The outlands' level places, which belong to what is built on them.
local COURTS: { { x: number, z: number, radius: number } } = {
	placed("Moor", Realms.STONE_RING),
	placed("Vale", Realms.GREEN),
	placed("Vale", Realms.GINKGO_HILL),
	placed("Flats", { x = Realms.CRATER.x, z = Realms.CRATER.z, radius = Realms.CRATER.crest }),
}
for _, tor in Realms.TORS do
	table.insert(COURTS, placed("Moor", tor))
end
for _, isle in Realms.ISLES do
	table.insert(COURTS, placed("Mere", isle))
end

-- Is this point inside the cavern or its tunnel?
function WorldShape.inCave(x: number, y: number, z: number): boolean
	return Realms.inCave(x - PLACE.Hollow.x, y + DROP, z - PLACE.Hollow.z)
end

--------------------------------------------------------------------------------
-- The land
--------------------------------------------------------------------------------

-- The open valley, on the plan's heights: soft ground, and between the realms long downs whose sides are weathered into steps.
local function valley(x: number, z: number, r: number): number
	local ground = 13 + 3.6 * noise(x / 92, 1.7, z / 92) + 1.3 * noise(x / 33, 9.1, z / 33)
	local downs = smooth(0.62, 0.9, ridged(x, z, 190, 7.3)) * smooth(280, 340, r)
	return ground + LandMath.terrace(20 * downs, 5)
end

local function mountains(x: number, z: number, height: number): number
	local d = WorldShape.reach(x, z) - WorldShape.PLAY_RADIUS -- studs past the ring
	if d < -48 then
		return height
	end
	local near = smooth(-48, 90, d) * (62 + 138 * ridged(x, z, 165, 2.3))
	local dip = smooth(90, 156, d) * 34
	local far = smooth(136, 262, d) * (74 + 158 * ridged(x, z, 210, 11.9))
	local raw = near - dip + far
	return height + mix(raw, LandMath.terrace(raw, 15), 0.55)
end

-- Ground height at (x, z). Over the cavern it is the hill's, not the cave floor.
function WorldShape.height(x: number, z: number): number
	local r = math.sqrt(x * x + z * z)
	if r < WorldShape.HILL.top then
		return shrine(r)
	end
	local h = mountains(x, z, valley(x, z, r))
	for _, ground in Realms.GROUND do
		local place = PLACE[ground.realm]
		h = ground.shape(x - place.x, z - place.z, h)
	end
	h = hillside(x, z, r, h - DROP)
	for _, path in PATHS do
		local distance, y = nearest(path, x, z, 24)
		if distance < 24 then
			local half = path.width / 2
			h = mix(y, h, smooth(half + 1, half + 13, distance))
		end
	end
	h += DROP
	for _, cut in Realms.CUT do
		local place = PLACE[cut.realm]
		h = cut.shape(x - place.x, z - place.z, h)
	end
	return h - DROP
end

local MOATED = 113 -- studs from the middle within which the only water is the moat's

-- The still-water level over (x, z), or nil where no water stands. Water fills up to it from the ground.
function WorldShape.waterLevel(x: number, z: number): number?
	local r = math.sqrt(x * x + z * z)
	if r < MOATED then
		local moat = WorldShape.MOAT
		return if r > moat.inner - 2 and r < moat.outer + 2 then moat.level else nil
	end
	for _, realm in { "Cascades", "Fen", "Mere", "Dunes" } do
		local place = PLACE[realm]
		local level = Realms.water(realm, x - place.x, z - place.z)
		if level then
			return level - DROP
		end
	end
	return nil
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

-- The land a body or an eye is in, by its name in World/Biomes: the cave under the Hollow counts as one of its own.
function WorldShape.biome(x: number, y: number, z: number): string
	return if WorldShape.inCave(x, y, z) then "Cavern" else WorldShape.realm(x, z)
end

function WorldShape.realm(x: number, z: number): Realm
	if x * x + z * z < WorldShape.HILL.top ^ 2 then
		return "Shrine"
	elseif WorldShape.reach(x, z) > WorldShape.PLAY_RADIUS then
		return "Vista"
	end
	for _, land in Realms.EXTENT do
		local place = PLACE[land.realm]
		if land.holds(x - place.x, z - place.z) then
			return land.realm :: any
		end
	end
	return "Valley"
end

-- The terrain material's name at a column, from its realm, height and steepness.
function WorldShape.material(x: number, z: number, height: number, slope: number): string
	local realm = WorldShape.realm(x, z) :: string
	if realm == "Shrine" then
		local r = math.sqrt(x * x + z * z)
		local moat = WorldShape.MOAT
		if r < 115 then
			return if r > moat.inner and r < moat.outer then "Sand" else "Ground"
		end
		return if noise(x / 14, 5.7, z / 14) > -0.25 then "LeafyGrass" else "Grass" -- the shoulder
	end
	local grain = noise(x / 14, 5.7, z / 14)
	local onPath = WorldShape.pathDistance(x, z)
	local place = PLACE[realm]
	if place then
		local own =
			Realms.material(realm, x - place.x, z - place.z, height + DROP, slope, grain, onPath)
		if own then
			return own
		end
	end
	local level = WorldShape.waterLevel(x, z)
	if level and height < level - 0.6 then
		return if grain > 0.1 then "Sand" else "Mud"
	end
	if height > 141 + 26 * grain and slope < 1.5 then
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
	if height > 56 then
		return if grain > 0 then "Rock" else "Slate"
	end
	return if grain > -0.25 then "LeafyGrass" else "Grass"
end

-- May scenery (trees, shrubs, loose rocks) stand here? Keeps paths, water, courts and steep faces clear.
function WorldShape.isOpenGround(x: number, z: number, clearance: number): boolean
	local r = math.sqrt(x * x + z * z)
	if r < WorldShape.HILL.top + 2 + clearance or WorldShape.pathDistance(x, z) < clearance then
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
	local place = PLACE[realm]
	if place and Realms.isKept(realm, x - place.x, z - place.z, clearance) then
		return false
	end
	return WorldShape.slope(x, z) < 0.7
end

return table.freeze(WorldShape)
