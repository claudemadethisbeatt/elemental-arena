--!strict
--[[
	Builds the whole valley: terrain first, then every zone's stonework, then the bookkeeping that keeps it cheap to
	draw and safe to stream. The same code runs in a server that starts without a world and in Edit mode, where
	World/Bake calls it to save the result into the place.

	Nothing outside Terrain and the one returned folder is created or changed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Detail = require("./Detail")
local Kit = require("./Kit")
local Pace = require("./Pace")
local Props = require("./Props")
local TerrainBuilder = require("./TerrainBuilder")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local Arenas = require("./Zones/Arenas")
local Caldera = require("./Zones/Caldera")
local Cascades = require("./Zones/Cascades")
local Colosseum = require("./Zones/Colosseum")
local Dunes = require("./Zones/Dunes")
local Fen = require("./Zones/Fen")
local Frontier = require("./Zones/Frontier")
local Frostveil = require("./Zones/Frostveil")
local Hollowroot = require("./Zones/Hollowroot")
local Hub = require("./Zones/Hub")
local Skybreak = require("./Zones/Skybreak")
local Social = require("./Zones/Social")
local Treasury = require("./Zones/Treasury")

export type Stats = { parts: number, trim: number, props: number, voxels: number, seconds: number }

local Main = {}

-- Zones that must never stream out from under a fighter: the two arenas, and what is seen from across the map.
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

-- Builds the world around `origin` (snapped to the terrain grid). The folder is returned without a parent.
function Main.build(terrain: Terrain, wanted: Vector3): (Folder, Stats)
	local origin = Vector3.new(
		math.round(wanted.X / 4) * 4,
		math.round(wanted.Y / 4) * 4,
		math.round(wanted.Z / 4) * 4
	)
	local started = os.clock()
	TerrainBuilder.clear(terrain, origin)
	TerrainBuilder.paint(terrain)
	local voxels = TerrainBuilder.build(terrain, origin)

	local root = Instance.new("Folder")
	root.Name = WorldConfig.WORLD_NAME
	root:SetAttribute("Version", WorldConfig.VERSION)
	root:SetAttribute("Origin", origin)
	Kit.begin(origin)
	Props.begin()
	for _, build in
		{
			Hub.build,
			Caldera.build,
			Cascades.build,
			Skybreak.build,
			Colosseum.build,
			Frostveil.build,
			Fen.build,
			Dunes.build,
			Hollowroot.build,
			Treasury.build,
			Frontier.build,
			Social.build,
			Arenas.build,
		}
	do
		build(root)
		Pace.breathe()
	end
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
			seconds = os.clock() - started,
		}
end

-- Empties the land this builder wrote. For the bake command, before it writes the next one.
function Main.clear(terrain: Terrain, origin: Vector3)
	TerrainBuilder.clear(terrain, origin)
end

return Main
