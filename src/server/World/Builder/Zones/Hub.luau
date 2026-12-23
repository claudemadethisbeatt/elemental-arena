--!strict
--[[
	The Sunken Confluence Shrine, at the middle of the valley. The combat floor is level y = 0; a moat rings it,
	four arched bridges cross to three stepped terraces, and a torii stands at each road.
	Nothing solid is built over the floor: the drop-in needs the sky above the spawn clear.
]]

local Architecture = require("../Architecture")
local Buildings = require("../Buildings")
local Flora = require("../Flora")
local Interactives = require("../Interactives")
local Kit = require("../Kit")
local Props = require("../Props")

local SKIN = Kit.SKIN
local SHRINE = Architecture.SHRINE
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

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
				(i % 3 - 1) * 0.45,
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
		box(folder, "SealSigil", at, 0, 0.1, 0.2, 0.26, 0.08, 4.2, gate.glow, TRIM)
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
	ring("MoatOuterWall", 79.4, 2.8, 2.7, 12, 72, SKIN.stoneDark, nil, nil)
	ring("MoatCoping", 79.6, 3.4, 3.3, 0.7, 72, SKIN.stoneLight, road(6), nil)
	ring("TerraceLow", 85.4, 9.6, 3, 3, 60, SKIN.flag, nil, GROUND)
	ring("RiserLow", 90.6, 2, 6.9, 6, 72, SKIN.stone, road(5.1), nil)
	ring("RiserLowCap", 90.6, 2.6, 7.4, 0.5, 72, SKIN.stoneLight, road(5.1), nil)
	ring("TerraceMid", 95.8, 9.6, 6.5, 4, 72, SKIN.flagWarm, nil, GROUND)
	ring("RiserHigh", 101.2, 2, 10.4, 6, 72, SKIN.stone, road(5.1), nil)
	ring("RiserHighCap", 101.2, 2.6, 10.9, 0.5, 72, SKIN.stoneLight, road(5.1), nil)
	ring("TerraceHigh", 107.6, 12, 10, 3, 72, SKIN.flag, nil, GROUND)
	ring("OuterKerb", 114, 1.8, 10.5, 4, 72, SKIN.stoneDark, road(5.1), nil)
	-- shallow buttresses give the moat wall a rhythm, with ivy falling between them
	for i = 0, 23 do
		local bearing = i * 15 + 7.5
		local at = facing(bearing, 77.8, 0, true)
		box(folder, "MoatButtress", at, 0, -1.68, 0, 2, 8.6, 1.5, SKIN.stone)
		box(folder, "MoatButtressCap", at, 0, 2.85, -0.1, 2.6, 0.5, 2, SKIN.stoneLight, TRIM)
		if i % 3 == 1 then
			Flora.ivy(folder, facing(bearing + 5, 78, 3.2, true), 5, 5.5)
		end
	end
end

local function gateway(folder: Instance, gate: Gate)
	local d = gate.degrees
	Architecture.bridge(folder, polar(d, 58.6, 0.12), polar(d, 81.4, 3.12), {
		width = 14,
		rise = 1.7,
		masonry = SHRINE,
		segments = 8,
	})
	Architecture.stairs(folder, facing(d, 85.8, 3), 13, 3.5, 5, SHRINE, true)
	Architecture.stairs(folder, facing(d, 96.4, 6.5), 13, 3.5, 5, SHRINE, true)
	Architecture.torii(folder, facing(d, 108.4, 10), { width = 19, height = 23, crest = gate.glow })
	for _, side in { -1, 1 } do
		local bearing = d + side * 9.4
		Architecture.banner(folder, facing(bearing, 107, 10), 17, gate.cloth, SKIN.bronze)
		Props.stoneLantern(folder, facing(d + side * 9.6, 84.6, 3), 1.05, SKIN.warmGlow, true)
		Architecture.pillar(folder, facing(d + side * 7.4, 101.2, 9.4), {
			height = 7.5,
			width = 2,
			masonry = SHRINE,
			runes = gate.glow,
		})
	end
	-- the way-stone: a carved marker that names the road
	local at = facing(d + 8.2, 88, 3, true)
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

function Hub.build(root: Instance)
	local folder = Kit.folder(root, "ConfluenceShrine")
	floor(folder)
	seal(folder)
	terraces(folder)
	for _, gate in GATES do
		gateway(folder, gate)
	end

	for quarter = 0, 3 do
		local d = quarter * 90 + 45
		Architecture.guardian(folder, facing(d, 107, 10, true), 23, SHRINE, SKIN.goldGlow)
		Interactives.brazier(folder, facing(d - 9, 105, 10), 1.1, SKIN.warmGlow, SHRINE)
		Interactives.brazier(folder, facing(d + 9, 105, 10), 1.1, SKIN.warmGlow, SHRINE)
		-- a lantern rope between two runed posts on each arc of the middle terrace
		local a, b = d - 17, d + 17
		for _, bearing in { a, b } do
			Architecture.pillar(folder, facing(bearing, 96, 6.5), {
				height = 12,
				width = 1.9,
				masonry = SHRINE,
				runes = SKIN.goldGlow,
				growth = SKIN.moss,
			})
		end
		Architecture.lanternRope(
			folder,
			polar(a, 96, 17.4),
			polar(b, 96, 17.4),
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

	-- two rest pavilions watch the fights from the high terrace
	Buildings.pavilion(
		folder,
		facing(66, 119, 9.6, true),
		{ width = 18, depth = 12, height = 9, roof = SKIN.roof }
	)
	Buildings.pavilion(
		folder,
		facing(204, 119, 9.6, true),
		{ width = 18, depth = 12, height = 9, roof = SKIN.roofTeal }
	)
	Interactives.beacon(folder, "Confluence", facing(24, 107, 10, true), SKIN.goldGlow, SHRINE)
	Interactives.beacon(folder, "Moon", facing(294, 107, 10, true), SKIN.goldGlow, SHRINE)

	-- maples and ginkgos lean over the outer kerb, clear of the drop-in's column
	for i, spot in
		{
			{ 30, 128, 34 },
			{ 58, 140, 27 },
			{ 118, 130, 32 },
			{ 146, 134, 28 },
			{ 160, 126, 24 },
			{ 226, 132, 35 },
			{ 252, 128, 26 },
			{ 312, 130, 33 },
			{ 334, 132, 27 },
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
