--!strict
--[[
	The HUD's design tokens: every color, size, spacing, shape and timing a widget uses, in one place, so the widgets
	look like one interface and a future setting (reduced motion, a high-contrast theme, a larger text size) changes
	one table instead of every widget. Pure data with no Roblox types (hex strings and numbers), so Lune tests can
	check it; Hud/HudKit turns it into Color3 and Font values.

	The look (Proposed, D-029, from the project lead's art direction of 2026-12-21, "colorful minimalism"): no black
	panels. Information floats on the world, held by type weight and a thin ink outline; the abilities share one
	translucent warm surface. A style's colors fill shapes (its identity chip, the icon plates, the AWAKEN gem, the
	hit count) rather than outline them. Three resources, three hues and three shapes: health a mint bar with a big
	number, energy a spark-yellow rail, Awakening a gauge and gem in the style's colors. Upright condensed numbers,
	bold italic for events, small tracked capitals for labels. Nothing is told by color alone.
]]

export type Accent = {
	-- The element's main color: icon plates, the identity chip, the AWAKEN gem.
	base: string,
	-- Deeper, the start of the style's gradients: damage, the last stretch of a timer.
	deep: string,
	-- Lighter, the end of the style's gradients: ready and Awakened states.
	highlight: string,
	-- Hottest, near white: an icon's light parts, the core of a flame, the top rule while Awakened.
	hot: string,
}

local HudStyle = {}

