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
		title = "The Sunken Confluence",
		biome = "Shrine",
		x = 97.7,
		y = 10,
		z = 43.5,
	},
	{ id = "Moon", title = "Moonwatch Terrace", biome = "Shrine", x = 43.5, y = 10, z = -97.7 },
	{ id = "ForgeCourt", title = "Cinder Court", biome = "Caldera", x = -190, y = 15, z = -22 },
	{ id = "Kilnwatch", title = "Kilnwatch Ledge", biome = "Caldera", x = -229, y = 63, z = -104 },
	{
		id = "ForgeSanctum",
		title = "The First Flame",
		biome = "Caldera",
		x = -343,
		y = 43.3,
		z = -10,
		hidden = true,
	},
	{
		id = "SpiritPool",
		title = "Mirror of the Pool",
		biome = "Cascades",
		x = 190,
		y = 13,
		z = -18,
	},
	{ id = "Source", title = "The Silent Source", biome = "Cascades", x = 362, y = 64, z = 14 },
	{
		id = "TidePavilion",
		title = "The Tide's Memory",
		biome = "Cascades",
		x = 272,
		y = 27.6,
		z = -71,
		hidden = true,
	},
	{
		id = "CliffShrine",
		title = "Shrine of the Second Leap",
		biome = "Skybreak",
		x = -72,
		y = 68,
		z = -270,
	},
	{
		id = "SkyCourt",
		title = "Sky Duel Plateau",
		biome = "Skybreak",
		x = -28,
		y = 94.6,
		z = -346,
	},
	{
		id = "AshenArena",
		title = "Sands of the Colosseum",
		biome = "Colosseum",
		x = 7.5,
		y = 4,
		z = 214,
	},
	{
		id = "InnerVault",
		title = "The Forgotten Blade",
		biome = "Colosseum",
		x = -23,
		y = 4,
		z = 337,
		hidden = true,
	},
	{
		id = "Sanctuary",
		title = "The Watcher's Sanctuary",
		biome = "Colosseum",
		x = -106.5,
		y = 12.5,
		z = 258.4,
		hidden = true,
	},
	{ id = "FrozenLake", title = "The Drowned Gate", biome = "Frost", x = 278, y = 20.6, z = -278 },
	{
		id = "Winterwatch",
		title = "The Winterwatch",
		biome = "Frost",
		x = 384.5,
		y = 36.3,
		z = -384.5,
	},
	{ id = "FenCrossing", title = "Lantern Crossing", biome = "Fen", x = 320, y = 12.4, z = 325 },
	{
		id = "DrownedWatcher",
		title = "The Watcher Below",
		biome = "Fen",
		x = 398,
		y = 8.2,
		z = 334,
	},
	{
		id = "AmberOasis",
		title = "The Trader's Shade",
		biome = "Dunes",
		x = -370,
		y = 12.1,
		z = 369,
	},
	{
		id = "BuriedCourt",
		title = "Court of the Low Sun",
		biome = "Dunes",
		x = -347.8,
		y = 12.6,
		z = 351.8,
	},
	{
		id = "HollowHeart",
		title = "Heart of the Hollow",
		biome = "Hollow",
		x = -343.9,
		y = 15.1,
		z = -343.9,
	},
	{
		id = "ElderCrown",
		title = "The Elder Crown",
		biome = "Hollow",
		x = -334,
		y = 87,
		z = -334,
		hidden = true,
	},
	-- the outlands
	{ id = "StoneRing", title = "The Whistling Stones", biome = "Moor", x = 0, y = 32, z = -484 },
	{ id = "Galewatch", title = "Galewatch Tor", biome = "Moor", x = 80, y = 74, z = -502 },
	{ id = "MirrorIsle", title = "Pagoda of Still Water", biome = "Mere", x = 468, y = 16, z = 0 },
	{
		id = "HeronIslet",
		title = "The Heron's Islet",
		biome = "Mere",
		x = 524,
		y = 14.4,
		z = -34,
		hidden = true,
	},
	{ id = "LanternGreen", title = "The Lantern Green", biome = "Vale", x = 0, y = 17, z = 495 },
	{
		id = "OldGinkgo",
		title = "Under the Old Ginkgo",
		biome = "Vale",
		x = 8,
		y = 34,
		z = 546,
		hidden = true,
	},
	{ id = "GlassCrater", title = "The Glass Crater", biome = "Flats", x = -508, y = 9, z = 0 },
	{
		id = "ColossusWatch",
		title = "Heel of the Colossus",
		biome = "Flats",
		x = -548,
		y = 18,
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
