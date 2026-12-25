--!strict
--[[
	Builds the whole valley: the land is surveyed, every zone's stonework is stood on it, the ground is cut away from under
	the paving (Carve) and written into Terrain, faces that share a plane are parted (Separate), and last comes the bookkeeping that keeps it cheap to
	draw. The same code runs in three places: `lune run build`, which puts the result into the place file; Edit mode, where
	World/Bake saves it into an open place; and a server that was started without either, which then has to wait for it.

	Nothing outside Terrain and the one returned folder is created or changed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Carve = require("./Carve")
local Detail = require("./Detail")
local Kit = require("./Kit")
local LandCode = require("./LandCode")
local Pace = require("./Pace")
local Props = require("./Props")
local Separate = require("./Separate")
local TerrainBuilder = require("./TerrainBuilder")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local Arenas = require("./Zones/Arenas")
local Caldera = require("./Zones/Caldera")
local Cascades = require("./Zones/Cascades")
local Colosseum = require("./Zones/Colosseum")
local Dressing = require("./Zones/Dressing")
local Dunes = require("./Zones/Dunes")
local Fen = require("./Zones/Fen")
local Flats = require("./Zones/Flats")
local Frontier = require("./Zones/Frontier")
local Frostveil = require("./Zones/Frostveil")
local Hollowroot = require("./Zones/Hollowroot")
local Hub = require("./Zones/Hub")
local Mere = require("./Zones/Mere")
local Moor = require("./Zones/Moor")
local Skybreak = require("./Zones/Skybreak")
local Social = require("./Zones/Social")
local Treasury = require("./Zones/Treasury")
local Vale = require("./Zones/Vale")

export type Stats = {
	parts: number,
	trim: number,
	props: number,
	voxels: number,
	carved: number, -- slabs the ground was cut away from
	skirts: number,
	parted: number, -- faces moved off a plane they shared with another
	lip: number, -- how far the pass took any surface one stands on up or down, at most
	shimmer: number, -- and those that still share one: none, or the world tests fail
	seconds: number,
}

local Main = {}

-- What is built in each realm's own drawing (Shared/World/Realms), and set down where the realm stands.
local REALMS: { { realm: string, build: (root: Instance) -> () } } = {
	{ realm = "Caldera", build = Caldera.build },
	{ realm = "Cascades", build = Cascades.build },
	{ realm = "Skybreak", build = Skybreak.build },
	{ realm = "Colosseum", build = Colosseum.build },
	{ realm = "Frost", build = Frostveil.build },
	{ realm = "Fen", build = Fen.build },
	{ realm = "Dunes", build = Dunes.build },
	{ realm = "Hollow", build = Hollowroot.build },
	{ realm = "Moor", build = Moor.build },
	{ realm = "Mere", build = Mere.build },
	{ realm = "Vale", build = Vale.build },
	{ realm = "Flats", build = Flats.build },
}

-- The valley is downloaded whole (default.project.json turns streaming off). These marks only matter in a place where that
-- switch was left on: zones that must never stream out from under a fighter, and what is seen from across the map.
local PERSISTENT: { [string]: boolean } = {
	ConfluenceShrine = true,
	AshenColosseum = true,
	-- a duelist arrives in one step: the floor must already be there
	SkybridgeEast = true,
	SkybridgeWest = true,
	CalderaNorth = true,
	CalderaSouth = true,
	Containment = true,
	Vistas = true,
}

-- Gathers a zone's loose masonry into one Persistent model, and marks the models already in it the same way.
local function persist(folder: Instance)
	local structure = Instance.new("Model")
	structure.Name = "Structure"
	structure.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	for _, item in folder:GetChildren() do
		if item:IsA("BasePart") then
			item.Parent = structure
		elseif item:IsA("Model") then
			item.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		end
	end
	structure.Parent = folder
end

Main.survey = TerrainBuilder.survey

-- The survey as a folder of strings for ServerStorage, and back into Terrain on the server that starts with it.
function Main.pack(land: LandCode.Land): Folder
	local folder = Instance.new("Folder")
	folder.Name = WorldConfig.LAND_NAME
	folder:SetAttribute("Version", WorldConfig.VERSION)
	for i, text in LandCode.encode(land) do
		local value = Instance.new("StringValue")
		value.Name = string.format("%03d", i)
		value.Value = text
		value.Parent = folder
	end
	return folder
end

-- False, with nothing written, when the folder is not this version's or is not whole.
function Main.lay(terrain: Terrain, origin: Vector3, packed: Instance): boolean
	if packed:GetAttribute("Version") ~= WorldConfig.VERSION then
		return false
	end
	local strings: { string } = {}
	for i = 1, #packed:GetChildren() do
		local value = packed:FindFirstChild(string.format("%03d", i))
		if not (value and value:IsA("StringValue")) then
			return false
		end
		strings[i] = value.Value
	end
	local land = LandCode.decode(strings)
	if land == nil then
		return false
	end
	TerrainBuilder.paint(terrain)
	TerrainBuilder.build(terrain, origin, land)
	return true
end

-- Builds the world around `origin` (snapped to the terrain grid), on `known` land when it was surveyed already (and cuts
-- that survey under the paving, so pack it afterwards). The
-- folder is returned without a parent.
function Main.build(terrain: Terrain, wanted: Vector3, known: LandCode.Land?): (Folder, Stats)
	local origin = Vector3.new(
		math.round(wanted.X / 4) * 4,
		math.round(wanted.Y / 4) * 4,
		math.round(wanted.Z / 4) * 4
	)
	local started = os.clock()
	TerrainBuilder.clear(terrain, origin)
	TerrainBuilder.paint(terrain)
	local land = known or TerrainBuilder.survey()

	local root = Instance.new("Folder")
	root.Name = WorldConfig.WORLD_NAME
	root:SetAttribute("Version", WorldConfig.VERSION)
	root:SetAttribute("Origin", origin)
	Kit.begin(origin)
	Props.begin()
	Hub.build(root)
	Pace.breathe()
	for _, zone in REALMS do
		Kit.within(zone.realm, function()
			zone.build(root)
		end)
		Pace.breathe()
	end
	for _, build in
		{
			Treasury.build,
			Frontier.build,
			Social.build,
			Arenas.build,
			Dressing.build, -- last: it fits itself in round the rest
		}
	do
		build(root)
		Pace.breathe()
	end
	local carved = Carve.run(root, land)
	local parted = Separate.run(root, land)
	local voxels = TerrainBuilder.build(terrain, origin, land)
	local trim = Detail.sort(root)
	for _, item in root:GetDescendants() do
		if item:IsA("Folder") and PERSISTENT[item.Name] then
			persist(item)
		end
	end
	return root,
		{
			parts = Kit.partCount(),
			trim = trim,
			props = Props.count(),
			voxels = voxels,
			carved = carved.slabs,
			skirts = carved.skirts,
			parted = parted.moved,
			lip = parted.lip,
			shimmer = parted.left,
			seconds = os.clock() - started,
		}
end

-- Empties the land this builder wrote. For the bake command, before it writes the next one.
function Main.clear(terrain: Terrain, origin: Vector3)
	TerrainBuilder.clear(terrain, origin)
end

return Main