HudStyle.COLOR = table.freeze({
	-- Tracks and the few solid backings (the layout editor's panel): a warm near-black, never a neutral gray.
	BG = "#1B0912",
	-- The translucent surface under the ability strip and the hit count: wine.
	SURFACE = "#2A0F1F",
	-- Hairlines and dividers.
	LINE = "#5A2E3E",
	-- Everything the player must read.
	TEXT = "#FFF7EC",
	-- Labels and secondary numbers.
	MUTED = "#CBBAB2",
	-- Text on a light or colored chip (a keycap, the identity chip, a lit state tag), and the outline of text that
	-- floats on the world.
	INK = "#1B0912",
	-- Low health and refusals, whatever the element.
	DANGER = "#FF3B4E",
})

-- Accents by element (Config/Elements ids). An element without an entry uses Fire's, so a new element shows
-- something until it gets its own.
HudStyle.ACCENT = table.freeze({
	-- Inferno: red to orange to gold.
	Fire = table.freeze({
		base = "#FF7A1A",
		deep = "#FF2E4D",
		highlight = "#FFC93C",
		hot = "#FFF1C9",
	}) :: Accent,
	-- Tidal: deep blue to cyan to ice.
	Water = table.freeze({
		base = "#2FC6F0",
		deep = "#3878FF",
		highlight = "#9CF3FF",
		hot = "#EAFBFF",
	}) :: Accent,
})

-- Energy is the same resource for every style, so its rail has colors of its own, apart from every element and from
-- health: spark yellow, deepening to amber at the rail's start.
HudStyle.ENERGY = "#FFE14D"
HudStyle.ENERGY_DEEP = "#FFB01A"

-- How see-through each surface is over the world. A plate (the layout editor) is near solid; the ability strip's
-- surface is a light wine wash that still darkens a bright sky enough for white text; a bar's track lets the world
-- through.
HudStyle.PLATE_TRANSPARENCY = 0.12
HudStyle.SURFACE_TRANSPARENCY = 0.3
HudStyle.TRACK_TRANSPARENCY = 0.45
-- Text that floats on the world (no surface behind it) has a thin INK outline at this transparency, so it reads on a
-- bright sky as well as in a dark room.
HudStyle.TEXT_STROKE = 0.35

-- Text sizes in pixels before a widget's scale.
HudStyle.TEXT = table.freeze({
	-- The biggest number of the HUD: the hit count.
	HERO = 76,
	-- Health.
	NUMBER = 38,
	-- Cooldown seconds, the energy value, the Awakening seconds.
	DISPLAY = 22,
	-- Style name, the Awakening title.
	TITLE = 16,
	-- Ability names on the strip.
	NAME = 17,
	-- The Awakening notification.
	NOTICE = 30,
	-- Ability names, state tags, readouts.
	BODY = 11,
	-- Small labels (ENERGY, a status's seconds).
	LABEL = 10,
	-- Keycaps.
	KEY = 10,
})

HudStyle.SPACE = table.freeze({ XS = 3, S = 6, M = 10, L = 16 })

-- Shapes. A slanted bar leans right by SLANT_RATIO of its height (an italic stroke); 0 corner radius everywhere
-- except the round touch buttons.
HudStyle.SHAPE = table.freeze({
	SLANT_RATIO = 0.6,
	HAIRLINE = 1,
	RULE = 2,
	KEYCAP = 18,
	CELL_GAP = 3,
	TILE_GAP = 6,
})

-- Timings in seconds. `INTENSITY` scales every decorative motion (pulses, pops, sweeps) and is the one value a
-- reduced-motion setting would lower; information (a bar's value, a timer) is never scaled away.
HudStyle.MOTION = table.freeze({
	INTENSITY = 1,
	FAST = 0.12,
	BASE = 0.2,
	SLOW = 0.35,
	-- How long the red ghost of lost health waits before it drains.
	DRAIN_DELAY = 0.35,
	-- One slow breath of a ready Awakening, not a flash.
	READY_PERIOD = 1.6,
	-- How fast a bar's drawn value closes on the real one (per second, exponential).
	APPROACH_RATE = 12,
})

-- Health under this share of the maximum turns the bar to DANGER.
HudStyle.LOW_HEALTH = 0.3

-- Health has its own colors, apart from every element, so it reads the same for every style: vivid mint when
-- healthy, amber in the middle, red when low (the fill blends between these stops by the share of health left).
-- `edge` is the bright leading edge of the fill.
HudStyle.HEALTH = table.freeze({
	HIGH = "#3DF2A6",
	MID = "#FFD34D",
	LOW = "#FF3B4E",
	EDGE = "#F3F2EB",
	-- The share of health at which the fill is exactly MID; LOW is reached at LOW_HEALTH.
	MID_AT = 0.6,
})

-- The core of a flame, hotter than any element's highlight.
HudStyle.FLAME_CORE = "#FFF4D8"

-- How much of the HUD is alive: the counts and rates of the decorative motion. Every one is still scaled by
-- MOTION.INTENSITY at the point of use.
HudStyle.LIFE = table.freeze({
	-- Flames along the Awakening gauge: a fixed pool, never created per frame.
	FLAMES = 14,
	-- Seconds for one flame to rise and fade.
	FLAME_LIFE = 0.9,
	-- How far above the gauge a flame rises, as a share of the gauge's height.
	FLAME_RISE = 1.6,
	-- How long the energy bar glows after it grows, and how long a tile pops when it comes off cooldown.
	GLOW = 0.45,
	POP = 0.28,
	-- Seconds for the diagonal stripes in a bar's track to drift one stripe.
	STRIPE_PERIOD = 1.4,
})

-- The accent of an element (Fire's for an unknown one).
function HudStyle.accent(element: string?): Accent
	local found = if element then HudStyle.ACCENT[element] else nil
	return found or HudStyle.ACCENT.Fire
end

local function channel(hex: string, from: number): number
	local value = tonumber(string.sub(hex, from, from + 1), 16) :: number
	local c = value / 255
	return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
end

-- WCAG contrast ratio of two "#RRGGBB" colors (1 to 21), so a test can hold the text to a readable minimum.
function HudStyle.contrast(a: string, b: string): number
	local function luminance(hex: string): number
		return 0.2126 * channel(hex, 2) + 0.7152 * channel(hex, 4) + 0.0722 * channel(hex, 6)
	end
	local la, lb = luminance(a), luminance(b)
	local hi, lo = math.max(la, lb), math.min(la, lb)
	return (hi + 0.05) / (lo + 0.05)
end

return table.freeze(HudStyle)
