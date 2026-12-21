--!strict
--[[
	Original icons for the abilities and the touch controls, as data: each is a few primitive shapes in a unit box,
	which Hud/HudKit draws with frames. A style added later needs an entry here, not new drawing code; an ability
	without one gets the fallback mark. An icon with an uploaded illustration (Config/HudImages) is drawn by `build`
	instead.

	Shapes: `bar` a filled rectangle, `diamond` a filled square turned 45 degrees, `frame` the outline of a diamond,
	`ring` the outline of a circle. `x`, `y` are the center and `w`, `h` the size, as shares of the icon's box;
	`rotation` in degrees (clockwise) is added to the shape's own (a diamond is already turned 45). `tone` picks the
	color: "text" the silhouette, "accent" the hot details, "muted" a quieter part of the silhouette.

	Two tones, drawn on a plate filled with the style's colors: the silhouette (what the move is) in ink, its hot
	details (where it burns or floods) in the accent's near-white `hot`, so the icon reads by its shape on any element.
	Hud/HudKit's `paint(hot, fade, INK)` gives that. A touch control painted in one color (Widgets/ControlButtons)
	still reads, since every icon is a few bold masses rather than a thin line drawing.
]]

export type Shape = {
	kind: "bar" | "diamond" | "disc" | "frame" | "ring",
	x: number,
	y: number,
	w: number,
	h: number,
	rotation: number?,
	tone: "text" | "accent" | "muted" | "deep" | "hot" | "ink",
}

export type Icon = { Shape }

local function bar(x: number, y: number, w: number, h: number, rotation: number?, tone: any?): Shape
	return { kind = "bar", x = x, y = y, w = w, h = h, rotation = rotation, tone = tone or "text" }
end

local function diamond(x: number, y: number, size: number, tone: any?): Shape
	return { kind = "diamond", x = x, y = y, w = size, h = size, tone = tone or "accent" }
end

-- A chevron pointing right (or left with `left`), made of two bars meeting at its tip.
local function chevron(x: number, y: number, size: number, tone: any?, left: boolean?): { Shape }
	local turn = if left then -1 else 1
	local length = size * 0.72
	-- Bold enough to read as ink on a colored plate.
	local thick = 0.11
	return {
		bar(x, y - size * 0.22, length, thick, 40 * turn, tone),
		bar(x, y + size * 0.22, length, thick, -40 * turn, tone),
	}
end

-- A chevron pointing up, the same two bars standing side by side.
local function chevronUp(x: number, y: number, size: number, tone: any?): { Shape }
	local length = size * 0.72
	-- Bold enough to read as ink on a colored plate.
	local thick = 0.11
	return {
		bar(x - size * 0.22, y, length, thick, -40, tone),
		bar(x + size * 0.22, y, length, thick, 40, tone),
	}
end

local function join(...: { Shape }): Icon
	local out: Icon = {}
	for _, group in { ... } do
		for _, shape in group do
			table.insert(out, table.freeze(shape))
		end
	end
	return table.freeze(out)
end

local function ring(x: number, y: number, size: number, tone: any?): Shape
	return { kind = "ring", x = x, y = y, w = size, h = size, tone = tone or "text" }
end

-- Every ability icon is a silhouette (what the move is) with hot details (what it burns or floods with), so a glance
-- tells the moves apart by shape and the details still read on the plate.
-- A circle, or a pill when the sides differ.
local function disc(x: number, y: number, w: number, h: number, tone: any?): Shape
	return { kind = "disc", x = x, y = y, w = w, h = h, tone = tone or "text" }
end

-- A teardrop of width `s` around (x, y), its point turned `angle` degrees from straight up: a flame, or water.
local function drop(x: number, y: number, s: number, tone: any, angle: number?): { Shape }
	local turn = math.rad(angle or 0)
	local tip =
		diamond(x + math.sin(turn) * 0.354 * s, y - math.cos(turn) * 0.354 * s, 0.707 * s, tone)
	tip.rotation = angle or 0
	return { disc(x, y, s, s, tone), tip }
