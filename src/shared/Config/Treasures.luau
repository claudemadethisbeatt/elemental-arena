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
		y = 10,
		turn = 70,
	},
	{
		id = "RuinNorthwest",
		title = "Wayside Cache",
		xp = COMMON,
		biome = "Valley",
		x = -138,
		z = -130,
		turn = 30,
	},
	{
		id = "RuinSoutheast",
		title = "Roadwarden's Box",
		xp = COMMON,
		biome = "Valley",
		x = 128,
		z = 126,
		turn = 200,
	},
	-- Caldera
	{
		id = "KilnLedge",
		title = "Smith's Savings",
		xp = COMMON,
		biome = "Caldera",
		x = -258,
		z = -106,
		turn = 90,
	},
	{
		id = "ForgeBack",
		title = "Tithe of the First Flame",
		xp = FAR,
		biome = "Caldera",
		x = -330,
		z = 44,
		turn = 90,
	},
	-- Cascades
	{
		id = "SourceBank",
		title = "Sunken Offering",
		xp = COMMON,
		biome = "Cascades",
		x = 356,
		z = -40,
		turn = 40,
	},
	{
		id = "PavilionYard",
		title = "Tidekeeper's Chest",
		xp = COMMON,
		biome = "Cascades",
		x = 310,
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
		z = -368,
		turn = 200,
	},
	{
		id = "SecondShelf",
		title = "Climber's Stash",
		xp = COMMON,
		biome = "Skybreak",
		x = 92,
		z = -258,
		turn = 250,
	},
	-- Colosseum
	{
		id = "HighSeats",
		title = "Emperor's Wager",
		xp = FAR,
		biome = "Colosseum",
		x = -62,
		z = 288,
		y = 15.2,
		turn = 120,
	},
	{
		id = "VaultTomb",
		title = "Grave Goods",
		xp = SECRET,
		biome = "Colosseum",
		x = -10,
		z = 357,
		y = 3.9,
		turn = 0,
	},
	-- Frostveil
	{
		id = "FrozenFall",
		title = "Behind the Frozen Fall",
		xp = SECRET,
		biome = "Frost",
		x = 398,
		z = -344,
		turn = 225,
	},
	{
		id = "HunterCamp",
		title = "Hunters' Lockbox",
		xp = COMMON,
		biome = "Frost",
		x = 396,
		z = -346,
		turn = 300,
	},
	{
		id = "LakeShore",
		title = "Gatekeeper's Toll",
		xp = COMMON,
		biome = "Frost",
		x = 268,
		z = -352,
		turn = 60,
	},
	-- Fen
	{
		id = "SunkenBoat",
		title = "Ferryman's Last Fare",
		xp = FAR,
		biome = "Fen",
		x = 284,
		z = 356,
		y = 7.6,
		turn = 45,
	},
	{
		id = "LanternHut",
		title = "Lantern-Keeper's Coffer",
		xp = COMMON,
		biome = "Fen",
		x = 388,
		z = 291,
		y = 12.4,
		turn = 62,
	},
	{
		id = "ReedHut",
		title = "Dry Boards",
		xp = COMMON,
		biome = "Fen",
		x = 303,
		z = 413,
		y = 12.4,
		turn = 170,
	},
	-- Dunes
	{
		id = "PriestNiche",
		title = "Priest's Niche",
		xp = SECRET,
		biome = "Dunes",
		x = -355,
		z = 359,
		y = 12,
		turn = 135,
	},
	{
		id = "GongMesa",
		title = "Gongbearer's Prize",
		xp = FAR,
		biome = "Dunes",
		x = -300,
		z = 419,
		y = 46.3,
		turn = 0,
	},
	{
		id = "HighMesa",
		title = "Hawk's Hoard",
		xp = FAR,
		biome = "Dunes",
		x = -392,
		z = 296,
		turn = 45,
	},
	-- Hollow
	{
		id = "HollowPool",
		title = "Rootbound Reliquary",
		xp = SECRET,
		biome = "Hollow",
		x = -335,
		z = -361,
		y = 15,
		turn = 45,
	},
	{
		id = "ElderRoots",
		title = "Forager's Hollow",
		xp = COMMON,
		biome = "Hollow",
		x = -290,
		z = -218,
		turn = 200,
	},
	{
		id = "CrownStones",
		title = "The Ninth Stone",
		xp = FAR,
		biome = "Hollow",
		x = -346,
		z = -334,
		turn = 90,
	},
	-- the outlands
	{
		id = "TorCairn",
		title = "Cairn of the High Road",
		xp = FAR,
		biome = "Moor",
		x = -84,
		z = -488,
	},
	{
		id = "HeathCache",
		title = "Shepherd's Cache",
		xp = COMMON,
		biome = "Moor",
		x = 36,
		z = -542,
		turn = 160,
	},
	{
		id = "PagodaSill",
		title = "The Bellringer's Box",
		xp = FAR,
		biome = "Mere",
		x = 496,
		z = 11,
		y = 22,
		turn = 180,
	},
	{
		id = "WestIslet",
		title = "Ferryman's Second Fare",
		xp = COMMON,
		biome = "Mere",
		x = 450,
		z = 30,
		turn = 60,
	},
	{
		id = "HarvestBox",
		title = "Harvest Money",
		xp = COMMON,
		biome = "Vale",
		x = -106,
		z = 502,
		turn = 40,
	},
	{
		id = "GinkgoRoots",
		title = "What the Old Tree Kept",
		xp = SECRET,
		biome = "Vale",
		x = -8,
		z = 544,
		turn = 30,
	},
	{
		id = "SwordPoint",
		title = "Under the Great Blade",
		xp = FAR,
		biome = "Flats",
		x = -418,
		z = 44,
		turn = 200,
	},
	{
		id = "GlassField",
		title = "Glasscutter's Pay",
		xp = COMMON,
		biome = "Flats",
		x = -502,
		z = 108,
		turn = 10,
	},
	-- the back woods, behind the corner biomes, where no road goes
	{
		id = "SnowWaypost",
		title = "The Last Waypost",
		xp = FAR,
		biome = "Valley",
		x = 470,
		z = -462,
		turn = 45,
	},
	{
		id = "FenWaypost",
		title = "Smuggler's Rest",
		xp = FAR,
		biome = "Valley",
		x = 470,
		z = 478,
		turn = 135,
	},
	{
		id = "DuneWaypost",
		title = "Caravan's End",
		xp = FAR,
		biome = "Valley",
		x = -470,
		z = 478,
		turn = 225,
	},
	{
		id = "HollowWaypost",
		title = "Woodcutter's Hoard",
		xp = FAR,
		biome = "Valley",
		x = -470,
		z = -462,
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
