--!strict
--[[
	What the Awakening meter does that is a choice of the HUD, not a published value: how hard its flames burn at each
	state and meter, when the one-time ready animation and the headline's pop fire, how the flames die down after an
	Awakening, how warm the lit cells get, and each element's theme (data, so a future style brings its own look
	without new widget code). Pure (Hud/HudStyle only), so Lune tests it; Hud/Widgets/AwakeningMeter draws it from
	the state HudFeed.awakeningLook derives from what the server published.
]]

local HudStyle = require("./HudStyle")

export type State = "charging" | "ready" | "active"

export type Theme = {
	-- "flame": a teardrop of two diamonds from a hot core to the accent; "spark": one small diamond (a droplet, a
	-- spark) in the element's own colors.
	shape: "flame" | "spark",
	-- The hot end of each mote ("#RRGGBB"); nil uses the element's highlight.
	core: string?,
	-- How many of the pool are embers: tiny bright dots that rise farther. They are the pool's last entries, so they
	-- only burn near a full meter (HudMotion.flames lights the pool in order as the intensity rises).
	embers: number,
	-- How far a mote rises at full lick, in gauge heights: a flame, an ember.
	rise: number,
	emberRise: number,
}

-- What a change of state starts: the ready sweep, the headline's pop, the flames dying down.
export type Events = { sweep: boolean, pop: boolean, dieDown: boolean }

-- How far along the meter reads, so each step looks different in size and color, not only in its words: an empty
-- gauge, building, close to ready, ready, Awakened, and the last stretch of an Awakening.
export type Stage = "empty" | "building" | "near" | "ready" | "active" | "urgent"

-- The meter's pixel sizes for a box `height` pixels tall: a gauge along the bottom, and above it a band that holds
-- the small charging line (label and percent), the large ready headline, or the Awakened title and seconds.
export type Metrics = {
	gauge: number,
	gaugeTop: number,
	band: number,
	label: number,
	percent: number,
	percentNear: number,
	headline: number,
	title: number,
	chip: number,
}

-- The bright band of the ready sweep, as shares of the gauge, and how bright it is (0 to 1).
export type Sweep = { from: number, to: number, strength: number }

local AwakeningLook = {}

-- The fixed pool of flames. An empty meter burns nothing; from the first points of it a few small embers, rising
-- steadily in count, height, size, speed and temperature to a tall blaze near full.
AwakeningLook.POOL = 32
local CHARGE_LOW = 0.1
local CHARGE_HIGH = 0.85
-- From this share of the meter the lit cells of the gauge start to warm.
AwakeningLook.CHARGE_START = 0.3
-- How much faster the flames run in the last stretch of an Awakening.
AwakeningLook.URGENT_SPEED = 1.7
-- The ready sweep: seconds to cross the gauge, and the band's width as a share of it.
AwakeningLook.SWEEP = 0.35
local SWEEP_WIDTH = 0.22
-- The headline's pop: where its scale starts, and how far past 1 it overshoots (an ease-out-back constant).
local POP_START = 0.5
local POP_BACK = 2.5
-- The one-time ready banner: how long it takes to sweep in and to fade out, and how long it lasts in all.
AwakeningLook.BANNER = 2
local BANNER_IN = 0.3
local BANNER_OUT = 0.5
-- After an Awakening: seconds for the blaze to die down, and how much of the gauge it still burns over at the start.
AwakeningLook.DIE_DOWN = 0.5
local AFTERGLOW_REACH = 0.25
-- The heat of the lit cells: at most this much while charging, this much in the last stretch, in steps of HEAT_STEP
-- so the cells' gradient is rebuilt only when the meter moves a step, not every frame.
local CHARGING_HEAT = 0.8
local URGENT_HEAT = 0.5
local HEAT_STEP = 0.1
-- The heat shimmer: one slow drift per period, at most this far (a share of a cell), drawn in steps so a frame
-- changes the gauge only when the drift has moved a visible amount.
local SHIMMER_PERIOD = 2.4
local SHIMMER_AMPLITUDE = 0.25
AwakeningLook.SHIMMER_STEP = 0.025
-- From this share of the meter the charging line reads as close to ready: the accent and a larger percent.
AwakeningLook.NEAR_READY = 0.75
-- The gauge's share of the box height (it sits on the box's bottom edge, on the strip), and the pixels between it
-- and the text band.
local GAUGE_SHARE = 0.26
local BAND_GAP = 2
-- Text sizes as shares of the band: a small quiet label, a big percent, a large ready headline (at most
-- TEXT.NOTICE), a smaller Awakened title.
local LABEL_SHARE = 0.3
local PERCENT_SHARE = 0.76
local PERCENT_NEAR_SHARE = 0.88
local TITLE_SHARE = 0.64
local CHIP_SHARE = 0.46

