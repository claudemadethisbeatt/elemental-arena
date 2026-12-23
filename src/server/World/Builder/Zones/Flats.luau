--!strict
--[[
	The Glass Flats (far west, behind the First Flame): black glass burst out of the ground round a crater, and the colossus
	that fell short of it. The crater's floor is a natural ring; steam lifts a fighter back out.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("../Architecture")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local SKIN = Kit.SKIN
local FORGE = Architecture.FORGE
local RUIN = Architecture.RUIN
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

local Flats = {}

-- A cluster of glass blades leaning out of one root; the tallest is solid.
local function shard(folder: Instance, x: number, z: number, tall: number, turn: number)
	local root = Kit.stand(x, z, turn, 1.6)
	local main = root * CFrame.Angles(0.22, 0, 0.12)
	box(folder, "GlassBlade", main, 0, tall / 2, 0, tall * 0.24, tall, tall * 0.15, SKIN.obsidian)
	box(
		folder,
		"GlassSeam",
		main,
		0,
		tall * 0.42,
		-tall * 0.076,
		tall * 0.03,
		tall * 0.7,
		0.12,
		SKIN.emberGlow,
		TRIM
	)
	for i = 1, 3 do
		local small = tall * (0.62 - i * 0.12)
		box(
			folder,
			"GlassSplinter",
			root * CFrame.Angles(0, i * 2.1, 0) * CFrame.Angles(0.55, 0.3 * i, 0),
			0,
			small / 2,
			0,
			small * 0.24,
			small,
			small * 0.16,
			SKIN.obsidian,
			{ solid = false, shadow = i == 1 }
		)
	end
end

function Flats.build(root: Instance)
	local folder = Kit.folder(root, "GlassFlats")
	local crater = WorldShape.CRATER
	local middle = CFrame.new(crater.x, crater.floor, crater.z)

	-- the floor of the crater: a wide fighting ring fused flat
	Kit.drum(
		folder,
		"CraterHeart",
		middle * CFrame.new(0, -0.6, 0),
		0.72,
		12,
		SKIN.obsidian,
		GROUND
	)
	Kit.ring(folder, "CraterFlag", {
		x = crater.x,
		z = crater.z,
		radius = 13,
		depth = 5,
		top = crater.floor + 0.1,
		height = 0.8,
		segments = 20,
	}, SKIN.basaltLight, GROUND)
	for i = 0, 5 do
		local spoke = middle * CFrame.Angles(0, i * math.pi / 3, 0)
		box(folder, "CraterVein", spoke, 0, 0.16, -8.2, 0.34, 0.08, 4, SKIN.emberGlow, TRIM)
	end
	for i = 0, 3 do
		local out = middle
			* CFrame.Angles(0, math.pi / 4 + i * math.pi / 2, 0)
			* CFrame.new(0, 0, -25)
		Interactives.brazier(folder, out, 1, SKIN.emberGlow, FORGE)
	end
	Interactives.beacon(
		folder,
		"GlassCrater",
		middle * CFrame.new(-22, 0, 0) * CFrame.Angles(0, math.rad(-90), 0),
		SKIN.emberGlow,
		FORGE
	)
	-- a steam vent on the far side of the ring from the shrine
	Interactives.updraft(folder, -464, crater.floor + 0.2, 0, 4.5, 36, 56)

	-- the colossus at the edge of the world, and its sword, which got further than it did
	local colossus = Kit.stand(-556, 0, -90, 2)
	Architecture.guardian(folder, colossus, 60, RUIN, SKIN.emberGlow)
	local sword = Kit.stand(-424, 34, 24, 4) * CFrame.Angles(0.16, 0, 0.2)
	box(folder, "GreatBlade", sword, 0, 17, 0, 6.4, 34, 1.7, SKIN.ironDark)
	box(folder, "GreatFuller", sword, 0, 17, 0, 1.4, 31, 1.9, SKIN.emberGlow, TRIM)
	box(folder, "GreatGuard", sword, 0, 34.6, 0, 16, 2.2, 3.2, SKIN.bronze)
	box(folder, "GreatGrip", sword, 0, 41, 0, 2.2, 10.6, 2.2, SKIN.woodDark)
	Kit.ball(folder, "GreatPommel", (sword * CFrame.new(0, 47, 0)).Position, 4.2, SKIN.bronze)
	Interactives.beacon(folder, "ColossusWatch", Kit.stand(-548, 44, 0), SKIN.emberGlow, RUIN)

	for i, spot in
		{
			{ -418, -44, 21 },
			{ -430, 84, 17 },
			{ -424, -100, 19 },
			{ -468, 112, 24 },
			{ -512, 92, 18 },
			{ -540, 88, 22 },
			{ -520, -84, 25 },
			{ -546, -58, 17 },
			{ -462, -108, 18 },
			{ -556, -92, 15 },
		}
	do
		shard(folder, spot[1], spot[2], spot[3], i * 67)
	end

	-- down from the forge's last shelf, and back up to it
	Interactives.launchPad(
		folder,
		-366,
		Kit.ground(-366, 74) + 0.2,
		74,
		Vector3.new(-430, Kit.ground(-430, 60), 60),
		14
	)
	Interactives.launchPad(
		folder,
		-430,
		Kit.ground(-430, -70) + 0.2,
		-70,
		Vector3.new(-360, Kit.ground(-360, -64), -64),
		16
	)

	Props.crackedWall(folder, Kit.stand(-452, 92, 40, 0.5), 10, 6.5, FORGE)
	Props.crackedWall(folder, Kit.stand(-520, -108, 100, 0.5), 9, 6, FORGE)
	Props.boulder(folder, Kit.stand(-440, 104, 0, 0.8), 7, SKIN.basalt, SKIN.emberGlow)
	Props.boulder(folder, Kit.stand(-550, 74, 0, 0.8), 6, SKIN.basalt, SKIN.emberGlow)
	Props.boulder(folder, Kit.stand(-438, -90, 0, 0.8), 6, SKIN.basalt, SKIN.emberGlow)
	Props.dummy(folder, middle * CFrame.new(0, 0, 0))
	for i = 0, 17 do
		local angle, out = i * 2.399, 72 + i * 2.6
		local x, z = crater.x + math.cos(angle) * out * 0.72, math.sin(angle) * out
		if WorldShape.isOpenGround(x, z, 3) then
			Flora.shrub(folder, x, z, Kit.random(2.4, 4), Flora.CHARRED)
		end
	end
end

return Flats
