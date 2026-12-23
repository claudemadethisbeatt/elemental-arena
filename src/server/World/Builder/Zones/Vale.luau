--!strict
--[[
	Lantern Vale (far south, behind the Colosseum): terraced fields round a village green, lanterns strung from its mast,
	and the old ginkgo on the hill above. Its scarecrows are for hitting.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("../Architecture")
local Buildings = require("../Buildings")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local SKIN = Kit.SKIN
local SHRINE = Architecture.SHRINE
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local DETAIL = { solid = false, shadow = true } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

local Vale = {}

-- A market stall: a counter under a striped awning. The frame's -Z is the side people buy from.
local function stall(folder: Instance, frame: CFrame, cloth: Color3)
	box(folder, "StallCounter", frame, 0, 1.4, -1.2, 7, 2.8, 1.6, SKIN.wood)
	box(folder, "StallTop", frame, 0, 2.95, -1.3, 7.6, 0.3, 2.2, SKIN.woodDark, TRIM)
	for _, x in { -3.6, 3.6 } do
		Kit.drum(
			folder,
			"StallPost",
			frame * CFrame.new(x, -0.4, -1.9),
			7.4,
			0.5,
			SKIN.woodDark,
			DETAIL
		)
		Kit.drum(folder, "StallPost", frame * CFrame.new(x, -0.4, 2), 9, 0.5, SKIN.woodDark, DETAIL)
	end
	for i = -2, 2 do
		box(
			folder,
			"StallAwning",
			frame * CFrame.new(i * 1.7, 7.7, -0.2) * CFrame.Angles(-0.32, 0, 0),
			0,
			i % 2 * 0.03,
			0,
			1.74,
			0.16,
			6.4,
			if i % 2 == 0 then Kit.cloth(cloth) else SKIN.paper,
			DETAIL
		)
	end
end

local function green(folder: Instance)
	local g = WorldShape.GREEN
	local middle = CFrame.new(g.x, g.top, g.z)
	Kit.ring(folder, "GreenPaving", {
		x = g.x,
		z = g.z,
		radius = 8,
		depth = 4.6,
		top = g.top + 0.1,
		height = 0.8,
		segments = 16,
	}, SKIN.flagWarm, GROUND)
	Kit.drum(folder, "MastFoot", middle * CFrame.new(0, -0.6, 0), 2, 6, SKIN.stoneDark)
	Kit.drum(folder, "MastStep", middle * CFrame.new(0, 1.4, 0), 0.6, 4.4, SKIN.stoneLight)
	Kit.drum(folder, "Mast", middle * CFrame.new(0, 2, 0), 19, 1.3, SKIN.lacquer)
	Kit.drum(folder, "MastCap", middle * CFrame.new(0, 21, 0), 0.9, 2.2, SKIN.bronze, TRIM)
	for i = 0, 5 do
		-- posts stand clear of the road, which crosses the green from east to west
		local degrees = 30 + i * 60
		local out = middle * CFrame.Angles(0, -math.rad(degrees), 0) * CFrame.new(23, 0, 0)
		Kit.drum(folder, "RopePost", out * CFrame.new(0, -1, 0), 11.5, 0.9, SKIN.woodDark)
		Architecture.lanternRope(
			folder,
			(middle * CFrame.new(0, 20, 0)).Position,
			(out * CFrame.new(0, 10, 0)).Position,
			3,
			2.2,
			SKIN.warmGlow
		)
	end
	Interactives.beacon(folder, "LanternGreen", CFrame.new(0, g.top, 495), SKIN.warmGlow, SHRINE)
	stall(
		folder,
		middle * CFrame.new(-15, 0, -14) * CFrame.Angles(0, math.rad(-135), 0),
		Color3.fromRGB(196, 72, 48)
	)
	stall(
		folder,
		middle * CFrame.new(15, 0, -14) * CFrame.Angles(0, math.rad(135), 0),
		Color3.fromRGB(58, 116, 122)
	)
	stall(
		folder,
		middle * CFrame.new(-17, 0, 13) * CFrame.Angles(0, math.rad(-50), 0),
		Color3.fromRGB(206, 158, 62)
	)
end

function Vale.build(root: Instance)
	local folder = Kit.folder(root, "LanternVale")
	green(folder)
	Architecture.torii(
		folder,
		CFrame.new(0, Kit.ground(0, 438) - 0.3, 438),
		{ width = 18, height = 19, crest = SKIN.warmGlow }
	)
	-- the two houses on the second terrace, open to the green
	for _, side in { -1, 1 } do
		Buildings.pavilion(
			folder,
			Kit.stand(side * 50, 502, side * 28),
			{ width = 19, depth = 13, height = 11, roof = SKIN.roof, walls = true, rise = 7.5 }
		)
		Props.barrel(folder, Kit.stand(side * 66, 500), 1)
		Props.urn(folder, Kit.stand(side * 67, 504), 1, Color3.fromRGB(150, 84, 52))
	end

	-- the hill of the old tree, with a prayer rope and what somebody hid behind it
	local hill = WorldShape.GINKGO_HILL
	Flora.tree(folder, hill.x, hill.z - 3, {
		height = 46,
		spread = 27,
		tone = Flora.GINKGO,
		lean = 5,
		turn = 90,
		petals = true,
	})
	Interactives.beacon(
		folder,
		"OldGinkgo",
		CFrame.new(hill.x + 8, hill.top, hill.z + 6) * CFrame.Angles(0, math.rad(90), 0),
		SKIN.goldGlow,
		SHRINE
	)

	-- field walls along the terrace edges, broken where people have always climbed through
	for _, run in { { -128, -82, 476 }, { 82, 128, 476 }, { -112, -70, 512 }, { 70, 112, 512 } } do
		local a = Vector3.new(run[1], Kit.ground(run[1], run[3]) - 0.6, run[3])
		local b = Vector3.new(run[2], Kit.ground(run[2], run[3]) - 0.6, run[3])
		Architecture.wall(folder, a, b, 3.9, 1.6, SHRINE, true)
	end
	-- scarecrows
	Props.dummy(folder, Kit.stand(-84, 466, 20))
	Props.dummy(folder, Kit.stand(84, 502, 200))
	Props.dummy(folder, Kit.stand(-92, 534, 160))
	Props.barricade(folder, Kit.stand(96, 466, 10, 0.3), 9)
	Props.boulder(folder, Kit.stand(-118, 540, 0, 0.7), 6, SKIN.rock)

	-- over the Colosseum's shoulder and down on to the first terrace
	Interactives.launchPad(
		folder,
		66,
		Kit.ground(66, 372) + 0.2,
		372,
		Vector3.new(26, Kit.ground(26, 452), 452),
		18
	)

	-- standing grain in rows, and the trees between the fields
	local x = -132
	while x <= 132 do
		for _, z in { 462, 498, 534 } do
			local at = x + Kit.random(-1.5, 1.5)
			if WorldShape.isOpenGround(at, z, 4) and math.abs(at) > 72 then
				Flora.grass(folder, at, z + Kit.random(-5, 5), Kit.random(3, 4.4), Flora.GINKGO)
			end
		end
		x += 6
	end
	for i, spot in
		{ { -140, 486 }, { 142, 492 }, { -70, 548 }, { 72, 546 }, { -66, 440 }, { 118, 540 } }
	do
		Flora.tree(folder, spot[1], spot[2], {
			height = 20 + i % 3 * 3,
			spread = 12,
			tone = if i % 2 == 0 then Flora.MAPLE else Flora.GINKGO,
			petals = i % 3 == 0,
			branches = 3,
			tufts = 4,
		})
	end
end

return Vale