local FIRE: Theme = table.freeze({
	shape = "flame" :: "flame",
	core = HudStyle.FLAME_CORE,
	embers = 6,
	rise = HudStyle.LIFE.FLAME_RISE,
	emberRise = HudStyle.LIFE.FLAME_RISE * 1.8,
})
-- Every element without a theme of its own: rising sparks or droplets in its accent, simpler than fire.
local DEFAULT: Theme = table.freeze({
	shape = "spark" :: "spark",
	core = nil,
	embers = 0,
	rise = HudStyle.LIFE.FLAME_RISE * 0.8,
	emberRise = HudStyle.LIFE.FLAME_RISE * 0.8,
})

-- Themes by element (Config/Elements ids). Today only Fire's style can awaken.
AwakeningLook.THEMES = table.freeze({
	Fire = FIRE,
}) :: { [string]: Theme }

local function finite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- The theme of an element (the simple default for an unknown one or nil).
function AwakeningLook.theme(element: string?): Theme
	local found = if element then AwakeningLook.THEMES[element] else nil
	return found or DEFAULT
end

-- Whether mote `index` (1 up) of a pool of `count` is an ember in `theme`.
function AwakeningLook.isEmber(theme: Theme, index: number, count: number): boolean
	return index > count - theme.embers
end

local function unit(value: number): number
	return math.clamp(if finite(value) then value else 0, 0, 1)
end

