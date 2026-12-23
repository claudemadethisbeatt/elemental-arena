--!strict
--[[
	Frostveil Hollow (north-east): a frozen lake in a bowl of snowfields, a drowned gate locked in its ice, a frozen
	fall on the second step, and the Winterwatch at the top, looking back over the whole valley.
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
local FROST = Architecture.FROST
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local DETAIL = { solid = false, shadow = true } :: Kit.Options

-- The diagonal of the hollow: OUT points away from the valley, up the snowfields.
local OUT = Vector3.new(1, 0, -1).Unit
local ALONG = Vector3.new(1, 0, 1).Unit

local Frostveil = {}

-- A place on the diagonal: `out` studs past the lake's middle, `side` studs across.
local function place(out: number, side: number): (number, number)
	local lake = WorldShape.LAKE
	return lake.x + OUT.X * out + ALONG.X * side, lake.z + OUT.Z * out + ALONG.Z * side
end

-- A cluster of leaning ice blades around a core: six-sided shafts with a sheared tip.
local function iceCluster(folder: Instance, x: number, z: number, height: number, blades: number)
	local ground = Kit.ground(x, z)
	for i = 0, blades - 1 do
		local tall = height * (if i == 0 then 1 else Kit.random(0.35, 0.75))
		local angle = i * 2.39
		local out = if i == 0 then 0 else height * 0.1 + i * 0.5
		local lean = if i == 0 then 0.06 else Kit.random(0.14, 0.36)
		local at = CFrame.new(x + math.cos(angle) * out, ground - 1.5, z + math.sin(angle) * out)
			* CFrame.Angles(0, -angle, 0)
			* CFrame.Angles(0, 0, -lean)
		local width = tall * 0.17
		local skin = if i % 2 == 0 then SKIN.ice else SKIN.iceDeep
		for turn = 0, 2 do
			local shaft = Kit.part(
				folder,
				"IceBlade",
				at * CFrame.Angles(0, turn * math.pi / 3, 0) * CFrame.new(0, tall / 2, 0),
				Vector3.new(width, tall - turn * 0.06, width * 0.58),
				skin,
				{ solid = turn == 0, shadow = turn == 0 }
			)
			shaft.Transparency = 0.12
			shaft.Reflectance = 0.06
		end
		local tip = Kit.wedge(
			folder,
			"IceTip",
			at * CFrame.new(0, tall - 0.05, 0),
			Vector3.new(width * 0.8, width * 1.7, width * 0.8),
			skin,
			TRIM
		)
		tip.Transparency = 0.12
	end
end

-- Snow lying along a ledge or a roof.
local function snowcap(folder: Instance, frame: CFrame, width: number, depth: number)
	Architecture.overgrow(folder, frame, width, depth, SKIN.snow, 3)
end

local function lake(folder: Instance)
	local at = WorldShape.LAKE
	-- pressure ridges: long plates of ice shouldered up against each other, away from the middle
	for i = 0, 15 do
		local angle = i * 0.3927 + Kit.random(-0.12, 0.12)
		local out = Kit.random(24, 41)
		local x, z = at.x + math.cos(angle) * out, at.z + math.sin(angle) * out
		local plate = CFrame.new(x, at.level - 0.35, z)
			* CFrame.Angles(0, -angle + Kit.random(-0.5, 0.5), 0)
			* CFrame.Angles(Kit.random(0.12, 0.3), 0, 0)
		local slab = Kit.part(
			folder,
			"IcePlate",
			plate,
			Vector3.new(Kit.random(5, 9), 0.7, Kit.random(4, 7)),
			if i % 2 == 0 then SKIN.ice else SKIN.iceDeep,
			{ solid = true, shadow = false }
		)
		slab.Reflectance = 0.05
	end
	-- the drowned gate, half out of the ice and leaning
	Architecture.torii(
		folder,
		CFrame.new(at.x, at.level - 7, at.z)
			* CFrame.Angles(0, math.pi / 4, 0)
			* CFrame.Angles(0, 0, 0.07),
		{ width = 20, height = 27, stone = true, broken = true, crest = SKIN.frostGlow }
	)
	for i = 0, 5 do
		local angle = i * math.pi / 3 + 0.4
		local x, z = at.x + math.cos(angle) * 19, at.z + math.sin(angle) * 19
		Props.pillar(folder, CFrame.new(x, at.level - 0.2, z), 7, 2.4, FROST, SKIN.snow)
	end
	for _, spot in { { 0.9, 34, 11 }, { 2.7, 38, 15 }, { 4.3, 36, 12 }, { 5.6, 40, 18 } } do
		iceCluster(
			folder,
			at.x + math.cos(spot[1]) * spot[2],
			at.z + math.sin(spot[1]) * spot[2],
			spot[3],
			5
		)
	end
end

-- The second step: a fall that froze as it poured, with a hollow behind it.
local function frozenFall(folder: Instance)
	for i = 0, 10 do
		local side = 30 + i * 3.1
		local x, z = place(66 + math.sin(i * 1.7) * 1.3, side)
		local foot = Kit.ground(place(58, side)) - 1
		local top = Kit.ground(place(78, side)) + 0.6
		local tall = math.max(5, top - foot)
		local column = Kit.drum(
			folder,
			"FrozenFall",
			CFrame.new(x, foot, z)
				* CFrame.Angles(Kit.random(-0.05, 0.05), 0, Kit.random(-0.05, 0.05)),
			tall,
			Kit.random(3.2, 4.6),
			if i % 3 == 0 then SKIN.iceDeep else SKIN.ice,
			{ solid = i ~= 5, shadow = true }
		)
		column.Transparency = 0.1
		column.Reflectance = 0.08
		for s = 1, 2 do
			local drip = CFrame.new(x, top, z) * CFrame.Angles(0, i * 0.8 + s * 2, 0)
			Kit.wedge(
				folder,
				"Icicle",
				drip * CFrame.new(0, 0, -1.8) * CFrame.Angles(math.pi, 0, 0),
				Vector3.new(0.7, tall * Kit.random(0.3, 0.6), 0.9),
				SKIN.ice,
				TRIM
			)
		end
	end
end

local function winterwatch(folder: Instance)
	local x, z = place(100, 0)
	local y = Kit.ground(x, z)
	local toward = CFrame.lookAt(Vector3.new(x, y, z), Vector3.new(0, y, 0))
	Kit.drum(folder, "WatchBed", CFrame.new(x, y - 4, z), 4.3, 34, FROST.dark)
	Kit.drum(
		folder,
		"WatchFloor",
		CFrame.new(x, y + 0.3, z),
		0.3,
		31,
		SKIN.flag,
		{ shadow = false }
	)
	Buildings.pavilion(
		folder,
		toward * CFrame.new(0, 1.6, 8),
		{ width = 15, depth = 12, height = 10, roof = SKIN.roof, rise = 7 }
	)
	snowcap(folder, toward * CFrame.new(0, 21, 8), 9, 5)
	-- a low parapet open to the view
	for i = -3, 3 do
		if i ~= 0 then
			local post = toward
				* CFrame.Angles(0, i * 0.24, 0)
				* CFrame.new(0, 0.6 + i % 2 * 0.05, -15)
			box(folder, "Parapet", post, 0, 0.9, 0, 3.7, 2.2, 1.3, FROST.body)
			box(folder, "ParapetCap", post, 0, 2.1, 0, 4, 0.35, 1.7, SKIN.snow, TRIM)
		end
	end
	Interactives.brazier(folder, toward * CFrame.new(-11, 0.6, -4), 1.1, SKIN.frostGlow, FROST)
	Interactives.brazier(folder, toward * CFrame.new(11, 0.6, -4), 1.1, SKIN.frostGlow, FROST)
	Interactives.beacon(
		folder,
		"Winterwatch",
		toward * CFrame.new(0, 0.6, -6),
		SKIN.frostGlow,
		FROST
	)
end

function Frostveil.build(root: Instance)
	local folder = Kit.folder(root, "Frostveil")
	lake(folder)
	frozenFall(folder)
	winterwatch(folder)

	Architecture.torii(
		folder,
		Kit.stand(214, -224, -45),
		{ width = 16, height = 19, stone = true, crest = SKIN.frostGlow }
	)
	Interactives.sign(
		folder,
		Kit.stand(200, -198, 225),
		"FROSTVEIL HOLLOW",
		"what sleeps here is patient"
	)
	Interactives.beacon(folder, "FrozenLake", Kit.stand(278, -278, 225), SKIN.frostGlow, FROST)
	Interactives.updraft(folder, 396, Kit.ground(396, -300) + 0.2, -300, 4.5, 40, 56)

	-- cairns and lanterns up the ramp, so the way shows in falling snow
	for i = 0, 4 do
		for _, side in { -1, 1 } do
			local x, z = place(52 + i * 10, side * (15 + i % 2))
			if i % 2 == 0 then
				Props.stoneLantern(
					folder,
					Kit.stand(x, z, i * 40),
					1,
					SKIN.frostGlow,
					side > 0,
					FROST
				)
			else
				local at = Kit.stand(x, z, i * 31)
				for s = 0, 3 do
					Kit.part(
						folder,
						"Cairn",
						at * CFrame.new(0, 0.5 + s * 0.85, 0) * CFrame.Angles(0, s * 0.9, 0),
						Vector3.new(2.6 - s * 0.5, 0.9, 2.2 - s * 0.45),
						SKIN.rock,
						{ solid = s < 2, shadow = s < 2 }
					)
				end
				box(folder, "CairnSnow", at, 0, 3.55, 0, 1.3, 0.24, 1.1, SKIN.snow, TRIM)
			end
		end
	end
	for _, spot in
		{
			{ 292, -376, 13 },
			{ 384, -262, 12 },
			{ 412, -346, 17 },
			{ 334, -412, 16 },
			{ 268, -330, 10 },
		}
	do
		iceCluster(folder, spot[1], spot[2], spot[3], 6)
	end
	Props.boulder(folder, Kit.stand(280, -300, 0, 0.6), 6, SKIN.iceDeep, SKIN.frostGlow)
	Props.boulder(folder, Kit.stand(352, -266, 0, 0.6), 7, SKIN.iceDeep)
	Props.boulder(folder, Kit.stand(300, -262, 40, 0.6), 5.5, SKIN.rock)
	Props.crackedWall(folder, Kit.stand(262, -300, 60, 0.4), 9, 6, FROST)
	Props.crackedWall(folder, Kit.stand(306, -252, 30, 0.4), 9, 6, FROST)
	Props.barricade(folder, Kit.stand(256, -262, 225), 9)
	Props.dummy(folder, CFrame.new(306, WorldShape.LAKE.level, -292) * CFrame.Angles(0, 0.4, 0))
	-- a hunters' camp under the trees
	local camp = Kit.stand(384, -352, 120)
	for _, side in { -1, 1 } do
		box(
			folder,
			"TentSide",
			camp * CFrame.new(side * 2.3, 2.5, 0) * CFrame.Angles(0, 0, side * 0.72),
			0,
			0,
			0,
			0.3,
			7,
			8,
			Kit.cloth(Color3.fromRGB(120, 96, 78)),
			DETAIL
		)
	end
	Kit.rod(
		folder,
		"TentRidge",
		(camp * CFrame.new(0, 5, -4.6)).Position,
		(camp * CFrame.new(0, 5, 4.6)).Position,
		0.4,
		SKIN.woodDark
	)
	Props.barrel(folder, camp * CFrame.new(5.5, -0.2, -2), 1)
	Props.barrel(folder, camp * CFrame.new(6.4, -0.2, 1), 0.85)
	Interactives.brazier(folder, camp * CFrame.new(0, 0, -9), 0.8, SKIN.emberGlow, FROST)

	local grown, tries = 0, 0
	while grown < 34 and tries < 1500 do
		tries += 1
		local angle, out = Kit.random(0, 6.28), Kit.random(58, 132)
		local x, z = 330 + math.cos(angle) * out, -330 + math.sin(angle) * out
		local sx = (x + z) / 2
		if
			WorldShape.reach(x, z) < WorldShape.PLAY_RADIUS - 10
			and WorldShape.isOpenGround(x, z, 5)
			and math.abs(sx) > 20
		then
			grown += 1
			Flora.pine(
				folder,
				x,
				z,
				Kit.random(20, 38),
				if grown % 3 == 0 then 5 else 4,
				Flora.SNOW
			)
		end
	end
	Kit.emitter(
		Kit.anchor(folder, "LakeBreath", CFrame.new(318, 22, -318), Vector3.new(70, 1, 70)),
		"FrostMist",
		{
			texture = "smoke_main.dds",
			colors = { Color3.fromRGB(226, 238, 250) },
			sizes = { 6, 12, 15 },
			alpha = { 1, 0.9, 1 },
			rate = 3,
			life = { 7, 11 },
			speed = { 0.4, 1.2 },
			spread = 80,
			push = Vector3.new(0.4, 0.05, 0.25),
			spin = 8,
		}
	)
end

return Frostveil
