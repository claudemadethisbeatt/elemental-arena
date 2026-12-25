--!strict
--[[
	The duelling rings: four platforms high over the valley, two Skybridges and two Volcanic Calderas, each with a floor for
	two, an edge to fall from, and stands where the crowd appears (client World/CrowdFx fills the seats). They stand well
	aside of the column everybody drops through. Server/DuelService reads the marks and the radius from the models.
]]

local Architecture = require("../Architecture")
local Kit = require("../Kit")

local SKIN = Kit.SKIN
local CLIFF, FORGE = Architecture.CLIFF, Architecture.FORGE
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local GROUND = { shadow = false } :: Kit.Options

local HEIGHT = 640
local AWAY = 250
local TAGS = { arena = "ValleyDuelArena", seat = "ValleySeat" }

local Arenas = {}

local function seat(parent: Instance, frame: CFrame, kind: string, sign: string?)
	local spot = Kit.part(parent, "Seat", frame, Vector3.new(1, 1, 1), SKIN.stone, {
		solid = false,
		transparency = 1,
	})
	spot:SetAttribute("Kind", kind)
	if sign then
		spot:SetAttribute("Sign", sign)
	end
	Kit.tag(spot, TAGS.seat)
end

-- A stand of three steps facing the middle, with places on every step.
local function stand(
	parent: Instance,
	frame: CFrame,
	width: number,
	masonry: Architecture.Masonry,
	sign: boolean
)
	for row = 0, 2 do
		box(
			parent,
			"StandStep",
			frame,
			0,
			row * 1.7 - 1,
			row * 3,
			width,
			2 + row * 0.02,
			3,
			if row % 2 == 0 then masonry.body else masonry.trim
		)
		local places = math.floor(width / 4.4)
		for i = 1, places do
			local x = (i - (places + 1) / 2) * 4.4 + (row % 2) * 0.9
			seat(
				parent,
				frame * CFrame.new(x, row * 1.7 + 0.5, row * 3),
				"Crowd",
				if sign and row == 2 and i == places then "SKILL ISSUE" else nil
			)
		end
	end
	box(parent, "StandBack", frame, 0, 3.6, 7.9, width + 1, 9, 1, masonry.dark)
	box(parent, "StandCap", frame, 0, 8.3, 7.9, width + 2, 0.7, 1.8, masonry.trim, TRIM)
end

-- A gallery over the back of a stand, for people who came to watch: a floor, a parapet to lean on, and a cage of clear
-- air nobody can step out of. It stands behind the solid back of the stand, out of reach of anything cast in the ring.
local function gallery(
	parent: Instance,
	frame: CFrame,
	width: number,
	masonry: Architecture.Masonry
)
	local model = Kit.model(parent, "Gallery")
	local top, near, deep = 9.6, 9.2, 7
	local middle = near + deep / 2
	box(model, "GalleryFloor", frame, 0, top - 0.6, middle, width, 1.2, deep, masonry.body, GROUND)
	box(
		model,
		"GalleryUnder",
		frame,
		0,
		top - 3,
		middle,
		width - 3,
		3.6,
		deep - 2,
		masonry.dark,
		GROUND
	)
	box(
		model,
		"GalleryParapet",
		frame,
		0,
		top + 0.8,
		near + 0.4,
		width,
		1.6,
		0.8,
		masonry.trim,
		GROUND
	)
	box(
		model,
		"GalleryCoping",
		frame,
		0,
		top + 1.7,
		near + 0.4,
		width + 0.4,
		0.24,
		1.2,
		masonry.dark,
		TRIM
	)
	box(model, "GalleryBack", frame, 0, top + 2.4, near + deep - 0.3, width, 4.8, 0.6, masonry.dark)
	-- piers divide the parapet, and carry on down as brackets
	for i = 0, 3 do
		local x = (i / 3 - 0.5) * (width - 2)
		box(model, "GalleryPier", frame, x, top - 0.1, near - 0.06, 1.3, 3.9, 1, masonry.body, TRIM)
	end
	for _, side in { -1, 1 } do
		box(
			model,
			"GalleryEnd",
			frame,
			side * (width / 2 - 0.3),
			top + 2.36,
			middle,
			0.6,
			4.8,
			deep,
			masonry.dark,
			GROUND
		)
		Architecture.lantern(
			parent,
			(frame * CFrame.new(side * (width / 2 - 1.6), top + 6.2, near + deep - 1)).Position,
			0.4,
			1.4,
			SKIN.warmGlow,
			false
		)
	end
	for _, wall in
		{
			{ 0, near - 0.2, width, 0.6 },
			{ 0, near + deep + 0.3, width, 0.6 },
			{ -width / 2 - 0.3, middle, 0.6, deep + 1.2 },
			{ width / 2 + 0.3, middle, 0.6, deep + 1.2 },
		}
	do
		box(
			model,
			"GalleryAir",
			frame,
			wall[1],
			top + 9,
			wall[2],
			wall[3],
			18,
			wall[4],
			SKIN.stone,
			{
				shadow = false,
				transparency = 1,
			}
		)
	end
	box(
		model,
		"GalleryAir",
		frame,
		0,
		top + 18,
		middle,
		width,
		0.6,
		deep + 1.2,
		SKIN.stone,
		{ shadow = false, transparency = 1 }
	)
	model:SetAttribute("Frame", Kit.worldFrame(frame * CFrame.new(0, top + 3.1, middle + 0.6)))
	model:SetAttribute("Width", width - 5)
	Kit.tag(model, "ValleyRim")
