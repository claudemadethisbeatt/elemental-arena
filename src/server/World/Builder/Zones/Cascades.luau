--!strict
-- Spirit Cascades and the Mist Sanctum (east): mossy shelves, three falls stepping down into a turquoise pool,
-- timber bridges, willows and maples, and the Tide Pavilion behind its seal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("../Architecture")
local Buildings = require("../Buildings")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local SKIN = Kit.SKIN
local SHRINE = Architecture.SHRINE
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options

local EAST = CFrame.Angles(0, -math.pi / 2, 0)

local Cascades = {}

-- A paper boat-lantern drifting on still water.
local function floatingLantern(parent: Instance, x: number, z: number, level: number)
	local model = Kit.model(parent, "FloatingLantern")
	local at = CFrame.new(x, level, z) * CFrame.Angles(0, Kit.random(0, 3), 0)
	box(model, "LanternRaft", at, 0, 0.14, 0, 1.9, 0.24, 1.9, SKIN.woodDark, TRIM)
	local core = box(model, "LanternCore", at, 0, 0.95, 0, 1.15, 1.4, 1.15, SKIN.warmGlow, TRIM)
	core.Transparency = 0.12
	box(model, "LanternRim", at, 0, 1.7, 0, 1.4, 0.16, 1.4, SKIN.lacquerDark, TRIM)
	Kit.light(core, SKIN.warmGlow.color, 1.3, 14)
	model:SetAttribute("Amount", 0.35)
	model:SetAttribute("Phase", Kit.random(0, 6))
	Kit.tag(model, WorldConfig.TAGS.float)
end

local function steppingStones(folder: Instance, points: { { number } }, level: number, bed: number)
	for i, point in points do
		local top = level + 0.75 + (i % 2) * 0.12
		local at = CFrame.new(point[1], bed - 1, point[2])
		Kit.drum(folder, "SteppingStone", at, top - bed + 1, 5.4, SKIN.stoneDark)
		Kit.drum(
			folder,
			"SteppingStoneTop",
			CFrame.new(point[1], top - 0.3, point[2]),
			0.42,
			4.9,
			SKIN.stone
		)
		Architecture.overgrow(folder, CFrame.new(point[1], top + 0.1, point[2]), 4, 4, SKIN.moss, 1)
	end
end

