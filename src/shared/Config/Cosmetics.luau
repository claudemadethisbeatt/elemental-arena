--!strict
--[[
	Everything a fighter can wear, as data. A LOOK is one armour set of a class in one finish; the catalogue is built here
	from seven sets and four finishes per class, 112 in all, so no look is a model somebody has to keep in step with the
	others: every set is a short list of blocks fixed to limbs, and every finish says what they are made of.

	Beside looks there are drop colours, falls, knockout bursts and titles. Shared/Cosmetics says who may wear what. None of
	it is known to the server's combat code, no block collides or can be hit, and no entry carries a combat number
	(tests/Wardrobe.spec).
]]

export type Shape = "Block" | "Wedge" | "Ball" | "Cylinder"
-- What a block is made of: the finish decides each.
export type Role = "plate" | "trim" | "cloth" | "glow"
export type Block = {
	limb: string, -- a part of the R15 body
	shape: Shape,
	size: { number },
	at: { number }, -- x, y, z from the limb's middle, then degrees about each axis
	role: Role,
	spin: number?, -- turns a minute about its own middle: halos and sigils
}
-- `pieces`: the names of what it is made of, for whatever has to make room under it (Config/Personas).
export type Set = { id: string, name: string, pieces: { string }, blocks: { Block } }
export type Finish = {
	id: string,
	name: string,
	plate: string, -- Enum.Material names
	trim: string,
	-- how the class's own colours are bent: 0 keeps them, up to 1 goes all the way to `toward`
	toward: string,
	bend: number,
	dark: number, -- how dark the plates are, 0 to 1
}
export type Look = {
	id: string,
	classId: string,
	name: string,
	level: number,
	set: Set,
	finish: Finish,
	tier: string,
}
export type Item = {
	id: string,
	name: string,
	level: number,
	hint: string?,
	hex: string?,
	clip: string?,
	place: boolean?, -- found somewhere in the valley (Config/Discoveries), not won
}

local Cosmetics = {}

--------------------------------------------------------------------------------
-- Pieces. Rows of { limb, shape, size, place, role, spin }; a limb without a side is worn on both.
--------------------------------------------------------------------------------

local SIDED = { "Shoulder", "Forearm", "Fist", "Thigh", "Shin", "Boot" }
local LIMBS: { [string]: string } = {
	Shoulder = "UpperArm",
	Forearm = "LowerArm",
	Fist = "Hand",
	Thigh = "UpperLeg",
	Shin = "LowerLeg",
	Boot = "Foot",
	Chest = "UpperTorso",
	Hips = "LowerTorso",
	Head = "Head",
}

type Row = { any }