end

local function begin(
	root: Instance,
	name: string,
	title: string,
	at: Vector3,
	radius: number,
	reach: number
): Model
	local model = Kit.model(root, name)
	model:SetAttribute("Title", title)
	model:SetAttribute("Centre", Kit.world(at.X, at.Y, at.Z))
	model:SetAttribute("Radius", radius)
	for i, side in { 1, -1 } do
		local from = at + Vector3.new(0, 3.2, side * reach)
		model:SetAttribute(
			if i == 1 then "MarkA" else "MarkB",
			Kit.worldFrame(CFrame.lookAt(from, Vector3.new(at.X, from.Y, at.Z)))
		)
	end
	Kit.tag(model, TAGS.arena)
	return model
end

-- A long broken bridge between two gates, open on both sides.
local function skybridge(root: Instance, name: string, at: Vector3, sign: boolean)
	local folder = Kit.folder(root, name)
	local model = begin(folder, name .. "Ring", "Skybridge", at, 46, 17)
	local base = CFrame.new(at)
	-- the deck: flags in three rows, uneven at the rim where the bridge has crumbled
	for row = -1, 1 do
		for i = -5, 5 do
			local long = 8.6
			local out = if row ~= 0 and i % 3 == 0 then -1.4 else 0
			box(
				model,
				"Deck",
				base,
				row * (9.6 + out / 2),
				-1 + (row + 1) * 0.012 + (i % 2) * 0.02,
				i * long,
				9.6 + out,
				2,
				long - 0.06,
				if (i + row) % 2 == 0 then SKIN.flag else SKIN.flagWarm,
				GROUND
			)
		end
	end
	box(model, "Keel", base, 0, -4, 0, 20, 4, 92, SKIN.stoneDark, GROUND)
	for i = -2, 2 do
		box(folder, "Rib", base, 0, -9, i * 19, 14 - math.abs(i) * 2, 6.4, 5, SKIN.granite)
		box(folder, "RibFoot", base, 0, -15, i * 19, 7 - math.abs(i), 6, 3.6, SKIN.stoneDark)
	end
	-- a low kerb along both edges, broken where the bridge has crumbled: it shows the edge and stops nobody
	for _, side in { -1, 1 } do
		for i = -4, 4, 2 do
			box(
				model,
				"DeckKerb",
				base,
				side * 13.9,
				0.17,
				i * 8.6 + 4.3,
				0.9,
				0.44 + i % 4 * 0.02,
				13.4,
				CLIFF.trim,
				TRIM
			)
		end
	end
	-- a bronze line down the middle and a ring where they meet
	box(model, "Line", base, 0, 0.06, 0, 0.5, 0.08, 84, SKIN.bronze, TRIM)
	Kit.ring(model, "Mark", {
		x = at.X,
		z = at.Z,
		radius = 7,
		depth = 0.5,
		top = at.Y + 0.09,
		height = 0.2,
		segments = 28,
	}, SKIN.windGlow, TRIM)
	for _, side in { -1, 1 } do
		local gate = base
			* CFrame.new(0, 0, side * 45)
			* CFrame.Angles(0, if side > 0 then math.pi else 0, 0)
		Architecture.torii(
			folder,
			gate,
			{ width = 20, height = 19, stone = true, crest = SKIN.windGlow }
		)
		Architecture.banner(
			folder,
			gate * CFrame.new(-13.4, 0, 1),
			15,
			Color3.fromRGB(70, 86, 148),
			SKIN.bronze
		)
		Architecture.banner(
			folder,
			gate * CFrame.new(13.4, 0, 1),
			15,
			Color3.fromRGB(196, 204, 226),
			SKIN.bronze
		)
		-- the stands float beside the bridge, across a gap nobody jumps
		local side_ = base * CFrame.new(side * 38, 1, 0) * CFrame.Angles(0, side * math.pi / 2, 0)
		stand(folder, side_, 40, CLIFF, sign and side > 0)
		gallery(folder, side_, 34, CLIFF)
		box(folder, "StandRock", side_, 0, -6, 4, 36, 8, 11, SKIN.rock)
		box(folder, "StandRock", side_, 3, -12, 4, 22, 6, 8, SKIN.stoneDark)
	end
	Kit.light(
		box(
			folder,
			"Glow",
			base,
			0,
			16,
			0,
			1,
			1,
			1,
			SKIN.windGlow,
			{ solid = false, shadow = false, transparency = 1 }
		),
		Color3.fromRGB(200, 220, 255),
		1.4,
		60
	)
