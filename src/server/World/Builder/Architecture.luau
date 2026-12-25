--!strict
--[[
	Masonry and joinery: pillars, torii, stairs, bridges, roofs, arches, walls, statues and lanterns. Every piece
	is built from plinth to finial out of several parts with small weathering offsets; none is a bare primitive.

	A frame is the piece's foot: +Y is up and -Z is its front.
]]

local Kit = require("./Kit")

local SKIN = Kit.SKIN
local box = Kit.box

local TRIM = { solid = false, shadow = false } :: Kit.Options
local DETAIL = { solid = false, shadow = true } :: Kit.Options

local Architecture = {}

export type Masonry = { body: Kit.Skin, trim: Kit.Skin, dark: Kit.Skin }

Architecture.SHRINE =
	{ body = SKIN.stone, trim = SKIN.stoneLight, dark = SKIN.stoneDark } :: Masonry
Architecture.FORGE =
	{ body = SKIN.basalt, trim = SKIN.basaltLight, dark = SKIN.obsidian } :: Masonry
Architecture.RUIN = { body = SKIN.ashStone, trim = SKIN.stone, dark = SKIN.ashDark } :: Masonry
Architecture.CLIFF = { body = SKIN.granite, trim = SKIN.stone, dark = SKIN.stoneDark } :: Masonry

-- Moss (or ash) gathered on a ledge: a film that hangs over its edge a little.
function Architecture.overgrow(
	parent: Instance,
	frame: CFrame,
	width: number,
	depth: number,
	skin: Kit.Skin,
	pads: number
)
	for i = 1, pads do
		local x = Kit.random(-0.42, 0.42) * width
		local z = Kit.random(-0.42, 0.42) * depth
		box(
			parent,
			"Overgrowth",
			frame * CFrame.Angles(0, Kit.random(-0.5, 0.5), 0),
			x,
			0.02 + 0.03 * i,
			z,
			width * Kit.random(0.25, 0.5),
			0.1,
			depth * Kit.random(0.3, 0.55),
			skin,
			TRIM
		)
	end
end

Architecture.FROST = { body = SKIN.granite, trim = SKIN.ice, dark = SKIN.stoneDark } :: Masonry
Architecture.BOG = { body = SKIN.stoneDark, trim = SKIN.stone, dark = SKIN.mud } :: Masonry
Architecture.DUNE =
	{ body = SKIN.sandstone, trim = SKIN.sandstoneLight, dark = SKIN.sandstoneDark } :: Masonry
Architecture.ROOT = { body = SKIN.rock, trim = SKIN.stone, dark = SKIN.stoneDark } :: Masonry

export type PillarSpec = {
	height: number,
	width: number,
	masonry: Masonry,
	broken: boolean?,
	runes: Kit.Skin?, -- a recessed glowing inlay on the front and back
	growth: Kit.Skin?,
}

-- Square pillar: stepped plinth, a shaft with raised corner fillets around recessed faces, bands and capital.
function Architecture.pillar(parent: Instance, frame: CFrame, spec: PillarSpec)
	local w, h, m = spec.width, spec.height, spec.masonry
	box(parent, "Plinth", frame, 0, 0.1, 0, w * 1.75, 1.4, w * 1.75, m.dark)
	box(parent, "PlinthStep", frame, 0, 1.05, 0, w * 1.45, 0.6, w * 1.45, m.trim, DETAIL)
	local shaft = if spec.broken then h * 0.62 else h - 2.6
	box(parent, "Shaft", frame, 0, 1.3 + shaft / 2, 0, w, shaft, w, m.body)
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			box(
				parent,
				"Fillet",
				frame,
				sx * w * 0.45,
				1.35 + shaft * 0.48,
				sz * w * 0.45,
				w * 0.24,
				shaft * 0.94,
				w * 0.24,
				m.trim,
				TRIM
			)
		end
	end
	box(parent, "Band", frame, 0, 1.3 + shaft * 0.3, 0, w * 1.16, 0.4, w * 1.16, m.dark, TRIM)
	if spec.runes then
		for _, side in { -1, 1 } do
			box(
				parent,
				"RuneInlay",
				frame,
				0,
				1.3 + shaft * 0.54,
				side * w * 0.485,
				w * 0.09,
				shaft * 0.2,
				0.12,
				spec.runes,
				TRIM
			)
			-- a lozenge over the bar, apart from it: the shrine's own mark
			box(
				parent,
				"RuneMark",
				frame
					* CFrame.new(0, 1.3 + shaft * 0.64 + w * 0.24, side * w * 0.48)
					* CFrame.Angles(0, 0, math.pi / 4),
				0,
				0,
				0,
				w * 0.2,
				w * 0.2,
				0.12,
				spec.runes,
				TRIM
			)
		end
	end
	if spec.broken then
		local crown = frame
			* CFrame.new(w * 0.1, 1.3 + shaft, 0)
			* CFrame.Angles(math.rad(9), math.rad(18), math.rad(-13))
		box(parent, "BrokenCrown", crown, 0, 0, 0, w * 0.82, w * 0.7, w * 0.78, m.body, DETAIL)
		box(
			parent,
			"BrokenChip",
			crown,
			w * 0.1,
			w * 0.5,
			w * 0.08,
			w * 0.4,
			w * 0.5,
			w * 0.42,
			m.body,
			DETAIL
		)
		local fallen = frame
			* CFrame.new(w * 1.6, w * 0.3, w * 0.7)
			* CFrame.Angles(math.rad(24), math.rad(50), math.rad(12))
		box(parent, "FallenChunk", fallen, 0, 0, 0, w * 0.8, w * 0.7, w * 1.1, m.body)
	else
		box(parent, "Neck", frame, 0, h - 1.15, 0, w * 1.18, 0.35, w * 1.18, m.dark, TRIM)
		box(parent, "Capital", frame, 0, h - 0.75, 0, w * 1.36, 0.55, w * 1.36, m.trim, DETAIL)
		box(parent, "Abacus", frame, 0, h - 0.24, 0, w * 1.66, 0.5, w * 1.66, m.body)
	end
	if spec.growth then
		local top = if spec.broken then 1.35 else h
		Architecture.overgrow(
			parent,
			frame * CFrame.new(0, top, 0),
			w * 1.6,
			w * 1.6,
			spec.growth,
			2
		)
	end
