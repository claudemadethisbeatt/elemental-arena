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

local ICONS: { [string]: Icon } = {
	-- A burst: a core with four sparks.
	IgnitionFist = join({
		diamond(0.5, 0.5, 0.3),
		bar(0.5, 0.12, 0.08, 0.2),
		bar(0.88, 0.5, 0.2, 0.08),
		bar(0.5, 0.88, 0.08, 0.2),
		bar(0.12, 0.5, 0.2, 0.08),
		bar(0.78, 0.22, 0.07, 0.18, 45, "muted"),
		bar(0.22, 0.78, 0.07, 0.18, 45, "muted"),
	}),
	-- A rush forward: three chevrons, the lead one in the element's color.
	CrimsonRush = join(
		chevron(0.26, 0.5, 0.5),
		chevron(0.5, 0.5, 0.5),
		chevron(0.74, 0.5, 0.5, "accent")
	),
	-- A roar: a fan of three streams from a point.
	InfernalRoar = join({
		diamond(0.15, 0.5, 0.18),
		bar(0.6, 0.5, 0.62, 0.08),
		bar(0.58, 0.3, 0.56, 0.07, -17),
		bar(0.58, 0.7, 0.56, 0.07, 17),
	}),
	-- A lance: a long shaft and its head.
	TidalLance = join({
		bar(0.44, 0.56, 0.74, 0.08, -38),
		diamond(0.8, 0.24, 0.2),
	}),
	-- A shift: two arrows passing each other.
	CurrentShift = join(
		{ bar(0.4, 0.32, 0.44, 0.08) },
		chevron(0.66, 0.32, 0.36),
		{ bar(0.6, 0.68, 0.44, 0.08, nil, "accent") },
		chevron(0.34, 0.68, 0.36, "accent", true)
	),
	-- A wave: layers rising to a crest.
	CrushingWave = join({
		bar(0.5, 0.84, 0.86, 0.08),
		bar(0.5, 0.64, 0.64, 0.08),
		bar(0.5, 0.44, 0.42, 0.08, nil, "accent"),
		diamond(0.5, 0.22, 0.16),
	}),
	-- A burst of embers: a ring with a hot core.
	EmberBurst = join({
		{ kind = "ring", x = 0.5, y = 0.5, w = 0.7, h = 0.7, tone = "text" },
		diamond(0.5, 0.5, 0.26),
	}),
	-- A pulse of water: two rings.
	TidalPulse = join({
		{ kind = "ring", x = 0.5, y = 0.5, w = 0.78, h = 0.78, tone = "muted" },
		{ kind = "ring", x = 0.5, y = 0.5, w = 0.46, h = 0.46, tone = "accent" },
	}),
	-- Awakening: a diamond inside a diamond.
	Awaken = join({
		{ kind = "frame", x = 0.5, y = 0.5, w = 0.56, h = 0.56, tone = "accent" },
		diamond(0.5, 0.5, 0.26),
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
