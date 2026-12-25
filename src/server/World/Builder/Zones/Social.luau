--!strict
--[[
	The shrine as a place to be: two pads to wait on for a duel and the board that shows who fights now, two chalk rings for a
	friendly bout, a training floor, a gong, a bell that hangs where only a leap reaches it, the round the shrine's people
	walk, perches for birds, and a few small things nobody has to find.
]]

local Interactives = require("../Interactives")
local Kit = require("../Kit")

local SKIN = Kit.SKIN
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options

local Social = {}

local function polar(degrees: number, radius: number, y: number): Vector3
	local angle = math.rad(degrees)
	return Vector3.new(math.cos(angle) * radius, y, math.sin(angle) * radius)
end

local function inward(degrees: number, radius: number, y: number): CFrame
	local at = polar(degrees, radius, y)
	return CFrame.lookAt(at, Vector3.new(0, y, 0))
end

local function centre(model: Model, at: Vector3)
	model:SetAttribute("Centre", Kit.world(at.X, at.Y, at.Z))
end

function Social.pad(parent: Instance, frame: CFrame)
	local model = Kit.model(parent, "QueuePad")
	centre(model, frame.Position)
	model:SetAttribute("Waiting", 0)
	Kit.drum(model, "PadBase", frame, 0.34, 10, SKIN.stoneDark, { shadow = false })
	Kit.drum(model, "PadRing", frame, 0.44, 9, SKIN.bronze, TRIM)
	Kit.drum(model, "PadFace", frame, 0.5, 8.2, SKIN.granite, TRIM)
	-- two blades crossed, inlaid
	for i, turn in { 0.785, -0.785 } do
		box(
			model,
			"PadBlade",
			frame * CFrame.Angles(0, turn, 0),
			0,
			0.5 + i * 0.03,
			0,
			0.5,
			0.1,
			6,
			SKIN.goldGlow,
			TRIM
		)
	end
	Kit.tag(model, "ValleyQueuePad")
end

local function board(parent: Instance, frame: CFrame)
	local model = Kit.model(parent, "DuelBoard")
	centre(model, frame.Position)
	for _, side in { -1, 1 } do
		box(model, "BoardPost", frame, side * 5.4, 4.4, 0, 1, 9.4, 1, SKIN.lacquer)
	end
	box(model, "BoardRoof", frame, 0, 9.4, 0, 14, 0.7, 3, SKIN.roof)
	box(model, "BoardRidge", frame, 0, 9.9, 0, 12, 0.5, 1.2, SKIN.lacquerDark, TRIM)
	local face = box(model, "BoardFace", frame, 0, 5, 0, 9.6, 6, 0.6, SKIN.stoneDark)
	face:SetAttribute("Face", true)
	box(model, "BoardFrame", frame, 0, 8.15, 0.05, 10, 0.4, 0.9, SKIN.bronze, TRIM)
	box(model, "BoardFrame", frame, 0, 1.85, 0.05, 10, 0.4, 0.9, SKIN.bronze, TRIM)
	Kit.tag(model, "ValleyDuelBoard")
end

function Social.sparRing(parent: Instance, at: Vector3)
	local model = Kit.model(parent, "SparRing")
	centre(model, at)
	model:SetAttribute("Radius", 11)
	Kit.ring(model, "Chalk", {
		x = at.X,
		z = at.Z,
		radius = 11,
		depth = 0.42,
		top = at.Y + 0.13,
		height = 0.12,
		segments = 40,
		step = 0.012,
	}, SKIN.paper, TRIM)
	for _, side in { -1, 1 } do
		box(model, "ChalkMark", CFrame.new(at), side * 3, 0.13, 0, 0.35, 0.1, 2.4, SKIN.paper, TRIM)
	end
	Kit.tag(model, "ValleySparRing")
end

function Social.dojo(parent: Instance, frame: CFrame)
	local model = Kit.model(parent, "Dojo")
	centre(model, frame.Position)
	model:SetAttribute("Frame", Kit.worldFrame(frame))
	box(model, "MatEdge", frame, 0, 0.14, 0, 17, 0.36, 8.6, SKIN.lacquerDark, { shadow = false })
	box(model, "Mat", frame, 0, 0.2, 0, 16, 0.4, 7.8, SKIN.paper, { shadow = false })
	box(model, "MatLine", frame, 0, 0.42, 0, 0.2, 0.06, 7, SKIN.lacquer, TRIM)
	Kit.tag(model, "ValleyDojo")