end

-- Fluted round column for the colosseum.
function Architecture.column(
	parent: Instance,
	frame: CFrame,
	height: number,
	diameter: number,
	masonry: Masonry,
	broken: boolean
)
	local d = diameter
	box(parent, "Plinth", frame, 0, 0.3, 0, d * 1.5, 1.6, d * 1.5, masonry.dark)
	Kit.drum(parent, "Torus", frame * CFrame.new(0, 1.05, 0), 0.6, d * 1.34, masonry.trim, DETAIL)
	Kit.drum(parent, "Scotia", frame * CFrame.new(0, 1.6, 0), 0.4, d * 1.16, masonry.body, TRIM)
	local shaft = if broken then height * Kit.random(0.35, 0.7) else height - 3.4
	Kit.drum(parent, "Shaft", frame * CFrame.new(0, 1.9, 0), shaft, d, masonry.body)
	for i = 0, 7 do
		local spoke = frame * CFrame.Angles(0, i * math.pi / 4, 0)
		box(
			parent,
			"Flute",
			spoke,
			0,
			1.95 + shaft / 2,
			d * 0.47,
			d * 0.17,
			shaft * 0.98,
			d * 0.12,
			masonry.trim,
			TRIM
		)
	end
	if broken then
		local crown = frame * CFrame.new(0, 1.7 + shaft, 0) * CFrame.Angles(0.24, 0.6, 0.16)
		box(parent, "Fracture", crown, 0, 0, 0, d * 0.62, d * 0.5, d * 0.58, masonry.body, DETAIL)
	else
		Kit.drum(
			parent,
			"Collar",
			frame * CFrame.new(0, height - 1.6, 0),
			0.5,
			d * 1.18,
			masonry.trim,
			TRIM
		)
		box(
			parent,
			"Capital",
			frame,
			0,
			height - 0.8,
			0,
			d * 1.3,
			0.7,
			d * 1.3,
			masonry.trim,
			DETAIL
		)
		box(parent, "Abacus", frame, 0, height - 0.22, 0, d * 1.55, 0.5, d * 1.55, masonry.body)
	end
end

-- A column that has toppled: drums lying in a broken line.
function Architecture.fallenColumn(
	parent: Instance,
	frame: CFrame,
	length: number,
	diameter: number,
	masonry: Masonry
)
	local x = -length / 2
	while x < length / 2 do
		local piece = Kit.random(0.2, 0.34) * length
		local at = frame
			* CFrame.new(x + piece / 2, diameter * 0.42, Kit.random(-0.5, 0.5))
			* CFrame.Angles(Kit.random(0, 3), Kit.random(-0.1, 0.1), Kit.random(-0.05, 0.05))
		Kit.part(parent, "FallenDrum", at, Vector3.new(piece, diameter, diameter), masonry.body, {
			shape = Enum.PartType.Cylinder,
		})
		Kit.part(
			parent,
			"DrumRing",
			at * CFrame.new(piece * 0.42, 0, 0),
			Vector3.new(0.4, diameter * 1.06, diameter * 1.06),
			masonry.trim,
			{ shape = Enum.PartType.Cylinder, solid = false, shadow = false }
		)
		x += piece + 0.7
	end
end

export type ToriiSpec = {
	width: number,
	height: number,
	stone: boolean?,
	broken: boolean?,
	crest: Kit.Skin?,
}

