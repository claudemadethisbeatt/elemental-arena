--!strict
-- Cinder Caldera and the Obsidian Forge (west): a basalt canyon in three shelves, two lava fissures, an iron
-- duel bridge across it, three kilns, and the Forge Sanctum behind its seal on the top shelf.

local Architecture = require("../Architecture")
local Buildings = require("../Buildings")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")

local SKIN = Kit.SKIN
local FORGE = Architecture.FORGE
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

local EAST = CFrame.Angles(0, -math.pi / 2, 0) -- turns a frame's front (-Z) to +X
local WEST = CFrame.Angles(0, math.pi / 2, 0)

local Caldera = {}

local function fissure(folder: Instance, sign: number)
	for i = 0, 11 do
		local x = -192 - i * 10
		local z = sign * ((if sign > 0 then 36 else 40) + 7 * math.sin(x / 23 + sign))
		local y = Kit.ground(x, z)
		-- cooled crust with bright veins between the plates, deep in the crack
		local plate = CFrame.new(x, y + 0.5, z)
			* CFrame.Angles(Kit.random(-0.08, 0.08), Kit.random(0, 3), Kit.random(-0.08, 0.08))
		box(folder, "Crust", plate, 0, 0, 0, 6.4, 0.7, 5.4, SKIN.obsidian, GROUND)
		box(
			folder,
			"MagmaVein",
			plate * CFrame.Angles(0, 0.8, 0),
			0,
			0.33,
			0,
			0.45,
			0.2,
			7,
			SKIN.emberGlow,
			TRIM
		)
		if i % 2 == 0 then
			local source = Kit.anchor(
				folder,
				"MagmaSource",
				CFrame.new(x, y + 1.5, z),
				Vector3.new(12, 0.5, 5)
			)
			Kit.light(source, SKIN.emberGlow.color, 2.6, 30)
			Kit.emitter(source, "Embers", {
				texture = "sparkles_main.dds",
				colors = { Color3.fromRGB(255, 200, 112), Color3.fromRGB(255, 78, 26) },
				sizes = { 0.3, 0.22, 0.05 },
				alpha = { 0, 0.1, 1 },
				rate = 7,
				life = { 2, 4.5 },
				speed = { 3, 8 },
				spread = 30,
				push = Vector3.new(1.4, 1.6, 0.6),
				spin = 90,
				glow = 1,
				lit = 0,
			})
			Kit.emitter(source, "Haze", {
				texture = "smoke_main.dds",
				colors = { Color3.fromRGB(255, 138, 74), Color3.fromRGB(96, 70, 72) },
				sizes = { 4, 7, 10 },
				alpha = { 0.92, 0.9, 1 },
				rate = 2.5,
				life = { 3, 5 },
				speed = { 3, 5 },
				spread = 20,
				spin = 20,
				glow = 0.3,
			})
		end
	end
end

-- Hexagonal basalt columns stacked against the canyon wall.
local function columns(folder: Instance, x: number, z: number, pieces: number)
	for i = 0, pieces - 1 do
		local px = x + (i % 4) * 3.3 + math.floor(i / 4) * 1.6
		local pz = z + math.floor(i / 4) * 3
		local tall = Kit.random(8, 20)
		Kit.drum(
			folder,
			"BasaltColumn",
			CFrame.new(px, Kit.ground(px, pz) - 3, pz)
				* CFrame.Angles(0, Kit.random(0, 1), Kit.random(-0.05, 0.05)),
			tall,
			3.7,
			SKIN.basalt
		)
	end
end