local PIECES: { [string]: { Row } } = {
	-- shoulders
	roundPauldron = {
		{ "Shoulder", "Ball", { 1.7, 1.2, 1.6 }, { 0.14, 0.3, 0 }, "plate" },
		{ "Shoulder", "Block", { 1.24, 0.14, 1.18 }, { 0.08, -0.12, 0 }, "trim" },
	},
	spikedPauldron = {
		{ "Shoulder", "Block", { 1.3, 0.5, 1.24 }, { 0.12, 0.5, 0, 0, 0, -14 }, "plate" },
		{ "Shoulder", "Wedge", { 0.4, 0.8, 0.5 }, { 0.42, 1, 0, 0, 90, 0 }, "trim" },
	},
	finPauldron = {
		{ "Shoulder", "Block", { 1.24, 0.34, 1.16 }, { 0.1, 0.52, 0, 0, 0, -20 }, "plate" },
		{ "Shoulder", "Wedge", { 0.16, 1.3, 0.9 }, { 0.6, 0.9, 0.1, 0, 0, -24 }, "glow" },
	},
	crystalPauldron = {
		{ "Shoulder", "Block", { 0.7, 0.9, 0.7 }, { 0.2, 0.62, 0, 20, 45, -18 }, "plate" },
		{ "Shoulder", "Block", { 0.4, 1.1, 0.4 }, { 0.46, 0.8, 0.24, -12, 45, -34 }, "glow" },
	},
	slabPauldron = {
		{ "Shoulder", "Block", { 1.6, 0.3, 1.5 }, { 0.26, 0.6, 0, 0, 0, -10 }, "plate" },
		{ "Shoulder", "Block", { 1.5, 0.26, 1.4 }, { 0.32, 0.32, 0, 0, 0, -18 }, "plate" },
		{ "Shoulder", "Block", { 1.64, 0.08, 1.54 }, { 0.26, 0.78, 0, 0, 0, -10 }, "trim" },
	},
	-- hands and forearms
	wrap = {
		{ "Forearm", "Block", { 1.08, 0.2, 1.08 }, { 0, 0.2, 0 }, "cloth" },
		{ "Forearm", "Block", { 1.08, 0.2, 1.08 }, { 0, -0.16, 0, 0, 0, 5 }, "cloth" },
	},
	gauntlet = {
		{ "Forearm", "Block", { 1.18, 0.9, 1.18 }, { 0, -0.02, 0 }, "plate" },
		{ "Forearm", "Block", { 1.26, 0.12, 1.26 }, { 0, 0.42, 0 }, "trim" },
		{ "Fist", "Block", { 1.12, 0.34, 1.14 }, { 0, 0, 0 }, "plate" },
	},
	bladeBracer = {
		{ "Forearm", "Block", { 1.12, 0.7, 1.12 }, { 0, 0, 0 }, "plate" },
		{ "Forearm", "Wedge", { 0.14, 0.7, 1 }, { 0.66, 0.1, 0, 0, 180, 0 }, "glow" },
	},
	coilBracer = {
		{ "Forearm", "Block", { 1.16, 0.12, 1.16 }, { 0, 0.34, 0 }, "glow" },
		{ "Forearm", "Block", { 1.16, 0.12, 1.16 }, { 0, 0.06, 0 }, "trim" },
		{ "Forearm", "Block", { 1.16, 0.12, 1.16 }, { 0, -0.22, 0 }, "glow" },
	},
	-- body
	sash = {
		{ "Hips", "Block", { 2.1, 0.44, 1.12 }, { 0, 0.05, 0 }, "cloth" },
		{ "Hips", "Block", { 0.5, 1.5, 0.12 }, { -0.7, -0.8, -0.56, 6, 0, 0 }, "cloth" },
	},
	belt = {
		{ "Hips", "Block", { 2.12, 0.36, 1.14 }, { 0, 0.06, 0 }, "plate" },
		{ "Hips", "Block", { 0.5, 0.42, 0.1 }, { 0, 0.06, -0.6 }, "trim" },
	},
	core = {
		{ "Chest", "Block", { 1.7, 1.1, 0.24 }, { 0, 0.14, -0.54 }, "plate" },
		{ "Chest", "Ball", { 0.5, 0.5, 0.3 }, { 0, 0.2, -0.66 }, "glow" },
	},
	cuirass = {
		{ "Chest", "Block", { 2.12, 1.2, 1.18 }, { 0, 0.16, 0 }, "plate" },
		{ "Chest", "Block", { 2.18, 0.14, 1.24 }, { 0, -0.36, 0 }, "trim" },
		{ "Chest", "Block", { 0.18, 1, 0.1 }, { 0, 0.2, -0.62 }, "glow" },
	},
	harness = {
		{ "Chest", "Block", { 0.3, 2, 1.1 }, { 0, 0.05, 0, 0, 0, 38 }, "trim" },
		{ "Chest", "Block", { 0.3, 2, 1.1 }, { 0, 0.05, 0, 0, 0, -38 }, "trim" },
	},
	mantle = {
		{ "Chest", "Block", { 2.5, 0.34, 1.5 }, { 0, 0.82, 0.05 }, "cloth" },
		{ "Chest", "Block", { 2.56, 0.1, 1.56 }, { 0, 0.62, 0.05 }, "trim" },
	},
	cloak = {
		{ "Chest", "Block", { 2.2, 0.3, 0.5 }, { 0, 0.8, 0.5 }, "trim" },
		{ "Chest", "Block", { 2.1, 1.5, 0.12 }, { 0, 0.02, 0.66, -5, 0, 0 }, "cloth" },
		{ "Hips", "Block", { 2.3, 1.7, 0.12 }, { 0, -0.6, 0.86, -9, 0, 0 }, "cloth" },
	},
	halfCloak = {
		{ "Chest", "Block", { 1.1, 0.26, 1.3 }, { -0.7, 0.82, 0.06 }, "trim" },
		{ "Chest", "Block", { 1.1, 2.4, 0.12 }, { -0.66, -0.4, 0.7, -7, 0, 0 }, "cloth" },
	},
	-- legs
	greaves = {
		{ "Shin", "Block", { 1.14, 0.86, 1.14 }, { 0, -0.04, 0 }, "plate" },
		{ "Shin", "Block", { 0.5, 0.4, 0.16 }, { 0, 0.44, -0.58 }, "trim" },
	},
	boots = {
		{ "Boot", "Block", { 1.1, 0.4, 1.2 }, { 0, 0.02, -0.04 }, "plate" },
		{ "Shin", "Block", { 1.12, 0.3, 1.12 }, { 0, -0.42, 0 }, "trim" },
	},
	tassets = {
		{ "Thigh", "Block", { 1.12, 0.7, 1.12 }, { 0.05, 0.3, 0, 0, 0, 5 }, "plate" },
	},
	-- head
	band = {
		{ "Head", "Block", { 1.28, 0.22, 1.28 }, { 0, 0.26, 0 }, "cloth" },
		{ "Head", "Block", { 0.2, 0.7, 0.08 }, { 0.2, 0, 0.7, 14, 0, 10 }, "cloth" },
	},
	horns = {
		{ "Head", "Wedge", { 0.2, 0.7, 0.34 }, { 0.42, 0.72, 0, -16, 90, 0 }, "plate" },
		{ "Head", "Wedge", { 0.2, 0.7, 0.34 }, { -0.42, 0.72, 0, -16, -90, 0 }, "plate" },
	},
	visor = {
		{ "Head", "Block", { 1.26, 0.26, 0.3 }, { 0, 0.12, -0.52 }, "plate" },
		{ "Head", "Block", { 1.1, 0.07, 0.06 }, { 0, 0.12, -0.69 }, "glow" },
	},
	crown = {
		{ "Head", "Cylinder", { 0.2, 1.4, 1.4 }, { 0, 0.5, 0, 0, 0, 90 }, "trim" },
		{ "Head", "Wedge", { 0.14, 0.44, 0.24 }, { 0, 0.78, -0.62 }, "glow" },
	},
	-- accents, each class's own
	embers = {
		{ "Shoulder", "Ball", { 0.24, 0.24, 0.24 }, { 0.7, 1.2, 0.2 }, "glow" },
		{ "Shoulder", "Ball", { 0.16, 0.16, 0.16 }, { 0.3, 1.5, -0.2 }, "glow" },
	},
	arcs = {
		{ "Chest", "Block", { 0.1, 1.5, 0.1 }, { 0.8, 1, 0.8, 0, 0, 28 }, "glow", 9 },
		{ "Chest", "Block", { 0.1, 1.5, 0.1 }, { -0.8, 1, 0.8, 0, 0, -28 }, "glow", -9 },
	},
	shards = {
		{ "Chest", "Block", { 0.3, 0.9, 0.3 }, { 1, 0.9, 0.9, 10, 45, 24 }, "glow", 4 },
		{ "Chest", "Block", { 0.3, 0.9, 0.3 }, { -1, 0.9, 0.9, 10, 45, -24 }, "glow", -4 },
		{ "Chest", "Block", { 0.24, 0.7, 0.24 }, { 0, 1.5, 1, 0, 45, 0 }, "glow", 4 },
	},
	sunCrest = {
		{ "Head", "Cylinder", { 0.08, 2.1, 2.1 }, { 0, 0.5, 0.8, 0, 90, 0 }, "glow", 3 },
		{ "Head", "Cylinder", { 0.1, 1.6, 1.6 }, { 0, 0.5, 0.82, 0, 90, 0 }, "trim" },
	},
	sigil = {
		{ "Chest", "Block", { 1.1, 1.1, 0.06 }, { 0, 0.5, 1.3, 0, 0, 45 }, "glow", 5 },
		{ "Chest", "Block", { 0.7, 0.7, 0.08 }, { 0, 0.5, 1.32 }, "trim", -5 },
	},
}