-- A torii: battered posts on stone feet, tie beam with wedges, centre strut, doubled lintel with upswept ends,
-- a tiled cap, iron shoes and a sacred rope with paper streamers.
function Architecture.torii(parent: Instance, frame: CFrame, spec: ToriiSpec)
	local w, h = spec.width, spec.height
	local post = h * 0.085
	local body = if spec.stone then SKIN.stone else SKIN.lacquer
	local dark = if spec.stone then SKIN.stoneDark else SKIN.woodDark
	for _, side in { -1, 1 } do
		local foot = frame * CFrame.new(side * w / 2, 0, 0)
		Kit.drum(
			parent,
			"ToriiFoot",
			foot * CFrame.new(0, -1.5, 0),
			2.4,
			post * 2.3,
			SKIN.stoneDark
		)
		Kit.drum(
			parent,
			"ToriiFootStep",
			foot * CFrame.new(0, 0.8, 0),
			0.6,
			post * 1.8,
			SKIN.stone,
			DETAIL
		)
		local low = (frame * CFrame.new(side * w / 2, 1.2, 0)).Position
		local high = (frame * CFrame.new(side * (w / 2 - h * 0.035), h * 0.93, 0)).Position
		Kit.rod(parent, "ToriiPost", low, high, post * 1.25, body)
		for _, t in { 0.06, 0.8 } do
			local at = low:Lerp(high, t)
			Kit.rod(
				parent,
				"ToriiShoe",
				at,
				low:Lerp(high, t + 0.05),
				post * 1.42,
				SKIN.ironDark,
				TRIM
			)
		end
		box(
			parent,
			"TieWedge",
			frame,
			side * (w / 2 + post * 0.9),
			h * 0.745,
			0,
			post * 0.5,
			post * 0.7,
			post * 0.9,
			dark,
			TRIM
		)
	end
	box(parent, "TieBeam", frame, 0, h * 0.74, 0, w * 1.2, h * 0.062, post * 0.75, body)
	box(parent, "Strut", frame, 0, h * 0.82, 0, post * 0.9, h * 0.11, post * 0.6, body, DETAIL)
	if spec.crest then
		box(
			parent,
			"CrestPlate",
			frame,
			0,
			h * 0.82,
			0,
			post * 1.6,
			h * 0.1,
			post * 0.72,
			SKIN.bronze,
			TRIM
		)
		box(
			parent,
			"CrestGlyph",
			frame * CFrame.new(0, h * 0.82, 0) * CFrame.Angles(0, 0, math.rad(45)),
			0,
			0,
			0,
			post * 0.5,
			post * 0.5,
			post * 0.84,
			spec.crest,
			TRIM
		)
	end
	-- the lintel in three lengths; the outer ones rise
	local reach = w * 0.66
	local function lintel(
		name: string,
		y: number,
		thick: number,
		deep: number,
		skin: Kit.Skin,
		long: number
	)
		box(parent, name, frame, 0, y, 0, w * 0.8, thick, deep, skin)
		for _, side in { -1, 1 } do
			if not (spec.broken and side > 0) then
				local from = (frame * CFrame.new(side * w * 0.385, y, 0)).Position
				local to = (frame * CFrame.new(side * reach * long, y + h * 0.045, 0)).Position
				Kit.span(parent, name, from, to, deep, thick, skin)
			end
		end
	end
	lintel("LintelLower", h * 0.9, h * 0.055, post * 0.95, body, 1)
	lintel("LintelUpper", h * 0.955, h * 0.055, post * 1.25, body, 1.05)
	lintel("LintelCap", h * 0.995, h * 0.028, post * 1.7, SKIN.roof, 1.09)
	if spec.broken then
		local fallen = frame
			* CFrame.new(w * 0.62, post * 0.7, -w * 0.16)
			* CFrame.Angles(0.1, 0.7, 0.12)
		box(parent, "FallenLintel", fallen, 0, 0, 0, w * 0.4, h * 0.075, post * 1.2, body)
	else
		-- shimenawa: a sagging rope and its folded papers
		local model = Kit.model(parent, "Shimenawa")
		local points = 6
		local function hang(t: number): Vector3
			local sag = 4 * t * (1 - t) * h * 0.09
			return (frame * CFrame.new((t - 0.5) * w * 0.94, h * 0.7 - sag, -post * 0.72)).Position
		end
		for i = 0, points - 1 do
			local t = (i + 0.5) / points
			Kit.rod(
				model,
				"Rope",
				hang(i / points),
				hang((i + 1) / points),
				h * 0.03 * (0.8 + 1.2 * t * (1 - t) * 2),
				SKIN.rope,
				TRIM
			)
			if i % 2 == 0 then
				local at = CFrame.new(hang(t)) * (frame - frame.Position)
				box(
					model,
					"Shide",
					at,
					0,
					-h * 0.045,
					0,
					h * 0.035,
					h * 0.06,
					0.06,
					SKIN.paper,
					TRIM
				)
				box(
					model,
					"Shide",
					at,
					h * 0.02,
					-h * 0.09,
					-0.04,
					h * 0.035,
					h * 0.06,
					0.06,
					SKIN.paper,
					TRIM
				)
			end
		end
		Kit.sway(model, "Lantern", hang(0.5) + Vector3.new(0, h * 0.08, 0), 0.25)
	end
end

-- Steps climbing toward -Z from the frame's foot, between sloped cheek walls with capped end posts.
function Architecture.stairs(
	parent: Instance,
	frame: CFrame,
	width: number,
	rise: number,
	run: number,
	masonry: Masonry,
	cheeks: boolean?
)
	local steps = math.max(1, math.ceil(rise / 0.95))
	local riser, tread = rise / steps, run / steps
	for i = 1, steps do
		local top = i * riser
		local z = -(i - 0.5) * tread
		box(parent, "Step", frame, 0, (top - 2) / 2, z, width, top + 2, tread + 0.02, masonry.body)
		box(
			parent,
			"Nosing",
			frame,
			0,
			top - 0.12,
			z + tread / 2,
			width - 0.3,
			0.2,
			0.22,
			masonry.trim,
			TRIM
		)
	end
	if cheeks == false then
		return
	end
	for _, side in { -1, 1 } do
		local x = side * (width / 2 + 0.7)
		local low = (frame * CFrame.new(x, 0.3, 0.4)).Position
		local high = (frame * CFrame.new(x, rise + 0.3, -run)).Position
		Kit.span(parent, "Cheek", low, high, 1.4, 2.4, masonry.dark)
		Kit.span(
			parent,
			"CheekCoping",
			low + Vector3.new(0, 1.4, 0),
			high + Vector3.new(0, 1.4, 0),
			1.8,
			0.4,
			masonry.trim,
			DETAIL
		)
		for _, foot in { { 0, 0.6 }, { rise, -run - 0.4 } } do
			box(parent, "CheekPost", frame, x, foot[1] + 0.8, foot[2], 2, 4, 2, masonry.body)
			box(
				parent,
				"CheekCap",
				frame,
				x,
				foot[1] + 2.95,
				foot[2],
				2.5,
				0.4,
				2.5,
				masonry.trim,
				DETAIL
			)
		end
	end