end

-- A round floor of basalt over a bowl of fire.
local function caldera(root: Instance, name: string, at: Vector3)
	local folder = Kit.folder(root, name)
	local model = begin(folder, name .. "Ring", "Volcanic Caldera", at, 34, 15)
	local base = CFrame.new(at)
	Kit.drum(model, "FloorCore", base * CFrame.new(0, -3, 0), 2.9, 25, SKIN.basalt, GROUND)
	for band = 0, 2 do
		Kit.ring(model, "Floor", {
			x = at.X,
			z = at.Z,
			radius = 15.4 + band * 7,
			depth = 7,
			top = at.Y + band % 2 * Kit.BAND,
			step = Kit.STEP,
			height = 3 + band * 0.4,
			segments = 24 + band * 6,
			overlap = -0.3,
			-- the last band has fallen away in places
			skip = if band == 2
				then function(_, index: number): boolean
					return index % 9 == 4
				end
				else nil,
		}, if band == 1 then SKIN.basaltLight else SKIN.basalt, GROUND)
	end
	-- fire shows between the bands, and far below
	Kit.ring(model, "Seam", {
		x = at.X,
		z = at.Z,
		radius = 11.9,
		depth = 0.5,
		top = at.Y + 0.1,
		height = 0.3,
		segments = 30,
	}, SKIN.emberGlow, TRIM)
	Kit.drum(folder, "LavaBowl", base * CFrame.new(0, -19, 0), 2, 96, SKIN.obsidian, GROUND)
	-- molten rock, not a sheet of light: its glow is the lamp's
	Kit.drum(folder, "Lava", base * CFrame.new(0, -17, 0), 0.6, 88, SKIN.lava, TRIM)
	Kit.light(
		box(
			folder,
			"LavaLight",
			base,
			0,
			-10,
			0,
			1,
			1,
			1,
			SKIN.emberGlow,
			{ solid = false, shadow = false, transparency = 1 }
		),
		Color3.fromRGB(255, 120, 60),
		2.4,
		60
	)
	for i = 0, 5 do
		local around = base * CFrame.Angles(0, i * math.pi / 3, 0)
		-- a chain of rock holds the floor up out of the bowl
		box(
			folder,
			"Strut",
			around * CFrame.new(0, -10, 24) * CFrame.Angles(0.5, 0, 0),
			0,
			0,
			0,
			4,
			15,
			4,
			SKIN.basalt
		)
		if i % 3 ~= 0 then
			box(folder, "Spike", around, 0, -4, 47, 5, 24 + i, 5, SKIN.obsidian)
			box(
				folder,
				"SpikeTip",
				around * CFrame.new(0, 10 + i / 2, 47) * CFrame.Angles(0.2, 0.4, 0.1),
				0,
				0,
				0,
				3,
				8,
				3,
				SKIN.basalt
			)
		end
	end
	for _, side in { -1, 1 } do
		local place = base
			* CFrame.new(0, 1, side * 47)
			* CFrame.Angles(0, if side > 0 then 0 else math.pi, 0)
		stand(folder, place, 36, FORGE, false)
		gallery(folder, place, 30, FORGE)
		box(folder, "StandRock", place, 0, -7, 4, 32, 10, 11, SKIN.basalt)
	end
	Kit.emitter(
		Kit.anchor(folder, "Embers", base * CFrame.new(0, -12, 0), Vector3.new(80, 2, 80)),
		"Embers",
		{
			texture = "sparkles_main.dds",
			colors = { Color3.fromRGB(255, 200, 120), Color3.fromRGB(255, 90, 40) },
			sizes = { 0.5, 0.35, 0 },
			alpha = { 0.1, 0.2, 1 },
			life = { 4, 7 },
			speed = { 4, 9 },
			rate = 26,
			spread = 20,
			glow = 1,
		} :: any
	)
end

function Arenas.build(root: Instance)
	skybridge(root, "SkybridgeEast", Vector3.new(AWAY, HEIGHT, 0), true)
	caldera(root, "CalderaSouth", Vector3.new(0, HEIGHT, AWAY))
	skybridge(root, "SkybridgeWest", Vector3.new(-AWAY, HEIGHT, 0), false)
	caldera(root, "CalderaNorth", Vector3.new(0, HEIGHT, -AWAY))
end

-- One small ring for a test world: the marks and the numbers, and a floor.
function Arenas.plain(root: Instance, at: Vector3)
	local model = begin(root, "PlainRing", "Test Ring", at, 34, 15)
	box(model, "Deck", CFrame.new(at), 0, -1, 0, 60, 2, 60, SKIN.flag, GROUND)
	for i = 1, 4 do
		seat(
			model,
			CFrame.new(at + Vector3.new(40, 1, i * 4)),
			"Crowd",
			if i == 4 then "SKILL ISSUE" else nil
		)
	end
end

return Arenas