end

local ICONS: { [string]: Icon } = {
	-- A fist thrown forward: the fist and its wrist in ink, its knuckles hot, sparks trailing behind.
	IgnitionFist = join(
		drop(0.5, 0.6, 0.74, "deep"),
		drop(0.27, 0.62, 0.3, "deep", -38),
		drop(0.73, 0.62, 0.3, "deep", 38),
		drop(0.5, 0.64, 0.6, "accent"),
		{
			bar(0.5, 0.58, 0.58, 0.3, nil, "ink"),
			disc(0.29, 0.47, 0.14, 0.19, "ink"),
			disc(0.43, 0.45, 0.14, 0.19, "ink"),
			disc(0.57, 0.45, 0.14, 0.19, "ink"),
			disc(0.71, 0.47, 0.14, 0.19, "ink"),
			disc(0.29, 0.47, 0.11, 0.16),
			disc(0.43, 0.45, 0.11, 0.16),
			disc(0.57, 0.45, 0.11, 0.16),
			disc(0.71, 0.47, 0.11, 0.16),
			bar(0.5, 0.6, 0.52, 0.2),
			bar(0.5, 0.82, 0.36, 0.18, nil, "ink"),
			bar(0.5, 0.82, 0.31, 0.14),
			disc(0.44, 0.64, 0.46, 0.17, "ink"),
			disc(0.44, 0.64, 0.41, 0.12),
		}
	),
	-- A rush forward: a comet with its speed lines.
	CrimsonRush = join(
		{
			disc(0.22, 0.27, 0.3, 0.09, "accent"),
			disc(0.15, 0.5, 0.24, 0.09, "deep"),
			disc(0.22, 0.73, 0.3, 0.09, "accent"),
		},
		drop(0.66, 0.5, 0.48, "deep", -90),
		drop(0.7, 0.5, 0.34, "accent", -90),
		{ disc(0.73, 0.5, 0.18, 0.18, "hot") }
	),
	-- A roar: a maned head with its mouth open.
	InfernalRoar = join(
		drop(0.5, 0.52, 0.48, "deep"),
		drop(0.43, 0.55, 0.44, "deep", -55),
		drop(0.57, 0.55, 0.44, "deep", 55),
		drop(0.42, 0.62, 0.38, "deep", -100),
		drop(0.58, 0.62, 0.38, "deep", 100),
		{
			disc(0.5, 0.62, 0.52, 0.52, "accent"),
			bar(0.4, 0.535, 0.15, 0.07, 24, "ink"),
			bar(0.6, 0.535, 0.15, 0.07, -24, "ink"),
			disc(0.5, 0.72, 0.28, 0.22, "ink"),
			disc(0.5, 0.76, 0.15, 0.1, "hot"),
			diamond(0.43, 0.655, 0.09, "text"),
			diamond(0.57, 0.655, 0.09, "text"),
		}
	),
	-- A lance: a long shaft and its head in ink, a hot point in the head, the grip and the spray of its thrust hot.
	TidalLance = join({
		bar(0.42, 0.6, 0.62, 0.1, -40),
		diamond(0.74, 0.28, 0.28, "text"),
		diamond(0.74, 0.28, 0.1, "accent"),
		bar(0.24, 0.78, 0.2, 0.08, 50, "accent"),
		diamond(0.2, 0.3, 0.1),
		diamond(0.58, 0.86, 0.1),
	}),
	-- A shift: two arrows passing each other around a still point.
	CurrentShift = join(
		{ bar(0.42, 0.3, 0.46, 0.1) },
		chevron(0.68, 0.3, 0.32),
		{ bar(0.58, 0.7, 0.46, 0.1, nil, "accent") },
		chevron(0.32, 0.7, 0.32, "accent", true),
		{ diamond(0.5, 0.5, 0.12, "text") }
	),
	-- A wave: layers rising to a curling crest and its spray.
	CrushingWave = join({
		bar(0.5, 0.86, 0.84, 0.1),
		bar(0.42, 0.68, 0.62, 0.1, -12),
		bar(0.4, 0.5, 0.4, 0.1, -28, "accent"),
		ring(0.66, 0.34, 0.3, "accent"),
		diamond(0.82, 0.16, 0.12, "text"),
	}),
	-- A burst of embers: a ring around a hot core, embers flying from it.
	EmberBurst = join({
		ring(0.5, 0.5, 0.5),
		diamond(0.5, 0.5, 0.26),
		diamond(0.16, 0.18, 0.12),
		diamond(0.84, 0.2, 0.1),
		diamond(0.82, 0.84, 0.12, "text"),
		diamond(0.18, 0.82, 0.1, "text"),
	}),
	-- A pulse of water: rings spreading from a drop, two drops thrown off.
	TidalPulse = join({
		ring(0.5, 0.5, 0.84, "muted"),
		ring(0.5, 0.5, 0.52, "accent"),
		diamond(0.5, 0.5, 0.18, "text"),
		diamond(0.12, 0.2, 0.1),
		diamond(0.88, 0.8, 0.1),
	}),
	-- Awakening: a flame with a tongue each side and a hot core.
	Awaken = join(
		drop(0.36, 0.68, 0.3, "deep", -32),
		drop(0.64, 0.68, 0.3, "deep", 32),
		drop(0.5, 0.62, 0.6, "deep"),
		drop(0.5, 0.68, 0.42, "accent"),
		drop(0.5, 0.74, 0.22, "hot")
	),
	-- Touch controls: one silhouette and one hot part each, so they read on a plain disc or a colored plate.
	-- A slash: the stroke and its hot arrowhead.
	LightAttack = join({
		bar(0.48, 0.52, 0.72, 0.1, -45),
		bar(0.66, 0.24, 0.34, 0.1, nil, "accent"),
		bar(0.78, 0.36, 0.1, 0.34, nil, "accent"),
	}),
	-- A guard: two chevrons pointing up.
	Block = join(chevronUp(0.5, 0.36, 0.5), chevronUp(0.5, 0.64, 0.5, "accent")),
	-- A dash: two chevrons, the lead one hot.
	Dash = join(chevron(0.38, 0.5, 0.56), chevron(0.62, 0.5, 0.56, "accent")),
	-- A charge: three rising bars, the tallest hot.
	Charge = join({
		bar(0.26, 0.68, 0.12, 0.3),
		bar(0.5, 0.56, 0.12, 0.54),
		bar(0.74, 0.44, 0.12, 0.78, nil, "accent"),
	}),
}