end

export type BridgeSpec = {
	width: number,
	rise: number, -- how much the middle is above the straight line
	timber: boolean?,
	masonry: Masonry,
	segments: number?,
	rails: boolean?,
}

-- An arched bridge from one deck point to another: deck, spandrels (stone) or ribs (timber), posts and rails.
function Architecture.bridge(parent: Instance, from: Vector3, to: Vector3, spec: BridgeSpec)
	local n = spec.segments or 8
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local right = Vector3.new(-flat.Unit.Z, 0, flat.Unit.X)
	local half = spec.width / 2
	local deckSkin = if spec.timber then SKIN.wood else spec.masonry.body
	local sideSkin = if spec.timber then SKIN.woodDark else spec.masonry.dark
	local railSkin = if spec.timber then SKIN.lacquer else spec.masonry.trim
	local function deck(t: number): Vector3
		return from:Lerp(to, t) + Vector3.new(0, 4 * spec.rise * t * (1 - t), 0)
	end
	for i = 0, n - 1 do
		local a, b = deck(i / n), deck((i + 1) / n)
		local reach = (b - a).Unit * 0.12
		local lift = Vector3.new(0, -0.5 + (i % 2) * 0.03, 0)
		Kit.span(parent, "Deck", a - reach + lift, b + reach + lift, spec.width, 1, deckSkin)
		for _, side in { -1, 1 } do
			local edge = right * (side * (half - 0.25))
			Kit.span(
				parent,
				"DeckEdge",
				a + edge + Vector3.new(0, 0.1, 0),
				b + edge + Vector3.new(0, 0.1, 0),
				0.7,
				0.5,
				sideSkin,
				TRIM
			)
			-- the body under the deck is deep at the banks and thin at the crown, which draws the arch
			local t = (i + 0.5) / n
			local depth = 0.9 + (math.abs(t - 0.5) * 2) ^ 2 * (spec.rise + 3.2)
			local under = (a + b) / 2
				+ right * (side * (half - 0.8))
				- Vector3.new(0, 0.8 + depth / 2, 0)
			Kit.part(
				parent,
				"Spandrel",
				CFrame.lookAt(under, under + flat),
				Vector3.new(if spec.timber then 0.8 else 1.5, depth, (b - a).Magnitude + 0.1),
				sideSkin,
				DETAIL
			)
		end
	end
	if spec.rails == false then
		return
	end
	for i = 0, n do
		local at = deck(i / n)
		if i % 2 == 0 then
			for _, side in { -1, 1 } do
				local foot = CFrame.lookAt(
					at + right * (side * (half - 0.3)),
					at + right * (side * (half - 0.3)) + flat
				)
				box(parent, "RailPost", foot, 0, 1.5, 0, 0.7, 3.2, 0.7, railSkin)
				Kit.ball(
					parent,
					"RailFinial",
					(foot * CFrame.new(0, 3.35, 0)).Position,
					0.8,
					SKIN.bronze,
					TRIM
				)
			end
		end
		if i < n then
			local nextAt = deck((i + 1) / n)
			for _, side in { -1, 1 } do
				local edge = right * (side * (half - 0.3))
				Kit.span(
					parent,
					"Rail",
					at + edge + Vector3.new(0, 2.5, 0),
					nextAt + edge + Vector3.new(0, 2.5, 0),
					0.45,
					0.4,
					railSkin
				)
				Kit.span(
					parent,
					"RailLower",
					at + edge + Vector3.new(0, 1.3, 0),
					nextAt + edge + Vector3.new(0, 1.3, 0),
					0.3,
					0.28,
					railSkin,
					TRIM
				)
			end
		end
	end
end

export type RoofSpec =
	{ width: number, depth: number, rise: number, tile: Kit.Skin, ribs: boolean? }

