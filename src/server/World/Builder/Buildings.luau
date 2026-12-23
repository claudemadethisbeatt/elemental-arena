--!strict
-- Whole structures assembled from the masonry kit: pavilions, pagodas, halls, chimneys, catwalks, the spire.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Architecture = require("./Architecture")
local Kit = require("./Kit")
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local SKIN = Kit.SKIN
local box = Kit.box
local TRIM = { solid = false, shadow = false } :: Kit.Options
local DETAIL = { solid = false, shadow = true } :: Kit.Options

local Buildings = {}

export type PavilionSpec = {
	width: number,
	depth: number,
	height: number, -- floor to eave
	roof: Kit.Skin,
	walls: boolean?, -- lattice screens on every side but the front
	rise: number?,
}

-- An open timber pavilion on a stepped stone platform, with tie beams, brackets and a swept roof.
function Buildings.pavilion(parent: Instance, frame: CFrame, spec: PavilionSpec)
	local w, d, h = spec.width, spec.depth, spec.height
	box(parent, "Platform", frame, 0, -1.6, 0, w + 5, 4.4, d + 5, SKIN.stoneDark)
	box(parent, "PlatformStep", frame, 0, 0.8, 0, w + 3, 0.7, d + 3, SKIN.stone)
	box(parent, "Boards", frame, 0, 1.2, 0, w + 0.6, 0.3, d + 0.6, SKIN.wood)
	Architecture.stairs(
		parent,
		frame * CFrame.new(0, -0.5, -d / 2 - 5.2),
		8,
		1.4,
		-2.4,
		Architecture.SHRINE,
		false
	)
	local floor = 1.35
	local across = math.max(2, math.floor(w / 9 + 0.5))
	local along = math.max(2, math.floor(d / 9 + 0.5))
	local function post(x: number, z: number)
		Kit.drum(
			parent,
			"PostStone",
			frame * CFrame.new(x, floor, z),
			0.5,
			2.1,
			SKIN.stoneLight,
			TRIM
		)
		Kit.drum(parent, "Post", frame * CFrame.new(x, floor + 0.3, z), h - 0.3, 1.25, SKIN.lacquer)
		Kit.drum(
			parent,
			"PostCollar",
			frame * CFrame.new(x, floor + h - 1.5, z),
			0.4,
			1.5,
			SKIN.bronze,
			TRIM
		)
		box(parent, "Bracket", frame, x, floor + h - 0.3, z, 2.6, 0.5, 0.8, SKIN.woodDark, TRIM)
		box(parent, "Bracket", frame, x, floor + h - 0.28, z, 0.8, 0.5, 2.6, SKIN.woodDark, TRIM)
	end
	for i = 0, across do
		local x = (i / across - 0.5) * w
		post(x, -d / 2)
		post(x, d / 2)
	end
	for i = 1, along - 1 do
		local z = (i / along - 0.5) * d
		post(-w / 2, z)
		post(w / 2, z)
	end
	for _, side in { -1, 1 } do
		box(
			parent,
			"TieBeam",
			frame,
			0,
			floor + h - 1,
			side * d / 2,
			w + 2,
			0.8,
			0.6,
			SKIN.lacquerDark,
			DETAIL
		)
		box(
			parent,
			"TieBeam",
			frame,
			side * w / 2,
			floor + h - 1,
			0,
			0.6,
			0.77,
			d + 2,
			SKIN.lacquerDark,
			DETAIL
		)
		-- a carved frieze of short struts under the beam
		for i = 1, across * 3 do
			box(
				parent,
				"Frieze",
				frame,
				((i - 0.5) / (across * 3) - 0.5) * w,
				floor + h - 1.97,
				side * d / 2,
				0.3,
				1.2,
				0.3,
				SKIN.woodDark,
				TRIM
			)
		end
		box(
			parent,
			"FriezeRail",
			frame,
			0,
			floor + h - 2.7,
			side * d / 2,
			w,
			0.3,
			0.4,
			SKIN.woodDark,
			TRIM
		)
	end
	if spec.walls then
		local function screen(at: CFrame, long: number)
			box(parent, "ScreenSill", at, 0, 1.5, 0, long, 3, 0.7, SKIN.woodDark)
			local pane = box(
				parent,
				"ScreenPaper",
				at,
				0,
				h / 2 + 0.6,
				0,
				long - 0.4,
				h - 4.6,
				0.25,
				SKIN.paper
			)
			pane.Transparency = 0.12
			local bars = math.floor(long / 1.5)
			for i = 0, bars do
				box(
					parent,
					"ScreenBar",
					at,
					(i / bars - 0.5) * long,
					h / 2 + 0.6,
					0,
					0.22,
					h - 4.4,
					0.5,
					SKIN.woodDark,
					TRIM
				)
			end
			for i = 1, 3 do
				box(
					parent,
					"ScreenRail",
					at,
					0,
					3 + i * (h - 4.4) / 4,
					0,
					long,
					0.22,
					0.46,
					SKIN.woodDark,
					TRIM
				)
			end
		end
		local base = frame * CFrame.new(0, floor, 0)
		screen(base * CFrame.new(0, 0, d / 2), w - 1.2)
		screen(base * CFrame.new(-w / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), d - 1.2)
		screen(base * CFrame.new(w / 2, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), d - 1.2)
	end
	Architecture.roof(parent, frame * CFrame.new(0, floor + h + 0.4, 0), {
		width = w + 6,
		depth = d + 9,
		rise = spec.rise or 6.5,
		tile = spec.roof,
		ribs = true,
	})
