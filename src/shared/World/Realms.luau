--!strict
--[[
	The realms of the valley, each as it was drawn: its ground, its water, how far it reaches and what it is made of, as pure
	maths. A realm and what is built in it (Server/World/Builder/Zones) share one drawing, the plan, and are set into the
	world together: Realms.PLACE says how far from the plan each one stands, and every realm lies DROP studs lower. A move is
	always a whole number of terrain cells, so nothing inside a realm changes with it.

	Everything here is on the plan. For the land as it stands in the world, ask Shared/World/WorldShape.
]]

local LandMath = require("./LandMath")

type Path = LandMath.Path
export type Pool =
	{ name: string, x: number, z: number, radius: number, level: number, bed: number }

local noise = math.noise
local smooth, mix, terrace, ridged =
	LandMath.smooth, LandMath.mix, LandMath.terrace, LandMath.ridged
local curve, nearest = LandMath.curve, LandMath.nearest

local Realms = {}

--------------------------------------------------------------------------------
-- Where they stand
--------------------------------------------------------------------------------

Realms.DROP = 64 -- the valley lies this much lower than on the plan: the shrine looks down on all of it

export type Place = { x: number, z: number }
local function moved(x: number, z: number): Place
	return table.freeze({ x = x, z = z })
end
-- the four cardinal realms and the outlands behind them
local WEST, EAST, NORTH, SOUTH = moved(-96, 0), moved(96, 0), moved(0, -96), moved(0, 96)
Realms.PLACE = table.freeze({
	Caldera = WEST,
	Flats = WEST,
	Cascades = EAST,
	Mere = EAST,
	Skybreak = NORTH,
	Moor = NORTH,
	Colosseum = SOUTH,
	Vale = SOUTH,
	Frost = moved(76, -76),
	Fen = moved(76, 76),
	Dunes = moved(-76, 76),
	Hollow = moved(-76, -76),
}) :: { [string]: Place }

--------------------------------------------------------------------------------
-- Their middles, waters and level places
--------------------------------------------------------------------------------

-- The corner biomes: a centre and the radius that is wholly theirs. Zone builders read these.
export type Corner = { x: number, z: number, radius: number }
local FROST: Corner = { x = 330, z = -330, radius = 118 }
local FEN: Corner = { x = 324, z = 330, radius = 118 }
local DUNES: Corner = { x = -330, z = 330, radius = 122 }
local HOLLOW: Corner = { x = -322, z = -322, radius = 118 }
Realms.CORNERS = table.freeze(
	{ Frost = FROST, Fen = FEN, Dunes = DUNES, Hollow = HOLLOW } :: { [string]: Corner }
)

-- The outlands: behind each of the four cardinal realms, half as wide again along the ring as they are deep.
export type Outland = { x: number, z: number, radius: number }
local MOOR: Outland = { x = 0, z = -486, radius = 78 }
local MERE: Outland = { x = 486, z = 0, radius = 78 }
local VALE: Outland = { x = 0, z = 486, radius = 78 }
local FLATS: Outland = { x = -486, z = 0, radius = 78 }
Realms.OUTLANDS =
	table.freeze({ Moor = MOOR, Mere = MERE, Vale = VALE, Flats = FLATS } :: { [string]: Outland })

-- A round piece of made ground: level inside its radius. Zone builders stand things on these.
export type Mound = { x: number, z: number, radius: number, top: number }
-- the moor's three tors and the ring of standing stones between them
Realms.TORS = table.freeze({
	{ x = -84, z = -482, radius = 17, top = 60 },
	{ x = 80, z = -494, radius = 19, top = 74 },
	{ x = 2, z = -534, radius = 15, top = 52 },
} :: { Mound })
Realms.STONE_RING = table.freeze({ x = 0, z = -470, radius = 26, top = 32 }) :: Mound
-- the mere's islands: the pagoda's, and two that have to be waded to
Realms.ISLES = table.freeze({
	{ x = 486, z = 0, radius = 25, top = 16 },
	{ x = 524, z = -34, radius = 8, top = 14.4 },
	{ x = 450, z = 30, radius = 8, top = 14.4 },
} :: { Mound })
-- the lantern village's green, and the hill of the old ginkgo above it
Realms.GREEN = table.freeze({ x = 0, z = 478, radius = 27, top = 17 }) :: Mound
Realms.GINKGO_HILL = table.freeze({ x = 0, z = 540, radius = 13, top = 34 }) :: Mound
-- the crater the glass flats are named for: floor, crest of its rim, and where the land is level again
Realms.CRATER =
	table.freeze({ x = -486, z = 0, radius = 30, floor = 9, crest = 46, rim = 27, foot = 68 })

-- The frozen lake, the marsh's still water, the buried court, and the cavern under the Hollow's hill.
Realms.LAKE = table.freeze({ x = 318, z = -318, radius = 46, level = 20 })
Realms.FEN_LEVEL = 8
Realms.TEMPLE = table.freeze({ x = -318, z = 322, radius = 40, floor = 11 })
Realms.CAVE = table.freeze({
	x = -334,
	z = -334,
	radius = 40, -- of the chamber
	floor = 15,
	roof = 50, -- inside, at the middle
	hill = 84, -- top of the hill over it
	mouth = 104, -- how far from the middle the tunnel opens, toward the valley
	width = 17, -- of the tunnel
})