local FALLBACK: Icon = join({ diamond(0.5, 0.5, 0.36, "muted") })

local HudIcons = {}

HudIcons.FALLBACK = FALLBACK

-- The icon of an ability id, an action ("LightAttack", "Block", "Dash", "Charge") or "Awaken"; the fallback mark for
-- anything without one.
function HudIcons.of(id: string): Icon
	return ICONS[id] or FALLBACK
end

function HudIcons.has(id: string): boolean
	return ICONS[id] ~= nil
end

-- An illustration (an id from Config/HudImages) `size` pixels square, for a caller of HudKit.icon and shaped like its
-- view. The art keeps its own colors, so `paint` only fades it.
function HudIcons.build(parent: Instance, image: string, size: number)
	local box = Instance.new("Frame")
	box.Name = "Icon"
	box.Size = UDim2.fromOffset(size, size)
	box.BackgroundTransparency = 1
	local art = Instance.new("ImageLabel")
	art.Size = UDim2.fromScale(1, 1)
	art.BackgroundTransparency = 1
	art.ScaleType = Enum.ScaleType.Fit
	art.Image = image
	art.Parent = box
	box.Parent = parent
	local function paint(_accent: Color3, fade: number, _base: Color3?)
		art.ImageTransparency = fade
	end
	return { frame = box, paint = paint }
end

return table.freeze(HudIcons)
