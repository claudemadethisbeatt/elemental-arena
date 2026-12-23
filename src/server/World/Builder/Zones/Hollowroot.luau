--!strict
--[[
	Hollowroot Deep (north-west): elder trees whose roots hold a hill together, and the cavern under it. The way in is a
	tunnel as wide as a road; inside, a round chamber with a still pool, crystal, and light that comes down the roots.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("../Architecture")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local SKIN = Kit.SKIN
local ROOT = Architecture.ROOT
local CAVE = WorldShape.CAVE
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local DETAIL = { solid = false, shadow = true } :: Kit.Options

local IN = Vector3.new(1, 0, 1).Unit -- from the chamber's middle out through the mouth
local ACROSS = Vector3.new(1, 0, -1).Unit

local Hollowroot = {}

-- `along` studs from the chamber's middle toward the mouth, `side` across, on the cave floor.
local function inside(along: number, side: number, y: number?): Vector3
	return Vector3.new(CAVE.x, CAVE.floor + (y or 0), CAVE.z) + IN * along + ACROSS * side
end

local function crystals(folder: Instance, foot: CFrame, size: number, glow: boolean)
	local model = Kit.model(folder, "Crystals")
	for i = 0, 5 do
		local tall = size * (if i == 0 then 1 else Kit.random(0.35, 0.7))
		local at = foot
			* CFrame.Angles(0, i * 1.05, 0)
			* CFrame.Angles(0, 0, if i == 0 then 0.08 else Kit.random(0.3, 0.7))
		local width = tall * 0.2
		for turn = 0, 1 do
			local shaft = Kit.part(
				model,
				"Crystal",
				at * CFrame.Angles(0, turn * math.pi / 4, 0) * CFrame.new(0, tall / 2 - 0.4, 0),
				Vector3.new(width, tall - turn * 0.05, width),
				SKIN.crystal,
				{ solid = i == 0 and turn == 0, shadow = false }
			)
			shaft.Transparency = 0.22
			shaft.Reflectance = 0.1
		end
		Kit.wedge(
			model,
			"CrystalTip",
			at * CFrame.new(0, tall - 0.45, 0),
			Vector3.new(width, width * 1.4, width),
			SKIN.crystal,
			TRIM
		)
	end
	if glow then
		local host = Kit.anchor(
			model,
			"CrystalLight",
			foot * CFrame.new(0, size * 0.6, 0),
			Vector3.new(0.5, 0.5, 0.5)
		)
		Kit.light(host, SKIN.rootGlow.color, 1.7, 14 + size * 1.6)
	end
end

local function mouth(folder: Instance)
	local at = CFrame.lookAt(inside(CAVE.mouth - 16, 0), inside(CAVE.mouth, 0))
	-- carved stones around the opening, held by roots
	Architecture.arch(folder, at * CFrame.new(0, -0.4, 0), CAVE.width + 2, 13, 6, 5, ROOT, nil)
	Architecture.drape(folder, at * CFrame.new(-6.5, 20, -3.4), 3, 9, Color3.fromRGB(74, 60, 104))
	Architecture.drape(folder, at * CFrame.new(6.5, 20, -3.4), 3, 9, Color3.fromRGB(74, 60, 104))
	for i, side in { -1, 1, -1, 1 } do
		local x = side * (11 + i * 1.4)
		Flora.root(folder, {
			(at * CFrame.new(x * 0.2, 30 + i, 3)).Position,
			(at * CFrame.new(x * 0.8, 25, -2.6)).Position,
			(at * CFrame.new(x * 1.12, 13, -4)).Position,
			(at * CFrame.new(x * 1.3, 1, -6 - i)).Position,
		}, 3.2 - i * 0.4)
	end
	for _, side in { -1, 1 } do
		Props.stoneLantern(
			folder,
			at * CFrame.new(side * 14, 0, -9),
			1.15,
			SKIN.rootGlow,
			true,
			ROOT
		)
	end
	-- lamps down the tunnel, on the walls and out of the way
	for i = 0, 3 do
		for _, side in { -1, 1 } do
			if (i + side) % 2 == 0 then
				local lamp = CFrame.lookAt(
					inside(44 + i * 11, side * (CAVE.width / 2 - 0.9), 7.5),
					inside(44 + i * 11, 0, 7.5)
				)
				box(folder, "LampBracket", lamp, 0, 0, 0.4, 0.5, 0.4, 1.4, SKIN.ironDark, TRIM)
				local cup =
					box(folder, "LampCup", lamp, 0, 0.5, -0.4, 0.8, 1, 0.8, SKIN.rootGlow, TRIM)
				Kit.light(cup, SKIN.rootGlow.color, 1.5, 20)
			end
		end
	end
end

local function chamber(folder: Instance)
	-- the round floor of the old rite, and the pool beside it
	Kit.drum(
		folder,
		"RiteBed",
		CFrame.new(inside(6, 0, -1.6)),
		1.7,
		34,
		ROOT.dark,
		{ shadow = false }
	)
	for i = 0, 11 do
		local spoke = CFrame.new(inside(6, 0, 0.1)) * CFrame.Angles(0, i * math.pi / 6, 0)
		box(
			folder,
			"RiteStone",
			spoke,
			0,
			0.02 + i % 2 * 0.03,
			-13.4,
			6.2,
			0.16,
			5,
			if i % 2 == 0 then SKIN.flag else SKIN.stone,
			TRIM
		)
		if i % 3 == 0 then
			box(folder, "RiteRune", spoke, 0, 0.16, -10, 0.2, 0.08, 2.6, SKIN.rootGlow, TRIM)
		end
	end
	Interactives.beacon(
		folder,
		"HollowHeart",
		CFrame.lookAt(inside(-14, 0, 0.1), inside(20, 0, 0.1)),
		SKIN.rootGlow,
		ROOT
	)
	-- roots come through the roof and down the walls
	for i = 0, 8 do
		local angle = i * 0.698 + 0.2
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		if out:Dot(IN) < 0.8 then
			local centre = Vector3.new(CAVE.x, CAVE.floor, CAVE.z)
			Flora.root(folder, {
				centre + out * 8 + Vector3.new(0, 35, 0),
				centre + out * 22 + Vector3.new(0, 29, 0),
				centre + out * 32 + Vector3.new(0, 18, 0),
				centre + out * 34 + Vector3.new(0, 7, 0),
				centre + out * 30 + Vector3.new(0, -0.6, 0),
			}, 3 - i % 3 * 0.5)
		end
	end
	-- stone teeth: short ones underfoot at the walls, long ones above
	for i = 0, 19 do
		local angle = i * 2.399
		local out = 9 + (i * 7) % 23
		local at = Vector3.new(CAVE.x + math.cos(angle) * out, 0, CAVE.z + math.sin(angle) * out)
		local roof = CAVE.floor + 35 * math.sqrt(math.max(0.05, 1 - (out / CAVE.radius) ^ 2))
		local long = Kit.random(4, 9)
		for side = 0, 3 do
			Kit.wedge(
				folder,
				"Stalactite",
				CFrame.new(at.X, roof + 1.5, at.Z)
					* CFrame.Angles(math.pi, side * math.pi / 2, 0)
					* CFrame.new(0, 0, -long * 0.08),
				Vector3.new(long * 0.3, long, long * 0.16),
				SKIN.rock,
				if side == 0 then DETAIL else TRIM
			)
		end
	end
	for i, spot in
		{
			{ -30, 12, 6 },
			{ -26, -18, 8 },
			{ -6, 32, 7 },
			{ 4, -33, 5 },
			{ -34, -3, 9 },
			{ 20, 29, 5 },
			{ 23, -27, 6 },
		}
	do
		crystals(
			folder,
			CFrame.new(inside(spot[1], spot[2], 0)) * CFrame.Angles(0, i, 0),
			spot[3],
			i % 2 == 1
		)
	end
	for i, spot in
		{ { -20, 26, 4 }, { 12, 31, 3 }, { -28, -10, 3.4 }, { 29, -20, 2.8 }, { -12, -31, 4.4 } }
	do
		Flora.mushrooms(
			folder,
			CFrame.new(inside(spot[1], spot[2], 0)) * CFrame.Angles(0, i * 2, 0),
			spot[3],
			SKIN.rootGlow
		)
	end
	for i = 0, 3 do
		local angle = i * 1.57
		local at = inside(6, 0) + Vector3.new(math.cos(angle) * 21, -0.1, math.sin(angle) * 21)
		Props.pillar(folder, CFrame.new(at), 7.5, 2.5, ROOT, SKIN.moss)
	end
	Kit.emitter(
		Kit.anchor(folder, "Spores", CFrame.new(inside(0, 0, 14)), Vector3.new(54, 20, 54)),
		"Spores",
		{
			texture = "sparkles_main.dds",
			colors = { Color3.fromRGB(206, 182, 255), Color3.fromRGB(150, 214, 220) },
			sizes = { 0.08, 0.26, 0.06 },
			alpha = { 1, 0.25, 1 },
			rate = 14,
			life = { 5, 9 },
			speed = { 0.2, 0.9 },
			spread = 180,
			push = Vector3.new(0, 0.12, 0),
			glow = 1,
			lit = 0,
		}
	)
end

function Hollowroot.build(root: Instance)
	local folder = Kit.folder(root, "HollowrootDeep")
	mouth(folder)
	chamber(folder)

	Interactives.sign(
		folder,
		Kit.stand(-186, -200, 45),
		"HOLLOWROOT DEEP",
		"mind the roots, they mind you"
	)
	for i, spot in
		{
			{ -236, -300, 74, 9 },
			{ -300, -232, 80, 10 },
			{ -222, -352, 66, 8 },
			{ -372, -230, 70, 9 },
			{ -420, -300, 72, 9 },
			{ -262, -404, 78, 10 },
			{ -340, -426, 68, 8 },
		}
	do
		Flora.elder(folder, spot[1], spot[2], spot[3], spot[4])
		local at = Kit.stand(spot[1] + 14, spot[2] + 9 - i, i * 50)
		Flora.mushrooms(folder, at, 3 + i % 3, if i % 2 == 0 then SKIN.rootGlow else nil)
	end
	-- the crown of the hill: a ring of standing stones nobody remembers raising, reached on the wind
	local crown = Kit.ground(CAVE.x, CAVE.z)
	for i = 0, 7 do
		local angle = i * math.pi / 4
		local x, z = CAVE.x + math.cos(angle) * 15, CAVE.z + math.sin(angle) * 15
		local stone = Kit.stand(x, z, 90 - i * 45, 2)
			* CFrame.Angles(Kit.random(-0.06, 0.06), 0, Kit.random(-0.08, 0.08))
		box(folder, "StandingStone", stone, 0, 5.5, 0, 3.8, 13 + i % 3 * 2, 2, ROOT.body)
		box(folder, "StoneRune", stone, 0, 7, -1.04, 0.22, 4, 0.12, SKIN.rootGlow, TRIM)
	end
	Interactives.beacon(
		folder,
		"ElderCrown",
		CFrame.new(CAVE.x, crown, CAVE.z),
		SKIN.rootGlow,
		ROOT
	)
	Interactives.launchPad(
		folder,
		-334,
		Kit.ground(-334, -222) + 0.3,
		-222,
		Vector3.new(-334, Kit.ground(-334, -306) + 0.3, -306),
		26
	)

	Props.boulder(folder, Kit.stand(-248, -262, 0, 0.8), 7, SKIN.rock)
	Props.boulder(folder, Kit.stand(-278, -248, 30, 0.8), 6, SKIN.rock)
	Props.crackedWall(folder, Kit.stand(-226, -254, 20, 0.5), 10, 6, ROOT)
	Props.crackedWall(folder, Kit.stand(-256, -222, 70, 0.5), 10, 6, ROOT)
	Props.barricade(folder, Kit.stand(-212, -226, 45, 0.4), 9)
	Props.dummy(folder, Kit.stand(-232, -228, 45))
	for i = 0, 29 do
		local angle, out = i * 2.399, 70 + i * 2.2
		local x, z = -322 + math.cos(angle) * out, -322 + math.sin(angle) * out
		if
			WorldShape.isOpenGround(x, z, 2)
			and WorldShape.reach(x, z) < WorldShape.PLAY_RADIUS - 10
		then
			if i % 3 == 0 then
				Flora.shrub(folder, x, z, Kit.random(3, 5.5), Flora.ELDER)
			else
				Flora.grass(folder, x, z, Kit.random(3, 5), Flora.ELDER)
			end
		end
	end
end

return Hollowroot