-- The river out of the Spirit pool, and the still pool at the foot of the shrine's hill where it ends.
local RIVER: Path = {
	name = "River",
	width = 13,
	points = curve({
		{ x = 194, y = 4, z = 16 },
		{ x = 182, y = 4, z = 29 },
		{ x = 168, y = 4, z = 38 },
	}, 6),
}
Realms.RIVER_LEVEL = 9

local POOLS: { [string]: { Pool } } = {
	Cascades = {
		{ name = "Spirit", x = 224, z = 4, radius = 33, level = 9, bed = 2 },
		{ name = "Middle", x = 279.5, z = -4, radius = 16, level = 25.4, bed = 20 },
		{ name = "High", x = 320, z = -8, radius = 15, level = 43.4, bed = 38 },
		{ name = "Source", x = 352, z = -12, radius = 11, level = 63.4, bed = 58 },
		{ name = "Tarn", x = 166, z = 40, radius = 14, level = 9, bed = 4 },
	},
	Dunes = { { name = "Oasis", x = -400, z = 372, radius = 19, level = 13, bed = 7.5 } },
	-- knee-deep everywhere, like the fen: a fight on the mere never turns into a swim
	Mere = { { name = "Mere", x = 486, z = 0, radius = 62, level = 12, bed = 9.5 } },
}
Realms.POOLS = POOLS

-- The one ramp that leads into the arena: a single paved slope from the road (`top`, at z = `from`) down to the
-- sand (`foot`, at z = `to`). The land under it is cut away, so the paving is all anybody ever walks on.
Realms.ENTRY = table.freeze({ x = -10, half = 9.6, from = 176, to = 207, top = 13.05, foot = 4.03 })

--------------------------------------------------------------------------------
-- Their ground: each is given the land under it, and fades into that at its own edge
--------------------------------------------------------------------------------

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
	local lake = Realms.LAKE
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
	return mix(height, math.max(Realms.FEN_LEVEL - 1.9, 8.1 + mound), w)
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
	local temple = Realms.TEMPLE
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
	local cave = Realms.CAVE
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
	ground = raise(ground, Realms.STONE_RING, x, z, 12)
	for _, tor in Realms.TORS do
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
	ground = raise(ground, Realms.GREEN, x, z, 12)
	return mix(height, raise(ground, Realms.GINKGO_HILL, x, z, 17), w)
end

-- Is (x, z) on one of the glowing cracks that run out from the crater?
local function crack(x: number, z: number): boolean
	local crater = Realms.CRATER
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
	local crater = Realms.CRATER
	local r = math.sqrt((x - crater.x) ^ 2 + (z - crater.z) ^ 2)
	local ground = 18 + 1.6 * noise(x / 33, 5.9, z / 33)
	local rim = crater.rim + 3 * noise(x / 12, 2.4, z / 12)
	ground = mix(rim, ground, smooth(crater.crest, crater.foot, r))
	ground = mix(crater.floor, ground, smooth(crater.radius, crater.crest, r))
	return mix(height, ground, w)
end

-- Is this point inside the cavern or its tunnel?
function Realms.inCave(x: number, y: number, z: number): boolean
	local cave = Realms.CAVE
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

export type Ground = (x: number, z: number, height: number) -> number

-- In the order they lie on one another.
Realms.GROUND = table.freeze({
	{ realm = "Moor", shape = moor },
	{ realm = "Mere", shape = mere },
	{ realm = "Vale", shape = vale },
	{ realm = "Flats", shape = flats },
	{ realm = "Caldera", shape = caldera },
	{ realm = "Cascades", shape = cascades },
	{ realm = "Skybreak", shape = skybreak },
	{ realm = "Colosseum", shape = colosseum },
	{ realm = "Frost", shape = frost },
	{ realm = "Fen", shape = fen },
	{ realm = "Dunes", shape = dunes },
	{ realm = "Hollow", shape = hollow },
} :: { { realm: string, shape: Ground } })

local function pools(realm: string, x: number, z: number, height: number): number
	for _, pool in POOLS[realm] do
		local dx, dz = x - pool.x, z - pool.z
		local r = math.sqrt(dx * dx + dz * dz)
		if r < pool.radius + 8 then
			local edge = pool.radius + 2.5 * noise(x / 13, 4.4, z / 13)
			height = mix(pool.bed, height, smooth(edge - 7, edge, r))
		end
	end
	return height
end

local function entry(x: number, z: number, height: number): number
	local ramp = Realms.ENTRY
	local across = math.abs(x - ramp.x)
	if across > ramp.half + 3 or z < ramp.from - 8 or z > ramp.to + 4 then
		return height
	end
	local t = math.clamp((z - ramp.from) / (ramp.to - ramp.from), 0, 1)
	local under = mix(ramp.top, ramp.foot, t) - 1.6
	return mix(math.min(height, under), height, smooth(ramp.half, ramp.half + 3, across))
