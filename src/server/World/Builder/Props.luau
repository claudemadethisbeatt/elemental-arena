--!strict
--[[
	Breakable cover (tag ReactiveProp) and training dummies (tag TrainingTarget). A prop is a model whose parts
	the server hides when it shatters and shows again when it reforms. Attributes it carries:
	  PropKind    "Stone" | "Wood" | "Metal": the chips, dust and sound of its breaking
	  MaxHealth   100 is one heavy landing, or five light strikes
	  Health, Stage (0 whole, 1 cracked, 2 shattered), HitSeq, HitX, HitZ   written by the server
	The dummies have no Humanoid, so combat never takes them for fighters.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("./Architecture")
local Kit = require("./Kit")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local SKIN = Kit.SKIN
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options

local Props = {}

local made = 0

function Props.begin()
	made = 0
end

function Props.count(): number
	return made
end

function Props.start(parent: Instance, name: string, kind: string, health: number): Model
	local model = Kit.model(parent, name)
	model:SetAttribute("PropKind", kind)
	model:SetAttribute("MaxHealth", health)
	model:SetAttribute("Health", health)
	model:SetAttribute("Stage", 0)
	model:SetAttribute("HitSeq", 0)
	Kit.tag(model, WorldConfig.TAGS.prop)
	made += 1
	return model
end

-- Something small that breaks at a touch: a dash through it is enough. It stays broken longer than cover does, because
-- nobody needs it back.
function Props.minor(parent: Instance, name: string, kind: string): Model
	local model = Props.start(parent, name, kind, 12)
	model:SetAttribute("RegenMs", Timings.minorRegenMs)
	return model
end

function Props.crate(parent: Instance, frame: CFrame, size: number)
	local model = Props.minor(parent, "Crate", "Wood")
	box(model, "CrateBody", frame, 0, size / 2 - 0.1, 0, size, size, size, SKIN.wood)
	for _, side in { -1, 1 } do
		box(
			model,
			"CrateSlat",
			frame,
			0,
			size / 2 - 0.1,
			side * (size / 2 + 0.04),
			size + 0.12,
			size * 0.2,
			0.14,
			SKIN.woodDark,
			TRIM
		)
		box(
			model,
			"CrateSlat",
			frame,
			side * (size / 2 + 0.04),
			size / 2 - 0.1,
			0,
			0.14,
			size + 0.1,
			size * 0.2,
			SKIN.woodDark,
			TRIM
		)
	end
	box(
		model,
		"CrateLid",
		frame,
		0,
		size - 0.06,
		0,
		size * 0.9,
		0.14,
		size * 0.9,
		SKIN.woodDark,
		TRIM
	)
end

-- Four stones somebody balanced.
function Props.cairn(parent: Instance, frame: CFrame, skin: Kit.Skin)
	local model = Props.minor(parent, "Cairn", "Stone")
	local y = -0.2
	for i, wide in { 2.4, 1.9, 1.3, 0.8 } do
		local tall = wide * 0.46
		box(
			model,
			"CairnStone",
			frame * CFrame.Angles(0, i * 0.9, 0.05 * (i % 2)),
			0,
			y + tall / 2,
			0,
			wide,
			tall,
			wide * 0.86,
			skin
		)
		y += tall - 0.03
	end
end

function Props.stone(parent: Instance, frame: CFrame, size: number)
	Kit.part(
		parent,
		"Rock",
		frame * CFrame.new(0, size * 0.2, 0) * CFrame.Angles(0.3, 0, 0.2),
		Vector3.new(size, size * 0.8, size * 0.9),
		SKIN.rock,
		{ solid = false, shadow = false }
	)
end

function Props.pillar(
	parent: Instance,
	frame: CFrame,
	height: number,
	width: number,
	masonry: Architecture.Masonry,
	growth: Kit.Skin?
)
	local model = Props.start(parent, "CoverPillar", "Stone", 100)
	Architecture.pillar(
		model,
		frame,
		{ height = height, width = width, masonry = masonry, growth = growth }
	)
end

-- A stone lantern (toro): hexagon of drums, a fire box with corner posts, and a swept cap.
function Props.stoneLantern(
	parent: Instance,
	frame: CFrame,
	scale: number,
	glow: Kit.Skin,
	lit: boolean,
	masonry: Architecture.Masonry?
)
	local m = masonry or Architecture.SHRINE
	local s = scale
	local model = Props.start(parent, "StoneLantern", "Stone", 60)
	Kit.drum(model, "Foot", frame * CFrame.new(0, -0.5, 0), 1.1 * s, 3.2 * s, m.dark)
	Kit.drum(model, "FootStep", frame * CFrame.new(0, 0.55 * s, 0), 0.4 * s, 2.4 * s, m.trim, TRIM)
	Kit.drum(model, "Stem", frame * CFrame.new(0, 0.8 * s, 0), 2.6 * s, 1.15 * s, m.body)
	Kit.drum(model, "StemBand", frame * CFrame.new(0, 1.9 * s, 0), 0.3 * s, 1.4 * s, m.trim, TRIM)
	Kit.drum(model, "Table", frame * CFrame.new(0, 3.3 * s, 0), 0.5 * s, 2.7 * s, m.trim)
	local core =
		box(model, "LanternCore", frame, 0, 4.45 * s, 0, 1.15 * s, 1.1 * s, 1.15 * s, glow, TRIM)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			box(
				model,
				"FirePost",
				frame,
				sx * 0.75 * s,
				4.45 * s,
				sz * 0.75 * s,
				0.35 * s,
				1.35 * s,
				0.35 * s,
				m.body,
				TRIM
			)
		end
	end
	box(model, "CapLow", frame, 0, 5.3 * s, 0, 3.4 * s, 0.4 * s, 3.4 * s, m.dark)
	box(model, "CapMid", frame, 0, 5.65 * s, 0, 2.4 * s, 0.4 * s, 2.4 * s, m.body, TRIM)
	box(model, "CapHigh", frame, 0, 6 * s, 0, 1.4 * s, 0.4 * s, 1.4 * s, m.dark, TRIM)
	for i = 0, 3 do
		local corner = frame
			* CFrame.Angles(0, i * math.pi / 2 + math.pi / 4, 0)
			* CFrame.new(0, 5.55 * s, -2.2 * s)
			* CFrame.Angles(0.5, 0, 0)
		box(model, "CapHorn", corner, 0, 0, 0, 0.5 * s, 0.3 * s, 0.9 * s, m.dark, TRIM)
	end
	Kit.ball(model, "Finial", (frame * CFrame.new(0, 6.5 * s, 0)).Position, 0.8 * s, m.trim, TRIM)
	if lit then
		Kit.light(core, glow.color, 1.7, 20)
	end
end

function Props.barricade(parent: Instance, frame: CFrame, width: number)
	local model = Props.start(parent, "TimberBarricade", "Wood", 70)
	for i = 0, 4 do
		local x = (i / 4 - 0.5) * width
		local tall = 5.4 + (i % 2) * 0.9
		local stake = frame
			* CFrame.new(x, 0, 0)
			* CFrame.Angles(math.rad(-8), 0, math.rad(Kit.random(-4, 4)))
		Kit.drum(model, "Stake", stake * CFrame.new(0, -0.8, 0), tall + 0.8, 0.95, SKIN.wood)
		Kit.wedge(
			model,
			"StakeTip",
			stake * CFrame.new(0, tall, 0),
			Vector3.new(0.7, 1, 0.7),
			SKIN.woodDark,
			TRIM
		)
	end
	for _, y in { 1.8, 3.8 } do
		box(model, "Rail", frame, 0, y, -0.55, width + 1.2, 0.7, 0.45, SKIN.woodDark)
		for i = 0, 4 do
			box(
				model,
				"Lashing",
				frame,
				(i / 4 - 0.5) * width,
				y,
				-0.45,
				1.15,
				0.45,
				1,
				SKIN.rope,
				TRIM
			)
		end
	end
	Kit.span(
		model,
		"Brace",
		(frame * CFrame.new(-width * 0.4, 0, 2.4)).Position,
		(frame * CFrame.new(-width * 0.3, 3.6, 0.2)).Position,
		0.6,
		0.6,
		SKIN.woodDark
	)
	Kit.span(
		model,
		"Brace",
		(frame * CFrame.new(width * 0.4, 0, 2.4)).Position,
		(frame * CFrame.new(width * 0.3, 3.6, 0.2)).Position,
		0.6,
		0.6,
		SKIN.woodDark
	)
end

-- A slab of old wall, already cracked: rough blocks in three courses.
function Props.crackedWall(
	parent: Instance,
	frame: CFrame,
	width: number,
	height: number,
	masonry: Architecture.Masonry
): Model
	local model = Props.start(parent, "CrackedWall", "Stone", 90)
	local courses = 3
	local tall = height / courses
	for course = 0, courses - 1 do
		local blocks = 3 + course % 2
		local wide = width / blocks
		for i = 0, blocks - 1 do
			box(
				model,
				"Block",
				frame * CFrame.Angles(0, Kit.random(-0.03, 0.03), 0),
				(i + 0.5) * wide - width / 2,
				(course + 0.5) * tall,
				Kit.random(-0.15, 0.15),
				wide - 0.12,
				tall - 0.1,
				2.4,
				if (i + course) % 3 == 0 then masonry.trim else masonry.body
			)
		end
	end
	box(
		model,
		"Mortar",
		frame,
		0,
		height / 2,
		0,
		width - 0.4,
		height - 0.4,
		1.7,
		masonry.dark,
		{ shadow = false }
	)
	for i = 1, 3 do
		local crack = frame
			* CFrame.new(Kit.random(-0.3, 0.3) * width, height * (0.2 + 0.2 * i), -1.4)
			* CFrame.Angles(0, 0, Kit.random(-0.9, 0.9))
		box(model, "Fissure", crack, 0, 0, 0, 0.16, height * 0.4, 0.1, SKIN.obsidian, TRIM)
	end
	return model
end

function Props.barrel(parent: Instance, frame: CFrame, scale: number)
	local model = Props.start(parent, "Barrel", "Wood", 30)
	local s = scale
	Kit.drum(model, "Staves", frame, 3.4 * s, 2.3 * s, SKIN.wood)
	Kit.drum(
		model,
		"Belly",
		frame * CFrame.new(0, 0.7 * s, 0),
		2 * s,
		2.6 * s,
		SKIN.wood,
		{ solid = false, shadow = true }
	)
	for _, y in { 0.45, 2.6 } do
		Kit.drum(
			model,
			"Hoop",
			frame * CFrame.new(0, y * s, 0),
			0.28 * s,
			2.52 * s,
			SKIN.iron,
			TRIM
		)
	end
	Kit.drum(
		model,
		"Lid",
		frame * CFrame.new(0, 3.4 * s, 0),
		0.14 * s,
		1.95 * s,
		SKIN.woodDark,
		TRIM
	)
	box(model, "LidBar", frame, 0, 3.6 * s, 0, 1.8 * s, 0.14 * s, 0.4 * s, SKIN.wood, TRIM)
end

function Props.urn(parent: Instance, frame: CFrame, scale: number, color: Color3)
	local clay: Kit.Skin = { material = Enum.Material.Granite, color = color, vary = 0.06 }
	local model = Props.start(parent, "CeramicUrn", "Stone", 25)
	local s = scale
	Kit.drum(model, "UrnFoot", frame, 0.5 * s, 1.4 * s, clay)
	Kit.ball(model, "UrnBody", (frame * CFrame.new(0, 1.7 * s, 0)).Position, 2.8 * s, clay)
	Kit.drum(
		model,
		"UrnBand",
		frame * CFrame.new(0, 1.6 * s, 0),
		0.3 * s,
		2.84 * s,
		SKIN.bronze,
		TRIM
	)
	Kit.drum(model, "UrnNeck", frame * CFrame.new(0, 2.8 * s, 0), 0.8 * s, 1.3 * s, clay)
	Kit.drum(model, "UrnLip", frame * CFrame.new(0, 3.55 * s, 0), 0.25 * s, 1.8 * s, clay, TRIM)
end

function Props.boulder(
	parent: Instance,
	frame: CFrame,
	size: number,
	skin: Kit.Skin,
	vein: Kit.Skin?
)
	local model = Props.start(parent, "Boulder", "Stone", 120)
	for i = 0, 5 do
		local tilt = CFrame.Angles(i * 0.7 + 0.3, i * 1.1, i * 0.5)
		local at = frame
			* CFrame.new(
				Kit.random(-0.2, 0.2) * size,
				size * (0.3 + 0.06 * i),
				Kit.random(-0.2, 0.2) * size
			)
			* tilt
		Kit.part(
			model,
			"Rock",
			at,
			Vector3.new(0.86, 0.72, 0.8) * (size * (1 - i * 0.07)),
			skin,
			{ shadow = i < 3 }
		)
	end
	if vein then
		for i = 0, 2 do
			local at = frame
				* CFrame.Angles(0, i * 2.1, 0)
				* CFrame.new(0, size * 0.42, -size * 0.47)
				* CFrame.Angles(0.2, 0, 0.5 - i * 0.4)
			box(model, "Vein", at, 0, 0, 0, 0.14, size * 0.55, 0.24, vein, TRIM)
		end
	end
end

-- Straw and timber on a stone foot. The client rocks it about the foot when it is hit.
function Props.dummy(parent: Instance, frame: CFrame)
	local model = Kit.model(parent, "TrainingFigure")
	model:SetAttribute("PropKind", "Wood")
	model:SetAttribute("HitSeq", 0)
	model:SetAttribute("Pivot", (Kit.worldFrame(frame * CFrame.new(0, 0.6, 0))).Position)
	Kit.tag(model, WorldConfig.TAGS.dummy)
	Kit.drum(model, "DummyFoot", frame * CFrame.new(0, -0.6, 0), 1.2, 3.6, SKIN.stoneDark)
	Kit.drum(model, "DummyPost", frame, 6.4, 0.7, SKIN.woodDark)
	Kit.drum(model, "DummyBody", frame * CFrame.new(0, 2.1, 0), 2.7, 2.2, SKIN.rope)
	for _, y in { 2.4, 3.4, 4.4 } do
		Kit.drum(
			model,
			"DummyBinding",
			frame * CFrame.new(0, y, 0),
			0.24,
			2.32,
			SKIN.lacquerDark,
			TRIM
		)
	end
	box(model, "DummyArms", frame, 0, 4.1, 0, 5, 0.55, 0.55, SKIN.wood)
	for _, side in { -1, 1 } do
		Kit.ball(
			model,
			"DummyFist",
			(frame * CFrame.new(side * 2.6, 4.1, 0)).Position,
			0.95,
			SKIN.rope,
			TRIM
		)
	end
	Kit.ball(model, "DummyHead", (frame * CFrame.new(0, 6, 0)).Position, 1.7, SKIN.rope)
	Kit.drum(model, "DummyHat", frame * CFrame.new(0, 6.5, 0), 0.22, 3, SKIN.wood, TRIM)
	Kit.drum(model, "DummyHatTop", frame * CFrame.new(0, 6.7, 0), 0.4, 1.5, SKIN.wood, TRIM)
end

return Props
