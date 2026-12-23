--!strict
--[[
	Mirrormere (far east, below the Silent Source): a wide lake nobody can drown in, a pagoda on its island reached by two
	bridges, and two islets that have to be waded to. It is the calm end of the map.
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

local Mere = {}

function Mere.build(root: Instance)
	local folder = Kit.folder(root, "Mirrormere")
	local isle = WorldShape.ISLES[1]
	local middle = CFrame.new(isle.x, isle.top, isle.z)
	Buildings.pagoda(folder, middle, 18, 5, SKIN.roofTeal, true)
	Interactives.beacon(
		folder,
		"MirrorIsle",
		middle * CFrame.new(-18, 0, 0),
		SKIN.spiritGlow,
		SHRINE
	)
	for _, side in { -1, 1 } do
		Architecture.bridge(
			folder,
			Vector3.new(isle.x, 15.2, side * 69),
			Vector3.new(isle.x, isle.top + 0.1, side * 23),
			{ width = 10, rise = 3.6, timber = true, masonry = SHRINE, segments = 10 }
		)
		Architecture.torii(
			folder,
			CFrame.new(isle.x, Kit.ground(isle.x, side * 76) - 0.2, side * 76),
			{ width = 17, height = 18, crest = SKIN.spiritGlow }
		)
		for _, other in { -1, 1 } do
			Props.stoneLantern(
				folder,
				CFrame.new(isle.x + other * 17, isle.top - 0.2, side * 13),
				1.1,
				SKIN.spiritGlow,
				true
			)
		end
	end
	-- a gate that stands in the water, facing the sunset over the cascades
	Architecture.torii(
		folder,
		CFrame.new(434, Kit.ground(434, 0) - 0.3, 0) * CFrame.Angles(0, math.pi / 2, 0),
		{ width = 19, height = 22, crest = SKIN.spiritGlow }
	)
	-- the islet nobody has built a bridge to
	local far = WorldShape.ISLES[2]
	Interactives.beacon(
		folder,
		"HeronIslet",
		CFrame.new(far.x, far.top, far.z) * CFrame.Angles(0, math.rad(230), 0),
		SKIN.spiritGlow,
		SHRINE
	)

	-- the ferryman's shelter on the west shore
	Buildings.pavilion(
		folder,
		Kit.stand(452, 88, 180),
		{ width = 18, depth = 13, height = 11, roof = SKIN.roofTeal }
	)
	Props.barrel(folder, Kit.stand(436, 86), 1)
	Props.barrel(folder, Kit.stand(437, 90), 0.85)
	Props.urn(folder, Kit.stand(468, 90), 1, Color3.fromRGB(78, 132, 138))

	-- down from the Source's shelf, and back up to it
	Interactives.launchPad(folder, 372, 64, -34, Vector3.new(486, Kit.ground(486, -88), -88), 14)
	Interactives.launchPad(
		folder,
		452,
		Kit.ground(452, -66) + 0.2,
		-66,
		Vector3.new(372, Kit.ground(372, 34), 34),
		16
	)

	for i, spot in
		{
			{ 428, -58, 21 },
			{ 424, 52, 24 },
			{ 548, -48, 23 },
			{ 552, 40, 21 },
			{ 516, 74, 24 },
			{ 520, -78, 20 },
		}
	do
		Flora.tree(folder, spot[1], spot[2], {
			height = spot[3],
			spread = 13,
			tone = if i % 2 == 0 then Flora.BLOSSOM else Flora.JADE,
			curtains = i % 2 == 1,
			petals = i % 2 == 0,
			branches = 3,
			tufts = 4,
		})
	end
	for i = 0, 35 do
		-- reeds just above the water line
		local angle = i * 0.1745 + Kit.random(-0.06, 0.06)
		local out = 65 + Kit.random(0, 5)
		local x, z = 486 + math.cos(angle) * out, math.sin(angle) * out
		if WorldShape.isOpenGround(x, z, 2) then
			Flora.grass(folder, x, z, Kit.random(3, 5), Flora.FEN)
		end
	end
	Props.boulder(folder, Kit.stand(560, 4, 0, 0.7), 7, SKIN.rock)
	Props.boulder(folder, Kit.stand(414, -84, 20, 0.7), 6, SKIN.rock)
	Kit.emitter(
		Kit.anchor(folder, "MereBreath", CFrame.new(486, 13, 0), Vector3.new(100, 1, 100)),
		"Mist",
		{
			texture = "smoke_main.dds",
			colors = { Color3.fromRGB(216, 236, 240) },
			sizes = { 6, 11, 14 },
			alpha = { 1, 0.92, 1 },
			rate = 3,
			life = { 7, 11 },
			speed = { 0.4, 1.1 },
			spread = 80,
			push = Vector3.new(0.3, 0.03, 0.2),
			spin = 8,
		}
	)
end

return Mere
