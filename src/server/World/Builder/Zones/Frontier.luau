--!strict
--[[
	Everything between and beyond the realms: the valley's woods, roadside lanterns and wayside ruins, the
	forests and far pagodas on the mountains, and the invisible ring that keeps fighters inside the world.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("../Architecture")
local Buildings = require("../Buildings")
local Flora = require("../Flora")
local Kit = require("../Kit")
local Props = require("../Props")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local SKIN = Kit.SKIN
local SHRINE = Architecture.SHRINE

local WOODS = 710 -- half the side of the square the forests are sown in

local BARE = 205 -- studs from the shrine nearer than which no tree is sown

local Frontier = {}

local function woods(folder: Instance)
	local placed: { Vector3 } = {}
	local function free(x: number, z: number, apart: number): boolean
		for _, other in placed do
			if (other.X - x) ^ 2 + (other.Z - z) ^ 2 < apart * apart then
				return false
			end
		end
		return true
	end
	local trees, tries = 0, 0
	while trees < 128 and tries < 6000 do
		tries += 1
		local x, z = Kit.random(-WOODS, WOODS), Kit.random(-WOODS, WOODS)
		local realm = WorldShape.realm(x, z)
		if
			(realm == "Valley" or (realm == "Skybreak" and z > -296))
			and WorldShape.reach(x, z) < WorldShape.PLAY_RADIUS - 12
			and WorldShape.isOpenGround(x, z, 7)
			and free(x, z, 21)
		then
			-- the hill stays low enough to look over from the shrine
			if x * x + z * z < BARE * BARE then
				continue
			end
			table.insert(placed, Vector3.new(x, 0, z))
			trees += 1
			-- out in the back woods the forest is mostly pine, and plainer: it is seen in passing
			local far = WorldShape.reach(x, z) > 420
			if trees % 5 < (if far then 4 else 3) then
				local tiers = if far then 3 elseif trees % 2 == 0 then 5 else 4
				Flora.pine(folder, x, z, Kit.random(24, 40), tiers)
			else
				local tone = if z < -60
					then Flora.GINKGO
					elseif z > 90 then Flora.CHARRED
					elseif x > 0 then Flora.JADE
					else Flora.MAPLE
				local height = Kit.random(20, 32)
				Flora.tree(folder, x, z, {
					height = height,
					spread = height * 0.5,
					tone = tone,
					branches = if far then 2 else 3,
					tufts = if far then 3 else 4,
					petals = trees % 3 == 0,
				})
			end
		end
	end
	local shrubs = 0
	tries = 0
	while shrubs < 80 and tries < 4500 do
		tries += 1
		local x, z = Kit.random(-WOODS, WOODS), Kit.random(-WOODS, WOODS)
		local realm = WorldShape.realm(x, z) :: string
		if
			WorldShape.reach(x, z) < WorldShape.PLAY_RADIUS - 18
			and WorldShape.isOpenGround(x, z, 3)
			-- the ash, the corner biomes and the outlands grow their own
			and (
				realm == "Valley"
				or realm == "Cascades"
				or realm == "Skybreak"
				or realm == "Colosseum"
			)
		then
			shrubs += 1
			Flora.shrub(
				folder,
				x,
				z,
				Kit.random(3, 6),
				if z > 120 then Flora.CHARRED elseif shrubs % 5 == 0 then Flora.MAPLE else Flora.JADE
			)
		end
	end
	-- tall grass gathers along the roads, where people run through it
	for _, path in WorldShape.PATHS do
		local gap = if string.find(path.name, "Ring", 1, true) then 5 else 2
		for i = 2, #path.points - 1, gap do
			local a, b = path.points[i], path.points[i + 1]
			local long = math.max(0.1, math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2))
			for _, side in { -1, 1 } do
				local out = side * (path.width / 2 + 2 + Kit.random(0, 4))
				local x = a.x - (b.z - a.z) / long * out + Kit.random(-3, 3)
				local z = a.z + (b.x - a.x) / long * out + Kit.random(-3, 3)
				if WorldShape.isOpenGround(x, z, 1.2) then
					Flora.grass(
						folder,
						x,
						z,
						Kit.random(2.6, 4.4),
						if x < -150 or z > 130 then Flora.GINKGO else Flora.JADE
					)
				end
			end
		end
	end
end

local function roadside(folder: Instance)
	for index, path in WorldShape.PATHS do
		for i = 4, #path.points - 3, 7 do
			local a, b = path.points[i], path.points[i + 1]
			local long = math.max(0.1, math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2))
			local side = if (i + index) % 2 == 0 then 1 else -1
			local out = side * (path.width / 2 + 1.8)
			local x, z = a.x - (b.z - a.z) / long * out, a.z + (b.x - a.x) / long * out
			if WorldShape.isOpenGround(x, z, 0.5) then
				Props.stoneLantern(folder, Kit.stand(x, z, i * 20), 1, SKIN.warmGlow, index <= 4)
			end
		end
	end
	-- wayside ruins on the outer trail
	for _, place in
		{ { -178, -243, 30 }, { 148, -258, 150 }, { 160, 252, 200 }, { -142, 262, 330 } }
	do
		local at = Kit.stand(place[1], place[2], place[3])
		Architecture.pillar(
			folder,
			at * CFrame.new(-6, 0, 0),
			{ height = 13, width = 2.4, masonry = SHRINE, broken = true, growth = SKIN.moss }
		)
		Architecture.pillar(
			folder,
			at * CFrame.new(6, 0, 1),
			{ height = 13, width = 2.4, masonry = SHRINE, growth = SKIN.moss }
		)
		local a, b =
			(at * CFrame.new(-14, -0.6, 5)).Position, (at * CFrame.new(-5, -0.6, 7)).Position
		Architecture.wall(folder, a, b, 6, 2, SHRINE, true)
		Architecture.rubble(folder, at.X, at.Z, at.Y, 8, 6, SKIN.stone)
		Props.barrel(
			folder,
			Kit.stand((at * CFrame.new(3, 0, -4)).X, (at * CFrame.new(3, 0, -4)).Z),
			1
		)
		Props.crackedWall(
			folder,
			at * CFrame.new(11, -0.4, 3) * CFrame.Angles(0, 0.5, 0),
			8,
			6,
			SHRINE
		)
	end
