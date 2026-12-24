--!strict
--[[
	What grows and lies on the ground round the camera: clover, ferns, moss, small flowers, fallen leaves under the trees
	they fell from, twigs and pebbles along the trails, a last ember on the ash. The baked valley has none of it, so a
	device that cannot afford it downloads and draws nothing; the preset says how many parts there may be and how far they
	reach (QualityPresets `coverParts`, `coverDistance`; Low has none).

	The land is cut into cells. A cell that comes into reach is laid a few pieces a frame and taken up when it is far
	behind; most of the parts are where one can see them well, so a cell gets the rest of its pieces as one walks up to
	it. They come from its own seed, one after the other: the same clover stands in the same place every time. Every piece is
	put where a ray from above meets bare ground: never on paving, in a building, in water or on ice. Nothing is higher
	than a fighter's shin, and nothing collides, casts a shadow or is found by a ray.

	Nature does not sow evenly. A slow noise over the land (`clump`) makes meadows where one kind of flower stands together,
	shaded hollows of fern and mushrooms, and ordinary ground between them. And here and there, one cell in some forty, off
	the paths, somebody has been: a cairn, a cold fire, a broken blade, a bowl with petals in it (FINDS).

	Nothing pops: the outer part of the circle thins out to nothing (Fading.band), a new piece comes up over a moment, and
	one that is taken up where it could be seen goes the same way.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fading = require("./Fading")
local FoliageSway = require("./FoliageSway")
local FxPool = require("./FxPool")
local Quality = require("./Quality")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

type Bend = { part: Part, rest: CFrame, foot: Vector3 }
type Cell = {
	x: number,
	z: number,
	roll: Random,
	parts: { BasePart },
	bends: { Bend }, -- what of it the wind moves
	tried: number,
	wanted: number, -- pieces to be tried, as near as it is now
	waits: boolean, -- in the queue
	leaf: Color3?, -- of the tree that stands over it
	petal: Color3, -- what blooms here
	mood: number, -- the noise at this place (`clump`)
	find: boolean, -- somebody left something here
	solid: number, -- how much of it is to be seen, 0 to 1, by how far away it is
}
-- Puts one piece on the ground: `at` is where, `up` the ground's normal, `ground` its colour.
type Piece = (cell: Cell, at: Vector3, up: Vector3, ground: Color3) -> ()

local GroundCover = {}

GroundCover.HIGHEST = 1.3 -- studs: no piece stands higher
local CELL = 10
local LOOK_EVERY = 0.25
local TRIED = 40 -- pieces a frame, at most
local PARTS_A_TRY = 2.2 -- about: some find no ground, some are three parts or more
local CLOSE, CLOSE_SHARE = 0.34, 0.7 -- of the reach, and of the parts that lie within that
local GIVEN = 30 -- cells that give their parts up at once when there are none left
local SWAY_NEAR = 46
local AWAY = CFrame.new(0, -980, 0)
local COME_SECONDS = 0.6
local TELL = 0.04 -- a smaller change of how solid a cell is nobody sees
local SHADE = 13 -- studs from a trunk that its leaves fall

local folder: Instance? = nil
local origin = Vector3.zero
local params: RaycastParams
local cells: { [string]: Cell } = {}
local queue: { Cell } = {}
local spare: { BasePart } = {}
local every: { [BasePart]: true } = {} -- on the ground, on its way there or back, or spare
local made = 0
local looked = 0
local laidFor = "" -- the preset and relief the cells were laid for
local turn = 0
local clock = 0
local fading = Fading.new(COME_SECONDS)
local starved = false -- every part there may be is on the ground, and a nearer cell waits for some

local CREAM, GOLD, WHITE =
	Color3.fromRGB(246, 232, 200), Color3.fromRGB(240, 196, 92), Color3.fromRGB(248, 248, 244)
local PETALS = { CREAM, GOLD, WHITE, WHITE }
-- The flowers of a land, beside those that grow everywhere.
local BLOOMS: { [string]: { Color3 } } = {
	Moor = { Color3.fromRGB(150, 96, 168), Color3.fromRGB(184, 120, 176) }, -- heather
	Mere = { Color3.fromRGB(108, 140, 214), Color3.fromRGB(226, 232, 250) },
	Cascades = { Color3.fromRGB(236, 164, 186), Color3.fromRGB(250, 214, 224) },
	Vale = { Color3.fromRGB(222, 84, 62), Color3.fromRGB(240, 196, 92) }, -- poppies
	Hollow = { Color3.fromRGB(120, 214, 196), Color3.fromRGB(198, 236, 214) },
	Fen = { Color3.fromRGB(196, 206, 120), Color3.fromRGB(150, 176, 214) },
}
local CAP, CAP_LIGHT = Color3.fromRGB(150, 74, 52), Color3.fromRGB(222, 200, 172)
local GLOW_CAP = Color3.fromRGB(96, 220, 200)
local STEEL, ASHES = Color3.fromRGB(142, 146, 156), Color3.fromRGB(58, 52, 52)
local MOSS, FERN = Color3.fromRGB(88, 108, 56), Color3.fromRGB(74, 104, 58)
local BARK, STONE = Color3.fromRGB(86, 64, 50), Color3.fromRGB(120, 116, 118)
local FROST, EMBER = Color3.fromRGB(226, 236, 246), Color3.fromRGB(255, 118, 46)

function GroundCover.start(effects: Instance, world: Instance)
	folder = effects
	local at = world:GetAttribute("Origin")
	origin = if typeof(at) == "Vector3" then at else Vector3.zero
	params = RaycastParams.new()
	params.IgnoreWater = false -- what lies under water is not covered
	params.RespectCanCollide = true
end

local function put(
	cell: Cell,
	shape: Enum.PartType,
	material: Enum.Material,
	color: Color3,
	size: Vector3,
	frame: CFrame,
	foot: Vector3?
)
	local part = table.remove(spare)
	if part == nil then
		if made >= Quality.preset.coverParts then
			return
		end
		made += 1
		local new = FxPool.plain("Cover")
		every[new] = true
		new.Parent = folder
		part = new
	end
	local piece = part :: Part
	local shade = cell.roll:NextNumber(0.84, 1.14)
	piece.Shape = shape
	piece.Material = material
	piece.Color = Color3.new(
		math.min(1, color.R * shade),
		math.min(1, color.G * shade),
		math.min(1, color.B * shade)
	)
	piece.Size = size
	piece.CFrame = frame
	fading.rise(piece, 1 - cell.solid)
	table.insert(cell.parts, piece)
	if foot then
		table.insert(cell.bends, { part = piece, rest = frame, foot = foot })
	end
end

-- A frame lying on the ground, turned somehow.
local function lying(cell: Cell, at: Vector3, up: Vector3): CFrame
	local side = if math.abs(up.X) > 0.9 then Vector3.zAxis else Vector3.xAxis
	return CFrame.fromMatrix(at, side:Cross(up).Unit, up)
		* CFrame.Angles(0, cell.roll:NextNumber(0, 6.28), 0)
end

local BALL, BLOCK, ROUND, WEDGE =
	Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder, Enum.PartType.Wedge
local LEAFY, SMOOTH = Enum.Material.LeafyGrass, Enum.Material.SmoothPlastic
local SLATE, WOOD, METAL = Enum.Material.Slate, Enum.Material.Wood, Enum.Material.Metal
local FLAT = CFrame.Angles(0, 0, math.pi / 2)

-- A tuft: three blades that lean apart.
local function blades(color: Color3, low: number, high: number): Piece
	return function(cell, at, up, ground)
		local roll = cell.roll
		local face = roll:NextNumber(0, 6.28)
		for i = 0, 2 do
			local tall = roll:NextNumber(low, high) * up.Y ^ 2 -- shorter on a steep bank, where it leans out
			local frame = CFrame.new(at - Vector3.new(0, 0.1, 0))
				* CFrame.Angles(0, face + i * 2.1, 0)
				* CFrame.new(0, 0, -0.12)
				* CFrame.Angles(-roll:NextNumber(0.15, 0.65), 0, 0)
				* CFrame.new(0, tall / 2, 0)
			put(
				cell,
				WEDGE,
				LEAFY,
				ground:Lerp(color, 0.6),
				Vector3.new(0.12, tall, roll:NextNumber(0.35, 0.7)),
				frame,
				at
			)
		end
	end
end

local PIECES: { [string]: Piece } = {
	grass = blades(Color3.fromRGB(128, 146, 72), 0.6, 1.1),
	fern = blades(FERN, 0.8, 1.3),
	dry = blades(Color3.fromRGB(190, 164, 104), 0.4, 0.9),
	rime = blades(FROST, 0.3, 0.7),
	clover = function(cell, at, up, ground)
		for _ = 1, 2 do
			local wide = cell.roll:NextNumber(0.5, 1.1)
			local off = cell.roll:NextNumber(-0.6, 0.6)
			put(
				cell,
				ROUND,
				LEAFY,
				ground:Lerp(FERN, 0.55),
				Vector3.new(0.12, wide, wide),
				lying(cell, at + up * 0.12, up) * CFrame.new(off, 0, 0) * FLAT
			)
		end
	end,
	-- a cushion with a smaller one grown into its edge: wide, flat, and hardly another colour than the ground
	moss = function(cell, at, up, ground)
		local wide = cell.roll:NextNumber(1.2, 3)
		local frame = lying(cell, at, up)
		local tone = cell.roll:NextNumber(0.15, 0.55)
		put(
			cell,
			ROUND,
			LEAFY,
			ground:Lerp(MOSS, tone),
			Vector3.new(0.1, wide, wide),
			frame * CFrame.new(0, cell.roll:NextNumber(0, 0.05), 0) * FLAT
		)
		put(
			cell,
			ROUND,
			LEAFY,
			ground:Lerp(MOSS, tone + 0.15),
			Vector3.new(0.16, wide * 0.55, wide * 0.55),
			frame * CFrame.new(wide * 0.42, cell.roll:NextNumber(0, 0.05), 0) * FLAT
		)
	end,
	-- higher and thinner than the rest: what is left standing between paths
	tall = blades(Color3.fromRGB(158, 156, 86), 0.95, 1.12),
	-- three of a kind on one foot
	bloom = function(cell, at)
		local roll = cell.roll
		for i = 0, 2 do
			local off = CFrame.Angles(0, i * 2.1 + roll:NextNumber(0, 0.8), 0)
			local foot = CFrame.new(at) * off * CFrame.new(0, 0, -roll:NextNumber(0.1, 0.32))
			local tall = roll:NextNumber(0.35, 0.72)
			local head = foot * CFrame.Angles(-0.2, 0, 0) * CFrame.new(0, tall, 0)
			put(
				cell,
				BLOCK,
				LEAFY,
				FERN,
				Vector3.new(0.05, tall, 0.05),
				foot * CFrame.Angles(-0.2, 0, 0) * CFrame.new(0, tall / 2, 0),
				at
			)
			local wide = roll:NextNumber(0.2, 0.34)
			put(cell, BALL, SMOOTH, cell.petal, Vector3.new(wide, wide, wide), head, at)
		end
	end,
	mushroom = function(cell, at, _, ground)
		local roll = cell.roll
		local lit = cell.mood < -0.45 and ground.R + ground.G + ground.B < 0.9
		for i = 1, 2 do
			local tall = roll:NextNumber(0.16, 0.4) / i
			local off = Vector3.new(roll:NextNumber(-0.4, 0.4), 0, roll:NextNumber(-0.4, 0.4))
			local foot = CFrame.new(at + off)
			local stem = foot * CFrame.new(0, tall / 2, 0) * FLAT
			put(cell, ROUND, SMOOTH, CAP_LIGHT, Vector3.new(tall, 0.1, 0.1), stem)
			put(
				cell,
				ROUND,
				if lit then Enum.Material.Neon else SMOOTH,
				if lit then GLOW_CAP else CAP,
				Vector3.new(0.09, tall * 1.5, tall * 1.5),
				foot * CFrame.new(0, tall, 0) * FLAT
			)
		end
	end,
	cone = function(cell, at)
		local wide = cell.roll:NextNumber(0.2, 0.32)
		put(
			cell,
			BALL,
			Enum.Material.Wood,
			BARK,
			Vector3.new(wide, wide, wide),
			CFrame.new(at + Vector3.new(0, wide * 0.4, 0))
		)
	end,
	-- a stone that lies in the ground, and one beside it
	stones = function(cell, at, up, ground)
		for i = 1, 2 do
			local wide = cell.roll:NextNumber(0.5, 1.2) / i
			put(
				cell,
				BLOCK,
				Enum.Material.Slate,
				ground:Lerp(STONE, 0.75),
				Vector3.new(wide, wide * 0.55, wide * 0.8),
				lying(cell, at, up)
					* CFrame.new(wide * (i - 1) * 1.8, 0, 0)
					* CFrame.Angles(cell.roll:NextNumber(-0.3, 0.3), 0, 0.2)
			)
		end
	end,
	flower = function(cell, at)
		local roll = cell.roll
		local tall = roll:NextNumber(0.45, 0.9)
		local lean = CFrame.Angles(roll:NextNumber(-0.25, 0.25), 0, roll:NextNumber(-0.25, 0.25))
		local foot = CFrame.new(at) * lean
		put(
			cell,
			BLOCK,
			LEAFY,
			FERN,
			Vector3.new(0.06, tall, 0.06),
			foot * CFrame.new(0, tall / 2, 0),
			at
		)
		local wide = roll:NextNumber(0.18, 0.3)
		put(
			cell,
			BALL,
			SMOOTH,
			PETALS[roll:NextInteger(1, #PETALS)],
			Vector3.new(wide, wide, wide),
			foot * CFrame.new(0, tall, 0),
			at
		)
	end,
	leaf = function(cell, at, up, ground)
		local color = cell.leaf or ground:Lerp(Color3.fromRGB(176, 104, 50), 0.6)
		for _ = 1, 3 do
			local off = cell.roll:NextNumber(-1.1, 1.1)
			local wide = cell.roll:NextNumber(0.26, 0.5)
			put(
				cell,
				BLOCK,
				LEAFY,
				color,
				Vector3.new(wide, 0.04, wide * 1.4),
				lying(cell, at + up * 0.06, up)
					* CFrame.new(off, 0, 0)
					* CFrame.Angles(cell.roll:NextNumber(-0.3, 0.3), 0, 0)
			)
		end
	end,
	twig = function(cell, at, up)
		local thin = cell.roll:NextNumber(0.07, 0.13)
		put(
			cell,
			BLOCK,
			Enum.Material.Wood,
			BARK,
			Vector3.new(thin, thin, cell.roll:NextNumber(0.7, 1.7)),
			lying(cell, at + up * 0.05, up)
		)
	end,
	pebble = function(cell, at, up, ground)
		local wide = cell.roll:NextNumber(0.18, 0.55)
		put(
			cell,
			BLOCK,
			Enum.Material.Slate,
			ground:Lerp(STONE, 0.6),
			Vector3.new(wide, wide * 0.7, wide * 1.2),
			lying(cell, at, up) * CFrame.Angles(0.4, 0, cell.roll:NextNumber(-0.4, 0.4))
		)
	end,
	ember = function(cell, at, up)
		put(
			cell,
			BLOCK,
			Enum.Material.Neon,
			EMBER,
			Vector3.new(0.1, 0.05, 0.16),
			lying(cell, at + up * 0.03, up)
		)
	end,
}

-- What somebody left behind. Each stands no higher than the rest, and none is there for anything but to be found.
local FINDS: { [string]: Piece } = {
	cairn = function(cell, at)
		local high = 0
		for i, wide in { 0.95, 0.66, 0.42 } do
			local tall = wide * 0.42
			put(
				cell,
				BLOCK,
				Enum.Material.Slate,
				STONE,
				Vector3.new(wide, tall, wide * 0.85),
				CFrame.new(at + Vector3.new(0, high + tall / 2, 0)) * CFrame.Angles(0, i * 1.3, 0)
			)
			high += tall
		end
	end,
	fire = function(cell, at, up)
		local bed = CFrame.new(at + up * 0.04) * FLAT
		put(cell, ROUND, Enum.Material.Sand, ASHES, Vector3.new(0.08, 1.3, 1.3), bed)
		for i = 1, 6 do
			local angle = i / 6 * math.pi * 2
			put(
				cell,
				BLOCK,
				Enum.Material.Slate,
				STONE,
				Vector3.new(0.4, 0.3, 0.32),
				CFrame.new(at + Vector3.new(math.cos(angle) * 0.85, 0.1, math.sin(angle) * 0.85))
					* CFrame.Angles(0.2, angle, 0)
			)
		end
		put(
			cell,
			BLOCK,
			Enum.Material.Wood,
			ASHES,
			Vector3.new(0.14, 0.14, 1),
			CFrame.new(at + up * 0.14) * CFrame.Angles(0.1, 0.8, 0)
		)
	end,
	blade = function(cell, at)
		local foot = CFrame.new(at) * CFrame.Angles(0.28, cell.roll:NextNumber(0, 6.28), 0.12)
		local function up(high: number): CFrame
			return foot * CFrame.new(0, high, 0)
		end
		put(cell, BLOCK, METAL, STEEL, Vector3.new(0.2, 0.8, 0.05), up(0.3))
		put(cell, BLOCK, METAL, BARK, Vector3.new(0.56, 0.08, 0.12), up(0.72))
		put(cell, BLOCK, WOOD, BARK, Vector3.new(0.1, 0.36, 0.1), up(0.92))
	end,
	bowl = function(cell, at)
		local rest = CFrame.new(at + Vector3.new(0, 0.12, 0)) * FLAT
		put(cell, ROUND, SLATE, STONE, Vector3.new(0.24, 0.8, 0.8), rest)
		for i = 1, 3 do
			put(
				cell,
				BLOCK,
				SMOOTH,
				cell.petal,
				Vector3.new(0.16, 0.04, 0.2),
				CFrame.new(at + Vector3.new(math.cos(i * 2.1) * 0.2, 0.26, math.sin(i * 2.1) * 0.2))
					* CFrame.Angles(0.1, i, 0)
			)
		end
	end,
}
local KINDS = { "cairn", "fire", "blade", "bowl" }
local FIND_SHARE, FIND_OFF = 0.026, 7 -- of the cells; studs from any path

local SPREADS: { [string]: boolean } = { bloom = true, mushroom = true, stones = true }
local STEEP = 0.84 -- of the ground's normal, upward

-- What lies on a material, by how often; a name twice is twice as often, `none` leaves the ground bare.
local GREEN =
	{ "grass", "grass", "tall", "clover", "clover", "fern", "moss", "moss", "flower", "stones" }
-- And where the noise runs high or low (`clump`): a meadow, a hollow.
local MEADOW = { "bloom", "bloom", "bloom", "tall", "tall", "grass", "flower", "clover" }
local HOLLOW = { "fern", "fern", "mushroom", "moss", "moss", "leaf", "stones", "cone" }
local HIGH, LOW = 0.24, -0.3
local EARTH = { "moss", "moss", "pebble", "twig", "leaf", "fern", "none" }
local TRAIL = { "pebble", "twig", "leaf", "none", "none", "none", "none", "none", "none" }
local ROCK = { "moss", "moss", "pebble", "none" }
local ON: { [string]: { string } } = {
	LeafyGrass = GREEN,
	Grass = GREEN,
	Mud = EARTH,
	Ground = EARTH,
	Pavement = TRAIL,
	Cobblestone = TRAIL,
	Slate = ROCK,
	Rock = ROCK,
	Limestone = ROCK,
	Snow = { "rime", "rime", "pebble", "none", "none" },
	Sand = { "dry", "pebble", "none", "none", "none" },
	Sandstone = { "pebble", "none", "none", "none" },
	Basalt = { "pebble", "none", "none" },
}
-- Where another land means another plant.
local HOT = { "pebble", "pebble", "ember", "none", "none" }
local MOORLAND = { "dry", "dry", "grass", "moss", "flower", "pebble" }
local WOODLAND = { "fern", "fern", "moss", "clover", "leaf", "twig", "grass" }
local OF: { [string]: { [string]: { string } } } = {
	Caldera = { Basalt = HOT, Slate = HOT, Cobblestone = HOT },
	Flats = { Basalt = HOT, Slate = HOT, Cobblestone = HOT },
	Moor = { Grass = MOORLAND, LeafyGrass = MOORLAND },
	Hollow = { LeafyGrass = WOODLAND, Mud = WOODLAND },
	Dunes = { LeafyGrass = { "dry" } },
}
local FALLEN = { "leaf", "leaf", "leaf", "twig", "none" }

-- The slow noise that makes meadows and hollows, about -1 to 1. Two waves that do not repeat together.
function GroundCover.clump(x: number, z: number): number
	return math.clamp(
		math.noise(x / 37.3, 11.5, z / 37.3) * 1.5 + math.noise(x / 13.7, 4.25, z / 13.7) * 0.5,
		-1,
		1
	)
end

-- What stands at a roll of 0 up to 1 on a material of a realm, or nil for bare ground. `mood`: the noise there.
function GroundCover.pick(realm: string, material: string, roll: number, mood: number?): string?
	local own = OF[realm] and OF[realm][material]
	local list = own or ON[material]
	if list == GREEN or realm == "Moor" and own then
		list = if (mood or 0) > HIGH then MEADOW elseif (mood or 0) < LOW then HOLLOW else list
	elseif realm == "Hollow" and own and (mood or 0) < 0 then
		list = HOLLOW
	end
	local name = list and list[math.floor(math.clamp(roll, 0, 0.9999) * #list) + 1]
	return if name ~= "none" then name else nil
end

local function keep(part: BasePart)
	part.CFrame = AWAY
	table.insert(spare, part)
end

local function release(cell: Cell)
	for _, part in cell.parts do
		if cell.solid > TELL then
			fading.sink(part, keep)
		else
			fading.drop(part)
			keep(part)
		end
	end
	table.clear(cell.parts)
	table.clear(cell.bends)
	cell.wanted = 0 -- if it still waits in the queue
end

local function seeded(x: number, z: number): Random
	return Random.new((x * 7919 + z * 104729) % 1000003 + 1)
end

local function releaseAll()
	for _, cell in cells do
		release(cell)
	end
	table.clear(cells)
	table.clear(queue)
end

-- How much of a cell is to be seen from here now.
local function thin(cell: Cell, solid: number)
	local whole = solid == 0 or solid == 1
	if math.abs(solid - cell.solid) > (if whole then 0 else TELL) then
		cell.solid = solid
		for _, part in cell.parts do
			fading.aim(part, 1 - solid)
		end
	end
end

-- How many pieces are tried in a cell `far` from the camera, so that the whole circle uses what the preset allows.
function GroundCover.quota(parts: number, distance: number, far: number): number
	local function each(share: number, reach: number): number
		return parts * share / PARTS_A_TRY / (math.pi * (reach / CELL) ^ 2)
	end
	local close = distance * CLOSE
	return math.ceil(
		each(1 - CLOSE_SHARE, distance) + (if far < close then each(CLOSE_SHARE, close) else 0)
	)
end

-- Has somebody been in this cell? Off the paths, on ground that hardly slopes, and always in the same places.
function GroundCover.hasFind(x: number, z: number): boolean
	if seeded(x + 517, z - 211):NextNumber() >= FIND_SHARE then
		return false
	end
	local wx, wz = (x + 0.5) * CELL, (z + 0.5) * CELL
	return WorldShape.isOpenGround(wx, wz, FIND_OFF) and WorldShape.slope(wx, wz) < 0.25
end

local function look(eye: Vector3)
	local preset = Quality.preset
	local reach = if Quality.relief > 1 or not folder then 0 else preset.coverDistance
	local key = preset.name .. (if reach > 0 then "" else " bare")
	if key ~= laidFor then
		laidFor = key
		releaseAll()
	end

	local own = eye - origin
	local above = own.Y - WorldShape.height(own.X, own.Z)
	if reach <= 0 or math.abs(above) > reach then
		if next(cells) then
			releaseAll()
		end
		return
	end
	local function far(x: number, z: number): number
		return math.sqrt(((x + 0.5) * CELL - own.X) ^ 2 + ((z + 0.5) * CELL - own.Z) ^ 2)
	end
	if starved and fading.leaving() == 0 then
		-- the furthest give way: bare ground out there is not missed, at one's feet it is
		starved = false
		local laid: { Cell } = {}
		for _, cell in cells do
			if #cell.parts > 0 and far(cell.x, cell.z) > reach * CLOSE then
				table.insert(laid, cell)
			end
		end
		table.sort(laid, function(a, b)
			return far(a.x, a.z) > far(b.x, b.z)
		end)
		for i = 1, math.min(#laid, GIVEN) do
			release(laid[i])
		end
	end
	local fresh = false
	local function ask(cell: Cell, wanted: number)
		cell.wanted = wanted
		if not cell.waits and cell.tried < wanted then
			cell.waits = true
			table.insert(queue, cell)
			fresh = true
		end
	end
	for name, cell in cells do
		local gone = far(cell.x, cell.z)
		thin(cell, Fading.band(gone, reach))
		if gone > reach + CELL then
			release(cell)
			cells[name] = nil
			continue
		end
		local wanted = GroundCover.quota(preset.coverParts, reach, gone)
		-- one that was close and is well behind gives its parts back, and is laid again as thin as the rest there
		if cell.tried > wanted and gone > reach * CLOSE + 2 * CELL then
			release(cell)
			cell.roll, cell.tried = seeded(cell.x, cell.z), 0
		end
		ask(cell, math.max(wanted, cell.tried))
	end
	local cx, cz, n = math.floor(own.X / CELL), math.floor(own.Z / CELL), math.ceil(reach / CELL)
	local crowns: { FoliageSway.Crown }? = nil
	for x = cx - n, cx + n do
		for z = cz - n, cz + n do
			local name = x .. "," .. z
			if cells[name] == nil and far(x, z) < reach then
				local roll = seeded(x, z)
				local wx, wz = (x + 0.5) * CELL, (z + 0.5) * CELL
				local blooms = BLOOMS[WorldShape.realm(wx, wz)] or PETALS
				local cell: Cell = {
					x = x,
					z = z,
					roll = roll,
					mood = GroundCover.clump(wx, wz),
					-- one colour to a patch, and the next patch another
					petal = blooms[math.floor((GroundCover.clump(wz, wx) + 1) * 7) % #blooms + 1],
					find = GroundCover.hasFind(x, z),
					parts = {},
					bends = {},
					tried = 0,
					wanted = 0,
					waits = false,
					leaf = nil,
					solid = Fading.band(far(x, z), reach),
				}
				local middle = origin + Vector3.new((x + 0.5) * CELL, 0, (z + 0.5) * CELL)
				crowns = crowns or FoliageSway.crowns(eye, reach + 40)
				for _, crown in crowns :: { FoliageSway.Crown } do
					local gap = (crown.pivot - middle) * Vector3.new(1, 0, 1)
					if gap.Magnitude < SHADE then
						cell.leaf = crown.model:GetAttribute("Leaf") :: Color3?
						break
					end
				end
				cells[name] = cell
				ask(cell, GroundCover.quota(preset.coverParts, reach, far(x, z)))
			end
		end
	end
	if fresh then
		table.sort(queue, function(a, b)
			return far(a.x, a.z) > far(b.x, b.z) -- the nearest is taken first, from the end
		end)
	end
end

local function try(cell: Cell)
	cell.tried += 1
	local roll = cell.roll
	local x = (cell.x + roll:NextNumber()) * CELL
	local z = (cell.z + roll:NextNumber()) * CELL
	local choice = roll:NextNumber()
	local from = origin + Vector3.new(x, WorldShape.height(x, z) + 5, z)
	local hit = workspace:Raycast(from, Vector3.new(0, -9, 0), params)
	if not hit or not hit.Instance:IsA("Terrain") or hit.Normal.Y < 0.6 then
		return
	end
	local material = hit.Material.Name
	if cell.find and cell.tried == 1 and ON[material] and ON[material] ~= TRAIL then
		-- the first thing in the cell, and on ground that something could grow on
		local kind = KINDS[(cell.x * 3 + cell.z * 5) % #KINDS + 1]
		FINDS[kind](cell, hit.Position, hit.Normal, STONE)
		return
	end
	local name = GroundCover.pick(WorldShape.realm(x, z), material, choice, cell.mood)
	if cell.leaf and name and material ~= "Snow" and roll:NextNumber() < 0.6 then
		name = FALLEN[math.floor(choice * #FALLEN) + 1]
	end
	if name and SPREADS[name] and hit.Normal.Y < STEEP then
		name = "grass" -- what stands on several feet has no room on a bank
	end
	local piece = if name then PIECES[name] else nil
	if piece then
		piece(cell, hit.Position, hit.Normal, workspace.Terrain:GetMaterialColor(hit.Material))
	end
end

-- The wind in the blades and flowers near by, a third of the cells at a time.
local function sway(eye: Vector3)
	turn = (turn + 1) % 3
	local wind = workspace.GlobalWind
	local force = math.clamp(wind.Magnitude / 10, 0.3, 2)
	local way = if wind.Magnitude > 0.5 then wind.Unit else Vector3.xAxis
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	for _, cell in cells do
		local middle = origin + Vector3.new((cell.x + 0.5) * CELL, 0, (cell.z + 0.5) * CELL)
		local gap = (middle - eye) * Vector3.new(1, 0, 1)
		if (cell.x + cell.z) % 3 ~= turn or gap.Magnitude > SWAY_NEAR then
			continue
		end
		local crest = math.sin(clock * 1.7 - (middle.X * way.X + middle.Z * way.Z) * 0.06)
		for i, bend in cell.bends do
			local lean = (0.09 + 0.09 * crest + 0.05 * math.sin(clock * 3.1 + i)) * force
			table.insert(parts, bend.part)
			table.insert(
				frames,
				CFrame.new(bend.foot)
					* CFrame.Angles(way.Z * lean, 0, -way.X * lean)
					* CFrame.new(-bend.foot)
					* bend.rest
			)
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function GroundCover.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera or folder == nil then
		return
	end
	clock += dt
	looked += dt
	local eye = camera.CFrame.Position
	if looked >= LOOK_EVERY then
		looked = 0
		look(eye)
	end
	fading.step(dt)
	-- a preset with fewer: what comes back goes, before anything is laid with it again
	while made > Quality.preset.coverParts and #spare > 0 do
		local part = table.remove(spare) :: BasePart
		every[part] = nil
		part:Destroy()
		made -= 1
	end
	local left = TRIED
	while left > 0 and #queue > 0 do
		if #spare == 0 and made >= Quality.preset.coverParts then
			starved = true
			break
		end
		local cell = queue[#queue]
		if cell.tried >= cell.wanted then
			cell.waits = false
			table.remove(queue)
			continue
		end
		try(cell)
		left -= 1
	end
	sway(eye)
end

-- Pieces that are coming or going at this moment.
function GroundCover.changing(): number
	return fading.count()
end

-- How many cells are laid or being laid, and how many parts were made for them.
function GroundCover.count(): (number, number)
	local n = 0
	for _ in cells do
		n += 1
	end
	return n, made
end

function GroundCover.clearAll()
	fading.clear()
	for part in every do
		part:Destroy()
	end
	table.clear(every)
	table.clear(cells)
	table.clear(queue)
	table.clear(spare)
	made, laidFor, starved = 0, "", false
	folder = nil
end

return GroundCover