local function court(folder: Instance)
	local x, z = -224, 0
	Kit.drum(folder, "CourtBed", CFrame.new(x, 12, z), 3.2, 40, SKIN.obsidian, GROUND)
	for band = 0, 2 do
		local radius = 6.6 + band * 5.4
		Kit.ring(folder, "CourtFlag", {
			x = x,
			z = z,
			radius = radius,
			depth = 5.1,
			top = 15.5 + band % 2 * Kit.BAND,
			step = Kit.STEP,
			height = 0.9,
			segments = math.max(8, math.floor(math.pi * radius / 6 + 0.5) * 2),
			overlap = -0.4,
		}, if band == 1 then SKIN.basalt else SKIN.basaltLight, GROUND)
	end
	Kit.ring(
		folder,
		"CourtRim",
		{ x = x, z = z, radius = 19.8, depth = 1.6, top = 15.7, height = 1.6, segments = 32 },
		SKIN.iron,
		GROUND
	)
	-- the great anvil, half sunk in its plinth
	local at = CFrame.new(x, 15.4, z) * CFrame.Angles(0, 0.5, 0)
	box(folder, "AnvilPlinth", at, 0, 0.7, 0, 7, 1.6, 5, SKIN.obsidian)
	box(folder, "AnvilStep", at, 0, 1.8, 0, 5.4, 0.7, 3.8, SKIN.basaltLight, TRIM)
	box(folder, "AnvilWaist", at, 0, 3, 0, 2.6, 2, 2, SKIN.ironDark)
	box(folder, "AnvilBody", at, 0, 4.5, 0, 5.6, 1.3, 2.6, SKIN.ironDark)
	Kit.wedge(
		folder,
		"AnvilHorn",
		at * CFrame.new(-3.9, 4, 0) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, 0),
		Vector3.new(2, 1.1, 2.4),
		SKIN.ironDark
	)
	box(folder, "AnvilFace", at, 0.2, 5.2, 0, 5, 0.16, 2.2, SKIN.iron, TRIM)
	box(
		folder,
		"AnvilScar",
		at * CFrame.Angles(0, 0.4, 0),
		0.3,
		5.3,
		0,
		2.6,
		0.08,
		0.16,
		SKIN.emberGlow,
		TRIM
	)
end

-- A stone deck high across the canyon on two arched piers: the elevated duelling ground.
local function duelBridge(folder: Instance)
	local x, deck = -241, 36
	for i = 0, 12 do
		local z = -78 + i * 13
		box(
			folder,
			"DuelDeck",
			CFrame.new(x, deck, z),
			0,
			-1 + (i % 2) * 0.03,
			0,
			14,
			2,
			13.05,
			SKIN.basalt
		)
		box(
			folder,
			"DuelInlay",
			CFrame.new(x, deck, z),
			0,
			0.07,
			0,
			8,
			0.12,
			11.4,
			SKIN.basaltLight,
			TRIM
		)
		for _, side in { -1, 1 } do
			box(
				folder,
				"DuelKerb",
				CFrame.new(x, deck, z),
				side * 6.6,
				0.5,
				0,
				1,
				1.2 + (i % 2) * 0.04,
				13,
				SKIN.obsidian
			)
			if i % 2 == 0 then
				box(
					folder,
					"DuelPost",
					CFrame.new(x, deck, z),
					side * 6.6,
					2,
					0,
					1.5,
					4,
					1.5,
					SKIN.basaltLight
				)
				box(
					folder,
					"DuelPostCap",
					CFrame.new(x, deck, z),
					side * 6.6,
					4.1,
					0,
					2,
					0.4,
					2,
					SKIN.iron,
					TRIM
				)
			end
		end
	end
	for _, side in { -1, 1 } do
		local z = side * 24
		for _, end_ in { -1, 1 } do
			box(
				folder,
				"BridgePier",
				CFrame.new(x + end_ * 4.6, 13, z),
				0,
				10,
				0,
				4,
				23,
				6,
				SKIN.basalt
			)
			box(
				folder,
				"BridgePierFoot",
				CFrame.new(x + end_ * 4.6, 13, z),
				0,
				1.4,
				0,
				5.6,
				5,
				7.6,
				SKIN.obsidian
			)
			box(
				folder,
				"BridgePierBand",
				CFrame.new(x + end_ * 4.6, 13, z),
				0,
				14,
				0,
				4.6,
				1,
				6.6,
				SKIN.iron,
				TRIM
			)
		end
		box(
			folder,
			"BridgePierHead",
			CFrame.new(x, 34, z),
			0,
			-0.6,
			0,
			15,
			1.6,
			8,
			SKIN.basaltLight
		)
		Architecture.chain(
			folder,
			Vector3.new(x - 6, deck - 1.4, z),
			Vector3.new(x - 6, deck - 1.4, side * 60),
			7,
			1.3
		)
		Architecture.chain(
			folder,
			Vector3.new(x + 6, deck - 1.4, z),
			Vector3.new(x + 6, deck - 1.4, side * 60),
			7,
			1.3
		)
	end
	Architecture.chain(
		folder,
		Vector3.new(x + 6.4, deck - 1, -24),
		Vector3.new(x + 6.4, deck - 1, 24),
		9,
		1.5
	)
	Architecture.chain(
		folder,
		Vector3.new(x - 6.4, deck - 1, -24),
		Vector3.new(x - 6.4, deck - 1, 24),
		9,
		1.5
	)