end

-- A pagoda: storeys that shrink as they climb, warm windows, a bronze mast. The far ones are scenery only; a `solid`
-- one can be walked up to and climbed.
function Buildings.pagoda(
	parent: Instance,
	frame: CFrame,
	width: number,
	storeys: number,
	tile: Kit.Skin,
	solid: boolean?
)
	local quiet = { solid = solid == true, shadow = true } :: Kit.Options
	box(parent, "PagodaBase", frame, 0, 0, 0, width * 1.5, 12, width * 1.5, SKIN.stoneDark, quiet)
	local y = 6
	for storey = 0, storeys - 1 do
		local w = width * (1 - storey * 0.14)
		local tall = width * 0.5 * (1 - storey * 0.05)
		box(
			parent,
			"PagodaWall",
			frame,
			0,
			y + tall / 2,
			0,
			w * 0.8,
			tall,
			w * 0.8,
			SKIN.plaster,
			quiet
		)
		for _, side in { -1, 1 } do
			box(
				parent,
				"PagodaWindow",
				frame,
				0,
				y + tall * 0.45,
				side * w * 0.405,
				w * 0.3,
				tall * 0.42,
				0.2,
				SKIN.warmGlow,
				TRIM
			)
			box(
				parent,
				"PagodaWindow",
				frame,
				side * w * 0.405,
				y + tall * 0.45,
				0,
				0.2,
				tall * 0.42,
				w * 0.3,
				SKIN.warmGlow,
				TRIM
			)
			for _, other in { -1, 1 } do
				box(
					parent,
					"PagodaPost",
					frame,
					side * w * 0.4,
					y + tall / 2,
					other * w * 0.4,
					w * 0.07,
					tall + 0.08,
					w * 0.07,
					SKIN.lacquer,
					TRIM
				)
			end
		end
		y += tall
		for i = 0, 3 do
			local eave = frame
				* CFrame.new(0, y - tall * 0.04, 0)
				* CFrame.Angles(0, i * math.pi / 2, 0)
				* CFrame.new(0, 0, -w * 0.36)
			Kit.wedge(
				parent,
				"PagodaRoof",
				eave,
				Vector3.new(w * 1.44, tall * 0.34, w * 0.72),
				tile,
				quiet
			)
		end
		y += tall * 0.2
	end
	Kit.drum(
		parent,
		"PagodaMast",
		frame * CFrame.new(0, y, 0),
		width * 0.7,
		width * 0.06,
		SKIN.bronze,
		quiet
	)
	for i = 1, 4 do
		Kit.drum(
			parent,
			"PagodaRing",
			frame * CFrame.new(0, y + width * 0.12 * i, 0),
			width * 0.03,
			width * (0.2 - 0.03 * i),
			SKIN.bronze,
			TRIM
		)
	end