-- A swept gable roof: three slabs a side that flatten toward the eave, tile ribs, rafter ends under it, ridge with horned
-- ends, closed gables behind lacquered boards. The frame is the centre at eave height; the ridge runs along X.
function Architecture.roof(parent: Instance, frame: CFrame, spec: RoofSpec)
	local w, rise = spec.width, spec.rise
	local reach = spec.depth / 2
	local profile = { { 0, rise }, { 0.34, rise * 0.5 }, { 0.7, rise * 0.16 }, { 1, 0.05 * rise } }
	for _, side in { -1, 1 } do
		for i = 1, 3 do
			local a, b = profile[i], profile[i + 1]
			local from = (frame * CFrame.new(0, a[2], side * a[1] * reach)).Position
			local to = (frame * CFrame.new(0, b[2], side * b[1] * reach)).Position
			local out = (to - from).Unit * 0.25
			local wide = w + (i - 1) * 0.9
			-- lookAt with the roof's own up, so the slab's width stays along the ridge
			local mid = CFrame.lookAt((from + to) / 2, to, frame.UpVector)
			Kit.part(
				parent,
				"RoofSlab",
				mid,
				Vector3.new(wide, 0.7, (to - from).Magnitude + 0.5),
				spec.tile
			)
			if spec.ribs then
				local ribs = math.floor(w / 3.4)
				for r = 0, ribs do
					local x = (r / ribs - 0.5) * (wide - 0.6)
					local across = frame.RightVector * x + frame.UpVector * 0.5
					Kit.span(
						parent,
						"RoofRib",
						from + across,
						to + across + out,
						0.5,
						0.34,
						spec.tile,
						TRIM
					)
				end
			end
		end
		box(
			parent,
			"EaveBeam",
			frame,
			0,
			-0.35,
			side * (reach - 0.7),
			w + 1,
			0.55,
			0.7,
			SKIN.woodDark,
			DETAIL
		)
		if spec.ribs then
			local rafters = math.floor(w / 3.2)
			for r = 0, rafters do
				box(
					parent,
					"Rafter",
					frame * CFrame.new((r / rafters - 0.5) * (w - 0.8), 0, side * (reach - 1.5)),
					0,
					-0.02,
					0,
					0.36,
					0.34,
					2.7,
					SKIN.wood,
					TRIM
				)
			end
		end
		for _, edge in { -1, 1 } do
			-- the board along the gable's edge, in two lengths that follow the sweep
			for i, stretch in { { 1, 2 }, { 2, 4 } } do
				local a, b = profile[stretch[1]], profile[stretch[2]]
				local x = edge * (w / 2 + 0.12 + i * 0.07)
				Kit.span(
					parent,
					"GableBoard",
					(frame * CFrame.new(x, a[2] - 0.5, side * a[1] * reach)).Position,
					(frame * CFrame.new(x, b[2] - 0.5, side * b[1] * reach * 0.97)).Position,
					0.4,
					0.95,
					SKIN.lacquerDark,
					TRIM
				)
			end
			-- upturned corner tiles
			local tip = frame * CFrame.new(edge * (w / 2 + 0.7), rise * 0.1, side * (reach - 0.1))
			Kit.part(
				parent,
				"EaveHorn",
				tip * CFrame.Angles(side * 0.5, 0, edge * 0.5),
				Vector3.new(1.9, 0.5, 1.9),
				spec.tile,
				TRIM
			)
			local gable = frame * CFrame.new(edge * (w / 2 - 0.9), 0, side * reach * 0.42)
			Kit.wedge(
				parent,
				"Gable",
				gable * CFrame.Angles(0, if side > 0 then math.pi else 0, 0),
				Vector3.new(0.6, rise * 0.86, reach * 0.84),
				SKIN.woodDark,
				DETAIL
			)
		end
	end
	box(parent, "Ridge", frame, 0, rise + 0.3, 0, w + 1.2, 0.9, 1.3, SKIN.stoneDark, DETAIL)
	box(parent, "RidgeCap", frame, 0, rise + 0.95, 0, w + 0.4, 0.45, 0.8, spec.tile, TRIM)
	for _, edge in { -1, 1 } do
		local horn = frame
			* CFrame.new(edge * (w / 2 + 0.6), rise + 1.1, 0)
			* CFrame.Angles(0, 0, edge * 0.55)
		Kit.part(parent, "RidgeHorn", horn, Vector3.new(2.2, 0.7, 1), SKIN.bronze, TRIM)
		-- what hangs at the peak of the gable
		local peak = frame * CFrame.new(edge * (w / 2 + 0.46), rise - 1.5, 0)
		box(
			parent,
			"GablePendant",
			peak * CFrame.Angles(math.pi / 4, 0, 0),
			0,
			0,
			0,
			0.24,
			0.95,
			0.95,
			SKIN.bronze,
			TRIM
		)
	end
end