end

function Social.gong(parent: Instance, frame: CFrame)
	local model = Kit.model(parent, "Gong")
	centre(model, (frame * CFrame.new(0, 4.4, 0)).Position)
	model:SetAttribute("Kind", "Gong")
	for _, side in { -1, 1 } do
		box(model, "GongPost", frame, side * 3.6, 4, 0, 0.9, 8.2, 0.9, SKIN.lacquer)
	end
	box(model, "GongBeam", frame, 0, 8, 0, 9.4, 0.8, 1, SKIN.lacquerDark)
	local disc = Kit.part(
		model,
		"Disc",
		frame * CFrame.new(0, 4.4, 0) * CFrame.Angles(0, math.pi / 2, 0),
		Vector3.new(0.45, 5.4, 5.4),
		SKIN.stone,
		{ shape = Enum.PartType.Cylinder }
	)
	disc:SetAttribute("Swings", true)
	local boss = Kit.part(
		model,
		"Boss",
		frame * CFrame.new(0, 4.4, -0.16) * CFrame.Angles(0, math.pi / 2, 0),
		Vector3.new(0.7, 1.7, 1.7),
		SKIN.bronze,
		{ shape = Enum.PartType.Cylinder, solid = false }
	)
	boss:SetAttribute("Swings", true)
	Kit.tag(model, "ValleyChime")
end

function Social.bell(parent: Instance, at: Vector3)
	local model = Kit.model(parent, "AirBell")
	centre(model, at)
	model:SetAttribute("Kind", "Bell")
	for i, spec in { { 0, 2.6, 1.6 }, { -1.1, 3.1, 0.7 }, { 1.1, 1.5, 0.9 } } do
		local part = Kit.drum(
			model,
			"Bell" .. i,
			CFrame.new(at + Vector3.new(0, spec[1] - spec[3] / 2, 0)),
			spec[3],
			spec[2],
			SKIN.goldGlow,
			TRIM
		)
		part:SetAttribute("Swings", true)
	end
	Kit.ring(model, "BellHalo", {
		x = at.X,
		z = at.Z,
		radius = 3,
		depth = 0.24,
		top = at.Y + 0.1,
		height = 0.2,
		segments = 18,
	}, SKIN.bronze, TRIM)
	Kit.tag(model, "ValleyChime")
end

local function mark(parent: Instance, name: string, tag: string, at: Vector3, index: number)
	local part = Kit.part(
		parent,
		name,
		CFrame.new(at),
		Vector3.one,
		SKIN.stone,
		{ solid = false, transparency = 1 }
	)
	part:SetAttribute("Index", index)
	Kit.tag(part, tag)
end

local function secret(parent: Instance, kind: string, frame: CFrame): Model
	local model = Kit.model(parent, "Secret" .. kind)
	model:SetAttribute("Kind", kind)
	centre(model, frame.Position)
	Kit.tag(model, "ValleySecret")
	return model
end

local function tablet(parent: Instance, frame: CFrame, text: string)
	local model = secret(parent, "Tablet", frame)
	box(model, "TabletFoot", frame, 0, 0.1, 0, 2.4, 0.7, 1.4, SKIN.stoneDark)
	local slab = box(
		model,
		"TabletFace",
		frame * CFrame.Angles(-0.18, 0, 0),
		0,
		1.4,
		0,
		1.9,
		2.3,
		0.4,
		SKIN.granite
	)
	Interactives.engrave(slab, "Lore", text, Color3.fromRGB(214, 200, 170))
end

-- Each of these is found in a realm, and set down there in that realm's own drawing (Kit.within).
local SECRETS: { [string]: (folder: Instance) -> () } = {}

function SECRETS.Frost(folder: Instance)
	tablet(folder, Kit.stand(236, -300, 40), "The lake froze the night\nthe gate was closed.")
end

function SECRETS.Dunes(folder: Instance)
	tablet(folder, Kit.stand(-250, 210, 80), "Leave the low sun\nto those who guard it.")
end

