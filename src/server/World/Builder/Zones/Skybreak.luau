--!strict
--[[
	Skybreak Cliffs and the Shattered Spire (north): three cliff faces, 26 to 28 studs each, up to the Sky Duel
	Plateau at y = 95. Three ways up: broken ledges (9 to 10 studs apart: past a single jump, inside a double),
	the old stairways, and the wind.
]]

local Architecture = require("../Architecture")
local Buildings = require("../Buildings")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")

local SKIN = Kit.SKIN
local CLIFF = Architecture.CLIFF
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

local EAST = CFrame.Angles(0, -math.pi / 2, 0)
local WEST = CFrame.Angles(0, math.pi / 2, 0)

local Skybreak = {}

-- A masonry shelf standing out of the cliff on corbels: a rung of the double-jump climb.
local function ledge(
	folder: Instance,
	x: number,
	top: number,
	z: number,
	width: number,
	depth: number
)
	local at = CFrame.new(x, top, z)
	box(folder, "ClimbLedge", at, 0, -0.6, 0, width, 1.2, depth, CLIFF.trim)
	box(folder, "LedgeCore", at, 0, -1.9, -0.8, width * 0.86, 1.5, depth * 0.8, CLIFF.body)
	for _, side in { -1, 1 } do
		box(
			folder,
			"LedgeCorbel",
			at * CFrame.new(side * width * 0.3, -3.6, -depth * 0.2) * CFrame.Angles(-0.35, 0, 0),
			0,
			0,
			0,
			1.3,
			3.4,
			depth * 0.55,
			CLIFF.dark,
			{ solid = false, shadow = true }
		)
	end
	box(folder, "LedgeRune", at, 0, 0.05, 0, width * 0.36, 0.1, 0.3, SKIN.windGlow, TRIM)
	Architecture.overgrow(folder, at, width, depth, SKIN.moss, 1)
end

-- One flight along the foot of a cliff face, ending in a landing that joins the shelf behind it.
local function flight(
	folder: Instance,
	x: number,
	base: number,
	z: number,
	run: number,
	rise: number,
	heading: number,
	landing: number
)
	local turn = if heading > 0 then EAST else WEST
	Architecture.stairs(folder, CFrame.new(x, base, z) * turn, 9, rise, run, CLIFF, true)
	local lx = x + heading * (run + 6)
	box(
		folder,
		"StairLanding",
		CFrame.new(lx, base + rise, z - landing / 2 + 4.5),
		0,
		-rise / 2 - 1.02,
		0,
		12,
		rise + 2,
		landing,
		CLIFF.body
	)
	box(
		folder,
		"StairLandingTop",
		CFrame.new(lx, base + rise, z - landing / 2 + 4.5),
		0,
		-0.1,
		0,
		12.6,
		0.36,
		landing + 0.6,
		CLIFF.trim
	)
	box(
		folder,
		"LandingPost",
		CFrame.new(lx + heading * 5.4, base + rise, z + 3.8),
		0,
		1.6,
		0,
		1.8,
		3.6,
		1.8,
		CLIFF.trim
	)
end