end

-- A tapering brick kiln chimney with iron hoops, glowing vents, smoke and embers.
function Buildings.chimney(parent: Instance, frame: CFrame, height: number, width: number)
	box(parent, "KilnBase", frame, 0, 1, 0, width * 1.7, 6, width * 1.7, SKIN.obsidian)
	box(
		parent,
		"KilnStep",
		frame,
		0,
		4.4,
		0,
		width * 1.4,
		1.2,
		width * 1.4,
		SKIN.basaltLight,
		DETAIL
	)
	local stages = 4
	local y = 4.8
	for i = 0, stages - 1 do
		local tall = (height - 5) / stages
		local w = width * (1 - i * 0.13)
		box(
			parent,
			"KilnShaft",
			frame * CFrame.Angles(0, i * 0.02, 0),
			0,
			y + tall / 2,
			0,
			w,
			tall + 0.1,
			w,
			SKIN.basalt
		)
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				box(
					parent,
					"KilnEdge",
					frame,
					sx * w * 0.47,
					y + tall / 2,
					sz * w * 0.47,
					w * 0.16,
					tall,
					w * 0.16,
					SKIN.basaltLight,
					TRIM
				)
			end
		end
		box(
			parent,
			"KilnHoop",
			frame,
			0,
			y + tall * 0.94,
			0,
			w * 1.16,
			0.9,
			w * 1.16,
			SKIN.iron,
			TRIM
		)
		if i < 3 then
			for side = 0, 3 do
				local face = frame
					* CFrame.new(0, y + tall * 0.45, 0)
					* CFrame.Angles(0, side * math.pi / 2, 0)
				for slot = -1, 1 do
					box(
						parent,
						"KilnVent",
						face,
						slot * w * 0.17,
						0,
						-w * 0.498,
						w * 0.06,
						tall * 0.26,
						0.2,
						SKIN.emberGlow,
						TRIM
					)
				end
				box(
					parent,
					"KilnVentHood",
					face,
					0,
					tall * 0.17,
					-w * 0.52,
					w * 0.62,
					0.5,
					0.8,
					SKIN.ironDark,
					TRIM
				)
			end
		end
		y += tall
	end
	local crown = box(
		parent,
		"KilnCrown",
		frame,
		0,
		y + 0.7,
		0,
		width * 0.86,
		1.5,
		width * 0.86,
		SKIN.obsidian
	)
	Kit.light(crown, SKIN.emberGlow.color, 3, 40)
	Kit.emitter(crown, "Smoke", {
		texture = "smoke_main.dds",
		colors = { Color3.fromRGB(92, 72, 70), Color3.fromRGB(52, 46, 54) },
		sizes = { 5, 11, 18 },
		alpha = { 0.55, 0.72, 1 },
		rate = 5,
		life = { 6, 9 },
		speed = { 7, 10 },
		spread = 8,
		push = Vector3.new(2.4, 1, 1),
		spin = 18,
	})
	Kit.emitter(crown, "Embers", {
		texture = "sparkles_main.dds",
		colors = { Color3.fromRGB(255, 196, 110), Color3.fromRGB(255, 84, 30) },
		sizes = { 0.4, 0.28, 0.08 },
		alpha = { 0, 0.1, 1 },
		rate = 10,
		life = { 2.5, 5 },
		speed = { 8, 15 },
		spread = 18,
		push = Vector3.new(3, 1, 1),
		spin = 90,
		glow = 1,
		lit = 0,
	})
end