function SECRETS.Skybreak(folder: Instance)
	tablet(
		folder,
		Kit.stand(-24, -214, 160),
		"Four came to the seal.\nNone of them asked who made it."
	)

	-- a very small training dummy, asleep on a ledge of the second cliff
	local bed = CFrame.new(-31, 59.3, -244) * CFrame.Angles(0, 0.6, 0)
	local chibi = secret(folder, "Sleeper", bed)
	box(chibi, "Blanket", bed, 0, 0.42, 0.3, 1.7, 0.7, 2, Kit.cloth(Color3.fromRGB(150, 60, 52)))
	Kit.ball(chibi, "Head", (bed * CFrame.new(0, 0.66, -1.2)).Position, 1.3, SKIN.rope)
	for _, side in { -1, 1 } do
		box(chibi, "ClosedEye", bed, side * 0.26, 1.12, -1.62, 0.24, 0.06, 0.1, SKIN.woodDark, TRIM)
	end
	box(chibi, "Pillow", bed, 0, 0.12, -1.3, 1.8, 0.4, 1, SKIN.paper)
end

function SECRETS.Cascades(folder: Instance)
	-- a rune behind the water of the lowest fall
	local rune = CFrame.new(251.6, 13.4, -4) * CFrame.Angles(0, -math.pi / 2, 0)
	local sign = secret(folder, "Rune", rune)
	box(sign, "RuneStone", rune, 0, 0, 0, 3.4, 3.8, 0.5, SKIN.obsidian, TRIM)
	for i, part in { { 0, 0, 0.3, 2.8 }, { 0.6, 0.6, 1.2, 0.3 }, { -0.6, -0.5, 1.2, 0.3 } } do
		box(
			sign,
			"RuneLine",
			rune,
			part[1],
			part[2],
			-0.3 - i * 0.02,
			part[3],
			part[4],
			0.12,
			SKIN.spiritGlow,
			TRIM
		)
	end
end

function SECRETS.Caldera(folder: Instance)
	-- a bench beside a crack that is, by all appearances, on fire
	local bench = Kit.stand(-176, 34, 200)
	local fine = secret(folder, "Fine", bench)
	box(fine, "BenchSeat", bench, 0, 1.1, 0, 3, 0.3, 1.1, SKIN.wood, TRIM)
	for _, side in { -1, 1 } do
		box(fine, "BenchLeg", bench, side * 1.2, 0.5, 0, 0.3, 1.1, 0.9, SKIN.woodDark, TRIM)
	end
	box(
		fine,
		"CrackGlow",
		bench * CFrame.Angles(0, 0.5, 0),
		1.6,
		0.06,
		-1.8,
		0.4,
		0.1,
		3.4,
		SKIN.emberGlow,
		TRIM
	)
	local lamp = box(fine, "FineLamp", bench, -0.9, 1.72, 0, 0.7, 0.94, 0.7, SKIN.warmGlow, TRIM)
	Kit.light(lamp, Color3.fromRGB(255, 170, 90), 1, 9)
	local plaque = box(fine, "FinePlaque", bench, 0, 1.9, 0.52, 2.4, 0.8, 0.14, SKIN.woodDark, TRIM)
	Interactives.engrave(plaque, "Words", "THIS IS FINE", Color3.fromRGB(255, 206, 140))
end

function Social.build(root: Instance)
	local folder = Kit.folder(root, "ShrineLife")
	Social.pad(folder, inward(37, 84.6, 0.06))
	Social.pad(folder, inward(53, 84.6, 0.06))
	board(folder, inward(45, 88, 0))
	Social.sparRing(folder, polar(135, 28, 0))
	Social.sparRing(folder, polar(315, 28, 0))
	Social.dojo(folder, inward(212, 84.8, 0.04))
	Social.gong(folder, inward(135, 87.4, 0))
	Social.bell(folder, polar(248, 34, 17))
	for i = 0, 23 do
		mark(folder, "Path", "ValleyPath", polar(i * 15 + 4, 82.4, 0.1), i + 1)
	end
	-- on two of the gates and on both pavilions
	for i, spot in
		{ { 0, 109.4, 16.3 }, { 66, 119, 10.3 }, { 180, 109.4, 16.3 }, { 204, 119, 10.3 } }
	do
		mark(folder, "Perch", "ValleyPerch", polar(spot[1], spot[2], spot[3]), i)
	end
	for _, realm in { "Skybreak", "Frost", "Dunes", "Cascades", "Caldera" } do
		Kit.within(realm, function()
			SECRETS[realm](folder)
		end)
	end
end

return Social
