--!strict
--[[
	Galewatch Moor (far north, behind Skybreak): open heath in a wind that never drops, a ring of standing stones, and three
	tors joined by the broken pieces of a road that once ran between their tops. The wind carries a fighter up.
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
local CLIFF = Architecture.CLIFF
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

local Moor = {}

-- The stones stand in pairs under a lintel, except where the ring road passes through (east and west).
local function stoneRing(folder: Instance)
	local ring = WorldShape.STONE_RING
	local middle = CFrame.new(ring.x, ring.top, ring.z)
	Kit.drum(folder, "RingHeart", middle * CFrame.new(0, -0.7, 0), 0.76, 9, SKIN.stoneLight, GROUND)
	Kit.ring(folder, "RingFlag", {
		x = ring.x,
		z = ring.z,
		radius = 9.6,
		depth = 4.4,
		top = ring.top + 0.1,
		height = 0.8,
		segments = 16,
	}, SKIN.flag, GROUND)
	for i = 0, 7 do
		local turn = middle * CFrame.Angles(0, math.rad(22.5 + i * 45), 0)
		box(folder, "RingRune", turn, 0, 0.17, -5.6, 0.3, 0.08, 2.6, SKIN.windGlow, TRIM)
	end
	for i = 0, 11 do
		local degrees = i * 30 + 15
		if Kit.nearCardinal(degrees + 90, 20) and Kit.bearingGap(degrees, 90) > 60 then
			if Kit.bearingGap(degrees, 270) > 60 then
				continue -- the road
			end
		end
		local out = middle * CFrame.Angles(0, -math.rad(degrees), 0) * CFrame.new(21, 0, 0)
		local tall = 12 + (i * 5) % 4
		box(
			folder,
			"StandingStone",
			out * CFrame.Angles(0, 0, Kit.random(-0.04, 0.04)),
			0,
			tall / 2 - 1.5,
			0,
			2.6,
			tall,
			4.4,
			if i % 2 == 0 then CLIFF.body else CLIFF.trim
		)
		box(folder, "StoneRune", out, -1.4, tall * 0.45, 0, 0.12, 3, 0.4, SKIN.windGlow, TRIM)
	end
	for _, degrees in { 60, 120, 240, 300 } do
		local out = middle * CFrame.Angles(0, -math.rad(degrees), 0) * CFrame.new(20.6, 0, 0)
		box(folder, "Lintel", out, 0, 11.6 + degrees % 7 * 0.05, 0, 3.4, 1.8, 13.6, CLIFF.dark)
	end
	Interactives.beacon(
		folder,
		"StoneRing",
		CFrame.new(0, ring.top, -484) * CFrame.Angles(0, math.pi, 0),
		SKIN.windGlow,
		CLIFF
	)
end

-- Pieces of the high road, hanging between two tors: short leaps, each a little higher than the last.
local function highRoad(
	folder: Instance,
	from: WorldShape.Mound,
	to: WorldShape.Mound,
	spans: number
)
	local a = Vector3.new(from.x, from.top, from.z)
	local b = Vector3.new(to.x, to.top, to.z)
	local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	local free = flat.Magnitude - from.radius - to.radius
	for i = 1, spans do
		local t = (from.radius + free * (i / (spans + 1))) / flat.Magnitude
		local at = a:Lerp(b, t)
		Buildings.floatingSpan(
			folder,
			CFrame.lookAt(at, at + flat) * CFrame.Angles(0, (i % 2 - 0.5) * 0.24, 0),
			11,
			8
		)
	end
end

function Moor.build(root: Instance)
	local folder = Kit.folder(root, "GalewatchMoor")
	local tors = WorldShape.TORS
	stoneRing(folder)
	highRoad(folder, tors[1], tors[3], 4)
	highRoad(folder, tors[3], tors[2], 3)

	-- the wind gate: what is left of the arch that faced Skybreak
	Architecture.arch(folder, Kit.stand(-58, -434, 14, 3), 24, 27, 8, 7, CLIFF, 0.68)

	-- the tallest tor keeps a gate and its shrine; the lowest, a beacon fire
	local high = tors[2]
	Architecture.torii(
		folder,
		CFrame.new(high.x, high.top, high.z + 8),
		{ width = 15, height = 17, stone = true, crest = SKIN.windGlow }
	)
	Interactives.beacon(
		folder,
		"Galewatch",
		CFrame.new(high.x, high.top, high.z - 8) * CFrame.Angles(0, math.pi, 0),
		SKIN.windGlow,
		CLIFF
	)
	for _, side in { -1, 1 } do
		Architecture.banner(
			folder,
			CFrame.new(high.x + side * 13, high.top - 0.3, high.z - 6),
			16,
			Color3.fromRGB(70, 86, 148),
			SKIN.bronze
		)
	end
	local low = tors[3]
	Interactives.brazier(folder, CFrame.new(low.x, low.top, low.z - 6), 1.1, SKIN.windGlow, CLIFF)

	Interactives.updraft(folder, -84, Kit.ground(-84, -450) + 0.2, -450, 5, 40, 58)
	Interactives.updraft(folder, 80, Kit.ground(80, -460) + 0.2, -460, 5, 54, 66)
	-- down from the Sky Duel Plateau, and back up to it
	Interactives.launchPad(folder, 26, 94, -378, Vector3.new(44, Kit.ground(44, -446), -446), 12)
	Interactives.launchPad(
		folder,
		-22,
		Kit.ground(-22, -446) + 0.2,
		-446,
		Vector3.new(-40, Kit.ground(-40, -376), -376),
		14
	)

	-- way-stones half sunk in the heath, and rock the wind has not moved yet
	for i, spot in
		{
			{ -128, -500 },
			{ -112, -462 },
			{ 132, -478 },
			{ 124, -520 },
			{ -44, -556 },
			{ 46, -556 },
			{ 56, -432 },
		}
	do
		local tall = 7 + i * 3 % 5
		box(
			folder,
			"WayStone",
			Kit.stand(spot[1], spot[2], i * 41) * CFrame.Angles(0, 0, Kit.random(-0.2, 0.2)),
			0,
			tall / 2 - 1.4,
			0,
			3,
			tall,
			1.8,
			CLIFF.body
		)
	end
	Props.boulder(folder, Kit.stand(-46, -500, 0, 0.8), 7, SKIN.rock)
	Props.boulder(folder, Kit.stand(44, -520, 40, 0.8), 6, SKIN.rock)
	Props.boulder(folder, Kit.stand(118, -500, 10, 0.8), 6.5, SKIN.rock)
	Props.pillar(folder, Kit.stand(-34, -452, 0, 0.3), 8, 2.4, CLIFF)
	Props.dummy(folder, CFrame.new(10, WorldShape.STONE_RING.top, -458))
	local made, tries = 0, 0
	while made < 46 and tries < 900 do
		tries += 1
		local x, z = Kit.random(-150, 150), Kit.random(-560, -412)
		if WorldShape.realm(x, z) == "Moor" and WorldShape.isOpenGround(x, z, 3) then
			made += 1
			if made % 9 == 0 then
				Flora.pine(folder, x, z, Kit.random(13, 19), 3, Flora.DRY)
			elseif made % 3 == 0 then
				Flora.shrub(folder, x, z, Kit.random(2.6, 4.4), Flora.BLOSSOM) -- heather
			else
				Flora.grass(folder, x, z, Kit.random(2.4, 4), Flora.DRY)
			end
		end
	end
end

return Moor