local function court(folder: Instance)
	local x, z, y = 0, -330, 94.6
	Kit.drum(folder, "SkyCourtBed", CFrame.new(x, y - 7, z), 6.7, 78, CLIFF.dark, GROUND)
	for band = 0, 4 do
		local radius = 7.6 + band * 6
		Kit.ring(folder, "SkyFlag", {
			x = x,
			z = z,
			radius = radius,
			depth = 5.7,
			top = y + band % 2 * Kit.BAND,
			step = Kit.STEP,
			height = 0.9,
			segments = math.max(8, math.floor(math.pi * radius / 7 + 0.5) * 2),
			overlap = -0.5,
		}, if band % 2 == 0 then SKIN.flag else SKIN.granite, GROUND)
	end
	Kit.drum(folder, "SkyHeart", CFrame.new(x, y - 0.6, z), 0.62, 9.4, SKIN.stoneLight, GROUND)
	for i = 0, 7 do
		local spoke = CFrame.new(x, y, z) * CFrame.Angles(0, i * math.pi / 4, 0)
		box(folder, "WindRune", spoke, 0, 0.07, -3, 0.24, 0.08, 2.4, SKIN.windGlow, TRIM)
		box(
			folder,
			"WindRune",
			spoke * CFrame.new(0, 0.07, -26.4) * CFrame.Angles(0, 0.5, 0),
			0,
			0,
			0,
			0.24,
			0.08,
			5,
			SKIN.windGlow,
			TRIM
		)
	end
	Kit.ring(folder, "SkyKerb", {
		x = x,
		z = z,
		radius = 37,
		depth = 2.2,
		top = y + 0.7,
		height = 1.8,
		segments = 48,
		skip = function(degrees)
			return Kit.bearingGap(degrees, 90) < 24
		end,
	}, SKIN.stoneLight, nil)
	-- broken monoliths frame the court; the south stays open to the whole world below
	for i = 0, 11 do
		local degrees = i * 30
		if Kit.bearingGap(degrees, 90) > 40 then
			local angle = math.rad(degrees)
			local at = CFrame.new(x + math.cos(angle) * 40.5, y - 1, z + math.sin(angle) * 40.5)
				* CFrame.Angles(0, -angle + math.pi / 2, 0)
			local tall = 13 + (i * 7) % 11
			local lean = at * CFrame.Angles(Kit.random(-0.07, 0.07), 0, Kit.random(-0.07, 0.07))
			box(folder, "MonolithFoot", at, 0, 0.8, 0, 7, 3, 5, CLIFF.dark)
			box(folder, "Monolith", lean, 0, tall / 2, 0, 4.8, tall, 2.8, CLIFF.body)
			box(
				folder,
				"MonolithEdge",
				lean,
				-2.1,
				tall * 0.48,
				0,
				0.8,
				tall * 0.9,
				3.2,
				CLIFF.trim,
				TRIM
			)
			box(
				folder,
				"MonolithEdge",
				lean,
				2.1,
				tall * 0.44,
				0,
				0.8,
				tall * 0.8,
				3.2,
				CLIFF.trim,
				TRIM
			)
			for r = 1, 3 do
				box(
					folder,
					"MonolithRune",
					lean,
					(r % 2 - 0.5) * 0.9,
					tall * (0.3 + 0.14 * r),
					0,
					1.3,
					0.24,
					3,
					SKIN.windGlow,
					TRIM
				)
			end
			box(
				folder,
				"MonolithBreak",
				lean * CFrame.new(0.5, tall, 0) * CFrame.Angles(0.1, 0.3, 0.35),
				0,
				0,
				0,
				3.8,
				2.4,
				2.5,
				CLIFF.body,
				TRIM
			)
		end
	end
end

