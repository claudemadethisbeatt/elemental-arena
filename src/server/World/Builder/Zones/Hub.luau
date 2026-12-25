--!strict
--[[
	The High Confluence, the shrine that crowns the hill in the middle of the valley. The combat floor is level y = 0; a moat
	rings it, four arched bridges cross to three terraces that step down and outward, a torii stands at each road, and from
	there the roads go down the hill in flights of stairs. Nobody has to climb to see the valley: past the terraces' kerbs
	nothing here stands higher than the eyes of who stands on the floor, but the torii, the guardians and the lantern ropes.
	Nothing solid is built over the floor: the drop-in needs the sky above the spawn clear.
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
local GROUND = { shadow = false } :: Kit.Options

-- The tops of the three terraces, from the moat outward: each has its wall at its outer edge.
local LOW, MID, HIGH = 0, -3.5, -7

type Gate = { name: string, line: string, degrees: number, glow: Kit.Skin, cloth: Color3 }

local GATES: { Gate } = {
	{
		name = "SPIRIT CASCADES",
		line = "still water remembers",
		degrees = 0,
		glow = SKIN.spiritGlow,
		cloth = Color3.fromRGB(38, 112, 116),
	},
	{
		name = "ASHEN COLOSSEUM",
		line = "the crowd is dust",
		degrees = 90,
		glow = SKIN.ashGlow,
		cloth = Color3.fromRGB(104, 34, 38),
	},
	{
		name = "CINDER CALDERA",
		line = "the forge still breathes",
		degrees = 180,
		glow = SKIN.emberGlow,
		cloth = Color3.fromRGB(168, 62, 32),
	},
	{
		name = "SKYBREAK CLIFFS",
		line = "leap twice",
		degrees = 270,
		glow = SKIN.windGlow,
		cloth = Color3.fromRGB(72, 88, 146),
	},
}

local Hub = {}

local function polar(degrees: number, radius: number, y: number): Vector3
	local angle = math.rad(degrees)
	return Vector3.new(math.cos(angle) * radius, y, math.sin(angle) * radius)
end

-- A frame on the ring looking outward (inward when `inward`).
local function facing(degrees: number, radius: number, y: number, inward: boolean?): CFrame
	local at = polar(degrees, radius, y)
	local ahead = polar(degrees, radius + (if inward then -1 else 1), y)
	return CFrame.lookAt(at, ahead)
end

local function floor(folder: Instance)
	Kit.drum(folder, "Foundation", CFrame.new(0, -4, 0), 3.72, 122, SKIN.grout, GROUND)
	for band = 0, 7 do
		local radius = 12.6 + band * 6
		local segments = math.max(10, math.floor(math.pi * radius / 7.4 + 0.5) * 2)
		local dark = band == 4
		Kit.ring(
			folder,
			"Flagstone",
			{
				x = 0,
				z = 0,
				radius = radius,
				depth = 5.72,
				top = if dark then -0.1 else band % 2 * Kit.BAND,
				step = Kit.STEP,
				height = 1,
				segments = segments,
				overlap = -0.5,
			},
			if dark then SKIN.stoneDark elseif band % 2 == 0 then SKIN.flag else SKIN.flagWarm,
			GROUND
		)
	end
	-- the rune ring, inlaid in the darker recessed band
	for i = 0, 35 do
		if i % 9 ~= 0 then
			local at = facing(i * 10, 36.6, 0)
			box(folder, "RunePlate", at, 0, -0.02, 0, 2.5, 0.1, 3.4, SKIN.granite, TRIM)
			box(folder, "Rune", at, 0, 0.045, 0.4, 0.2, 0.07, 1.9, SKIN.goldGlow, TRIM)
			box(
				folder,
				"Rune",
				at,
				(i % 2 - 0.5) * 1.2, -- a hook, to one side: laid across the stroke it would be a cross
				0.075,
				-0.7 + (i % 2) * 0.9,
				1.1,
				0.07,
				0.2,
				SKIN.goldGlow,
				TRIM
			)
		end
	end
	-- bronze compass rays from the seal to the four roads
	for _, gate in GATES do
		local at = facing(gate.degrees, 22, 0)
		box(folder, "CompassRay", at, 0, 0.05, 0, 0.9, 0.1, 22, SKIN.bronze, TRIM)
		for _, side in { -1, 1 } do
			box(folder, "CompassEdge", at, side * 1.15, 0.05, 1.5, 0.22, 0.1, 18, SKIN.bronze, TRIM)
			local tip = at
				* CFrame.new(side * 1.25, 0.1 + side * 0.012, -10)
				* CFrame.Angles(0, side * 0.7, 0)
			box(folder, "CompassTip", tip, 0, 0, 0, 0.7, 0.1, 4, SKIN.bronze, TRIM)
		end
	end
end

-- The cracked elemental seal at the very centre, flush with the floor so the ring stays open ground.
local function seal(folder: Instance)
	Kit.drum(folder, "SealBed", CFrame.new(0, -1, 0), 0.98, 18.4, SKIN.stoneDark, GROUND)
	Kit.drum(folder, "SealFace", CFrame.new(0, -0.5, 0), 0.54, 16.4, SKIN.granite, GROUND)
	Kit.ring(folder, "SealRim", {
		x = 0,
		z = 0,
		radius = 8.6,
		depth = 0.9,
		top = 0.09,
		height = 0.4,
		segments = 24,
	}, SKIN.bronze, TRIM)
	for _, gate in GATES do
		local at = facing(gate.degrees + 45, 4.6, 0)
		for i = 0, 2 do
			box(
				folder,
				"SealSigil",
				at,
				0,
				0.07,
				1.8 - i * 1.5,
				3.4 - i * 0.9,
				0.08,
				0.26,
				gate.glow,
				TRIM
			)
		end
	end
	Kit.drum(folder, "SealHeart", CFrame.new(0, 0, 0), 0.13, 2.6, SKIN.bronze, TRIM)
	Kit.drum(folder, "SealCore", CFrame.new(0, 0, 0), 0.17, 1.3, SKIN.goldGlow, TRIM)
	-- cracks run out of the seal and across the first flagstones, faintly lit from below
	for i = 0, 6 do
		local bearing = i * 51 + 14
		local lift = 0.13 + i * 0.003
		local from = polar(bearing, 1.6, lift)
		for step = 1, 4 do
			local to = polar(bearing + Kit.random(-13, 13), 1.6 + step * 3.2, lift + step * 0.02)
			Kit.span(folder, "SealCrack", from, to, 0.62 - step * 0.1, 0.06, SKIN.obsidian, TRIM)
			if step < 3 then
				local above = Vector3.new(0, 0.05, 0)
				Kit.span(
					folder,
					"SealGlow",
					from + above,
					to + above,
					0.14,
					0.04,
					SKIN.goldGlow,
					TRIM
				)
			end
			from = to
		end
	end
end

local function terraces(folder: Instance)
	local function road(half: number): (number) -> boolean
		return function(degrees: number): boolean
			return Kit.nearCardinal(degrees, half)
		end
	end
	local function ring(
		name: string,
		radius: number,
		depth: number,
		top: number,
		height: number,
		segments: number,
		skin: Kit.Skin,
		skip: ((number) -> boolean)?,
		options: Kit.Options?
	)
		Kit.ring(folder, name, {
			x = 0,
			z = 0,
			radius = radius,
			depth = depth,
			top = top,
			height = height,
			segments = segments,
			skip = skip,
		}, skin, options)
	end
	ring("MoatInnerWall", 60.4, 2.6, -0.32, 9, 60, SKIN.stoneDark, nil, GROUND)
	ring("FloorCoping", 60.6, 2.2, 0.34, 0.9, 60, SKIN.stoneLight, road(7), GROUND)
	ring("MoatOuterWall", 79.4, 2.8, LOW - 0.3, 9, 72, SKIN.stoneDark, nil, nil)
	ring("MoatCoping", 79.6, 3.4, LOW + 0.3, 0.7, 72, SKIN.stoneLight, road(6), nil)
	ring("TerraceLow", 85.4, 9.6, LOW, 3, 60, SKIN.flag, nil, GROUND)
	ring("RiserLow", 90.6, 2, LOW + 0.4, 6, 72, SKIN.stone, road(5.1), nil)
	ring("RiserLowCap", 90.6, 2.6, LOW + 0.9, 0.5, 72, SKIN.stoneLight, road(5.1), nil)
	ring("TerraceMid", 95.8, 9.6, MID, 4, 72, SKIN.flagWarm, nil, GROUND)
	ring("RiserHigh", 101.2, 2, MID + 0.4, 6, 72, SKIN.stone, road(5.1), nil)
	ring("RiserHighCap", 101.2, 2.6, MID + 0.9, 0.5, 72, SKIN.stoneLight, road(5.1), nil)
	ring("TerraceHigh", 107.6, 12, HIGH, 3, 72, SKIN.flag, nil, GROUND)
	ring("OuterKerb", 114, 1.8, HIGH + 0.5, 4, 72, SKIN.stoneDark, road(5.1), nil)
	-- the two outer walls: a foot course, a pier every fifteen degrees, and between the piers a sunk field in a raised edge
	for _, wall in
		{ { radius = 91.6, top = LOW, foot = MID }, { radius = 102.2, top = MID, foot = HIGH } }
	do
		ring(
			"WallFoot",
			wall.radius + 0.1,
			1.7,
			wall.foot + 0.75,
			1.4,
			36,
			SKIN.stoneDark,
			road(9),
			GROUND
		)
		for i = 0, 23 do
			local bearing = i * 15 + 7.5
			if not Kit.nearCardinal(bearing, 8) then
				local tall = wall.top - wall.foot + 0.3
				local at = facing(bearing, wall.radius, wall.foot)
				box(folder, "WallPier", at, 0, tall / 2, -0.1, 2.2, tall, 1.3, SKIN.granite, GROUND)
				box(
					folder,
					"WallPierCap",
					at,
					0,
					tall + 0.35,
					0.1,
					2.9,
					0.62,
					2.2,
					SKIN.stone,
					TRIM
				)
			end
			local between = facing(i * 15, wall.radius, wall.foot)
			if not Kit.nearCardinal(i * 15, 12) then
				local field = between * CFrame.new(0, 2.3, 0)
				local wide = wall.radius * 0.2618 - 4.6
				local edge, sunk = SKIN.stoneLight, SKIN.stoneDark
				box(folder, "WallField", field, 0, 0, 0.02, wide, 1.9, 0.5, edge, TRIM)
				box(folder, "WallField", field, 0, 0, -0.06, wide - 0.8, 1.3, 0.5, sunk, TRIM)
			end
		end
	end
	-- shallow buttresses give the moat wall a rhythm, and ivy falls down the wall below it
	for i = 0, 23 do
		local bearing = i * 15 + 7.5
		local at = facing(bearing, 77.8, 0, true)
		box(folder, "MoatButtress", at, 0, LOW - 4.68, 0, 2, 8.6, 1.5, SKIN.stone)
		box(folder, "MoatButtressCap", at, 0, LOW - 0.15, -0.1, 2.6, 0.5, 2, SKIN.stoneLight, TRIM)
		if i % 3 == 1 then
			Flora.ivy(folder, facing(bearing + 5, 91.8, LOW + 0.2), 5, 3.2)
		end
	end
end

local function gateway(folder: Instance, gate: Gate)
	local d = gate.degrees
	Architecture.bridge(folder, polar(d, 58.6, 0.12), polar(d, 81.4, LOW + 0.12), {
		width = 14,
		rise = 1.7,
		masonry = SHRINE,
		segments = 8,
	})
	Architecture.stairs(folder, facing(d, 95.2, MID, true), 13, LOW - MID, 5, SHRINE, true)
	Architecture.stairs(folder, facing(d, 105.6, HIGH, true), 13, MID - HIGH, 5, SHRINE, true)
	Architecture.torii(
		folder,
		facing(d, 109.4, HIGH),
		{ width = 19, height = 23, crest = gate.glow }
	)
	for _, side in { -1, 1 } do
		local bearing = d + side * 9.4
		Architecture.banner(folder, facing(bearing, 107, HIGH), 17, gate.cloth, SKIN.bronze)
		Props.stoneLantern(folder, facing(d + side * 9.6, 84.6, LOW), 1.05, SKIN.warmGlow, true)
		Architecture.pillar(folder, facing(d + side * 7.4, 101.2, MID - 0.6), {
			height = 7.5,
			width = 2,
			masonry = SHRINE,
			runes = gate.glow,
		})
	end
	-- the way-stone: a carved marker that names the road
	local at = facing(d + 8.2, 88, LOW, true)
	box(folder, "WayStoneFoot", at, 0, 0.3, 0, 5.2, 1.2, 2.2, SKIN.stoneDark)
	box(folder, "WayStoneTrim", at, 0, 3.1, 0.12, 4.6, 5, 0.9, SKIN.stoneLight, TRIM)
	local slab = box(folder, "WayStone", at, 0, 3.1, 0, 4, 4.6, 1.1, SKIN.stoneDark)
	box(folder, "WayStoneCap", at, 0, 5.8, 0, 5.2, 0.6, 2, SKIN.stone, TRIM)
	Interactives.engrave(
		slab,
		"Engraving",
		gate.name .. "\n" .. gate.line,
		gate.glow.color:Lerp(Color3.new(1, 1, 1), 0.35)
	)
end

-- The stairs down the hill. The land has the flights and the landings (WorldShape's four roads, whose points from the second
-- on are the head and the foot of each); here they get their stone.
local STEP_RISE = 1.15 -- at most, so that one walks up

local function descents(folder: Instance)
	for index = 1, #GATES do
		local points = WorldShape.PATHS[index].points
		for flight = 0, WorldShape.HILL.steps - 1 do
			local a, b = points[2 + flight * 2], points[3 + flight * 2]
			local head, foot = Vector3.new(a.x, a.y, a.z), Vector3.new(b.x, b.y, b.z)
			local away = Vector3.new(foot.X - head.X, 0, foot.Z - head.Z)
			local count = math.ceil((head.Y - foot.Y) / STEP_RISE)
			local tread, rise = away.Magnitude / count, (head.Y - foot.Y) / count
			-- the first lies level with the head; each reaches back under the one above it, and down into the ground
			for i = 1, count do
				local out = head + away.Unit * ((i - 0.5) * tread)
				local at = CFrame.lookAt(out, out - away)
				local skin = if i % 4 == 0 then SKIN.stoneLight else SKIN.stone
				box(
					folder,
					"HillStep",
					at,
					0,
					-(i - 1) * rise - 1.35,
					-0.4,
					13,
					2.8,
					tread + 0.8,
					skin,
					GROUND
				)
			end
			local beside = away.Unit:Cross(Vector3.yAxis) * 7.2
			for _, side in { -1, 1 } do
				Kit.span(
					folder,
					"HillCheek",
					head + beside * side - away.Unit,
					foot + beside * side + away.Unit,
					1.4,
					2.4,
					SKIN.stoneDark
				)
				Kit.span(
					folder,
					"HillCoping",
					head + beside * side - away.Unit + Vector3.new(0, 1.36, 0),
					foot + beside * side + away.Unit + Vector3.new(0, 1.36, 0),
					1.8,
					0.4,
					SKIN.stoneLight,
					TRIM
				)
				for _, stop in { head - away.Unit * 1.4, foot + away.Unit * 1.4 } do
					local newel = CFrame.lookAt(stop + beside * side, stop + beside * side + away)
					box(folder, "Newel", newel, 0, 0.5, 0, 2, 4, 2, SKIN.stone, GROUND)
					box(folder, "NewelCap", newel, 0, 2.7, 0, 2.6, 0.5, 2.6, SKIN.stoneLight, TRIM)
				end
			end
		end
	end
end

function Hub.build(root: Instance)
	local folder = Kit.folder(root, "ConfluenceShrine")
	floor(folder)
	seal(folder)
	terraces(folder)
	for _, gate in GATES do
		gateway(folder, gate)
	end
	descents(folder)

	for quarter = 0, 3 do
		local d = quarter * 90 + 45
		Architecture.guardian(folder, facing(d, 107, HIGH, true), 17, SHRINE, SKIN.goldGlow)
		Interactives.brazier(folder, facing(d - 9, 105.6, HIGH), 1.1, SKIN.warmGlow, SHRINE)
		Interactives.brazier(folder, facing(d + 9, 105.6, HIGH), 1.1, SKIN.warmGlow, SHRINE)
		-- a lantern rope between two runed posts on each arc of the middle terrace
		local a, b = d - 17, d + 17
		for _, bearing in { a, b } do
			Architecture.pillar(folder, facing(bearing, 96, MID), {
				height = 12,
				width = 1.9,
				masonry = SHRINE,
				runes = SKIN.goldGlow,
				growth = SKIN.moss,
			})
		end
		Architecture.lanternRope(
			folder,
			polar(a, 96, MID + 10.9),
			polar(b, 96, MID + 10.9),
			5,
			3.4,
			SKIN.warmGlow
		)
		-- breakable cover near the rim of the floor; the middle stays open
		Props.pillar(folder, facing(d, 45, 0), 8.5, 2.6, SHRINE, SKIN.moss)
		Props.urn(folder, facing(d + 12, 51, 0), 1, Color3.fromRGB(146, 84, 62))
		Props.urn(folder, facing(d + 15, 53, 0), 0.8, Color3.fromRGB(82, 104, 112))
		Props.stoneLantern(folder, facing(d - 12, 53, 0), 0.95, SKIN.warmGlow, quarter % 2 == 0)
		Props.dummy(folder, facing(d + 24, 52, 0, true))
	end

	-- two rest pavilions on the shoulder of the hill, their backs to the valley
	Buildings.pavilion(
		folder,
		facing(66, 119, HIGH - 0.4, true),
		{ width = 18, depth = 12, height = 9, roof = SKIN.roof }
	)
	Buildings.pavilion(
		folder,
		facing(204, 119, HIGH - 0.4, true),
		{ width = 18, depth = 12, height = 9, roof = SKIN.roofTeal }
	)
	-- whoever arrives at one of these looks out over the valley
	Interactives.beacon(folder, "Confluence", facing(24, 104.6, HIGH), SKIN.goldGlow, SHRINE)
	Interactives.beacon(folder, "Moon", facing(294, 104.6, HIGH), SKIN.goldGlow, SHRINE)

	-- maples and ginkgos on the first bench of the hill: one looks over their crowns, not at them
	for i, spot in
		{
			{ 31, 158, 18 },
			{ 60, 161, 16 },
			{ 121, 157, 18 },
			{ 149, 160, 17 },
			{ 228, 159, 18 },
			{ 314, 158, 17 },
		}
	do
		local at = polar(spot[1], spot[2], 0)
		Flora.tree(folder, at.X, at.Z, {
			height = spot[3],
			spread = spot[3] * 0.52,
			tone = if i % 3 == 0 then Flora.GINKGO else Flora.MAPLE,
			turn = spot[1] + 180,
			lean = spot[3] * 0.24,
			petals = i % 2 == 1,
		})
	end
end

return Hub