-- A riveted iron walkway on trusses, from deck point to deck point.
function Buildings.catwalk(parent: Instance, from: Vector3, to: Vector3, width: number)
	local along = to - from
	local length = along.Magnitude
	local right = Vector3.new(-along.Z, 0, along.X).Unit
	local plates = math.max(2, math.floor(length / 5 + 0.5))
	for i = 0, plates - 1 do
		local a, b = from + along * (i / plates), from + along * ((i + 1) / plates)
		local drop = Vector3.new(0, -0.3 + (i % 2) * 0.04, 0)
		Kit.span(parent, "Plate", a + drop, b + drop, width, 0.6, SKIN.iron)
		local joint = CFrame.lookAt(a, a + right)
		box(parent, "PlateSeam", joint, 0, 0.09, 0, 0.5, 0.18, width, SKIN.ironDark, TRIM)
		for _, side in { -1, 1 } do
			local edge = right * (side * (width / 2 - 0.2))
			Kit.rod(
				parent,
				"Stanchion",
				a + edge,
				a + edge + Vector3.new(0, 3, 0),
				0.32,
				SKIN.ironDark,
				TRIM
			)
			-- truss under the plates
			Kit.rod(
				parent,
				"Truss",
				a + edge - Vector3.new(0, 0.5, 0),
				b + edge - Vector3.new(0, 2.4, 0),
				0.34,
				SKIN.ironDark,
				TRIM
			)
		end
	end
	for _, side in { -1, 1 } do
		local edge = right * (side * (width / 2 - 0.2))
		Kit.rod(
			parent,
			"Handrail",
			from + edge + Vector3.new(0, 3, 0),
			to + edge + Vector3.new(0, 3, 0),
			0.4,
			SKIN.iron,
			TRIM
		)
		Kit.rod(
			parent,
			"Handrail",
			from + edge + Vector3.new(0, 1.7, 0),
			to + edge + Vector3.new(0, 1.7, 0),
			0.24,
			SKIN.iron,
			TRIM
		)
		Kit.span(
			parent,
			"Girder",
			from + edge - Vector3.new(0, 0.9, 0),
			to + edge - Vector3.new(0, 0.9, 0),
			0.5,
			1.1,
			SKIN.ironDark,
			DETAIL
		)
		Kit.rod(
			parent,
			"Stanchion",
			to + edge,
			to + edge + Vector3.new(0, 3, 0),
			0.32,
			SKIN.ironDark,
			TRIM
		)
	end
end

export type HallSpec = {
	width: number, -- inside, across the door
	depth: number,
	height: number,
	door: number,
	doorHeight: number,
	masonry: Architecture.Masonry,
	runes: Kit.Skin,
	skylight: boolean?,
}