function Skybreak.build(root: Instance)
	local folder = Kit.folder(root, "SkybreakCliffs")

	Architecture.torii(
		folder,
		CFrame.new(0, 14, -186),
		{ width = 23, height = 27, broken = true, crest = SKIN.windGlow }
	)
	for _, side in { -1, 1 } do
		Architecture.banner(
			folder,
			Kit.stand(side * 18, -190, 90 - side * 90),
			21,
			Color3.fromRGB(70, 86, 148),
			SKIN.bronze
		)
		Architecture.guardian(
			folder,
			CFrame.new(side * 27, 14, -194) * CFrame.Angles(0, math.pi, 0),
			19,
			CLIFF,
			SKIN.windGlow
		)
	end

	-- first face, 14 to 40: ledges east of the gate
	ledge(folder, 12, 23.5, -201.5, 11, 8)
	ledge(folder, 25, 32.5, -204, 10, 8)
	-- second face, 40 to 67: ledges to the west
	ledge(folder, -14, 49.5, -239.5, 11, 8)
	ledge(folder, -27, 58.8, -242, 10, 8)
	-- third face, 67 to 95: a broken bridge floats up to the plateau
	Buildings.floatingSpan(folder, CFrame.new(10, 76.5, -270) * CFrame.Angles(0, 0.3, 0), 12, 8)
	Buildings.floatingSpan(folder, CFrame.new(23, 86, -276) * CFrame.Angles(0, -0.5, 0), 12, 8)
	-- the old crossing east of the plateau, for those who trust the wind
	Buildings.floatingSpan(folder, CFrame.new(52, 78, -262) * CFrame.Angles(0, 1.1, 0), 14, 8)
	Buildings.floatingSpan(folder, CFrame.new(70, 87, -282) * CFrame.Angles(0, 0.4, 0), 13, 8)

	-- the stairways, one flight at the foot of each face
	flight(folder, -104, 14, -199, 36, 26, 1, 18)
	flight(folder, 84, 40, -238, 36, 27, -1, 18)
	flight(folder, -88, 67, -276, 38, 28, 1, 18)

	Interactives.updraft(folder, 46, Kit.ground(46, -194) + 0.2, -194, 5, 36, 56)
	Interactives.updraft(folder, -52, Kit.ground(-52, -230) + 0.2, -230, 5, 36, 56)
	Interactives.updraft(folder, 58, Kit.ground(58, -264) + 0.2, -270, 5, 40, 60)

	court(folder)
	Buildings.spire(folder, CFrame.new(62, 93, -352), 92, 19, SKIN.windGlow)
	Architecture.torii(
		folder,
		CFrame.new(0, 94, -291),
		{ width = 20, height = 21, stone = true, crest = SKIN.windGlow }
	)
	for i, spot in
		{ { -30, -296 }, { 30, -296 }, { -46, -318 }, { 46, -322 }, { -70, -258 }, { 40, -222 } }
	do
		Architecture.banner(
			folder,
			Kit.stand(spot[1], spot[2], i * 35, 0.5),
			18,
			if i % 2 == 0 then Color3.fromRGB(196, 204, 226) else Color3.fromRGB(70, 86, 148),
			SKIN.bronze
		)
	end
	-- cloud drifting past the edge of the plateau
	for _, spot in { { -78, 84, -306 }, { 84, 82, -310 }, { 0, 78, -286 }, { -40, 58, -246 } } do
		Kit.emitter(
			Kit.anchor(
				folder,
				"CloudBank",
				CFrame.new(spot[1], spot[2], spot[3]),
				Vector3.new(50, 6, 26)
			),
			"Cloud",
			{
				texture = "smoke_main.dds",
				colors = { Color3.fromRGB(250, 232, 222), Color3.fromRGB(196, 200, 226) },
				sizes = { 12, 20, 24 },
				alpha = { 1, 0.86, 1 },
				rate = 1.6,
				life = { 9, 14 },
				speed = { 1, 2.4 },
				spread = 80,
				push = Vector3.new(0.35, 0.02, 0.1),
				spin = 5,
			}
		)
	end

	Interactives.beacon(
		folder,
		"SkyCourt",
		CFrame.new(-28, 94.6, -346) * CFrame.Angles(0, math.pi, 0),
		SKIN.windGlow,
		CLIFF
	)
	Interactives.beacon(folder, "CliffShrine", Kit.stand(-72, -270, 180), SKIN.windGlow, CLIFF)

	Props.pillar(folder, CFrame.new(-20, 94.5, -318), 8, 2.4, CLIFF)
	Props.pillar(folder, CFrame.new(20, 94.5, -342), 8, 2.4, CLIFF)
	Props.boulder(folder, Kit.stand(-34, -190, 0, 0.6), 7, SKIN.rock)
	Props.boulder(folder, Kit.stand(30, -258, 0, 0.6), 6, SKIN.rock)
	Props.boulder(folder, Kit.stand(-10, -222, 0, 0.6), 5.5, SKIN.rock)
	Props.stoneLantern(folder, Kit.stand(-8, -262), 1.05, SKIN.windGlow, true, CLIFF)
	Props.stoneLantern(folder, Kit.stand(12, -226), 1.05, SKIN.windGlow, true, CLIFF)
	Props.crackedWall(folder, Kit.stand(44, -226, 15, 0.4), 10, 6.5, CLIFF)
	Props.dummy(folder, CFrame.new(-10, 94.6, -346) * CFrame.Angles(0, math.pi, 0))
	Props.dummy(folder, CFrame.new(10, 94.6, -346) * CFrame.Angles(0, math.pi, 0))

	for i, spot in
		{
			{ -48, -186 },
			{ 70, -190 },
			{ -90, -222 },
			{ 88, -222 },
			{ -30, -272 },
			{ 86, -262 },
			{ -58, -340 },
			{ -48, -362 },
			{ 30, -364 },
		}
	do
		if i % 3 == 0 then
			Flora.tree(folder, spot[1], spot[2], {
				height = 20,
				spread = 11,
				tone = Flora.GINKGO,
				lean = 8,
				turn = 20,
				petals = i % 2 == 0,
			})
		else
			Flora.pine(folder, spot[1], spot[2], 24 + i % 4 * 3, 5)
		end
	end
	for _, spot in
		{
			{ -22, 39.4, -206 },
			{ 40, 39.4, -206 },
			{ 6, 66.4, -244.6 },
			{ 46, 66.4, -244.6 },
			{ -16, 94, -282.6 },
			{ 40, 94, -282.6 },
		}
	do
		Flora.ivy(
			folder,
			CFrame.new(spot[1], spot[2], spot[3]) * CFrame.Angles(0, math.pi, 0),
			10,
			14
		)
	end
end

return Skybreak
