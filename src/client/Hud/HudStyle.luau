--!strict
--[[
	The HUD's design tokens: every color, size, spacing, shape and timing a widget uses, in one place, so the widgets
	look like one interface and a future setting (reduced motion, a high-contrast theme, a larger text size) changes
	one table instead of every widget. Pure data with no Roblox types (hex strings and numbers), so Lune tests can
	check it; Hud/HudKit turns it into Color3 and Font values.

	The look (Proposed, agent Recommendation from the project lead's creative direction, 2026-12-21): charcoal and
	off-white surfaces, sharp corners and slanted bars, heavy italic numbers, and one restrained accent per element.
	Anything the player must read is off-white on charcoal; an accent marks meaning (low health, a ready Awakening,
	an active state), never decoration.
]]

export type Accent = {
	-- The element's main color: fills, the Awaken key, an active outline.
	base: string,
	-- Deeper: damage, warnings, the last stretch of a timer.
	deep: string,
	-- Lighter: ready and Awakened states.
	highlight: string,
}

local HudStyle = {}

HudStyle.COLOR = table.freeze({
	-- Plates and tracks.
	BG = "#111214",
	SURFACE = "#292B30",
	-- Hairlines and inactive edges.
	LINE = "#3A3D44",
	-- Everything the player must read.
	TEXT = "#F3F2EB",
	-- Labels and secondary numbers.
	MUTED = "#8C9097",
	-- Text on an off-white chip (a keycap, a lit state tag).
	INK = "#111214",
	-- Low health and refusals, whatever the element.
	DANGER = "#E3462D",
	-- Behind a card on cooldown.
	SHADE = "#050506",
})

-- Accents by element (Config/Elements ids). An element without an entry uses Fire's, so a new element shows
-- something until it gets its own.
HudStyle.ACCENT = table.freeze({
	Fire = table.freeze({ base = "#FF7737", deep = "#E3462D", highlight = "#FFC16A" }) :: Accent,
	Water = table.freeze({ base = "#37C8ED", deep = "#1975D1", highlight = "#B2F0FF" }) :: Accent,
})

-- Energy is the same resource for every style, so its bar has one color of its own, apart from both elements and
-- from health (off-white): a muted lime.
HudStyle.ENERGY = "#A7E36B"

-- How see-through a plate is over the world: solid enough to read on a bright sky, light enough not to be a wall.
HudStyle.PLATE_TRANSPARENCY = 0.12
HudStyle.SHADE_TRANSPARENCY = 0.3

-- Text sizes in pixels before a widget's scale.
HudStyle.TEXT = table.freeze({
	-- Health numbers, cooldown seconds.
	DISPLAY = 22,
	-- Style name, the Awakening title.
	TITLE = 14,
	-- Ability names, state tags, readouts.
	BODY = 10,
	-- Small labels (ENERGY, a status's seconds).
	LABEL = 9,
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