local function blocksOf(names: { string }): { Block }
	local out: { Block } = {}
	for _, name in names do
		for _, row in PIECES[name] do
			local limb = row[1] :: string
			local function add(part: string, side: number)
				local p = row[4]
				table.insert(
					out,
					table.freeze({
						limb = part,
						shape = row[2],
						size = table.freeze(table.clone(row[3])),
						-- a left limb wears the mirror image
						at = table.freeze({
							p[1] * side,
							p[2],
							p[3],
							p[4] or 0,
							(p[5] or 0) * side,
							(p[6] or 0) * side,
						}),
						role = row[5],
						spin = row[6],
					})
				)
			end
			if table.find(SIDED, limb) then
				add("Right" .. LIMBS[limb], 1)
				add("Left" .. LIMBS[limb], -1)
			else
				add(LIMBS[limb], 1)
			end
		end
	end
	return table.freeze(out) :: any
end

--------------------------------------------------------------------------------
-- The catalogue
--------------------------------------------------------------------------------

type SetRow = { name: string, pieces: { string } }

local SETS: { [string]: { SetRow } } = {
	InfernoBrawler = {
		{ name = "Ring Wraps", pieces = { "wrap", "sash", "band" } },
		{ name = "Pit Fighter", pieces = { "wrap", "harness", "belt", "boots" } },
		{ name = "Kiln Guard", pieces = { "gauntlet", "core", "sash", "greaves" } },
		{ name = "Cinder Mantle", pieces = { "gauntlet", "mantle", "belt", "greaves", "embers" } },
		{
			name = "Forge Lord",
			pieces = { "spikedPauldron", "gauntlet", "cuirass", "belt", "boots", "embers" },
		},
		{
			name = "Horned Pyre",
			pieces = {
				"spikedPauldron",
				"gauntlet",
				"core",
				"halfCloak",
				"greaves",
				"horns",
				"embers",
			},
		},
		{
			name = "Caldera Sovereign",
			pieces = {
				"slabPauldron",
				"gauntlet",
				"cuirass",
				"cloak",
				"greaves",
				"horns",
				"sigil",
				"embers",
			},
		},
	},
	VoltHerald = {
		{ name = "Courier", pieces = { "coilBracer", "harness", "band" } },
		{ name = "Stormrunner", pieces = { "coilBracer", "sash", "boots", "visor" } },
		{ name = "Conductor", pieces = { "bladeBracer", "core", "belt", "greaves" } },
		{ name = "Livewire", pieces = { "finPauldron", "coilBracer", "harness", "boots", "arcs" } },
		{
			name = "Thunderhead",
			pieces = { "finPauldron", "bladeBracer", "core", "halfCloak", "greaves", "arcs" },
		},
		{
			name = "Tempest Crown",
			pieces = { "finPauldron", "bladeBracer", "cuirass", "belt", "greaves", "visor", "arcs" },
		},
		{
			name = "Voice of the Storm",
			pieces = {
				"finPauldron",
				"bladeBracer",
				"cuirass",
				"cloak",
				"greaves",
				"crown",
				"arcs",
				"sigil",
			},
		},
	},
	RimeWarden = {
		{ name = "Snowbound", pieces = { "wrap", "mantle", "sash" } },
		{ name = "Lake Watch", pieces = { "bladeBracer", "sash", "boots", "band" } },
		{ name = "Hoarfrost", pieces = { "gauntlet", "core", "belt", "greaves" } },
		{
			name = "Icebound",
			pieces = { "crystalPauldron", "gauntlet", "harness", "greaves", "shards" },
		},
		{
			name = "Glacier Guard",
			pieces = { "crystalPauldron", "gauntlet", "cuirass", "tassets", "boots", "shards" },
		},
		{
			name = "Winter Regent",
			pieces = {
				"crystalPauldron",
				"bladeBracer",
				"core",
				"cloak",
				"greaves",
				"crown",
				"shards",
			},
		},
		{
			name = "The Long Cold",
			pieces = {
				"crystalPauldron",
				"gauntlet",
				"cuirass",
				"cloak",
				"greaves",
				"horns",
				"shards",
				"sigil",
			},
		},
	},
	DawnTemplar = {
		{ name = "Novice", pieces = { "wrap", "sash", "mantle" } },
		{ name = "Pilgrim Guard", pieces = { "gauntlet", "sash", "boots", "band" } },
		{ name = "Vigil Plate", pieces = { "roundPauldron", "gauntlet", "core", "belt" } },
		{
			name = "Sunward",
			pieces = { "roundPauldron", "gauntlet", "cuirass", "tassets", "boots" },
		},
		{
			name = "Noon Bastion",
			pieces = { "slabPauldron", "gauntlet", "cuirass", "tassets", "greaves", "sunCrest" },
		},
		{
			name = "Golden Hour",
			pieces = {
				"slabPauldron",
				"gauntlet",
				"cuirass",
				"halfCloak",
				"greaves",
				"visor",
				"sunCrest",
			},
		},
		{
			name = "Crown of Morning",
			pieces = {
				"slabPauldron",
				"gauntlet",
				"cuirass",
				"cloak",
				"greaves",
				"crown",
				"sunCrest",
				"sigil",
			},
		},
	},
}

