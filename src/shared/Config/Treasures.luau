--!strict
--[[
	XP treasures: chests worth finding, each once per player for good. The builder sets the chest at (x, z), on `y` when
	it stands on masonry and on the ground otherwise. The server alone decides that a player reached one and gives the
	XP; XP moves the progression level and nothing in combat. They cannot be farmed: a claim is saved for ever.

	Map space, like Config/Shrines. Ids are saved in profiles: never rename or reuse one.
	XP is Provisional: `common` 150, `far` 300, `secret` 600.
]]

export type Treasure = {
	id: string,
	title: string,
	xp: number,
	biome: string,
	x: number,
	z: number,
	y: number?,
	turn: number?, -- degrees about the vertical
}

local COMMON, FAR, SECRET = 150, 300, 600

local Treasures = {}

Treasures.RADIUS = 6.5 -- studs from the chest at which it opens
Treasures.HINT_RADIUS = 90 -- the compass shows an unopened chest from this near

local LIST: { Treasure } = {
	-- the shrine and the valley's roads
	{
		id = "HubTerrace",
		title = "Pilgrim's Offering",
		xp = COMMON,
		biome = "Shrine",
		x = -98,
		z = 40,
		y = -7,
		turn = 70,
	},
	{
		id = "RuinNorthwest",
		title = "Wayside Cache",
		xp = COMMON,
		biome = "Valley",
		x = -196,
		z = -261,
		turn = 30,
	},
	{
		id = "RuinSoutheast",
		title = "Roadwarden's Box",
		xp = COMMON,
		biome = "Valley",
		x = 140,
		z = 266,
		turn = 200,
	},
	-- Caldera
	{
		id = "KilnLedge",
		title = "Smith's Savings",
		xp = COMMON,
		biome = "Caldera",
		x = -354,
		z = -106,
		turn = 90,
	},
	{
		id = "ForgeBack",
		title = "Tithe of the First Flame",
		xp = FAR,
		biome = "Caldera",
		x = -426,
		z = 44,
		turn = 90,
	},
	-- Cascades
	{
		id = "SourceBank",
		title = "Sunken Offering",
		xp = COMMON,
		biome = "Cascades",
		x = 452,
		z = -40,
		turn = 40,
	},
	{
		id = "PavilionYard",
		title = "Tidekeeper's Chest",
		xp = COMMON,
		biome = "Cascades",
		x = 406,
		z = -70,
		turn = 200,
	},
	-- Skybreak
	{
		id = "SpireFoot",
		title = "What the Spire Dropped",
		xp = FAR,
		biome = "Skybreak",
		x = 40,
		z = -464,
		turn = 200,
	},
	{
		id = "SecondShelf",
		title = "Climber's Stash",
		xp = COMMON,
		biome = "Skybreak",
		x = 92,
		z = -354,
		turn = 250,
	},
	-- Colosseum
	{
		id = "HighSeats",
		title = "Emperor's Wager",
		xp = FAR,
		biome = "Colosseum",
		x = -62,
		z = 384,
		y = -48.8,
		turn = 120,
	},
	{
		id = "VaultTomb",
		title = "Grave Goods",
		xp = SECRET,
		biome = "Colosseum",
		x = -10,
		z = 453,
		y = -60.1,
		turn = 0,
	},
	-- Frostveil
	{
		id = "FrozenFall",
		title = "Behind the Frozen Fall",
		xp = SECRET,
		biome = "Frost",
		x = 474,
		z = -420,
		turn = 225,
	},
	{
		id = "HunterCamp",
		title = "Hunters' Lockbox",
		xp = COMMON,
		biome = "Frost",
		x = 472,
		z = -422,
		turn = 300,
	},
	{
		id = "LakeShore",
		title = "Gatekeeper's Toll",
		xp = COMMON,
		biome = "Frost",
		x = 344,
		z = -428,
		turn = 60,
	},
	-- Fen
	{
		id = "SunkenBoat",
		title = "Ferryman's Last Fare",
		xp = FAR,
		biome = "Fen",
		x = 360,
		z = 432,
		y = -56.4,
		turn = 45,
	},
	{
		id = "LanternHut",
		title = "Lantern-Keeper's Coffer",
		xp = COMMON,
		biome = "Fen",
		x = 464,
		z = 367,
		y = -51.6,
		turn = 62,
	},
	{
		id = "ReedHut",
		title = "Dry Boards",
		xp = COMMON,
		biome = "Fen",
		x = 379,
		z = 489,
		y = -51.6,
		turn = 170,
	},
	-- Dunes
	{
		id = "PriestNiche",
		title = "Priest's Niche",
		xp = SECRET,
		biome = "Dunes",
		x = -431,
		z = 435,
		y = -52,
		turn = 135,
	},
	{
		id = "GongMesa",
		title = "Gongbearer's Prize",
		xp = FAR,
		biome = "Dunes",
		x = -376,
		z = 495,
		y = -17.7,
		turn = 0,
	},
	{
		id = "HighMesa",
		title = "Hawk's Hoard",
		xp = FAR,
		biome = "Dunes",
		x = -468,
		z = 372,
		turn = 45,
	},
	-- Hollow
	{
		id = "HollowPool",
		title = "Rootbound Reliquary",
		xp = SECRET,
		biome = "Hollow",
		x = -411,
		z = -437,
		y = -49,
		turn = 45,
	},
	{
		id = "ElderRoots",
		title = "Forager's Hollow",
		xp = COMMON,
		biome = "Hollow",
		x = -366,
		z = -294,
		turn = 200,
	},
	{
		id = "CrownStones",
		title = "The Ninth Stone",
		xp = FAR,
		biome = "Hollow",
		x = -422,
		z = -410,
		turn = 90,
	},
	-- the outlands
	{
		id = "TorCairn",
		title = "Cairn of the High Road",
		xp = FAR,
		biome = "Moor",
		x = -84,
		z = -584,
	},
	{
		id = "HeathCache",
		title = "Shepherd's Cache",
		xp = COMMON,
		biome = "Moor",
		x = 36,
		z = -638,
		turn = 160,
	},
	{
		id = "PagodaSill",
		title = "The Bellringer's Box",
		xp = FAR,
		biome = "Mere",
		x = 592,
		z = 11,
		y = -42,
		turn = 180,
	},
	{
		id = "WestIslet",
		title = "Ferryman's Second Fare",
		xp = COMMON,
		biome = "Mere",
		x = 546,
		z = 30,
		turn = 60,
	},
	{
		id = "HarvestBox",
		title = "Harvest Money",
		xp = COMMON,
		biome = "Vale",
		x = -106,
		z = 598,
		turn = 40,
	},
	{
		id = "GinkgoRoots",
		title = "What the Old Tree Kept",
		xp = SECRET,
		biome = "Vale",
		x = -8,
		z = 640,
		turn = 30,
	},
	{
		id = "SwordPoint",
		title = "Under the Great Blade",
		xp = FAR,
		biome = "Flats",
		x = -514,
		z = 44,
		turn = 200,
	},
	{
		id = "GlassField",
		title = "Glasscutter's Pay",
		xp = COMMON,
		biome = "Flats",
		x = -598,
		z = 108,
		turn = 10,
	},
	-- the back woods, behind the corner biomes, where no road goes
	{
		id = "SnowWaypost",
		title = "The Last Waypost",
		xp = FAR,
		biome = "Valley",
		x = 530,
		z = -542,
		turn = 45,
	},
	{
		id = "FenWaypost",
		title = "Smuggler's Rest",
		xp = FAR,
		biome = "Valley",
		x = 542,
		z = 522,
		turn = 135,
	},
	{
		id = "DuneWaypost",
		title = "Caravan's End",
		xp = FAR,
		biome = "Valley",
		x = -530,
		z = 574,
		turn = 225,
	},
	{
		id = "HollowWaypost",
		title = "Woodcutter's Hoard",
		xp = FAR,
		biome = "Valley",
		x = -526,
		z = -506,
		turn = 315,
	},
}
for _, treasure in LIST do
	table.freeze(treasure)
end
Treasures.LIST = table.freeze(LIST)

local byId: { [string]: Treasure } = {}
for _, treasure in LIST do
	byId[treasure.id] = treasure
end
Treasures.BY_ID = table.freeze(byId)

return table.freeze(Treasures)
