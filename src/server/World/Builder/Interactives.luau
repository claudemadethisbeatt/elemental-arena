--!strict
--[[
	Seals, their switches, discovery shrines and wind currents. The builder only makes the bodies and writes the
	attributes; the server runtime decides when something opens, the client shows it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("./Architecture")
local Kit = require("./Kit")
local Shrines = require(ReplicatedStorage.Shared.Config.Shrines)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local SKIN = Kit.SKIN
local TAGS = WorldConfig.TAGS
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options

local Interactives = {}

-- Letters cut into the front of a slab. Every name in the world is written on something that stands there.
function Interactives.engrave(slab: BasePart, name: string, text: string, color: Color3): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0.4
	gui.MaxDistance = 140
	local words = Instance.new("TextLabel")
	words.Name = "Words"
	words.Size = UDim2.fromScale(1, 1)
	words.BackgroundTransparency = 1
	words.FontFace = Font.fromEnum(Enum.Font.Fondamento)
	words.TextScaled = true
	words.TextColor3 = color
	words.Text = text
	words.Parent = gui
	local inset = Instance.new("UIPadding")
	inset.PaddingLeft = UDim.new(0.08, 0)
	inset.PaddingRight = UDim.new(0.08, 0)
	inset.PaddingTop = UDim.new(0.12, 0)
	inset.PaddingBottom = UDim.new(0.12, 0)
	inset.Parent = words
	gui.Parent = slab
	return words
end

-- A roadside board on two posts, naming the land ahead. The frame's -Z is the side that is read.
function Interactives.sign(parent: Instance, frame: CFrame, title: string, line: string)
	for _, side in { -1, 1 } do
		Kit.drum(
			parent,
			"SignPost",
			frame * CFrame.new(side * 3.7, -1, 0.3),
			7.6,
			0.8,
			SKIN.woodDark
		)
		Kit.ball(
			parent,
			"SignKnob",
			(frame * CFrame.new(side * 3.7, 6.7, 0.3)).Position,
			0.9,
			SKIN.bronze,
			TRIM
		)
	end
	local board = box(parent, "SignBoard", frame, 0, 4.4, 0, 8.2, 2.9, 0.5, SKIN.wood)
	box(parent, "SignRail", frame, 0, 6.05, 0.02, 8.8, 0.45, 0.8, SKIN.woodDark, TRIM)
	box(parent, "SignRail", frame, 0, 2.75, 0.02, 8.8, 0.45, 0.8, SKIN.woodDark, TRIM)
	Interactives.engrave(board, "Engraving", title .. "\n" .. line, Color3.fromRGB(240, 222, 186))
end

-- A chest that opens once for each player who reaches it. The lid is drawn open on that player's screen alone.
function Interactives.treasure(parent: Instance, id: string, frame: CFrame)
	local model = Kit.model(parent, "Treasure_" .. id)
	model:SetAttribute("TreasureId", id)
	Kit.tag(model, TAGS.treasure)
	box(model, "ChestBody", frame, 0, 0.95, 0, 3.6, 1.9, 2.3, SKIN.wood)
	for _, x in { -1.45, 0, 1.45 } do
		box(model, "ChestBand", frame, x, 0.96, 0, 0.36, 2, 2.44, SKIN.bronze, TRIM)
	end
	box(model, "ChestFoot", frame, 0, 0.1, 0, 3.8, 0.4, 2.5, SKIN.woodDark, TRIM)
	-- the lid turns about its back edge
	local hinge = frame * CFrame.new(0, 1.9, 1.15)
	model:SetAttribute("Hinge", Kit.worldFrame(hinge))
	box(
		model,
		"Lid",
		hinge,
		0,
		0.32,
		-1.15,
		3.7,
		0.66,
		2.4,
		SKIN.woodDark,
		{ solid = false, shadow = true }
	)
	box(model, "Lid", hinge, 0, 0.72, -1.15, 3.3, 0.36, 1.7, SKIN.wood, TRIM)
	for _, x in { -1.45, 0, 1.45 } do
		box(model, "Lid", hinge, x, 0.5, -1.15, 0.36, 1, 2.5, SKIN.bronze, TRIM)
	end
	box(model, "Lid", hinge, 0, 0.1, -2.42, 0.7, 0.8, 0.3, SKIN.ironDark, TRIM)
	local gold = box(model, "Gold", frame, 0, 1.78, 0, 3, 0.2, 1.8, SKIN.sunGlow, TRIM)
	Kit.light(gold, SKIN.sunGlow.color, 1.1, 11)
end

-- A runic energy barrier filling an opening; the frame is the middle of its sill, facing -Z.
function Interactives.gate(
	parent: Instance,
	id: string,
	title: string,
	frame: CFrame,
	width: number,
	height: number,
	glow: Kit.Skin,
	needs: number
)
	local model = Kit.model(parent, "Seal_" .. id)
	model:SetAttribute("GateId", id)
	model:SetAttribute("Title", title)
	model:SetAttribute("Needs", needs)
	model:SetAttribute("Lit", 0)
	model:SetAttribute("Open", false)
	model:SetAttribute("Glow", glow.color)
	Kit.tag(model, TAGS.gate)
	-- one solid pane holds the way; the rest is light laid over it
	local pane = box(
		model,
		"Barrier",
		frame,
		0,
		height / 2,
		0,
		width,
		height,
		0.8,
		{ material = Enum.Material.ForceField, color = glow.color },
		{ transparency = 0.35, shadow = false }
	)
	local columns = math.max(3, math.floor(width / 3.4))
	local rows = math.max(3, math.floor(height / 3.4))
	for c = 0, columns - 1 do
		for r = 0, rows - 1 do
			local tile = box(
				model,
				"Shard",
				frame,
				((c + 0.5) / columns - 0.5) * width,
				(r + 0.5) / rows * height,
				(c + r) % 2 * 0.06 - 0.5,
				width / columns - 0.18,
				height / rows - 0.18,
				0.14,
				{
					material = Enum.Material.Glass,
					color = glow.color:Lerp(Color3.new(1, 1, 1), 0.25),
				},
				TRIM
			)
			tile.Transparency = 0.72
		end
	end
	-- the sigil: two turned squares inside a ring
	local centre = frame * CFrame.new(0, height * 0.5, -0.75)
	local size = math.min(width, height) * 0.3
	for i = 0, 11 do
		local spoke = centre * CFrame.Angles(0, 0, i * math.pi / 6)
		box(model, "Sigil", spoke, 0, size * 1.25, 0, size * 0.62, 0.16, 0.12, glow, TRIM)
	end
	for turn = 0, 1 do
		for side = 0, 3 do
			local edge = centre * CFrame.Angles(0, 0, side * math.pi / 2 + turn * math.pi / 4)
			box(
				model,
				"Sigil",
				edge,
				0,
				size * 0.72,
				-0.02 - turn * 0.03,
				size * 1.44,
				0.14,
				0.1,
				glow,
				TRIM
			)
		end
	end
	-- written in light on the seal itself, so the words go when it does
	local words = Interactives.engrave(
		pane,
		"SealLabel",
		string.format("%s\nSEALED  0 / %d", title, needs),
		glow.color:Lerp(Color3.new(1, 1, 1), 0.5)
	)
	words.Size = UDim2.fromScale(1, 0.24)
	words.Position = UDim2.fromScale(0, 0.03)
	Kit.light(pane, glow.color, 2, 26)
	Kit.anchor(model, "Burst", centre, Vector3.new(width * 0.8, height * 0.8, 0.5))
end

local function flame(part: BasePart, color: Color3, enabled: boolean)
	local fire = Kit.emitter(part, "Flame", {
		texture = "fire_main.dds",
		colors = { color:Lerp(Color3.new(1, 1, 0.8), 0.5), color },
		sizes = { 1.5, 1.9, 0.4 },
		alpha = { 0.25, 0.3, 1 },
		rate = 16,
		life = { 0.5, 0.9 },
		speed = { 3, 5 },
		spread = 10,
		spin = 60,
		glow = 0.85,
		lit = 0,
	})
	fire.Enabled = enabled
	fire:SetAttribute("Off", not enabled)
	local embers = Kit.emitter(part, "Embers", {
		texture = "sparkles_main.dds",
		colors = { color:Lerp(Color3.new(1, 1, 1), 0.4), color },
		sizes = { 0.22, 0.16, 0.05 },
		alpha = { 0, 0.1, 1 },
		rate = 6,
		life = { 1.2, 2.4 },
		speed = { 3, 6 },
		spread = 25,
		push = Vector3.new(1, 2, 0.5),
		glow = 1,
		lit = 0,
	})
	embers.Enabled = enabled
	embers:SetAttribute("Off", not enabled)
end

-- An iron fire bowl on a stone foot. Lit ones are scenery that flares; an unlit one is a switch.
function Interactives.brazier(
	parent: Instance,
	frame: CFrame,
	scale: number,
	glow: Kit.Skin,
	masonry: Architecture.Masonry,
	switch: { gate: string, action: string }?
)
	local model = Kit.model(parent, "Brazier")
	local s = scale
	box(model, "BrazierFoot", frame, 0, 0.2 * s, 0, 3.6 * s, 1.4 * s, 3.6 * s, masonry.dark)
	box(model, "BrazierStep", frame, 0, 1.05 * s, 0, 2.8 * s, 0.5 * s, 2.8 * s, masonry.trim, TRIM)
	Kit.drum(
		model,
		"BrazierStem",
		frame * CFrame.new(0, 1.2 * s, 0),
		1.9 * s,
		1.3 * s,
		masonry.body
	)
	for i = 0, 3 do
		local arm = frame
			* CFrame.Angles(0, i * math.pi / 2, 0)
			* CFrame.new(0, 2.7 * s, -1.25 * s)
			* CFrame.Angles(-0.5, 0, 0)
		box(
			model,
			"BrazierClaw",
			arm,
			0,
			0.5 * s,
			0,
			0.35 * s,
			2 * s,
			0.35 * s,
			SKIN.ironDark,
			TRIM
		)
	end
	Kit.drum(model, "BrazierBowl", frame * CFrame.new(0, 3 * s, 0), 0.9 * s, 3 * s, SKIN.iron)
	Kit.drum(
		model,
		"BrazierRim",
		frame * CFrame.new(0, 3.75 * s, 0),
		0.3 * s,
		3.4 * s,
		SKIN.ironDark,
		TRIM
	)
	local lit = switch == nil
	local coals = Kit.drum(
		model,
		"Coals",
		frame * CFrame.new(0, 3.95 * s, 0),
		0.24 * s,
		2.5 * s,
		if lit then glow else SKIN.obsidian,
		TRIM
	)
	flame(coals, glow.color, lit)
	local light = Kit.light(coals, glow.color, 2.4, 26)
	light.Enabled = lit
	light:SetAttribute("Off", not lit)
	model:SetAttribute("Glow", glow.color)
	if switch then
		model:SetAttribute("GateId", switch.gate)
		model:SetAttribute("SwitchKind", "Prompt")
		model:SetAttribute("Lit", false)
		Kit.tag(model, TAGS.switch)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "Ignite"
		prompt.ActionText = switch.action
		prompt.ObjectText = "Seal of the " .. switch.gate
		prompt.HoldDuration = 0.7
		prompt.MaxActivationDistance = 11
		prompt.RequiresLineOfSight = false
		prompt.Parent = coals
	end
end

-- A spirit pad: standing on it (or landing on it) rings it awake.
function Interactives.resonancePad(parent: Instance, frame: CFrame, glow: Kit.Skin, gate: string)
	local model = Kit.model(parent, "ResonancePad")
	model:SetAttribute("GateId", gate)
	model:SetAttribute("SwitchKind", "Pad")
	model:SetAttribute("Lit", false)
	model:SetAttribute("Glow", glow.color)
	Kit.tag(model, TAGS.switch)
	Kit.drum(model, "PadFoot", frame * CFrame.new(0, -3, 0), 3.4, 11, SKIN.stoneDark)
	Kit.drum(model, "PadStep", frame, 0.75, 9, SKIN.stone)
	Kit.drum(model, "PadFace", frame * CFrame.new(0, 0.5, 0), 0.35, 7, SKIN.stoneLight)
	local core =
		Kit.drum(model, "Coals", frame * CFrame.new(0, 0.6, 0), 0.31, 2.4, SKIN.obsidian, TRIM)
	for i = 0, 7 do
		local spoke = frame * CFrame.Angles(0, i * math.pi / 4, 0)
		box(model, "PadRune", spoke, 0, 0.86, -2.4, 0.3, 0.1, 1.5, SKIN.obsidian, TRIM)
	end
	local light = Kit.light(core, glow.color, 2.2, 22)
	light.Enabled = false
	light:SetAttribute("Off", true)
end

-- A discovery shrine: an altar of turned and squared stones, and over it three bronze arms that bend in round a dormant
-- crystal, which wakes, once, for whoever finds it.
function Interactives.beacon(
	parent: Instance,
	id: string,
	frame: CFrame,
	glow: Kit.Skin,
	masonry: Architecture.Masonry
)
	local shrine = Shrines.BY_ID[id]
	assert(shrine, "no shrine is called " .. id .. " in Config/Shrines")
	local model = Kit.model(parent, "Beacon_" .. id)
	model:SetAttribute("BeaconId", id)
	model:SetAttribute("Title", shrine.title)
	model:SetAttribute("Place", Kit.worldFrame(frame))
	model:SetAttribute("Glow", glow.color)
	Kit.tag(model, TAGS.beacon)
	Kit.drum(model, "AltarFoot", frame * CFrame.new(0, -1, 0), 1.7, 6.4, masonry.dark)
	Kit.drum(model, "AltarStep", frame * CFrame.new(0, 0.6, 0), 0.5, 5, masonry.trim)
	box(model, "AltarBase", frame, 0, 1.3, 0, 2.5, 0.6, 2.5, masonry.dark, TRIM)
	box(model, "AltarStem", frame, 0, 2.5, 0, 1.7, 2.8, 1.7, masonry.body)
	box(model, "AltarBand", frame, 0, 2.3, 0, 1.86, 0.26, 1.86, SKIN.bronze, TRIM)
	box(model, "AltarNeck", frame, 0, 3.68, 0, 2.2, 0.32, 2.2, masonry.dark, TRIM)
	box(model, "AltarTable", frame, 0, 4.04, 0, 2.9, 0.42, 2.9, masonry.trim)
	Kit.drum(model, "AltarRing", frame * CFrame.new(0, 4.2, 0), 0.26, 2.3, SKIN.bronze, TRIM)
	for i = 0, 2 do
		local arm = frame * CFrame.Angles(0, i * math.pi * 2 / 3, 0)
		local foot = (arm * CFrame.new(0, 4.3, -0.95)).Position
		local bend = (arm * CFrame.new(0, 6.1, -1.6)).Position
		local tip = (arm * CFrame.new(0, 7.9, -0.75)).Position
		Kit.rod(model, "AltarProng", foot, bend, 0.36, SKIN.bronze, TRIM)
		Kit.rod(model, "AltarProng", bend, tip, 0.27, SKIN.bronze, TRIM)
	end
	local crystal = Kit.part(
		model,
		"Crystal",
		frame * CFrame.new(0, 6.1, 0) * CFrame.Angles(math.rad(45), 0, math.rad(35)),
		Vector3.new(1.3, 1.3, 1.3),
		{
			material = Enum.Material.Glass,
			color = glow.color:Lerp(Color3.new(0.3, 0.3, 0.35), 0.45),
		},
		TRIM
	)
	local light = Kit.light(crystal, glow.color, 2, 22)
	light.Enabled = false
	light:SetAttribute("Off", true)
end

-- A rising column of wind. `speed` is studs per second at its heart; it lets go at the top.
function Interactives.updraft(
	parent: Instance,
	x: number,
	y: number,
	z: number,
	radius: number,
	height: number,
	speed: number
)
	local base = CFrame.new(x, y, z)
	Kit.drum(
		parent,
		"UpdraftFoot",
		base * CFrame.new(0, -1.4, 0),
		1.7,
		radius * 2 + 2,
		SKIN.stoneDark
	)
	Kit.drum(parent, "UpdraftRing", base * CFrame.new(0, 0.2, 0), 0.2, radius * 2, SKIN.stone)
	Kit.drum(
		parent,
		"UpdraftGlyph",
		base * CFrame.new(0, 0.3, 0),
		0.15,
		radius * 0.7,
		SKIN.windGlow,
		TRIM
	)
	for i = 0, 5 do
		box(
			parent,
			"UpdraftRune",
			base * CFrame.Angles(0, i * math.pi / 3, 0),
			0,
			0.43,
			-radius * 0.68,
			0.28,
			0.1,
			radius * 0.4,
			SKIN.windGlow,
			TRIM
		)
	end
	local column = Kit.part(
		parent,
		"Updraft",
		base * CFrame.new(0, height / 2, 0),
		Vector3.new(radius * 2, height, radius * 2),
		SKIN.windGlow,
		{ solid = false, transparency = 1 }
	)
	column:SetAttribute("Radius", radius)
	column:SetAttribute("Speed", speed)
	Kit.tag(column, TAGS.updraft)
	local source = Kit.anchor(
		parent,
		"WindSource",
		base * CFrame.new(0, 0.6, 0),
		Vector3.new(radius * 1.5, 0.4, radius * 1.5)
	)
	Kit.emitter(source, "Current", {
		texture = "smoke_main.dds",
		colors = { Color3.fromRGB(226, 240, 255) },
		sizes = { 1.2, 2.6, 0.6 },
		alpha = { 0.86, 0.82, 1 },
		rate = 12,
		life = { height / speed * 0.9, height / speed * 1.3 },
		speed = { speed * 0.8, speed },
		spread = 2,
		spin = 220,
		glow = 0.4,
	})
	Kit.emitter(source, "Motes", {
		texture = "sparkles_main.dds",
		colors = { Color3.fromRGB(200, 224, 255) },
		sizes = { 0.16, 0.22, 0.05 },
		alpha = { 0.2, 0.2, 1 },
		rate = 10,
		life = { height / speed, height / speed * 1.4 },
		speed = { speed * 0.7, speed },
		spread = 3,
		glow = 1,
		lit = 0,
	})
end

-- A wind pad that throws a fighter to a landing point (map space, the ground there).
function Interactives.launchPad(
	parent: Instance,
	x: number,
	y: number,
	z: number,
	target: Vector3,
	arc: number
)
	local base = CFrame.new(x, y, z)
	Kit.drum(parent, "LaunchFoot", base * CFrame.new(0, -1.5, 0), 2, 9, SKIN.stoneDark)
	Kit.drum(parent, "LaunchStep", base * CFrame.new(0, 0.3, 0), 0.4, 7.6, SKIN.bronze)
	local plate =
		Kit.drum(parent, "LaunchPad", base * CFrame.new(0, 0.5, 0), 0.3, 6.6, SKIN.stoneLight)
	local toward = CFrame.lookAt(base.Position, Vector3.new(target.X, y, target.Z))
	for i = 0, 2 do
		for _, side in { -1, 1 } do
			local chevron = toward
				* CFrame.new(side * 0.85, 0.84, 1.2 - i * 1.3)
				* CFrame.Angles(0, side * 0.75, 0)
			box(parent, "LaunchChevron", chevron, 0, 0, 0, 0.32, 0.1, 2.1, SKIN.windGlow, TRIM)
		end
	end
	plate:SetAttribute("Target", Kit.world(target.X, target.Y, target.Z))
	plate:SetAttribute("Arc", arc)
	Kit.tag(plate, TAGS.launch)
	Kit.emitter(
		Kit.anchor(parent, "PadSource", base * CFrame.new(0, 1, 0), Vector3.new(5, 0.3, 5)),
		"Breath",
		{
			texture = "smoke_main.dds",
			colors = { Color3.fromRGB(220, 236, 255) },
			sizes = { 0.8, 1.6, 0.4 },
			alpha = { 0.85, 0.85, 1 },
			rate = 7,
			life = { 0.8, 1.3 },
			speed = { 7, 11 },
			spread = 5,
			spin = 180,
			glow = 0.4,
		}
	)
end

-- One pouring sheet of a waterfall: layered translucent strips the client scrolls, foam and mist.
function Interactives.falls(
	parent: Instance,
	lip: Vector3,
	foot: number,
	width: number,
	heading: number
)
	local tall = lip.Y - foot
	local frame = CFrame.new(lip) * CFrame.Angles(0, math.rad(heading), 0)
	for i = 0, 2 do
		local sheet = box(
			parent,
			"FallSheet",
			frame,
			(i - 1) * width * 0.05,
			-tall / 2 + 0.6,
			-0.5 - i * 0.45,
			width * (1 - i * 0.16),
			tall + 1.2,
			0.35,
			SKIN.water,
			TRIM
		)
		sheet.Transparency = 0.38 + i * 0.12
		sheet.Reflectance = 0.06
	end
	-- streaks of white water; the client slides them down and wraps them
	local streaks = math.floor(width / 1.7)
	for i = 0, streaks - 1 do
		local long = tall * Kit.random(0.22, 0.4)
		local streak = box(
			parent,
			"FallStreak",
			frame,
			((i + 0.5) / streaks - 0.5) * width * 0.94,
			-tall * Kit.random(0.2, 0.8),
			-1.7 - (i % 3) * 0.12,
			Kit.random(0.35, 0.9),
			long,
			0.12,
			SKIN.foam,
			TRIM
		)
		streak.Transparency = 0.42
		streak:SetAttribute("Top", Kit.world(0, lip.Y, 0).Y)
		streak:SetAttribute("Foot", Kit.world(0, foot, 0).Y)
		streak:SetAttribute("Speed", Kit.random(22, 34))
		Kit.tag(streak, TAGS.falls)
	end
	-- the spout: a worn slab from the shelf above to the edge, with the stream lying on it
	box(parent, "FallLip", frame, 0, -0.75, 3.4, width + 2.4, 1.3, 8.6, SKIN.stoneDark)
	for _, side in { -1, 1 } do
		box(parent, "FallCheek", frame, side * (width / 2 + 1), 0.16, 3, 1.8, 2.2, 7.4, SKIN.stone)
	end
	local stream = box(parent, "FallStream", frame, 0, 0, 3.6, width, 0.3, 8.8, SKIN.water, TRIM)
	stream.Transparency = 0.4
	local pool = Kit.anchor(
		parent,
		"FallFoot",
		frame * CFrame.new(0, -tall + 0.4, -2.2),
		Vector3.new(width, 0.4, 3)
	)
	Kit.emitter(pool, "Foam", {
		texture = "smoke_main.dds",
		colors = { Color3.fromRGB(232, 248, 250) },
		sizes = { 1.4, 3.4, 4.6 },
		alpha = { 0.45, 0.7, 1 },
		rate = width * 1.6,
		life = { 0.8, 1.5 },
		speed = { 3, 7 },
		spread = 55,
		push = Vector3.new(0, -5, 0),
		spin = 60,
	})
	Kit.emitter(pool, "Mist", {
		texture = "smoke_main.dds",
		colors = { Color3.fromRGB(224, 242, 246) },
		sizes = { 5, 10, 14 },
		alpha = { 0.88, 0.9, 1 },
		rate = width * 0.3,
		life = { 3, 5 },
		speed = { 1.5, 3.5 },
		spread = 70,
		push = Vector3.new(0.6, 0.5, 0.2),
		spin = 14,
	})
end

return Interactives