-- A sealed stone hall: buttressed walls, a framed doorway in the front (-Z) and a stepped roof. The frame is
-- the middle of its floor.
function Buildings.hall(parent: Instance, frame: CFrame, spec: HallSpec)
	local w, d, h, m = spec.width, spec.depth, spec.height, spec.masonry
	local thick = 3
	box(parent, "HallFloor", frame, 0, -2, 0, w + 6, 4, d + 6, m.dark)
	for i = 0, math.floor(w / 6) - 1 do
		for j = 0, math.floor(d / 6) - 1 do
			box(
				parent,
				"HallFlag",
				frame,
				(i + 0.5) * 6 - math.floor(w / 6) * 3,
				0.02 + ((i + j) % 2) * 0.04,
				(j + 0.5) * 6 - math.floor(d / 6) * 3,
				5.7,
				0.2,
				5.7,
				if (i + j) % 2 == 0 then m.body else m.trim,
				{ shadow = false }
			)
		end
	end
	box(parent, "HallBack", frame, 0, h / 2, d / 2 + thick / 2, w + 2 * thick, h, thick, m.body)
	local jamb = (w - spec.door) / 2 + thick
	for _, side in { -1, 1 } do
		box(parent, "HallSide", frame, side * (w / 2 + thick / 2), h / 2, 0, thick, h, d, m.body)
		box(
			parent,
			"HallFront",
			frame,
			side * (spec.door / 2 + jamb / 2),
			h / 2,
			-d / 2 - thick / 2,
			jamb,
			h,
			thick,
			m.body
		)
		-- door jambs with inlaid runes
		box(
			parent,
			"Jamb",
			frame,
			side * (spec.door / 2 + 1),
			spec.doorHeight / 2,
			-d / 2 - thick - 0.2,
			2,
			spec.doorHeight,
			1.6,
			m.trim
		)
		for i = 1, 4 do
			box(
				parent,
				"JambRune",
				frame,
				side * (spec.door / 2 + 1),
				spec.doorHeight * i / 5,
				-d / 2 - thick - 1.02,
				0.5,
				0.9,
				0.12,
				spec.runes,
				TRIM
			)
		end
		local buttresses = math.max(2, math.floor(d / 9))
		for i = 0, buttresses do
			local z = (i / buttresses - 0.5) * d
			box(
				parent,
				"Buttress",
				frame,
				side * (w / 2 + thick + 0.9),
				h * 0.36,
				z,
				2,
				h * 0.76,
				2.4,
				m.dark
			)
			local cap = frame
				* CFrame.new(side * (w / 2 + thick + 0.9), h * 0.74, z)
				* CFrame.Angles(0, if side > 0 then math.pi / 2 else -math.pi / 2, 0)
			Kit.wedge(parent, "ButtressCap", cap, Vector3.new(2.4, 1.8, 2), m.trim, DETAIL)
		end
	end
	local over = h - spec.doorHeight
	box(
		parent,
		"Lintel",
		frame,
		0,
		spec.doorHeight + over / 2,
		-d / 2 - thick / 2,
		spec.door + 0.1,
		over,
		thick + 0.5,
		m.body
	)
	box(
		parent,
		"LintelBand",
		frame,
		0,
		spec.doorHeight + 0.9,
		-d / 2 - thick - 0.4,
		spec.door + 6,
		1.8,
		1.8,
		m.trim
	)
	box(
		parent,
		"LintelRune",
		frame,
		0,
		spec.doorHeight + 0.9,
		-d / 2 - thick - 1.32,
		spec.door * 0.6,
		0.3,
		0.12,
		spec.runes,
		TRIM
	)
	-- the roof in three steps; a skylight leaves a slot over the middle
	for i = 0, 2 do
		local rw, rd = w + 2 * thick + 3 - i * 6, d + 2 * thick + 3 - i * 6
		if spec.skylight then
			local hole = 5
			for _, side in { -1, 1 } do
				box(
					parent,
					"RoofStep",
					frame,
					side * (rw / 4 + hole / 4),
					h + 0.9 + i * 1.6,
					0,
					rw / 2 - hole / 2,
					1.8,
					rd,
					if i % 2 == 0 then m.dark else m.body
				)
			end
			for _, side in { -1, 1 } do
				local long = (rd - hole) / 2
				box(
					parent,
					"RoofStep",
					frame,
					0,
					h + 0.87 + i * 1.6,
					side * (hole / 2 + long / 2),
					hole + 0.1,
					1.78,
					long,
					if i % 2 == 0 then m.dark else m.body
				)
			end
		else
			box(
				parent,
				"RoofStep",
				frame,
				0,
				h + 0.9 + i * 1.6,
				0,
				rw,
				1.8,
				rd,
				if i % 2 == 0 then m.dark else m.body
			)
		end
	end
	for _, side in { -1, 1 } do
		for _, other in { -1, 1 } do
			box(
				parent,
				"RoofHorn",
				frame
					* CFrame.new(side * (w / 2 + thick), h + 2.6, other * (d / 2 + thick))
					* CFrame.Angles(other * 0.22, 0, side * -0.22),
				0,
				0,
				0,
				1.6,
				4.4,
				1.6,
				m.trim,
				DETAIL
			)
		end
	end
end