end

function Caldera.build(root: Instance)
	local folder = Kit.folder(root, "CinderCaldera")
	court(folder)
	fissure(folder, 1)
	fissure(folder, -1)
	duelBridge(folder)

	-- the way in: a chained arch across the road
	local arch = CFrame.new(-180, 14.6, 2) * EAST
	Architecture.arch(folder, arch, 17, 13, 5, 3.6, FORGE)
	Architecture.chain(folder, Vector3.new(-180, 27.5, -9), Vector3.new(-180, 27.5, 13), 7, 1.1)
	Architecture.arch(folder, CFrame.new(-193, 14.6, 1) * EAST, 19, 15, 4, 3.4, FORGE, 0.68)
	for _, z in { -13, 15 } do
		Interactives.brazier(
			folder,
			CFrame.new(-172, Kit.ground(-172, z), z),
			1.25,
			SKIN.emberGlow,
			FORGE
		)
		Architecture.banner(
			folder,
			Kit.stand(-168, z * 1.25, 90),
			19,
			Color3.fromRGB(150, 52, 28),
			SKIN.bronze
		)
	end

	-- up through the shelves
	Architecture.stairs(folder, CFrame.new(-264.4, 15, 0) * WEST, 16, 13, 12.4, FORGE, true)
	Architecture.stairs(folder, CFrame.new(-302, 28, 0) * WEST, 16, 15, 12.8, FORGE, true)
	for _, z in { -13, 13 } do
		Architecture.pillar(
			folder,
			CFrame.new(-279, 28, z),
			{ height = 15, width = 2.8, masonry = FORGE, runes = SKIN.emberGlow }
		)
		Architecture.pillar(
			folder,
			CFrame.new(-317, 43, z),
			{ height = 13, width = 2.6, masonry = FORGE, runes = SKIN.emberGlow }
		)
	end
	Architecture.lanternRope(
		folder,
		Vector3.new(-279, 41.6, -13),
		Vector3.new(-279, 41.6, 13),
		4,
		2,
		SKIN.emberGlow
	)

	-- iron over the fissures: two crossings on the forge floor, two on the shelf, two up to the duel deck
	for _, side in { -1, 1 } do
		Buildings.catwalk(
			folder,
			Vector3.new(-206, 15.6, side * 25),
			Vector3.new(-206, 16.4, side * 56),
			7
		)
		Buildings.catwalk(
			folder,
			Vector3.new(-291, 28.5, side * 24),
			Vector3.new(-291, 28.5, side * 55),
			7
		)
		Buildings.catwalk(
			folder,
			Vector3.new(-277, 28.4, side * 20),
			Vector3.new(-247.5, 36.4, side * 26),
			6
		)
	end

	Buildings.chimney(folder, Kit.stand(-216, -76, 12, 2), 58, 13)
	Buildings.chimney(folder, Kit.stand(-262, 78, -9, 2), 66, 14)
	Buildings.chimney(folder, Kit.stand(-312, -70, 20, 2), 50, 12)
	for _, spot in
		{
			{ -196, 62, 9 },
			{ -226, 70, 11 },
			{ -290, 72, 8 },
			{ -192, -66, 10 },
			{ -250, -74, 12 },
			{ -286, -76, 9 },
		}
	do
		columns(folder, spot[1], spot[2] - 4, spot[3])
	end

	-- the Forge Sanctum
	local hall = CFrame.new(-338, 43.2, 0) * EAST
	Buildings.hall(folder, hall, {
		width = 30,
		depth = 20,
		height = 21,
		door = 13,
		doorHeight = 14,
		masonry = FORGE,
		runes = SKIN.emberGlow,
		skylight = true,
	})
	Interactives.gate(
		folder,
		"Forge Sanctum",
		"FORGE SANCTUM",
		hall * CFrame.new(0, 0.1, -11.6),
		13,
		13.8,
		SKIN.emberGlow,
		2
	)
	-- inside: the first flame, in a crucible hung on chains
	local heart = hall * CFrame.new(0, 0, 3)
	Kit.drum(folder, "CrucibleFoot", heart, 1.4, 11, SKIN.obsidian)
	Kit.drum(folder, "CrucibleStep", heart * CFrame.new(0, 1.4, 0), 0.6, 8.6, SKIN.basaltLight)
	Kit.drum(folder, "Crucible", heart * CFrame.new(0, 2, 0), 3, 6, SKIN.iron)
	local melt = Kit.drum(
		folder,
		"CrucibleMelt",
		heart * CFrame.new(0, 5, 0),
		0.12,
		5.2,
		SKIN.emberGlow,
		TRIM
	)
	Kit.light(melt, SKIN.emberGlow.color, 4, 44)
	for i = 0, 3 do
		local top = (heart * CFrame.Angles(0, i * math.pi / 2 + 0.78, 0) * CFrame.new(0, 19, -8)).Position
		local low = (heart * CFrame.Angles(0, i * math.pi / 2 + 0.78, 0) * CFrame.new(0, 4.6, -3)).Position
		Architecture.chain(folder, low, top, 1, 0.9)
	end
	Kit.emitter(melt, "Sparks", {
		texture = "sparkles_main.dds",
		colors = { Color3.fromRGB(255, 220, 150), Color3.fromRGB(255, 90, 30) },
		sizes = { 0.34, 0.24, 0.05 },
		alpha = { 0, 0.1, 1 },
		rate = 16,
		life = { 1.4, 3 },
		speed = { 6, 12 },
		spread = 18,
		glow = 1,
		lit = 0,
	})
	Interactives.beacon(
		folder,
		"ForgeSanctum",
		hall * CFrame.new(-10, 0.1, 5),
		SKIN.emberGlow,
		FORGE
	)

	-- its two switches stand beyond the fissures on the middle shelf
	Interactives.brazier(
		folder,
		Kit.stand(-291, 61, 0, 0.2),
		1.5,
		SKIN.emberGlow,
		FORGE,
		{ gate = "Forge Sanctum", action = "Open the magma valve" }
	)
	Interactives.brazier(
		folder,
		Kit.stand(-291, -61, 0, 0.2),
		1.5,
		SKIN.emberGlow,
		FORGE,
		{ gate = "Forge Sanctum", action = "Open the magma valve" }
	)

	Interactives.updraft(folder, -227.5, 15.4, -26, 4.5, 34, 58)
	Interactives.launchPad(
		folder,
		-204,
		Kit.ground(-204, 18) + 0.2,
		18,
		Vector3.new(-241, 36, 10),
		14
	)
	Interactives.beacon(folder, "ForgeCourt", Kit.stand(-190, -22, 40), SKIN.emberGlow, FORGE)
	-- the watch ledge above the kilns: only the wind goes up there
	Interactives.beacon(folder, "Kilnwatch", Kit.stand(-229, -104, 90), SKIN.emberGlow, FORGE)
	Interactives.updraft(
		folder,
		-222,
		Kit.ground(-222, -84) + 0.2,
		-84,
		4.5,
		76 - Kit.ground(-222, -84),
		62
	)

	Props.boulder(folder, Kit.stand(-212, 21, 0, 0.6), 6, SKIN.basalt, SKIN.emberGlow)
	Props.boulder(folder, Kit.stand(-252, 18, 0, 0.6), 7, SKIN.basalt, SKIN.emberGlow)
	Props.boulder(folder, Kit.stand(-250, -20, 0, 0.6), 5.4, SKIN.basalt, SKIN.emberGlow)
	Props.barricade(folder, Kit.stand(-207, -12, 70), 9)
	Props.barricade(folder, Kit.stand(-245, 8, 100), 9)
	for i, spot in { { -197, 14 }, { -194, 12 }, { -196, 10 }, { -254, -10 }, { -256, -13 } } do
		Props.barrel(folder, Kit.stand(spot[1], spot[2]), 1 + (i % 2) * 0.15)
	end
	Props.dummy(folder, Kit.stand(-234, 21, -30))
	Props.dummy(folder, Kit.stand(-214, -21, 160))
	for i, spot in { { -172, 44 }, { -186, -96 }, { -166, -48 }, { -204, 100 } } do
		Flora.tree(folder, spot[1], spot[2], {
			height = 20 + i * 2,
			spread = 9,
			tone = Flora.CHARRED,
			bark = SKIN.obsidian,
			branches = 4,
		})
	end
end

return Caldera
