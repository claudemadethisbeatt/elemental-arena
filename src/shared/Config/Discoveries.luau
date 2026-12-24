--!strict
--[[
	Quiet places and small courtesies the valley answers, as data. Each gives a title and a little XP, once: no list
	to work off, nothing on the map. A title's `hint` in the wardrobe is all that is ever said about it.

	A place is found by standing still in it, in peace, for `seconds`; the server watches (Server/World/DiscoveryService). `y`
	is the ground there and `height` how far above or below it the feet may be. `classId`: only that class is answered. An id
	is a title's id (Config/Cosmetics) and is saved in profiles: never rename or reuse one.

	Map space, like Config/Shrines. Whoever finds MOST_OF of them with one class also earns the drop colour AURA.
]]

export type Place = {
	id: string,
	x: number,
	y: number,
	z: number,
	radius: number,
	height: number,
	seconds: number,
	classId: string?,
}

local Discoveries = {}

Discoveries.XP = 200 -- between a shrine and a hidden one (Config/Shrines)

local PLACES: { Place } = {
	-- the middle of the standing stones on the moor
	{ id = "StoneListener", x = 0, y = 32, z = -470, radius = 6, height = 3, seconds = 5 },
	-- under the old ginkgo above the lantern village
	{ id = "LeafReader", x = 0, y = 34, z = 540, radius = 12, height = 4, seconds = 5 },
	-- the far islet of Mirrormere
	{ id = "StillWater", x = 524, y = 14.4, z = -34, radius = 7, height = 3, seconds = 5 },
	-- the bottom of the crater in the glass
	{ id = "GlassEcho", x = -486, y = 9, z = 0, radius = 12, height = 5, seconds = 5 },
	-- one for each class, where its power has something to say
	{
		id = "Hearthkeeper", -- between the two fissures, on the forge's terrace
		x = -290,
		y = 28,
		z = 0,
		radius = 9,
		height = 3,
		seconds = 6,
		classId = "InfernoBrawler",
	},
	{
		id = "LightningRod", -- the highest of the three tors
		x = 80,
		y = 74,
		z = -494,
		radius = 14,
		height = 6,
		seconds = 6,
		classId = "VoltHerald",
	},
	{
		id = "MirrorWalker", -- on the water itself, which holds nobody else
		x = 486,
		y = 12.04,
		z = -42,
		radius = 11,
		height = 0.8,
		seconds = 6,
		classId = "RimeWarden",
	},
	{
		id = "Lamplighter", -- in the dark under the Hollow's hill
		x = -334,
		y = 15,
		z = -334,
		radius = 34,
		height = 9,
		seconds = 6,
		classId = "DawnTemplar",
	},
}

-- The one that is no place: a bow to a straw dummy, which has never been bowed to before (Server/HubService).
Discoveries.COURTESY = "GoodManners"
Discoveries.AURA = "Wanderlight"
Discoveries.MOST_OF = 4

for _, place in PLACES do
	table.freeze(place)
end
Discoveries.PLACES = table.freeze(PLACES)

return table.freeze(Discoveries)