-- Four finishes for each class, from six materials, in the order they are earned.
local FINISHES: { [string]: Finish } = {
	Obsidian = {
		id = "Obsidian",
		name = "Obsidian",
		plate = "Glass",
		trim = "Metal",
		toward = "0C0A0E",
		bend = 0.55,
		dark = 0.85,
	},
	Brass = {
		id = "Brass",
		name = "Brushed Brass",
		plate = "Metal",
		trim = "DiamondPlate",
		toward = "C9973F",
		bend = 0.6,
		dark = 0.25,
	},
	Crystal = {
		id = "Crystal",
		name = "Frosted Crystal",
		plate = "Glacier",
		trim = "Glass",
		toward = "E8F6FF",
		bend = 0.55,
		dark = 0.1,
	},
	Ash = {
		id = "Ash",
		name = "Charred Ash",
		plate = "Slate",
		trim = "Basalt",
		toward = "4A4340",
		bend = 0.5,
		dark = 0.6,
	},
	Ceramic = {
		id = "Ceramic",
		name = "Gilded Ceramic",
		plate = "SmoothPlastic",
		trim = "Metal",
		toward = "F6EFE2",
		bend = 0.7,
		dark = 0,
	},
	Veined = {
		id = "Veined",
		name = "Veined Slate",
		plate = "Slate",
		trim = "Neon",
		toward = "23212B",
		bend = 0.45,
		dark = 0.7,
	},
}
for _, finish in FINISHES do
	table.freeze(finish)
