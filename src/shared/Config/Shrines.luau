--!strict
--[[
	Every discovery shrine: its name, the biome it stands in and where (map space: the valley's middle is 0, 0, 0). The
	world builder sets the stones, the server lets a player find one by walking up to it, the compass and the travel
	menu read this list. tests/WorldBuild.spec checks that each shrine really stands here, so the two cannot drift.

	Ids are saved in players' profiles: never rename or reuse one.
	`hidden` shrines are secrets: the compass does not show them until they are found.
]]

export type Shrine = {
	id: string,
	title: string,
	biome: string, -- a WorldShape realm
	x: number,
	y: number,
	z: number,
	hidden: boolean?,
}

local Shrines = {}

Shrines.RADIUS = 11 -- studs from the altar at which it is found
Shrines.XP = 120 -- progression only
Shrines.HIDDEN_XP = 260

local LIST: { Shrine } = {
	{
		id = "Confluence",
		title = "The High Confluence",
		biome = "Shrine",
		x = 95.6,
		y = -7,
		z = 42.5,
	},
	{ id = "Moon", title = "Moonwatch Terrace", biome = "Shrine", x = 42.5, y = -7, z = -95.6 },
	{ id = "ForgeCourt", title = "Cinder Court", biome = "Caldera", x = -286, y = -49, z = -22 },
	{ id = "Kilnwatch", title = "Kilnwatch Ledge", biome = "Caldera", x = -325, y = -1, z = -104 },
	{
		id = "ForgeSanctum",
		title = "The First Flame",
		biome = "Caldera",
		x = -439,
		y = -20.7,
		z = -10,
		hidden = true,
	},
	{
		id = "SpiritPool",
		title = "Mirror of the Pool",
		biome = "Cascades",
		x = 286,
		y = -51,
		z = -18,
	},
	{ id = "Source", title = "The Silent Source", biome = "Cascades", x = 458, y = 0, z = 14 },
	{
		id = "TidePavilion",
		title = "The Tide's Memory",
		biome = "Cascades",
		x = 368,
		y = -36.4,
		z = -71,
		hidden = true,
	},
	{
		id = "CliffShrine",
		title = "Shrine of the Second Leap",
		biome = "Skybreak",
		x = -72,
		y = 4,
		z = -366,
	},
	{
		id = "SkyCourt",
		title = "Sky Duel Plateau",
		biome = "Skybreak",
		x = -28,
		y = 30.6,
		z = -442,
	},
	{
		id = "AshenArena",
		title = "Sands of the Colosseum",
		biome = "Colosseum",
		x = 7.5,
		y = -60,
		z = 310,
	},
	{
		id = "InnerVault",
		title = "The Forgotten Blade",
		biome = "Colosseum",
		x = -23,
		y = -60,
		z = 433,
		hidden = true,
	},
	{
		id = "Sanctuary",
		title = "The Watcher's Sanctuary",
		biome = "Colosseum",
		x = -106.5,
		y = -51.5,
		z = 354.4,
		hidden = true,
	},
	{
		id = "FrozenLake",
		title = "The Drowned Gate",
		biome = "Frost",
		x = 354,
		y = -43.4,
		z = -354,
	},
	{
		id = "Winterwatch",
		title = "The Winterwatch",
		biome = "Frost",
		x = 460.5,
		y = -27.7,
		z = -460.5,
	},
	{ id = "FenCrossing", title = "Lantern Crossing", biome = "Fen", x = 396, y = -51.6, z = 401 },
	{
		id = "DrownedWatcher",
		title = "The Watcher Below",
		biome = "Fen",
		x = 474,
		y = -55.8,
		z = 410,
	},
	{
		id = "AmberOasis",
		title = "The Trader's Shade",
		biome = "Dunes",
		x = -446,
		y = -51.9,
		z = 445,
	},
	{
		id = "BuriedCourt",
		title = "Court of the Low Sun",
		biome = "Dunes",
		x = -423.8,
		y = -51.4,
		z = 427.8,
	},
	{
		id = "HollowHeart",
		title = "Heart of the Hollow",
		biome = "Hollow",
		x = -419.9,
		y = -48.9,
		z = -419.9,
	},
	{
		id = "ElderCrown",
		title = "The Elder Crown",
		biome = "Hollow",
		x = -410,
		y = 23,
		z = -410,
		hidden = true,
	},
	-- the outlands
	{ id = "StoneRing", title = "The Whistling Stones", biome = "Moor", x = 0, y = -32, z = -580 },
	{ id = "Galewatch", title = "Galewatch Tor", biome = "Moor", x = 80, y = 10, z = -598 },
	{ id = "MirrorIsle", title = "Pagoda of Still Water", biome = "Mere", x = 564, y = -48, z = 0 },
	{
		id = "HeronIslet",
		title = "The Heron's Islet",
		biome = "Mere",
		x = 620,
		y = -49.6,
		z = -34,
		hidden = true,
	},
	{ id = "LanternGreen", title = "The Lantern Green", biome = "Vale", x = 0, y = -47, z = 591 },
	{
		id = "OldGinkgo",
		title = "Under the Old Ginkgo",
		biome = "Vale",
		x = 8,
		y = -30,
		z = 642,
		hidden = true,
	},
	{ id = "GlassCrater", title = "The Glass Crater", biome = "Flats", x = -604, y = -55, z = 0 },
	{
		id = "ColossusWatch",
		title = "Heel of the Colossus",
		biome = "Flats",
		x = -644,
		y = -46,
		z = 44,
		hidden = true,
	},
}
for _, shrine in LIST do
	table.freeze(shrine)
end
Shrines.LIST = table.freeze(LIST)

local byId: { [string]: Shrine } = {}
for _, shrine in LIST do
	byId[shrine.id] = shrine
end
Shrines.BY_ID = table.freeze(byId)
-- The shrine of the hub, where everybody lands: one may always go back there, found or not.
Shrines.HOME = "Confluence"
assert(byId[Shrines.HOME], "the hub has a shrine")

return table.freeze(Shrines)