-- The Shattered Spire: a leaning tower whose upper half hangs in pieces, turning slowly in the wind.
function Buildings.spire(
	parent: Instance,
	frame: CFrame,
	height: number,
	width: number,
	runes: Kit.Skin
)
	local m = Architecture.CLIFF
	box(parent, "SpireBase", frame, 0, 0, 0, width * 1.7, 5, width * 1.7, m.dark)
	box(parent, "SpireStep", frame, 0, 3, 0, width * 1.42, 1.6, width * 1.42, m.trim)
	local y = 3.4
	local stages = 5
	for i = 0, stages - 1 do
		local tall = height * 0.6 / stages
		local w = width * (1 - i * 0.12)
		local at = frame * CFrame.Angles(0, i * math.rad(9), 0)
		box(parent, "SpireShaft", at, 0, y + tall / 2, 0, w, tall + 0.1, w, m.body)
		for corner = 0, 3 do
			local edge = at * CFrame.Angles(0, corner * math.pi / 2, 0)
			box(
				parent,
				"SpireRib",
				edge,
				w * 0.48,
				y + tall / 2,
				w * 0.48,
				w * 0.2,
				tall,
				w * 0.2,
				m.trim,
				DETAIL
			)
			box(
				parent,
				"SpireWindow",
				edge,
				0,
				y + tall * 0.52,
				-w * 0.485,
				w * 0.2,
				tall * 0.46,
				0.4,
				m.dark,
				TRIM
			)
			box(
				parent,
				"SpireRune",
				edge,
				0,
				y + tall * 0.52,
				-w * 0.505,
				w * 0.05,
				tall * 0.32,
				0.3,
				runes,
				TRIM
			)
		end
		box(parent, "SpireCornice", at, 0, y + tall, 0, w * 1.2, 0.9, w * 1.2, m.trim, DETAIL)
		y += tall
	end
	-- the broken upper half: chunks held in the air, each larger one with its own cornice
	for i = 0, 8 do
		local model = Kit.model(parent, "SpireFragment")
		local w = width * Kit.random(0.24, 0.56) * (1 - i * 0.05)
		local out = width * Kit.random(0.05, 0.5) + i * 0.5
		local angle = i * 2.4
		local at = frame
			* CFrame.new(math.cos(angle) * out, y + 5 + i * height * 0.052, math.sin(angle) * out)
			* CFrame.Angles(Kit.random(-0.3, 0.3), angle, Kit.random(-0.3, 0.3))
		box(model, "Fragment", at, 0, 0, 0, w, w * 1.2, w, m.body, DETAIL)
		box(model, "FragmentBand", at, 0, w * 0.4, 0, w * 1.16, w * 0.16, w * 1.16, m.trim, TRIM)
		box(model, "FragmentRune", at, 0, -w * 0.1, -w * 0.51, w * 0.1, w * 0.5, 0.2, runes, TRIM)
		box(
			model,
			"FragmentChip",
			at * CFrame.Angles(0.5, 0.7, 0),
			w * 0.5,
			w * 0.72,
			0,
			w * 0.4,
			w * 0.36,
			w * 0.5,
			m.body,
			TRIM
		)
		model:SetAttribute("Amount", 0.7 + i * 0.12)
		model:SetAttribute("Phase", i * 1.3)
		Kit.tag(model, WorldConfig.TAGS.float)
	end
end

-- A slab of broken bridge hanging in the air: solid, still, and wide enough to land on.
function Buildings.floatingSpan(parent: Instance, frame: CFrame, length: number, width: number)
	local m = Architecture.CLIFF
	box(parent, "FloatingDeck", frame, 0, -0.6, 0, width, 1.2, length, m.trim)
	box(parent, "FloatingCore", frame, 0, -1.9, 0, width * 0.78, 1.6, length * 0.82, m.body)
	box(
		parent,
		"FloatingKeel",
		frame * CFrame.Angles(0.1, 0.2, 0),
		0,
		-3.3,
		0,
		width * 0.44,
		1.8,
		length * 0.5,
		m.dark,
		DETAIL
	)
	for _, side in { -1, 1 } do
		box(
			parent,
			"FloatingCurb",
			frame,
			side * (width / 2 - 0.35),
			0.35,
			length * 0.08 * side,
			0.7,
			0.8,
			length * 0.7,
			m.body,
			TRIM
		)
		box(
			parent,
			"FloatingPost",
			frame,
			side * (width / 2 - 0.35),
			1.1,
			-length * 0.3 * side,
			0.9,
			2.4,
			0.9,
			m.trim,
			DETAIL
		)
	end
	for i = 0, 3 do
		box(
			parent,
			"FloatingPaver",
			frame,
			0,
			0.03,
			(i - 1.5) * length * 0.23,
			width * 0.72,
			0.1,
			length * 0.2,
			if i % 2 == 0 then m.body else m.dark,
			TRIM
		)
	end
	Architecture.overgrow(parent, frame, width * 0.9, length * 0.8, SKIN.moss, 2)
end

return Buildings
