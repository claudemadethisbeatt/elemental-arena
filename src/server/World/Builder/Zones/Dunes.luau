--!strict
--[[
	The Amber Dunes (south-west): a buried court with its columns still standing, three mesas, a colossus that fell on
	its face, and an oasis. The mesa tops are reached by the wind or by two leaps.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("../Architecture")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")
local Realms = require(ReplicatedStorage.Shared.World.Realms)

local SKIN = Kit.SKIN
local DUNE = Architecture.DUNE
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local DETAIL = { solid = false, shadow = true } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

local Dunes = {}

-- A four-sided needle with a bronze cap, on a stepped foot.
local function obelisk(folder: Instance, frame: CFrame, height: number)
	local w = height * 0.13
	box(folder, "ObeliskFoot", frame, 0, 0.2, 0, w * 2.4, 2.4, w * 2.4, DUNE.dark)
	box(folder, "ObeliskStep", frame, 0, 1.8, 0, w * 1.8, 0.9, w * 1.8, DUNE.trim)
	local stages = 4
	for i = 0, stages - 1 do
		local wide = w * (1.24 - i * 0.14)
		box(
			folder,
			"Obelisk",
			frame,
			0,
			2.2 + (i + 0.5) * height / stages,
			0,
			wide,
			height / stages + 0.05,
			wide,
			DUNE.body
		)
		for side = 0, 3 do
			local face = frame * CFrame.Angles(0, side * math.pi / 2, 0)
			for g = 0, 1 do
				box(
					folder,
					"Glyph",
					face,
					(g - 0.5) * wide * 0.4,
					2.2 + (i + 0.3 + g * 0.35) * height / stages,
					-wide / 2 - 0.02,
					wide * 0.26,
					height * 0.045,
					0.12,
					DUNE.dark,
					TRIM
				)
			end
		end
	end
	for side = 0, 3 do
		Kit.wedge(
			folder,
			"ObeliskCap",
			frame * CFrame.Angles(0, side * math.pi / 2, 0) * CFrame.new(0, 2.2 + height, -w * 0.2),
			Vector3.new(w * 0.8, w * 0.9, w * 0.4),
			SKIN.bronze,
			TRIM
		)
	end
end

local function temple(folder: Instance)
	local at = Realms.TEMPLE
	local y = at.floor
	Kit.drum(folder, "CourtBed", CFrame.new(at.x, y - 5, at.z), 4.6, 82, DUNE.dark, GROUND)
	for band = 0, 4 do
		local radius = 8 + band * 7
		Kit.ring(folder, "CourtFlag", {
			x = at.x,
			z = at.z,
			radius = radius,
			depth = 6.7,
			top = y + band % 2 * Kit.BAND,
			step = Kit.STEP,
			height = 0.9,
			segments = math.max(8, math.floor(math.pi * radius / 7.6 + 0.5) * 2),
			overlap = -0.5,
			skip = function(_, index)
				return band > 1 and (index * 5 + band) % 8 == 0
			end,
		}, if band % 2 == 0 then DUNE.trim else DUNE.body, GROUND)
	end
	Kit.drum(folder, "SunDisc", CFrame.new(at.x, y - 0.5, at.z), 0.55, 7, SKIN.bronze, GROUND)
	for i = 0, 11 do
		local ray = CFrame.new(at.x, y, at.z) * CFrame.Angles(0, i * math.pi / 6, 0)
		box(folder, "SunRay", ray, 0, 0.09, -5, 0.4, 0.08, 2.6, SKIN.bronze, TRIM)
	end
	-- two rings of columns; the sand has the north side
	for i = 0, 13 do
		local degrees = i * 360 / 14 + 8
		-- open on the valley's side and before the apse
		if Kit.bearingGap(degrees, 315) > 24 and Kit.bearingGap(degrees, 135) > 24 then
			local angle = math.rad(degrees)
			local place =
				CFrame.new(at.x + math.cos(angle) * 34, y - 0.2, at.z + math.sin(angle) * 34)
			Architecture.column(folder, place, 22, 3.6, DUNE, i % 4 == 1)
			if i % 4 ~= 1 and i % 4 ~= 0 then
				local ahead = math.rad(degrees + 360 / 28)
				box(
					folder,
					"Architrave",
					CFrame.new(
						at.x + math.cos(ahead) * 33.2,
						y + 22.6,
						at.z + math.sin(ahead) * 33.2
					) * CFrame.Angles(0, -ahead + math.pi / 2, 0),
					0,
					0,
					0,
					15.6,
					2.2 + i % 2 * 0.05,
					4,
					DUNE.trim
				)
				-- the course above it, standing out over both faces, and a dark band between the two
				local over = CFrame.new(
					at.x + math.cos(ahead) * 33.2,
					y + 23.9 + i % 2 * 0.05,
					at.z + math.sin(ahead) * 33.2
				) * CFrame.Angles(0, -ahead + math.pi / 2, 0)
				box(folder, "ArchitraveBand", over, 0, 0, 0, 15.2, 0.5, 4.5, DUNE.dark, TRIM)
				box(folder, "Cornice", over, 0, 0.6, 0, 16.2, 0.8, 5.6, DUNE.body, DETAIL)
			end
		end
	end
	Architecture.fallenColumn(
		folder,
		CFrame.new(at.x + 14, y, at.z + 12) * CFrame.Angles(0, 0.9, 0),
		16,
		3.4,
		DUNE
	)
	Architecture.fallenColumn(
		folder,
		CFrame.new(at.x - 15, y, at.z - 6) * CFrame.Angles(0, 2.2, 0),
		14,
		3.4,
		DUNE
	)
	for i = 0, 4 do
		local angle = i * 1.2566 + 0.6
		Props.pillar(
			folder,
			CFrame.new(at.x + math.cos(angle) * 20, y - 0.1, at.z + math.sin(angle) * 20),
			7,
			2.5,
			DUNE,
			SKIN.sandstoneLight
		)
	end
	-- the apse on the far side: a stepped dais, the altar and a cracked false wall with the priests' niche behind
	local back = CFrame.lookAt(Vector3.new(at.x - 29, y, at.z + 29), Vector3.new(at.x, y, at.z))
	box(folder, "DaisLow", back, 0, 0.4, 0, 22, 1, 12, DUNE.dark)
	box(folder, "DaisHigh", back, 0, 1.2, 1.4, 18, 0.9, 8.4, DUNE.trim)
	for _, side in { -1, 1 } do
		Architecture.guardian(folder, back * CFrame.new(side * 8, 1.4, 3), 16, DUNE, SKIN.sunGlow)
		Interactives.brazier(folder, back * CFrame.new(side * 7, 0.9, -4), 1, SKIN.sunGlow, DUNE)
		box(folder, "NicheWall", back, side * 5.2, 6, 11.4, 2.4, 12, 7.6, DUNE.body)
	end
	box(folder, "NicheBack", back, 0, 5.95, 15.6, 12.8, 12, 1.6, DUNE.body)
	box(folder, "NicheRoof", back, 0, 12.6, 11.6, 13.4, 1.4, 9.6, DUNE.dark)
	box(folder, "NicheFloor", back, 0, 0.55, 11.4, 9, 1, 7.6, DUNE.dark, GROUND)
	Props.crackedWall(folder, back * CFrame.new(0, 1, 7.3), 7.6, 8.4, DUNE)
	Interactives.beacon(folder, "BuriedCourt", back * CFrame.new(0, 1.65, 1.2), SKIN.sunGlow, DUNE)
end

-- The colossus: face down in a dune, one hand reaching out of it.
local function colossus(folder: Instance)
	local at = Kit.stand(-398, 336, 30, 2)
	local lying = at * CFrame.new(0, 4, 0) * CFrame.Angles(0.2, 0, 0.12)
	Kit.part(folder, "ColossusHead", lying, Vector3.new(14, 15, 16), DUNE.body)
	box(folder, "ColossusBrow", lying, 0, 5, -7.6, 13, 2, 2.4, DUNE.trim, DETAIL)
	box(folder, "ColossusNose", lying, 0, 1, -8.6, 2.4, 5.4, 2.6, DUNE.trim, DETAIL)
	for _, side in { -1, 1 } do
		box(folder, "ColossusEye", lying, side * 3.4, 2.8, -8.02, 3.2, 1.5, 0.4, DUNE.dark, TRIM)
		box(folder, "ColossusEar", lying, side * 7.3, 1, 0, 1.4, 5, 3.4, DUNE.dark, DETAIL)
		box(folder, "Headdress", lying, side * 8.4, -1, 2, 2.6, 17, 13, DUNE.trim)
	end
	box(folder, "Crown", lying, 0, 9, 1, 15.4, 3, 14, SKIN.bronze)
	local hand = Kit.stand(-372, 312, -40, 1)
	Kit.part(
		folder,
		"Wrist",
		hand * CFrame.new(0, 4, 0) * CFrame.Angles(0, 0, 0.1),
		Vector3.new(6, 10, 5),
		DUNE.body
	)
	Kit.part(folder, "Palm", hand * CFrame.new(-0.8, 11, 0), Vector3.new(8, 6, 4), DUNE.body)
	for i = 0, 3 do
		local finger = hand
			* CFrame.new(-3.8 + i * 2.1, 14, 0)
			* CFrame.Angles(0.3 + i * 0.1, 0, (i - 1.5) * -0.12)
		box(folder, "Finger", finger, 0, 2.2, 0, 1.7, 5, 2, DUNE.trim)
		box(
			folder,
			"FingerTip",
			finger * CFrame.new(0, 4.6, 0) * CFrame.Angles(0.7, 0, 0),
			0,
			1.4,
			0,
			1.6,
			3,
			1.8,
			DUNE.trim
		)
	end
	box(
		folder,
		"Thumb",
		hand * CFrame.new(4, 10.5, -0.4) * CFrame.Angles(0.2, 0, -0.7),
		0,
		2,
		0,
		1.9,
		5,
		2.1,
		DUNE.trim
	)
end

local function oasis(folder: Instance)
	for i = 0, 7 do
		local angle = i * 0.785 + 0.3
		local out = 24 + i % 3 * 3
		Flora.palm(
			folder,
			-400 + math.cos(angle) * out,
			372 + math.sin(angle) * out,
			Kit.random(17, 25)
		)
	end
	for i = 0, 15 do
		local angle = i * 0.3927
		Flora.grass(
			folder,
			-400 + math.cos(angle) * 21.5,
			372 + math.sin(angle) * 21.5,
			4.4,
			Flora.PALM
		)
	end
	-- a trader's shade
	local shade = Kit.stand(-376, 388, 60)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			Kit.drum(
				folder,
				"ShadePole",
				shade * CFrame.new(sx * 5, -0.6, sz * 4),
				8 + sz,
				0.5,
				SKIN.woodDark
			)
		end
	end
	Kit.part(
		folder,
		"ShadeCloth",
		shade * CFrame.new(0, 7.8, 0) * CFrame.Angles(0.24, 0, 0),
		Vector3.new(11.4, 0.16, 9.6),
		Kit.cloth(Color3.fromRGB(176, 74, 52)),
		DETAIL
	)
	box(folder, "Rug", shade, 0, 0.12, 0, 8, 0.12, 6, Kit.cloth(Color3.fromRGB(128, 48, 48)), TRIM)
	for i = 0, 3 do
		Props.urn(
			folder,
			shade * CFrame.new(-3.6 + i * 2, 0, 3),
			0.75 + i % 2 * 0.2,
			Color3.fromRGB(176, 112, 74)
		)
	end
	Interactives.beacon(folder, "AmberOasis", Kit.stand(-370, 369, 240), SKIN.sunGlow, DUNE)
end

function Dunes.build(root: Instance)
	local folder = Kit.folder(root, "AmberDunes")
	temple(folder)
	colossus(folder)
	oasis(folder)

	obelisk(folder, Kit.stand(-222, 214, 45, 0.6), 24)
	obelisk(folder, Kit.stand(-210, 234, 45, 0.6), 24)
	Interactives.sign(
		folder,
		Kit.stand(-190, 184, 225),
		"AMBER DUNES",
		"the court sinks a finger a year"
	)

	-- a weathered arch stands across the way to the oasis
	Architecture.arch(folder, Kit.stand(-352, 344, 45, 2), 15, 13, 7, 5, DUNE, nil)
	-- wind up two of the mesas, and hand-cut ledges for the third
	Interactives.updraft(folder, -368, Kit.ground(-368, 288) + 0.2, 288, 4.5, 40, 56)
	Interactives.updraft(folder, -300, Kit.ground(-300, 386) + 0.2, 386, 4.5, 46, 60)
	for i = 0, 1 do
		local angle = 2.6 + i * 0.7
		local out = 19 - i
		box(
			folder,
			"MesaLedge",
			CFrame.new(-262 + math.cos(angle) * out, 22 + i * 7, 372 + math.sin(angle) * out)
				* CFrame.Angles(0, -angle, 0),
			0,
			-1,
			0,
			8,
			2,
			8,
			DUNE.trim
		)
	end
	-- mesa tops: a watch-cairn, a bronze gong and the best view south
	local top = Kit.stand(-300, 412, 0)
	Kit.drum(folder, "MesaFloor", top * CFrame.new(0, -3, 0), 3.3, 20, DUNE.dark, GROUND)
	for _, side in { -1, 1 } do
		Kit.drum(folder, "GongPost", top * CFrame.new(side * 3.6, 0, 3), 9, 0.9, SKIN.woodDark)
	end
	box(folder, "GongBeam", top, 0, 8.4, 3, 9.4, 0.8, 0.9, SKIN.woodDark, DETAIL)
	Kit.part(
		folder,
		"Gong",
		top * CFrame.new(0, 4.8, 3) * CFrame.Angles(0, math.pi / 2, 0),
		Vector3.new(0.5, 5.4, 5.4),
		SKIN.bronze,
		{ shape = Enum.PartType.Cylinder, solid = true }
	)

	for i, spot in
		{ { -252, 268 }, { -286, 262 }, { -360, 400 }, { -258, 330 }, { -340, 258 }, { -420, 330 } }
	do
		if i % 2 == 0 then
			Props.boulder(
				folder,
				Kit.stand(spot[1], spot[2], i * 50, 0.8),
				6 + i % 3,
				SKIN.sandstone
			)
		else
			Props.crackedWall(folder, Kit.stand(spot[1], spot[2], i * 40, 0.6), 10, 6, DUNE)
		end
	end
	Props.barricade(folder, Kit.stand(-284, 296, 225, 0.4), 9)
	Props.dummy(folder, CFrame.new(-318, Realms.TEMPLE.floor, 306))
	Props.dummy(folder, CFrame.new(-304, Realms.TEMPLE.floor, 326) * CFrame.Angles(0, 1.6, 0))
	for i = 0, 17 do
		local angle, out = i * 2.4, 52 + i * 3.6
		local x, z = -330 + math.cos(angle) * out, 330 + math.sin(angle) * out
		if Kit.open(x, z, 2) then
			if i % 3 == 0 then
				Flora.shrub(folder, x, z, Kit.random(2.6, 4), Flora.DRY)
			else
				Flora.grass(folder, x, z, Kit.random(2.4, 3.6), Flora.DRY)
			end
			Architecture.rubble(folder, x + 4, z + 3, Kit.ground(x + 4, z + 3), 3, 3, DUNE.body)
		end
	end
	Kit.emitter(
		Kit.anchor(folder, "DuneCrest", CFrame.new(-330, 25, 300), Vector3.new(120, 1, 120)),
		"BlownSand",
		{
			texture = "smoke_main.dds",
			colors = { Color3.fromRGB(222, 184, 132) },
			sizes = { 2, 6, 9 },
			alpha = { 1, 0.9, 1 },
			rate = 7,
			life = { 3, 5 },
			speed = { 4, 9 },
			spread = 70,
			push = Vector3.new(3, 0.1, 1.4),
			spin = 20,
		}
	)
end

return Dunes