end

-- Four fallen watch-houses behind the corner biomes. No road leads there: each keeps a chest for whoever goes and looks.
local function wayposts(folder: Instance)
	for index, place in
		{
			{ 530, -550, Architecture.FROST },
			{ 542, 514, Architecture.BOG },
			{ -530, 566, Architecture.DUNE },
			{ -526, -514, Architecture.ROOT },
		} :: { { any } }
	do
		local x: number, z: number, masonry: Architecture.Masonry = place[1], place[2], place[3]
		for i = 0, 5 do
			local angle = math.rad(i * 60 + 30)
			local px, pz = x + math.cos(angle) * 14, z + math.sin(angle) * 14
			Architecture.column(
				folder,
				Kit.stand(px, pz, i * 60, 0.5),
				13,
				2.6,
				masonry,
				i % 3 ~= 0
			)
		end
		Architecture.fallenColumn(folder, Kit.stand(x + 19, z + 6, index * 40), 12, 2.6, masonry)
		Architecture.rubble(folder, x - 9, z + 12, Kit.ground(x - 9, z + 12), 6, 6, masonry.body)
		Props.stoneLantern(folder, Kit.stand(x - 7, z - 2), 1.1, SKIN.warmGlow, true, masonry)
		Props.crackedWall(folder, Kit.stand(x + 2, z - 15, index * 20, 0.5), 9, 6, masonry)
		Props.barrel(folder, Kit.stand(x + 9, z - 3), 1)
	end
end

local function vistas(folder: Instance)
	local pines, tries = 0, 0
	while pines < 190 and tries < 7000 do
		tries += 1
		local x, z = Kit.random(-980, 980), Kit.random(-980, 980)
		local reach = WorldShape.reach(x, z)
		if
			reach > WorldShape.PLAY_RADIUS + 8
			and reach < WorldShape.PLAY_RADIUS + 226
			and WorldShape.height(x, z) < 106
			and WorldShape.slope(x, z) < 1.3
		then
			pines += 1
			Flora.farPine(folder, x, z, Kit.random(30, 52))
		end
	end
	for _, place in
		{
			{ -250, -788, 36, 5, 30 },
			{ 798, 256, 32, 4, -60 },
			{ -804, 250, 28, 4, 80 },
			{ 250, 796, 30, 4, 200 },
		}
	do
		Buildings.pagoda(
			folder,
			Kit.stand(place[1], place[2], place[5], 2),
			place[3],
			place[4],
			SKIN.roof
		)
	end
	-- the ribs of a colossal bridge that once left the valley
	for i = 0, 2 do
		local x, z = 720 + i * 46, -150 - i * 40
		Architecture.arch(
			folder,
			Kit.stand(x, z, 52, 30),
			40,
			62,
			12,
			11,
			Architecture.CLIFF,
			if i == 1 then 0.55 else nil
		)
	end
end

local function containment(folder: Instance)
	local count = 128 -- enough to follow the lobes at the four corners
	for i = 0, count - 1 do
		local function at(index: number): Vector3
			local angle = index / count * math.pi * 2
			local radius = WorldShape.edge(angle)
			return Vector3.new(math.cos(angle) * radius, 150, math.sin(angle) * radius)
		end
		local a, b = at(i), at(i + 1)
		-- it is invisible, so the camera looks through it; a dash sweep still stops at it
		Kit.part(
			folder,
			"Containment",
			CFrame.lookAt((a + b) / 2, b),
			Vector3.new(4, 460, (b - a).Magnitude + 3),
			SKIN.stone,
			{ transparency = 1, shadow = false }
		)
	end
end

function Frontier.build(root: Instance)
	local folder = Kit.folder(root, "Frontier")
	woods(Kit.folder(folder, "Woods"))
	roadside(Kit.folder(folder, "Roadside"))
	wayposts(Kit.folder(folder, "Wayposts"))
	vistas(Kit.folder(folder, "Vistas"))
	containment(Kit.folder(folder, "Containment"))
end

return Frontier