end
local WEARS: { [string]: { string } } = {
	InfernoBrawler = { "Ash", "Brass", "Obsidian", "Veined" },
	VoltHerald = { "Ceramic", "Obsidian", "Brass", "Veined" },
	RimeWarden = { "Crystal", "Ash", "Ceramic", "Obsidian" },
	DawnTemplar = { "Brass", "Ceramic", "Ash", "Veined" },
}

-- The level each look opens at: a row per set, a column per finish. The first three cost nothing.
local LEVELS = {
	{ 1, 1, 10, 50 },
	{ 1, 15, 30, 100 },
	{ 20, 35, 50, 120 },
	{ 40, 60, 80, 150 },
	{ 75, 100, 125, 200 },
	{ 150, 175, 210, 250 },
	{ 275, 325, 400, 500 },
}

local TIERS: { { any } } = {
	{ 500, "Sovereign" },
	{ 250, "Mythic" },
	{ 100, "Champion" },
	{ 50, "Veteran" },
	{ 2, "Fighter" },
	{ 1, "Starter" },
}

function Cosmetics.tierOf(level: number): string
	for _, row in TIERS do
		if level >= (row[1] :: number) then
			return row[2] :: string
		end
	end
	return "Starter"
end

local looks: { Look } = {}
local byId: { [string]: Look } = {}
for _, classId in { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" } do
	for i, row in SETS[classId] do
		local set: Set = table.freeze({
			id = classId .. i,
			name = row.name,
			pieces = table.freeze(row.pieces) :: any,
			blocks = blocksOf(row.pieces),
		})
		for j, finish in WEARS[classId] do
			local level = LEVELS[i][j]
			local look: Look = table.freeze({
				id = classId .. "." .. i .. "." .. finish,
				classId = classId,
				name = row.name .. ", " .. FINISHES[finish].name,
				level = level,
				set = set,
				finish = FINISHES[finish],
				tier = Cosmetics.tierOf(level),
			})
			table.insert(looks, look)
			byId[look.id] = look
		end
	end
end
Cosmetics.LOOKS = table.freeze(looks) :: { Look }
Cosmetics.BY_ID = table.freeze(byId) :: { [string]: Look }

local function items(list: { Item }): { Item }
	for _, item in list do
		table.freeze(item)
	end
	return table.freeze(list) :: any
end

-- The colour of the dive and its slam.
Cosmetics.AURAS = items({
	{ id = "Class", name = "Class colours", level = 1 },
	{ id = "Ivory", name = "Ivory", level = 25, hex = "FFF4DC" },
	{ id = "Verdant", name = "Verdant", level = 50, hex = "6BE58A" },
	{ id = "Rose", name = "Rose", level = 100, hex = "FF7FA6" },
	{ id = "Abyss", name = "Abyss", level = 250, hex = "4B6BFF" },
	{ id = "Eclipse", name = "Eclipse", level = 500, hex = "B06BFF" },
	-- no level opens it (Config/Discoveries)
	{
		id = "Wanderlight",
		name = "Wanderlight",
		level = 0,
		hint = "Find four of the valley's quiet places",
		hex = "9FE8D2",
	},
})
-- How the fall itself looks (Animation/ClassClips).
Cosmetics.FALLS = items({
	{ id = "Standard", name = "Standard drop", level = 1, clip = "SkyDive" },
	{ id = "Freefall", name = "Freefall dive", level = 25, clip = "FallFreefall" },
	{ id = "Meteor", name = "Meteor spin", level = 100, clip = "FallMeteor" },
	{ id = "Sovereign", name = "Sovereign glide", level = 250, clip = "FallSovereign" },
})
-- What an opponent goes down in.
Cosmetics.BURSTS = items({
	{ id = "Plain", name = "Plain", level = 1 },
	{ id = "Embers", name = "Shattering embers", level = 50 },
	{ id = "Lightning", name = "Lightning pillar", level = 100 },
	{ id = "Fracture", name = "Frost fracture", level = 250 },
	{ id = "Sunfall", name = "Sunfall", level = 500 },
})
-- `level` 0 is earned by doing something, said in `hint`; the server grants it (Server/TitleService).
Cosmetics.TITLES = items({
	{ id = "None", name = "", level = 1 },
	{ id = "Contender", name = "Contender", level = 10 },
	{ id = "Veteran", name = "Veteran", level = 50 },
	{ id = "Champion", name = "Champion", level = 100 },
	{ id = "Mythic", name = "Mythic", level = 250 },
	{ id = "Sovereign", name = "Sovereign", level = 500 },
	{ id = "ParryWall", name = "Parry Wall", level = 0, hint = "Parry five blows in a row" },
	{
		id = "SkyWalker",
		name = "Sky Walker",
		level = 0,
		hint = "Stand on the North spire of Skybreak",
	},
	{ id = "RingOut", name = "Ring Out", level = 0, hint = "Win a round by the edge" },
	{
		id = "IronWill",
		name = "Iron Will",
		level = 0,
		hint = "Win a round with less than 15 health",
	},
	{ id = "Untouched", name = "Untouched", level = 0, hint = "Win a round without losing health" },
	{
		id = "RunItBack",
		name = "Run It Back",
		level = 0,
		hint = "Win a rematch you asked for after a loss",
	},
	-- found, not won (Config/Discoveries)
	{
		id = "GoodManners",
		name = "Good Manners",
		level = 0,
		hint = "Somebody made of straw has never been bowed to",
		place = true,
	},
	{
		id = "StoneListener",
		name = "Stone Listener",
		level = 0,
		hint = "On the moor they stand in a ring. Be still among them",
		place = true,
	},
	{
		id = "LeafReader",
		name = "Leaf Reader",
		level = 0,
		hint = "Rest under the oldest tree above the lanterns",
		place = true,
	},
	{
		id = "StillWater",
		name = "Still Water",
		level = 0,
		hint = "Few go to the far islet, and nobody stays",
		place = true,
	},
	{
		id = "GlassEcho",
		name = "Glass Echo",
		level = 0,
		hint = "Something fell here once. Stand where it lies",
		place = true,
	},
	{
		id = "Hearthkeeper",
		name = "Hearthkeeper",
		level = 0,
		hint = "Inferno: rest where two rivers of fire pass by",
		place = true,
	},
	{
		id = "LightningRod",
		name = "Lightning Rod",
		level = 0,
		hint = "Volt: wait on the highest of three tors",
		place = true,
	},
	{
		id = "MirrorWalker",
		name = "Mirror Walker",
		level = 0,
		hint = "Rime: stand still where nobody else can stand",
		place = true,
	},
	{
		id = "Lamplighter",
		name = "Lamplighter",
		level = 0,
		hint = "Dawn: be the only light under the hill",
		place = true,
	},
})

return table.freeze(Cosmetics)