end

-- What is cut into the land once the roads lie on it: beds of water, and the arena's ramp.
Realms.CUT = table.freeze({
	{
		realm = "Cascades",
		shape = function(x, z, height)
			local bank, bed = nearest(RIVER, x, z, 22)
			if bank < 22 then
				height = mix(math.min(height, 11.5), height, smooth(9, 22, bank))
				height = mix(bed, height, smooth(4, 9, bank))
			end
			return pools("Cascades", x, z, height)
		end,
	},
	{
		realm = "Dunes",
		shape = function(x, z, height)
			return pools("Dunes", x, z, height)
		end,
	},
	{
		realm = "Mere",
		shape = function(x, z, height)
			height = pools("Mere", x, z, height)
			for _, isle in Realms.ISLES do
				height = raise(height, isle, x, z, 6)
			end
			return height
		end,
	},
	{ realm = "Colosseum", shape = entry },
} :: { { realm: string, shape: Ground } })

-- The still-water level over a place in a realm, or nil where no water stands.
function Realms.water(realm: string, x: number, z: number): number?
	local list: { Pool }? = POOLS[realm]
	for _, pool in list or {} :: { Pool } do
		local dx, dz = x - pool.x, z - pool.z
		if dx * dx + dz * dz < (pool.radius + 3) ^ 2 then
			return pool.level
		end
	end
	if realm == "Cascades" then
		return if nearest(RIVER, x, z, 12) < 10 then Realms.RIVER_LEVEL else nil
	end
	return if realm == "Fen" and claim(FEN, x, z) >= 1 then Realms.FEN_LEVEL else nil
end

--------------------------------------------------------------------------------
-- How far each reaches, and what it is made of
--------------------------------------------------------------------------------

local function round(corner: Corner): (x: number, z: number) -> boolean
	return function(x, z)
		return (x - corner.x) ^ 2 + (z - corner.z) ^ 2 < (corner.radius + 30) ^ 2
	end
end

local function behind(land: Outland): (x: number, z: number) -> boolean
	return function(x, z)
		return apart(land, x, z) < land.radius + 10
	end
end

-- The first that holds a place has it.
Realms.EXTENT = table.freeze({
	{ realm = "Moor", holds = behind(MOOR) },
	{ realm = "Mere", holds = behind(MERE) },
	{ realm = "Vale", holds = behind(VALE) },
	{ realm = "Flats", holds = behind(FLATS) },
	{
		realm = "Caldera",
		holds = function(x, z)
			return x < -152 and x > -410 and math.abs(z) < 150
		end,
	},
	{
		realm = "Cascades",
		holds = function(x, z)
			return x > 158 and x < 420 and math.abs(z + 5) < 140
		end,
	},
	{
		realm = "Skybreak",
		holds = function(x, z)
			return z < -172 and z > -410 and math.abs(x) < 142
		end,
	},
	{
		realm = "Colosseum",
		holds = function(x, z)
			return (x + 10) ^ 2 + (z - 250) ^ 2 < 112 * 112
				or (z > 300 and z < 396 and math.abs(x + 10) < 60)
		end,
	},
	{ realm = "Frost", holds = round(FROST) },
	{ realm = "Fen", holds = round(FEN) },
	{ realm = "Dunes", holds = round(DUNES) },
	{ realm = "Hollow", holds = round(HOLLOW) },
} :: { { realm: string, holds: (x: number, z: number) -> boolean } })

-- The terrain material's name at a place in a realm, or nil where it is what the valley's own ground would be there.
function Realms.material(
	realm: string,
	x: number,
	z: number,
	height: number,
	slope: number,
	grain: number,
	onPath: number
): string?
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
	elseif realm == "Frost" then
		local lake = Realms.LAKE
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
	return nil
end

-- May nothing be sown at this place, because it belongs to what is built there?
function Realms.isKept(realm: string, x: number, z: number, clearance: number): boolean
	if realm == "Colosseum" then
		local dx, dz = x + 10, z - 250
		return dx * dx + dz * dz < 84 * 84
			or (math.abs(dx) < 44 and z > 170)
			or (x + 106) ^ 2 + (z - 262) ^ 2 < 24 * 24
	elseif realm == "Skybreak" then
		return x * x + (z + 330) ^ 2 < 46 * 46
	elseif realm == "Frost" then
		local lake = Realms.LAKE
		return (x - lake.x) ^ 2 + (z - lake.z) ^ 2 < (lake.radius + 8 + clearance) ^ 2
	elseif realm == "Dunes" then
		local temple = Realms.TEMPLE
		return (x - temple.x) ^ 2 + (z - temple.z) ^ 2 < (temple.radius + 10 + clearance) ^ 2
	elseif realm == "Hollow" then
		return Realms.inCave(x, Realms.CAVE.floor, z)
	end
	return false
end

return table.freeze(Realms)