-- How hard the flames burn (0 none, 1 a full blaze; HudMotion.flames' intensity) for a state and the meter's share.
function AwakeningLook.intensity(state: State, fill: number): number
	if state == "ready" or state == "active" then
		return 1
	end
	local u = unit(fill)
	return if u > 0 then CHARGE_LOW + (CHARGE_HIGH - CHARGE_LOW) * u else 0
end

-- How tall the flames lick at an intensity, as a share of their full rise: low licks first, tall at a blaze.
function AwakeningLook.lick(intensity: number): number
	return 0.25 + 0.75 * unit(intensity)
end

-- A mote's size at an intensity, as a share of the largest: small embers first.
function AwakeningLook.girth(intensity: number): number
	return 0.3 + 0.7 * unit(intensity)
end

-- How fast the flames' clock runs (1 at a middling fire): faster as they intensify, faster still in the last
-- stretch of an Awakening.
function AwakeningLook.speed(state: State, urgent: boolean, intensity: number): number
	local base = 0.6 + 0.7 * unit(intensity)
	return if state == "active" and urgent then base * AwakeningLook.URGENT_SPEED else base
end

-- The flames' color temperature (0 deep red embers, 1 white-hot), in steps so their gradients are repainted only
-- when it moves one.
function AwakeningLook.temperature(intensity: number): number
	return math.floor(unit(intensity) / HEAT_STEP + 0.5) * HEAT_STEP
end

-- How much of its alpha a mote keeps behind the text, so the percent and the headline stay readable at full heat:
-- `inText` it has risen into the text, `onPercent` it is also under the percent.
function AwakeningLook.veil(inText: boolean, onPercent: boolean): number
	if not inText then
		return 1
	end
	return if onPercent then 0.4 else 0.7
end

-- The ready banner `elapsed` seconds in: how much of its sweep is still to come (1 where it starts, 0 in place) and
-- its alpha; nil before it starts, after BANNER, and for a bad time.
function AwakeningLook.banner(elapsed: number): (number?, number)
	if not finite(elapsed) or elapsed < 0 or elapsed >= AwakeningLook.BANNER then
		return nil, 0
	end
	local left = 1 - math.min(1, elapsed / BANNER_IN)
	local fadeIn = math.min(1, elapsed / (BANNER_IN * 0.6))
	local fadeOut = math.min(1, (AwakeningLook.BANNER - elapsed) / BANNER_OUT)
	return left * left * left, fadeIn * fadeOut
end

-- What going from `previous` to `current` starts (nil: nothing was drawn, between lives or before the first frame).
-- The sweep fires once, when the meter fills (charging to ready): not when a HUD first sees a meter that is already
-- full. The headline pops on that and when the Awakening starts. The flames die down when it ends.
function AwakeningLook.events(previous: State?, current: State?): Events
	local sweep = previous == "charging" and current == "ready"
	return {
		sweep = sweep,
		pop = sweep or (current == "active" and previous ~= nil and previous ~= "active"),
		dieDown = previous == "active" and current ~= nil and current ~= "active",
	}
end

-- The ready sweep `elapsed` seconds in: a bright band crossing the gauge left to right, fading as it goes; nil
-- before it starts, after it has left the gauge, and for a bad time.
function AwakeningLook.sweep(elapsed: number): Sweep?
	if not finite(elapsed) or elapsed < 0 or elapsed >= AwakeningLook.SWEEP then
		return nil
	end
	local u = elapsed / AwakeningLook.SWEEP
	local head = u * (1 + SWEEP_WIDTH)
	return { from = head - SWEEP_WIDTH, to = head, strength = 1 - 0.5 * u }
end

-- The headline's scale `elapsed` seconds into its pop (LIFE.POP long): it grows in, overshoots a little, settles on 1.
function AwakeningLook.pop(elapsed: number): number
	if not finite(elapsed) or elapsed < 0 or elapsed >= HudStyle.LIFE.POP then
		return 1
	end
	local v = elapsed / HudStyle.LIFE.POP - 1
	local eased = 1 + (POP_BACK + 1) * v * v * v + POP_BACK * v * v
	return POP_START + (1 - POP_START) * eased
end

-- The blaze left `elapsed` seconds after an Awakening ended: its intensity, and the share of the gauge it burns
-- over, both easing to 0 over DIE_DOWN.
function AwakeningLook.afterglow(elapsed: number): (number, number)
	if not finite(elapsed) or elapsed < 0 or elapsed >= AwakeningLook.DIE_DOWN then
		return 0, 0
	end
	local left = 1 - elapsed / AwakeningLook.DIE_DOWN
	local strength = left * left
	return strength, strength * AFTERGLOW_REACH
end

-- How warm the lit cells are (0 the base accent into the highlight, 1 the full deep-to-highlight gradient), in steps.
function AwakeningLook.heat(state: State, fill: number, urgent: boolean): number
	local raw: number
	if state == "active" then
		raw = if urgent then URGENT_HEAT else 1
	elseif state == "ready" then
		raw = 1
	elseif finite(fill) and fill >= AwakeningLook.CHARGE_START then
		raw = CHARGING_HEAT
			* math.min(1, (fill - AwakeningLook.CHARGE_START) / (1 - AwakeningLook.CHARGE_START))
	else
		raw = 0
	end
	return math.floor(raw / HEAT_STEP + 0.5) * HEAT_STEP
end

-- How far the heat gradient has drifted at time `t` for a heat (0 still), in steps of SHIMMER_STEP.
function AwakeningLook.shimmer(t: number, heat: number): number
	if not (finite(t) and finite(heat)) or heat <= 0 then
		return 0
	end
	local raw = SHIMMER_AMPLITUDE * math.min(1, heat) * math.sin(2 * math.pi * t / SHIMMER_PERIOD)
	return math.floor(raw / AwakeningLook.SHIMMER_STEP + 0.5) * AwakeningLook.SHIMMER_STEP
end

function AwakeningLook.stage(state: State, fill: number, urgent: boolean): Stage
	if state == "active" then
		return if urgent then "urgent" else "active"
	elseif state == "ready" then
		return "ready"
	elseif not finite(fill) or fill <= 0 then
		return "empty"
	end
	return if fill >= AwakeningLook.NEAR_READY then "near" else "building"
end

-- The meter as a whole percent ("70%"), or "--%" while the server has published none (`fill` nil).
function AwakeningLook.percent(fill: number?): string
	if fill == nil or not finite(fill) then
		return "--%"
	end
	return string.format("%d%%", math.floor(math.clamp(fill, 0, 1) * 100 + 1e-6))
end

-- Small capitals spread out: one space between letters and three between words, the HUD's tracked label (Roblox
-- text has no letter spacing).
function AwakeningLook.tracked(text: string): string
	local words = {}
	for word in string.gmatch(text, "%S+") do
		table.insert(words, table.concat(string.split(word, ""), " "))
	end
	return table.concat(words, "   ")
end

function AwakeningLook.metrics(height: number): Metrics
	local h = if finite(height) then math.max(4, height) else 4
	local function share(of: number, part: number, least: number): number
		return math.max(least, math.floor(of * part + 0.5))
	end
	local gauge = share(h, GAUGE_SHARE, 3)
	local gaugeTop = math.max(0, h - gauge)
	local band = math.max(1, gaugeTop - BAND_GAP)
	return {
		gauge = gauge,
		gaugeTop = gaugeTop,
		band = band,
		label = share(band, LABEL_SHARE, 8),
		percent = share(band, PERCENT_SHARE, 8),
		percentNear = share(band, PERCENT_NEAR_SHARE, 9),
		headline = math.min(band, HudStyle.TEXT.NOTICE),
		title = share(band, TITLE_SHARE, 9),
		chip = share(band, CHIP_SHARE, 9),
	}
end

return table.freeze(AwakeningLook)