-- A run of coursed wall with plinth, coping, pilasters and, when ruined, a jagged broken top.
function Architecture.wall(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	height: number,
	thick: number,
	masonry: Masonry,
	ruined: boolean?
)
	local length = (to - from).Magnitude
	local bays = math.max(1, math.floor(length / 7 + 0.5))
	local bay = length / bays
	local frame = CFrame.lookAt(from, Vector3.new(to.X, from.Y, to.Z))
		* CFrame.Angles(0, -math.pi / 2, 0)
	-- the run now goes along the frame's own X... from the start toward the end
	local direction = (to - from).Unit
	for i = 0, bays - 1 do
		local centre = from + direction * ((i + 0.5) * bay)
		local at = CFrame.new(centre) * (frame - frame.Position)
		-- broken tops step by half studs, on offsets no other course uses, so none ends level with its neighbour
		local tall = if ruined
			then math.floor(height * Kit.random(0.45, 1) * 2) / 2 + 0.3 + i % 2 * 0.06
			else height
		box(
			parent,
			"WallPlinth",
			at,
			0,
			0.4,
			0,
			bay + 0.05,
			2.2 + (i % 2) * 0.03,
			thick * 1.3,
			masonry.dark
		)
		box(parent, "WallCourse", at, 0, tall / 2, 0, bay + 0.04, tall, thick, masonry.body)
		-- proud blocks break the flat face
		for block = 1, 3 do
			local across = Kit.random(-0.36, 0.36) * bay
			local top = Kit.random(0.25, 0.8) * tall + 0.6
			local wide, high = Kit.random(1.4, 2.6), Kit.random(0.9, 1.5)
			-- a block ends between the quarter studs that plinths, courses and caps end on, and never with its neighbour
			top = math.floor(top * 4) / 4 + 0.165 + block * 0.021 + i % 2 * 0.009
			box(
				parent,
				"WallBlock",
				at,
				across,
				top - high / 2,
				0,
				wide,
				high,
				thick + Kit.random(0.24, 0.5),
				masonry.trim,
				TRIM
			)
		end
		if ruined then
			local chip = at
				* CFrame.new(Kit.random(-0.3, 0.3) * bay, tall, 0)
				* CFrame.Angles(0.1, 0.2, Kit.random(-0.4, 0.4))
			box(
				parent,
				"WallChip",
				chip,
				0,
				0,
				0,
				bay * 0.45,
				1.6,
				thick * 0.9,
				masonry.body,
				DETAIL
			)
		else
			box(
				parent,
				"WallCoping",
				at,
				0,
				tall + 0.25,
				0,
				bay + 0.06,
				0.6 + (i % 2) * 0.03,
				thick * 1.35,
				masonry.trim,
				DETAIL
			)
		end
	end
	for i = 0, bays do
		local at = CFrame.new(from + direction * (i * bay)) * (frame - frame.Position)
		local tall = if ruined
			then math.floor(height * Kit.random(0.6, 1.05) * 2) / 2 + 0.17
			else height + 0.9
		box(parent, "Pilaster", at, 0, tall / 2, 0, 1.7, tall, thick * 1.5, masonry.body)
		box(parent, "PilasterCap", at, 0, tall + 0.2, 0, 2.2, 0.5, thick * 1.75, masonry.trim, TRIM)
	end
end

-- A round arch of wedge-cut stones on two piers. `keep` below 1 leaves the crown broken away.
function Architecture.arch(
	parent: Instance,
	frame: CFrame,
	span: number,
	spring: number,
	depth: number,
	thick: number,
	masonry: Masonry,
	keep: number?
)
	for _, side in { -1, 1 } do
		local x = side * (span / 2 + thick / 2)
		box(parent, "PierFoot", frame, x, 0.5, 0, thick * 1.5, 3, depth * 1.3, masonry.dark)
		box(parent, "Pier", frame, x, spring / 2 + 0.5, 0, thick, spring, depth, masonry.body)
		box(
			parent,
			"PierPanel",
			frame,
			x,
			spring / 2 + 1,
			0,
			thick * 0.6,
			spring * 0.6,
			depth + 0.3,
			masonry.trim,
			TRIM
		)
		box(
			parent,
			"Impost",
			frame,
			x,
			spring + 0.8,
			0,
			thick * 1.35,
			0.8,
			depth * 1.2,
			masonry.trim,
			DETAIL
		)
	end
	local stones = 11
	local radius = span / 2 + thick / 2
	local width = 2 * (radius + thick / 2) * math.tan(math.pi / stones / 2) + 0.05
	for i = 0, stones - 1 do
		local t = (i + 0.5) / stones
		if not (keep and t > keep) then
			local angle = math.pi * t
			local key = i == (stones - 1) / 2
			local proud = if key then 0.7 else (i % 2) * 0.16
			local at = frame
				* CFrame.new(math.cos(angle) * radius, spring + 1.2 + math.sin(angle) * radius, 0)
				* CFrame.Angles(0, 0, angle)
			Kit.part(
				parent,
				if key then "Keystone" else "Voussoir",
				at,
				Vector3.new(thick + proud, width, depth + proud),
				if key then masonry.trim else masonry.body
			)
		end
	end
end

