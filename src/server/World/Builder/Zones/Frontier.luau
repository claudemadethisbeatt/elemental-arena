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
	while trees < 74 and tries < 4000 do
		tries += 1
		local x, z = Kit.random(-420, 420), Kit.random(-420, 420)
		local realm = WorldShape.realm(x, z)
		if
			(realm == "Valley" or (realm == "Skybreak" and z > -200))
			and WorldShape.reach(x, z) < 372
			and WorldShape.isOpenGround(x, z, 7)
			and free(x, z, 21)
		then
			table.insert(placed, Vector3.new(x, 0, z))
			trees += 1
			if trees % 5 < 3 then
				Flora.pine(folder, x, z, Kit.random(24, 40), if trees % 2 == 0 then 5 else 4)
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
					branches = 3,
					tufts = 4,
					petals = trees % 3 == 0,
				})
			end
		end
	end
	local shrubs = 0
	tries = 0
	while shrubs < 70 and tries < 3000 do
		tries += 1
		local x, z = Kit.random(-420, 420), Kit.random(-420, 420)
		local realm = WorldShape.realm(x, z) :: string
		if
			WorldShape.reach(x, z) < 366
			and WorldShape.isOpenGround(x, z, 3)
			-- the ash and the corner biomes grow their own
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
		for i = 2, #path.points - 1, 2 do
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
		{ { -146, -112, 30 }, { 140, -104, 150 }, { 122, 116, 200 }, { -142, 104, 330 } }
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

local function vistas(folder: Instance)
	local pines, tries = 0, 0
	while pines < 170 and tries < 6000 do
		tries += 1
		local x, z = Kit.random(-760, 760), Kit.random(-760, 760)
		local reach = WorldShape.reach(x, z)
		if
			reach > 392
			and reach < 610
			and WorldShape.height(x, z) < 170
			and WorldShape.slope(x, z) < 1.3
		then
			pines += 1
			Flora.farPine(folder, x, z, Kit.random(30, 52))
		end
	end
	for _, place in
		{
			{ -196, -500, 34, 5, 30 },
			{ 508, 196, 30, 4, -60 },
			{ -520, 190, 26, 4, 80 },
			{ 190, 506, 28, 4, 200 },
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
		local x, z = 430 + i * 46, -112 - i * 40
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
	local count = 96 -- enough to follow the lobes at the four corners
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
	vistas(Kit.folder(folder, "Vistas"))
	containment(Kit.folder(folder, "Containment"))
end

return Frontier