function Cascades.build(root: Instance)
	local folder = Kit.folder(root, "SpiritCascades")

	-- the water's fall, shelf by shelf
	Interactives.falls(folder, Vector3.new(335.4, 63.6, -12), 43.4, 12, 90)
	Interactives.falls(folder, Vector3.new(296.4, 43.6, -8), 25.4, 17, 90)
	Interactives.falls(folder, Vector3.new(255.4, 25.6, -4), 9, 23, 90)

	-- roads: torii, the stairs up the shelves, bridges over the river and the middle pool
	Architecture.torii(
		folder,
		CFrame.new(171, Kit.ground(171, -30), -30) * EAST * CFrame.Angles(0, 0.2, 0),
		{ width = 17, height = 20, crest = SKIN.spiritGlow }
	)
	Architecture.torii(
		folder,
		CFrame.new(243, 13, -51.6) * EAST,
		{ width = 15, height = 17, stone = true }
	)
	Architecture.stairs(folder, CFrame.new(248, 13, -52) * EAST, 13, 13.1, 15, SHRINE, true)
	Architecture.stairs(folder, CFrame.new(286, 26, 36) * EAST, 13, 18.1, 18, SHRINE, true)
	Architecture.bridge(
		folder,
		Vector3.new(146, 12.2, 25),
		Vector3.new(153, 12.4, 58),
		{ width = 9, rise = 3.4, timber = true, masonry = SHRINE, segments = 10 }
	)
	Architecture.bridge(
		folder,
		Vector3.new(272, 26.4, -26),
		Vector3.new(272, 26.4, 19),
		{ width = 8, rise = 3.6, timber = true, masonry = SHRINE, segments = 12 }
	)

	-- the first resonance pad stands in the pool, reached by stones; the second waits above the middle fall
	steppingStones(
		folder,
		{ { 211, -27 }, { 214, -19.5 }, { 217, -12 }, { 221, -4.5 }, { 224, 3 } },
		9,
		2
	)
	Interactives.resonancePad(folder, CFrame.new(227, 9.4, 13), SKIN.spiritGlow, "Tide Pavilion")
	steppingStones(folder, { { 226, 24 }, { 222, 32 } }, 9, 2)
	Interactives.resonancePad(folder, CFrame.new(318, 43.8, 22), SKIN.spiritGlow, "Tide Pavilion")

	-- the Tide Pavilion
	local pavilion = CFrame.new(280, 26.2, -66) * CFrame.Angles(0, math.pi, 0)
	Buildings.pavilion(
		folder,
		pavilion,
		{ width = 24, depth = 20, height = 13, roof = SKIN.roofTeal, walls = true, rise = 9 }
	)
	Interactives.gate(
		folder,
		"Tide Pavilion",
		"TIDE PAVILION",
		pavilion * CFrame.new(0, 1.35, -10),
		22.6,
		11.6,
		SKIN.spiritGlow,
		2
	)
	-- inside: a basin of held water and the moon mirror
	local basin = pavilion * CFrame.new(0, 1.3, 3)
	Kit.drum(folder, "BasinFoot", basin, 0.9, 9, SKIN.stoneDark)
	Kit.drum(folder, "BasinWall", basin * CFrame.new(0, 0.9, 0), 1, 7.8, SKIN.stoneLight)
	local mirror = Kit.drum(
		folder,
		"BasinWater",
		basin * CFrame.new(0, 1.92, 0),
		0.12,
		6.8,
		SKIN.spiritGlow,
		TRIM
	)
	mirror.Transparency = 0.35
	Kit.light(mirror, SKIN.spiritGlow.color, 3.2, 34)
	for i = 0, 11 do
		local at = basin * CFrame.Angles(0, i * math.pi / 6, 0) * CFrame.new(0, 7, -3.4)
		box(
			folder,
			"MoonMirror",
			basin * CFrame.new(0, 7, 5.4) * CFrame.Angles(0, 0, i * math.pi / 6),
			0,
			3.1,
			0,
			1.75,
			0.5,
			0.5,
			SKIN.bronze,
			TRIM
		)
		if i % 3 == 0 then
			box(folder, "Droplet", at, 0, 0, 0, 0.3, 0.3, 0.3, SKIN.spiritGlow, TRIM)
		end
	end
	Interactives.beacon(
		folder,
		"TidePavilion",
		pavilion * CFrame.new(8, 1.35, 5),
		SKIN.spiritGlow,
		SHRINE
	)

	-- lanterns over the river and on the pool
	Architecture.lanternRope(
		folder,
		Vector3.new(140, 25, 28),
		Vector3.new(160, 25, 57),
		4,
		3,
		SKIN.warmGlow
	)
	for _, spot in { { 140, 28 }, { 160, 57 } } do
		Kit.drum(
			folder,
			"RopePost",
			Kit.stand(spot[1], spot[2], 0, 1),
			26.5 - Kit.ground(spot[1], spot[2]),
			1,
			SKIN.woodDark
		)
	end
	for _, spot in
		{
			{ 207, -4 },
			{ 213, 10 },
			{ 236, -10 },
			{ 240, 12 },
			{ 216, 22 },
			{ 180, 26 },
			{ 160, 37 },
			{ 134, 43 },
		}
	do
		floatingLantern(folder, spot[1], spot[2], WorldShape.RIVER_LEVEL)
	end

	Interactives.updraft(folder, 326, 44.2, 27, 4.5, 27, 52)
	Interactives.launchPad(
		folder,
		240,
		Kit.ground(240, 42) + 0.3,
		42,
		Vector3.new(276, 26.3, 34),
		9
	)
	Interactives.beacon(folder, "SpiritPool", Kit.stand(190, -18, -90), SKIN.spiritGlow, SHRINE)
	Interactives.beacon(folder, "Source", Kit.stand(362, 14, 90), SKIN.spiritGlow, SHRINE)

	for _, spot in
		{
			{ 184, -20 },
			{ 200, -31 },
			{ 232, -41 },
			{ 266, -42 },
			{ 268, 30 },
			{ 290, 24 },
			{ 312, 4 },
			{ 206, 44 },
		}
	do
		Props.stoneLantern(
			folder,
			Kit.stand(spot[1], spot[2], spot[1]),
			1,
			SKIN.spiritGlow,
			spot[1] % 3 ~= 0
		)
	end
	Architecture.guardian(
		folder,
		CFrame.new(262, 26, -24) * CFrame.Angles(0, math.pi / 2, 0),
		17,
		SHRINE,
		SKIN.spiritGlow
	)
	Architecture.guardian(
		folder,
		CFrame.new(262, 26, 22) * CFrame.Angles(0, math.pi / 2, 0),
		17,
		SHRINE,
		SKIN.spiritGlow
	)
	Props.crackedWall(folder, Kit.stand(196, -48, 20, 0.4), 10, 6, SHRINE)
	Props.dummy(folder, Kit.stand(180, -44, 150))
	Props.dummy(folder, Kit.stand(222, -58, 170))
	Props.boulder(folder, Kit.stand(206, 40, 0, 0.8), 6, SKIN.rock)

	for i, spot in
		{
			{ 186, 46, 30, 1 },
			{ 196, -22, 24, 2 },
			{ 228, 57, 28, 2 },
			{ 254, -30, 25, 1 },
			{ 270, 52, 30, 1 },
			{ 268, -88, 27, 3 },
			{ 298, -40, 25, 1 },
			{ 308, -34, 26, 3 },
			{ 330, 46, 24, 1 },
			{ 350, 26, 27, 2 },
			{ 352, -40, 28, 1 },
			{ 220, -76, 31, 3 },
			{ 178, 8, 23, 3 },
		}
	do
		local willow = spot[4] == 2
		Flora.tree(folder, spot[1], spot[2], {
			height = spot[3],
			spread = spot[3] * (if willow then 0.44 else 0.5),
			tone = if willow then Flora.JADE elseif spot[4] == 3 then Flora.BLOSSOM else Flora.MAPLE,
			curtains = willow,
			branches = if willow then 6 else 5,
			petals = i % 2 == 0,
			bark = if spot[4] == 3 then SKIN.barkPale else nil,
		})
	end
	-- reeds along the banks, ivy down the shelf faces
	for i = 0, 27 do
		local angle = i * 0.4 + 1.1
		local x, z = 224 + math.cos(angle) * 35.5, 4 + math.sin(angle) * 35.5
		if x < 250 and math.abs(z + 27) > 7 then
			Flora.grass(folder, x, z, 4.6, Flora.JADE)
		end
	end
	for _, spot in
		{
			{ 256, 25.4, 14 },
			{ 256, 25.4, -24 },
			{ 297, 43.4, 12 },
			{ 297, 43.4, -28 },
			{ 336, 63.4, 6 },
		}
	do
		Flora.ivy(
			folder,
			CFrame.new(spot[1] - 0.8, spot[2], spot[3]) * CFrame.Angles(0, math.pi / 2, 0),
			9,
			11
		)
	end
end

return Cascades