-- A robed stone guardian under a wide straw hat, both hands on a sword: the shrine's silent watchers. The robe falls in
-- four sloped panels from the sash, the mantle slopes off the neck; nothing of it is a plain stack of boxes.
function Architecture.guardian(
	parent: Instance,
	frame: CFrame,
	height: number,
	masonry: Masonry,
	glow: Kit.Skin
)
	local u = height / 20
	local function piece(
		name: string,
		x: number,
		y: number,
		z: number,
		sx: number,
		sy: number,
		sz: number,
		skin: Kit.Skin,
		tilt: CFrame?
	)
		local at = frame * CFrame.new(x * u, y * u, z * u) * (tilt or CFrame.new())
		return Kit.part(parent, name, at, Vector3.new(sx, sy, sz) * u, skin, DETAIL)
	end
	box(parent, "StatueBase", frame, 0, 0.6 * u, 0, 9 * u, 3 * u, 8 * u, masonry.dark)
	box(parent, "StatueStep", frame, 0, 2.5 * u, 0, 7.6 * u, 1 * u, 6.6 * u, masonry.trim)
	-- a sloped stone: its tall side against the body, falling away toward `turn`
	local function slope(
		name: string,
		x: number,
		y: number,
		z: number,
		turn: number,
		size: Vector3,
		skin: Kit.Skin
	)
		local at = frame * CFrame.new(x * u, y * u, z * u) * CFrame.Angles(0, turn, 0)
		Kit.wedge(parent, name, at, size * u, skin, TRIM)
	end
	box(parent, "Robe", frame, 0, 6.1 * u, 0.2 * u, 4.4 * u, 6.6 * u, 3.4 * u, masonry.body)
	for i = 0, 3 do
		local across = i % 2 == 0
		local reach = if across then 1.7 else 2.2
		local turn = i * math.pi / 2
		slope(
			"RobePanel",
			-math.sin(turn) * (reach + 0.72),
			2.9,
			0.2 - math.cos(turn) * (reach + 0.72),
			turn,
			Vector3.new(if across then 4.5 else 3.5, 6, 1.5),
			if across then masonry.body else masonry.trim
		)
	end
	box(parent, "Torso", frame, 0, 11.2 * u, 0.3 * u, 4.2 * u, 3.6 * u, 2.9 * u, masonry.body)
	piece("Sash", 0, 9.3, 0.25, 4.9, 1, 3.9, masonry.dark)
	piece("SashKnot", 1.2, 9, -1.95, 1, 1.5, 0.5, masonry.dark, CFrame.Angles(0, 0, 0.12))
	for _, side in { -1, 1 } do
		piece(
			"Collar",
			side * 0.72,
			11.5,
			-1.22,
			0.55,
			3.3,
			0.35,
			masonry.trim,
			CFrame.Angles(0, 0, side * -0.4)
		)
		slope(
			"Mantle",
			side * 2.35,
			12,
			0.3,
			side * -math.pi / 2,
			Vector3.new(3.6, 1.7, 2.3),
			masonry.trim
		)
		local arm = CFrame.Angles(0.5, 0, side * 0.32)
		piece("Arm", side * 2.4, 10.3, -0.8, 1.5, 3.8, 1.6, masonry.body, arm)
		piece("Cuff", side * 1.95, 9.2, -1.7, 1.8, 0.7, 1.95, masonry.dark, arm)
		piece("Eye", side * 0.42, 14.3, -0.98, 0.34, 0.14, 0.2, glow)
	end
	piece("Hands", 0, 9.4, -2.6, 1.8, 1.1, 1.2, masonry.trim)
	piece("Head", 0, 14, 0.1, 1.9, 2.3, 2, masonry.body)
	-- the hat: four rounds, each narrower and higher
	for i, round in { { 5.4, 0.3 }, { 4.2, 0.45 }, { 2.7, 0.5 }, { 1.1, 0.45 } } do
		local y = 14.7 + (i - 1) * 0.42
		Kit.drum(
			parent,
			"Hat",
			frame * CFrame.new(0, y * u, 0.1 * u) * CFrame.Angles(0.06, 0, 0),
			round[2] * u,
			round[1] * u,
			if i == 1 then masonry.trim else masonry.dark,
			if i == 1 then DETAIL else TRIM
		)
	end
	piece("SwordGrip", 0, 10.4, -2.7, 0.5, 2.6, 0.5, masonry.dark)
	piece("SwordGuard", 0, 8.9, -2.8, 2.8, 0.45, 0.8, masonry.trim)
	piece("SwordBlade", 0, 5.9, -2.8, 1, 6, 0.4, masonry.trim)
	piece("SwordRune", 0, 6.4, -3, 0.16, 3.4, 0.12, glow)
end

-- A chain of alternating links between two points, hanging in a shallow curve.
function Architecture.chain(parent: Instance, from: Vector3, to: Vector3, sag: number, size: number)
	local length = (to - from).Magnitude
	local links = math.max(4, math.floor(length / (size * 1.5)))
	local function at(t: number): Vector3
		return from:Lerp(to, t) - Vector3.new(0, 4 * sag * t * (1 - t), 0)
	end
	for i = 0, links - 1 do
		local a, b = at(i / links), at((i + 1) / links)
		local frame = CFrame.lookAt(
			(a + b) / 2,
			b,
			if math.abs((b - a).Unit.Y) > 0.98 then Vector3.xAxis else Vector3.yAxis
		) * CFrame.Angles(0, 0, if i % 2 == 0 then 0.6 else 0.6 + math.pi / 2)
		Kit.part(
			parent,
			"Link",
			frame,
			Vector3.new(size, size * 0.34, (b - a).Magnitude * 1.22),
			SKIN.iron,
			TRIM
		)
	end
end

-- A paper lantern on a cord: it swings from its hook, and flares when a shockwave passes.
function Architecture.lantern(
	parent: Instance,
	hook: Vector3,
	drop: number,
	size: number,
	glow: Kit.Skin,
	lit: boolean
)
	local model = Kit.model(parent, "HangingLantern")
	local top = hook - Vector3.new(0, drop, 0)
	Kit.rod(model, "Cord", hook, top, 0.12, SKIN.woodDark, TRIM)
	local frame = CFrame.new(top)
	Kit.drum(
		model,
		"LanternCap",
		frame * CFrame.new(0, -0.25 * size, 0),
		0.25 * size,
		size * 0.8,
		SKIN.woodDark,
		TRIM
	)
	local core = Kit.drum(
		model,
		"LanternCore",
		frame * CFrame.new(0, -1.45 * size, 0),
		1.2 * size,
		size * 0.86,
		glow,
		TRIM
	)
	core.Transparency = 0.1
	Kit.drum(
		model,
		"LanternHoop",
		frame * CFrame.new(0, -0.92 * size, 0),
		0.12 * size,
		size,
		SKIN.lacquerDark,
		TRIM
	)
	Kit.drum(
		model,
		"LanternFoot",
		frame * CFrame.new(0, -1.65 * size, 0),
		0.2 * size,
		size * 0.7,
		SKIN.woodDark,
		TRIM
	)
	box(
		model,
		"Tassel",
		frame,
		0,
		-2.15 * size,
		0,
		0.16 * size,
		0.9 * size,
		0.16 * size,
		SKIN.lacquer,
		TRIM
	)
	if lit then
		Kit.light(core, glow.color, 1.5, 17)
	end
	Kit.sway(model, "Lantern", hook, 1)
