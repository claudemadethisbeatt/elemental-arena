--!strict
--[[
	Original icons for the abilities and the touch controls, as data: each is a few primitive shapes in a unit box,
	which Hud/HudKit draws with frames (no uploaded images, so no asset ids). A style added later needs an entry here,
	not new drawing code; an ability without one gets the fallback mark. A human may replace any icon with an uploaded
	image later (then Config would carry its id, once uploaded and reported).

	Shapes: `bar` a filled rectangle, `diamond` a filled square turned 45 degrees, `frame` the outline of a diamond,
	`ring` the outline of a circle. `x`, `y` are the center and `w`, `h` the size, as shares of the icon's box;
	`rotation` in degrees (clockwise) is added to the shape's own (a diamond is already turned 45). `tone` picks the
	color: "text" (off-white), "accent" (the style's element), "muted".
]]

export type Shape = {
	kind: "bar" | "diamond" | "frame" | "ring",
	x: number,
	y: number,
	w: number,
	h: number,
	rotation: number?,
	tone: "text" | "accent" | "muted",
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
	local thick = 0.09
	return {
		bar(x, y - size * 0.22, length, thick, 40 * turn, tone),
		bar(x, y + size * 0.22, length, thick, -40 * turn, tone),
	}
end

-- A chevron pointing up, the same two bars standing side by side.
local function chevronUp(x: number, y: number, size: number, tone: any?): { Shape }
	local length = size * 0.72
	local thick = 0.09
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

-- Every ability icon has one silhouette in off-white (what it is) and its element in the accent (what it burns or
-- floods with), so a glance tells the move and the element apart.
local ICONS: { [string]: Icon } = {
	-- A fist thrown forward: the knuckles, a flame trailing behind and sparks where it lands.
	IgnitionFist = join({
		diamond(0.27, 0.52, 0.24),
		diamond(0.13, 0.38, 0.12),
		diamond(0.13, 0.66, 0.1),
		bar(0.56, 0.5, 0.32, 0.34),
		bar(0.56, 0.42, 0.32, 0.04, nil, "muted"),
		bar(0.56, 0.58, 0.32, 0.04, nil, "muted"),
		bar(0.5, 0.73, 0.2, 0.08),
		bar(0.86, 0.29, 0.14, 0.05, -35, "accent"),
		bar(0.9, 0.5, 0.14, 0.05, nil, "accent"),
		bar(0.86, 0.71, 0.14, 0.05, 35, "accent"),
	}),
	-- A rush forward: speed lines, then a chevron and the big lead one in the element's color.
	CrimsonRush = join({
		bar(0.16, 0.32, 0.2, 0.05, nil, "muted"),
		bar(0.12, 0.5, 0.16, 0.05, nil, "muted"),
		bar(0.16, 0.68, 0.2, 0.05, nil, "muted"),
	}, chevron(0.44, 0.5, 0.44), chevron(0.7, 0.5, 0.62, "accent")),
	-- A roar: open jaws breathing a fan of fire, a hot point at its heart.
	InfernalRoar = join({
		bar(0.24, 0.39, 0.3, 0.09, -22),
		bar(0.24, 0.61, 0.3, 0.09, 22),
		bar(0.66, 0.5, 0.4, 0.07, nil, "accent"),
		bar(0.64, 0.3, 0.36, 0.06, -24, "accent"),
		bar(0.64, 0.7, 0.36, 0.06, 24, "accent"),
		diamond(0.9, 0.5, 0.12, "text"),
	}),
	-- A lance: a long shaft and its grip, the head and the spray of its thrust in the element's color.
	TidalLance = join({
		bar(0.42, 0.58, 0.66, 0.07, -40),
		bar(0.3, 0.7, 0.2, 0.06, 50, "muted"),
		diamond(0.75, 0.28, 0.24),
		diamond(0.22, 0.36, 0.08),
		diamond(0.62, 0.82, 0.08),
	}),
	-- A shift: two arrows passing each other around a still point.
	CurrentShift = join(
		{ bar(0.42, 0.3, 0.46, 0.07) },
		chevron(0.68, 0.3, 0.32),
		{ bar(0.58, 0.7, 0.46, 0.07, nil, "accent") },
		chevron(0.32, 0.7, 0.32, "accent", true),
		{ diamond(0.5, 0.5, 0.1, "muted") }
	),
	-- A wave: layers rising to a curling crest and its spray.
	CrushingWave = join({
		bar(0.5, 0.86, 0.84, 0.08),
		bar(0.42, 0.68, 0.62, 0.08, -12),
		bar(0.4, 0.5, 0.4, 0.08, -28, "accent"),
		ring(0.66, 0.34, 0.3, "accent"),
		diamond(0.82, 0.16, 0.1, "text"),
	}),
	-- A burst of embers: a ring around a hot core, embers flying from it.
	EmberBurst = join({
		ring(0.5, 0.5, 0.5),
		diamond(0.5, 0.5, 0.22),
		diamond(0.18, 0.18, 0.1),
		diamond(0.83, 0.2, 0.08),
		diamond(0.82, 0.82, 0.1),
		diamond(0.2, 0.83, 0.08),
	}),
	-- A pulse of water: rings spreading from a drop, two drops thrown off.
	TidalPulse = join({
		ring(0.5, 0.5, 0.84, "muted"),
		ring(0.5, 0.5, 0.52, "accent"),
		diamond(0.5, 0.5, 0.14, "text"),
		diamond(0.12, 0.2, 0.08),
		diamond(0.88, 0.8, 0.08),
	}),
	-- Awakening: a diamond inside a diamond, a flame tip rising from it.
	Awaken = join({
		{ kind = "frame", x = 0.5, y = 0.56, w = 0.6, h = 0.6, tone = "accent" },
		diamond(0.5, 0.56, 0.26, "text"),
		diamond(0.5, 0.16, 0.14),
	}),
	-- Touch controls.
	LightAttack = join({
		bar(0.48, 0.52, 0.72, 0.1, -45),
		bar(0.66, 0.24, 0.34, 0.1),
		bar(0.78, 0.36, 0.1, 0.34),
	}),
	-- A guard: two chevrons pointing up.
	Block = join(chevronUp(0.5, 0.36, 0.5), chevronUp(0.5, 0.64, 0.5, "accent")),
	Dash = join(chevron(0.38, 0.5, 0.56), chevron(0.62, 0.5, 0.56)),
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

return table.freeze(HudIcons)
