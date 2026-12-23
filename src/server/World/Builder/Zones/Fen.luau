--!strict
--[[
	The Whispering Fen (south-east): knee-deep water between hummocks, boardwalks on stilts, a lantern-keeper's
	village and a drowned watcher. The boardwalks are the quick way; the water is the quiet one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("../Architecture")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local SKIN = Kit.SKIN
local BOG = Architecture.BOG
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local DETAIL = { solid = false, shadow = true } :: Kit.Options

local DECK = 12.4 -- height of every boardwalk's top

local Fen = {}

-- A straight run of boardwalk with uneven planks, stringers and piles down to the mud.
local function boardwalk(
	folder: Instance,
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	width: number
)
	local from, to = Vector3.new(x0, DECK, z0), Vector3.new(x1, DECK, z1)
	local length = (to - from).Magnitude
	local frame = CFrame.lookAt(from, to)
	-- one unbroken deck to walk on; the loose planks above it are only for the eye
	box(folder, "Boardwalk", frame, 0, -0.4, -length / 2, width, 0.8, length, SKIN.wood)
	local planks = math.floor(length / 2.1)
	for i = 0, planks - 1 do
		box(
			folder,
			"Plank",
			frame,
			Kit.random(-0.25, 0.25),
			0.02 + i % 3 * 0.015,
			-(i + 0.5) * length / planks,
			width + Kit.random(0.2, 1),
			0.12,
			length / planks - 0.22,
			if i % 4 == 0 then SKIN.woodDark else SKIN.wood,
			TRIM
		)
	end
	local piles = math.max(2, math.floor(length / 9))
	for i = 0, piles do
		for _, side in { -1, 1 } do
			local foot = frame * CFrame.new(side * (width / 2 + 0.1), 0, -length * i / piles)
			local bed = Kit.ground(foot.X, foot.Z) - 2
			local tall = DECK - bed + (if (i + side) % 2 == 0 then 1.6 else 0.5)
			Kit.drum(
				folder,
				"Pile",
				CFrame.new(foot.X, bed, foot.Z),
				tall,
				0.9,
				SKIN.woodDark,
				DETAIL
			)
		end
	end
end

-- A reed-roofed hut on stilts, its porch level with the boardwalk. The frame's -Z is the door.
local function hut(folder: Instance, x: number, z: number, degrees: number)
	local frame = CFrame.new(x, DECK, z) * CFrame.Angles(0, math.rad(degrees), 0)
	box(folder, "HutFloor", frame, 0, -0.5, 0, 15, 1, 17, SKIN.wood)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local foot = frame * CFrame.new(sx * 6.8, 0, sz * 7.8)
			local bed = Kit.ground(foot.X, foot.Z) - 2
			Kit.drum(
				folder,
				"Stilt",
				CFrame.new(foot.X, bed, foot.Z),
				DECK - bed + 9.4,
				1.1,
				SKIN.woodDark
			)
		end
	end
	local room = frame * CFrame.new(0, 0, 2.5)
	box(folder, "HutBack", room, 0, 3.95, 5, 12, 8, 0.6, SKIN.wood)
	for _, side in { -1, 1 } do
		box(folder, "HutSide", room, side * 5.8, 4, 0, 0.6, 8, 10, SKIN.wood)
		box(folder, "HutFront", room, side * 4.2, 3.9, -5, 3.8, 8, 0.6, SKIN.wood)
		box(folder, "WallRail", room, side * 6.15, 2.6, 0, 0.3, 0.5, 10.4, SKIN.woodDark, TRIM)
		box(folder, "WallRail", room, side * 6.15, 6, 0, 0.3, 0.5, 10.4, SKIN.woodDark, TRIM)
	end
	box(folder, "Lintel", room, 0, 7.6, -5.05, 5, 0.9, 0.8, SKIN.woodDark, DETAIL)
	Architecture.roof(folder, room * CFrame.new(0, 8.6, -0.6), {
		width = 15,
		depth = 16,
		rise = 6,
		tile = SKIN.rope,
		ribs = false,
	})
	Architecture.lantern(
		folder,
		(room * CFrame.new(3.6, 8, -7)).Position,
		0.8,
		1.2,
		SKIN.fenGlow,
		true
	)
	box(folder, "Cot", room, -3.6, 0.9, 2.4, 3, 0.9, 6, SKIN.woodDark)
	box(
		folder,
		"CotCloth",
		room,
		-3.6,
		1.42,
		2.4,
		2.8,
		0.2,
		5.8,
		Kit.cloth(Color3.fromRGB(96, 108, 88)),
		TRIM
	)
	Props.barrel(folder, room * CFrame.new(3.8, 0, 3), 0.85)
end

local function lilies(folder: Instance, x: number, z: number)
	for i = 0, 4 do
		local angle = i * 1.4 + x
		local at = Vector3.new(
			x + math.cos(angle) * (1 + i * 0.9),
			WorldShape.FEN_LEVEL + 0.04 + i * 0.02,
			z + math.sin(angle) * (1 + i * 0.9)
		)
		if Kit.ground(at.X, at.Z) < WorldShape.FEN_LEVEL - 0.7 then
			Kit.drum(folder, "LilyPad", CFrame.new(at), 0.08, Kit.random(1.6, 3), SKIN.moss, TRIM)
			if i % 3 == 0 then
				Kit.ball(
					folder,
					"LilyBud",
					at + Vector3.new(0, 0.4, 0),
					0.7,
					Kit.cloth(Color3.fromRGB(228, 196, 206)),
					TRIM
				)
			end
		end
	end
end

local function driftingLantern(folder: Instance, x: number, z: number)
	local model = Kit.model(folder, "FloatingLantern")
	local at = CFrame.new(x, WorldShape.FEN_LEVEL, z)
	box(model, "LanternRaft", at, 0, 0.14, 0, 1.9, 0.24, 1.9, SKIN.woodDark, TRIM)
	local core = box(model, "LanternCore", at, 0, 0.95, 0, 1.1, 1.4, 1.1, SKIN.fenGlow, TRIM)
	core.Transparency = 0.15
	box(model, "LanternRim", at, 0, 1.7, 0, 1.4, 0.16, 1.4, SKIN.woodDark, TRIM)
	Kit.light(core, SKIN.fenGlow.color, 1.1, 14)
	model:SetAttribute("Amount", 0.3)
	model:SetAttribute("Phase", Kit.random(0, 6))
	Kit.tag(model, WorldConfig.TAGS.float)
end

function Fen.build(root: Instance)
	local folder = Kit.folder(root, "WhisperingFen")

	Architecture.torii(
		folder,
		Kit.stand(208, 228, -45),
		{ width = 15, height = 17, crest = SKIN.fenGlow }
	)
	Interactives.sign(
		folder,
		Kit.stand(196, 198, 135),
		"WHISPERING FEN",
		"keep to the boards after dark"
	)

	-- the walk: in from the road, a crossroads, and three arms
	Architecture.stairs(
		folder,
		CFrame.new(260, 10, 276) * CFrame.Angles(0, math.rad(-135), 0),
		8,
		2.32,
		6,
		BOG,
		false
	)
	boardwalk(folder, 264, 280, 318, 324, 8)
	boardwalk(folder, 320, 320, 372, 292, 7)
	boardwalk(folder, 320, 330, 306, 394, 7)
	boardwalk(folder, 324, 326, 384, 372, 7)
	Kit.drum(folder, "Crossing", CFrame.new(320, DECK - 0.92, 325), 0.96, 22, SKIN.wood)
	for i = 0, 7 do
		local at = CFrame.new(320, DECK, 325)
			* CFrame.Angles(0, i * math.pi / 4 + 0.39, 0)
			* CFrame.new(0, 0, -10.4)
		if i % 2 == 0 then
			Kit.drum(folder, "CrossingPost", at * CFrame.new(0, -6, 0), 14, 0.8, SKIN.woodDark)
			Architecture.lantern(
				folder,
				(at * CFrame.new(0, 7.6, 0.9)).Position,
				0.4,
				1.3,
				SKIN.fenGlow,
				i % 4 == 0
			)
			box(folder, "CrossingArm", at, 0, 7.6, 0.6, 0.35, 0.35, 1.8, SKIN.woodDark, TRIM)
		end
	end
	hut(folder, 382, 287, 62)
	hut(folder, 304, 406, 170)
	hut(folder, 395, 381, -128)

	-- the drowned watcher: a guardian sunk to the chest, tilted, with the marsh growing over it
	Architecture.guardian(
		folder,
		CFrame.new(352, 1.5, 336) * CFrame.Angles(0, 2.4, 0) * CFrame.Angles(0.12, 0, 0.16),
		30,
		BOG,
		SKIN.fenGlow
	)
	for _, side in { -1, 1 } do
		Architecture.pillar(
			folder,
			Kit.stand(352 + side * 15, 336 - side * 8, 20, 1),
			{ height = 15, width = 2.6, masonry = BOG, broken = side < 0, growth = SKIN.moss }
		)
	end

	-- a sunken boat
	local boat = CFrame.new(284, WorldShape.FEN_LEVEL - 0.6, 356) * CFrame.Angles(0.06, 0.8, 0.2)
	box(folder, "BoatKeel", boat, 0, 0, 0, 3.4, 0.5, 13, SKIN.woodDark)
	for _, side in { -1, 1 } do
		box(
			folder,
			"BoatSide",
			boat * CFrame.new(side * 2, 1, 0) * CFrame.Angles(0, 0, side * -0.4),
			0,
			0,
			0,
			0.4,
			2.4,
			12.4,
			SKIN.wood
		)
		for i = 0, 3 do
			box(
				folder,
				"BoatRib",
				boat * CFrame.new(side * 1.8, 0.9, -4.5 + i * 3) * CFrame.Angles(0, 0, side * -0.4),
				0,
				0,
				0,
				0.5,
				2.2,
				0.4,
				SKIN.woodDark,
				TRIM
			)
		end
	end

	Interactives.beacon(folder, "FenCrossing", CFrame.new(320, DECK, 325), SKIN.fenGlow, BOG)
	Interactives.beacon(folder, "DrownedWatcher", Kit.stand(398, 334, 90), SKIN.fenGlow, BOG)

	for i, spot in
		{
			{ 276, 316, 27 },
			{ 340, 290, 30 },
			{ 300, 352, 25 },
			{ 350, 372, 32 },
			{ 406, 316, 28 },
			{ 268, 370, 26 },
			{ 336, 420, 30 },
			{ 402, 420, 27 },
			{ 286, 260, 24 },
			{ 416, 356, 26 },
		}
	do
		Flora.tree(folder, spot[1], spot[2], {
			height = spot[3],
			spread = spot[3] * 0.46,
			tone = Flora.FEN,
			curtains = true,
			branches = 6,
			lean = 6,
			bark = SKIN.root,
		})
		local roots = Vector3.new(spot[1], Kit.ground(spot[1], spot[2]), spot[2])
		for r = 0, 3 do
			local angle = r * 1.57 + i
			local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
			local foot = roots + out * 7
			Flora.root(folder, {
				roots + Vector3.new(0, 6, 0),
				roots + out * 4 + Vector3.new(0, 4.4, 0),
				Vector3.new(foot.X, Kit.ground(foot.X, foot.Z) - 0.5, foot.Z),
			}, 1.3)
		end
	end
	for i = 0, 11 do
		local angle = i * 0.524
		local x, z =
			324 + math.cos(angle) * (44 + i % 3 * 20), 332 + math.sin(angle) * (44 + i % 3 * 20)
		Flora.mushrooms(
			folder,
			Kit.stand(x, z, i * 40),
			2.4 + i % 4 * 1.1,
			if i % 3 == 0 then SKIN.fenGlow else nil
		)
		lilies(folder, x + 8, z - 7)
		if i % 2 == 0 and Kit.ground(x - 9, z + 6) < WorldShape.FEN_LEVEL - 0.6 then
			driftingLantern(folder, x - 9, z + 6)
		end
	end
	for i = 0, 63 do
		local angle, out = i * 2.399, 16 + i * 1.45
		local x, z = 324 + math.cos(angle) * out, 330 + math.sin(angle) * out
		local depth = WorldShape.FEN_LEVEL - Kit.ground(x, z)
		if depth > -1.4 and depth < 1.2 then
			Flora.grass(folder, x, z, Kit.random(4, 6.4), Flora.FEN)
		end
	end
	Props.barricade(folder, Kit.stand(286, 300, 45, 0.4), 8)
	Props.crackedWall(folder, Kit.stand(364, 318, 20, 0.6), 9, 6, BOG)
	Props.crackedWall(folder, Kit.stand(338, 352, 110, 0.6), 9, 6, BOG)
	Props.boulder(folder, Kit.stand(300, 306, 0, 0.6), 6, SKIN.rock)
	Props.boulder(folder, Kit.stand(374, 346, 0, 0.6), 7, SKIN.rock)
	Props.dummy(folder, Kit.stand(312, 296, 200))
	for i = 0, 3 do
		Props.urn(
			folder,
			CFrame.new(374 + i * 1.5, DECK, 282 - i * 1.2),
			0.8,
			Color3.fromRGB(96, 104, 84)
		)
	end
	for _, spot in { { 300, 14, 300 }, { 352, 14, 350 }, { 372, 14, 306 } } do
		Kit.emitter(
			Kit.anchor(
				folder,
				"Fireflies",
				CFrame.new(spot[1], spot[2], spot[3]),
				Vector3.new(46, 8, 46)
			),
			"Fireflies",
			{
				texture = "sparkles_main.dds",
				colors = { Color3.fromRGB(214, 240, 140), Color3.fromRGB(150, 214, 120) },
				sizes = { 0.1, 0.34, 0.08 },
				alpha = { 1, 0.1, 1 },
				rate = 9,
				life = { 3, 6 },
				speed = { 0.4, 1.6 },
				spread = 180,
				push = Vector3.new(0.1, 0.1, 0),
				drag = 0.4,
				glow = 1,
				lit = 0,
			}
		)
	end
end

return Fen