end

-- Lanterns strung on a sagging rope between two points; every other one carries a light.
function Architecture.lanternRope(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	lanterns: number,
	sag: number,
	glow: Kit.Skin
)
	local pieces = lanterns * 2
	local function at(t: number): Vector3
		return from:Lerp(to, t) - Vector3.new(0, 4 * sag * t * (1 - t), 0)
	end
	for i = 0, pieces - 1 do
		Kit.rod(parent, "StrungRope", at(i / pieces), at((i + 1) / pieces), 0.22, SKIN.rope, TRIM)
	end
	for i = 1, lanterns do
		Architecture.lantern(parent, at((i - 0.5) / lanterns), 0.6, 1.5, glow, i % 2 == 1)
	end
end

-- A tall standard: stone foot, lacquered pole, crossbar, and cloth cut in strips that ripple downwards.
function Architecture.banner(
	parent: Instance,
	frame: CFrame,
	height: number,
	color: Color3,
	crest: Kit.Skin?
)
	box(parent, "BannerFoot", frame, 0, 0.3, 0, 2.6, 1.8, 2.6, SKIN.stoneDark)
	Kit.drum(parent, "BannerPole", frame, height, 0.55, SKIN.woodDark)
	Kit.ball(
		parent,
		"BannerFinial",
		(frame * CFrame.new(0, height + 0.3, 0)).Position,
		1,
		SKIN.bronze,
		TRIM
	)
	box(parent, "BannerBar", frame, 1.7, height - 1.2, 0, 4.2, 0.3, 0.3, SKIN.woodDark, TRIM)
	local cloth = Kit.cloth(color)
	local model = Kit.model(parent, "Banner")
	local strips = 6
	local long = height * 0.62 / strips
	for i = 0, strips - 1 do
		local strip = box(
			model,
			"Cloth",
			frame,
			1.95,
			height - 1.4 - (i + 0.5) * long,
			(i % 2) * 0.03,
			3.2 - i * 0.08,
			long + 0.08,
			0.1,
			cloth,
			DETAIL
		)
		strip:SetAttribute("Row", i + 1)
		if crest and i == 1 then
			local mark = box(
				model,
				"Crest",
				frame
					* CFrame.new(1.95, height - 1.4 - (i + 0.5) * long, 0)
					* CFrame.Angles(0, 0, math.rad(45)),
				0,
				0,
				0,
				1.2,
				1.2,
				0.2,
				crest,
				TRIM
			)
			mark:SetAttribute("Row", i + 1)
		end
	end
	Kit.sway(model, "Banner", (frame * CFrame.new(1.95, height - 1.2, 0)).Position, 1)
	model:SetAttribute("Rows", strips)
	model:SetAttribute("Drop", long)
	model:SetAttribute("Side", frame.RightVector)
end

-- Cloth hung from a beam, on the frame's front; the frame is the middle of its top edge.
function Architecture.drape(
	parent: Instance,
	frame: CFrame,
	width: number,
	length: number,
	color: Color3
)
	local model = Kit.model(parent, "Drape")
	local cloth = Kit.cloth(color)
	local strips = 5
	local long = length / strips
	for i = 0, strips - 1 do
		local strip = box(
			model,
			"Cloth",
			frame,
			0,
			-(i + 0.5) * long,
			(i % 2) * 0.03,
			width - i * 0.1,
			long + 0.08,
			0.1,
			cloth,
			DETAIL
		)
		strip:SetAttribute("Row", i + 1)
	end
	Kit.sway(model, "Banner", frame.Position, 0.8)
	model:SetAttribute("Rows", strips)
	model:SetAttribute("Drop", long)
	model:SetAttribute("Side", frame.RightVector)
end

-- A loose heap of rubble, half sunk.
function Architecture.rubble(
	parent: Instance,
	x: number,
	z: number,
	y: number,
	spread: number,
	pieces: number,
	skin: Kit.Skin
)
	for _ = 1, pieces do
		local size = Kit.random(0.8, 2.8)
		Kit.part(
			parent,
			"Rubble",
			CFrame.new(
				x + Kit.random(-spread, spread),
				y + size * 0.18,
				z + Kit.random(-spread, spread)
			)
				* CFrame.Angles(Kit.random(-0.6, 0.6), Kit.random(0, 6), Kit.random(-0.6, 0.6)),
			Vector3.new(size * Kit.random(0.9, 1.5), size * 0.8, size),
			skin,
			{ solid = size > 1.8, shadow = size > 1.4 }
		)
	end
end

return Architecture
