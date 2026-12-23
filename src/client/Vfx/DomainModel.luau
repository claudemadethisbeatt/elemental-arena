--!strict
--[[
	Pure maths for the skies ults open. Roblox-free so Lune can test it.

	A profile says how far a class pulls the light, never what the light becomes: the live look is the place's own light
	moved toward it by weight = envelope(time) * proximity(distance) * strength. At weight 0 the result is exactly the
	baseline, which is what guarantees a clean restore.

	  Local   levels 1-99: a breath of the class's colour near the caster, ~2.5 s
	  Sky     levels 100-249: the air and the horizon turn; the light on the ground is NOT touched
	  Domain  level 250+: the whole sky is the class's, its weather falls, and the shadows take its hue

	What an ult may never do is hide the fight. The colour lives in the sky (Atmosphere) and in the caster's own effects;
	the ground, the fighters and their tells keep the brightness they had. LIMITS are the lighting guide's
	(Shared/World/Biomes.LIMITS, docs/CONFLUENCE_LIGHTING.md) and hold for every class at every level, over every biome and
	weather, lightning flashes included: `readable` is the last step before anything is written to Lighting.
]]

export type Rgb = { number }

export type Look = {
	atmosphereDensity: number,
	atmosphereOffset: number,
	atmosphereColor: Rgb,
	atmosphereDecay: Rgb,
	atmosphereGlare: number,
	atmosphereHaze: number,
	tint: Rgb,
	contrast: number,
	saturation: number,
	brightness: number,
	exposure: number,
	ambient: Rgb,
	outdoorAmbient: Rgb,
	diffuseScale: number,
	shadowSoftness: number,
}

-- What falls or rises in a Domain, round the camera: sparse enough to see through.
export type Weather = {
	from: Rgb,
	to: Rgb,
	rate: number, -- particles a second at full weight
	size: number,
	speed: number,
	rises: boolean,
	drift: number, -- studs a second squared, sideways
	glow: number, -- LightEmission
}

type Sky = {
	air: Rgb,
	decay: Rgb,
	density: number,
	offset: number,
	haze: number,
	glare: number,
	tint: Rgb,
	hue: Rgb, -- of the shadows; its mean is 1, so it colours them and never darkens them
	contrast: number,
	saturation: number,
	storm: boolean?, -- lightning in this sky
	weather: Weather,
}

export type Profile = {
	class: string,
	tier: string,
	sky: Sky,
	reach: number, -- 0..1: how much of the sky this tier takes
	affectsMap: boolean, -- Domain only: hues the ambient light, not just the sky
	particles: number, -- 0..1 of the sky's weather
	fadeIn: number,
	fadeOut: number,
}

local DomainModel = {}

DomainModel.LIMITS = table.freeze({
	densityMost = 0.36,
	exposureMost = 0.18,
	exposureLeast = 0, -- an ult may brighten a dark place a little; it never dims one below its own light
	offsetMost = 0.35, -- more than this and the far ridges dissolve into the sky
	hazeMost = 2.6,
	glareMost = 0.6,
	tintLeast = 0.9, -- of any channel: the whole-screen tint may take at most a tenth of a colour
	contrastMost = 0.16,
	saturationMost = 0.16,
	saturationLeast = -0.12,
	brightnessMost = 0.03,
	hueMost = 0.14, -- how far one channel of the shadows may leave their mean
})

local function shades(r: number, g: number, b: number): Rgb
	local mean = (r + g + b) / 3
	return { r / mean, g / mean, b / mean }
end

local SKIES: { [string]: Sky } = {
	-- a volcano over the horizon: amber air, crimson only where it is far away
	InfernoBrawler = {
		air = { 1, 0.6, 0.32 },
		decay = { 0.62, 0.16, 0.1 },
		density = 0.34,
		offset = 0.2,
		haze = 2.3,
		glare = 0.5,
		tint = { 1, 0.965, 0.92 },
		hue = shades(1.09, 0.98, 0.93),
		contrast = 0.12,
		saturation = 0.08,
		weather = {
			from = { 1, 0.72, 0.3 },
			to = { 0.8, 0.2, 0.1 },
			rate = 34,
			size = 0.34,
			speed = 9,
			rises = true,
			drift = 5,
			glow = 0.8,
		},
	},
	-- deep winter: pale ice above, indigo in the distance, snow
	RimeWarden = {
		air = { 0.72, 0.84, 1 },
		decay = { 0.24, 0.27, 0.62 },
		density = 0.33,
		offset = 0.12,
		haze = 1.9,
		glare = 0.05,
		tint = { 0.94, 0.97, 1 },
		hue = shades(0.93, 1, 1.07),
		contrast = 0.1,
		saturation = -0.06,
		weather = {
			from = { 0.97, 0.99, 1 },
			to = { 0.7, 0.82, 1 },
			rate = 46,
			size = 0.26,
			speed = 7,
			rises = false,
			drift = 2,
			glow = 0.25,
		},
	},
	-- a storm front: slate cyan close by, violet behind it, and lightning
	VoltHerald = {
		air = { 0.5, 0.74, 0.95 },
		decay = { 0.42, 0.24, 0.72 },
		density = 0.36,
		offset = 0.05,
		haze = 1.6,
		glare = 0,
		tint = { 0.965, 0.97, 1 },
		hue = shades(0.97, 0.99, 1.06),
		contrast = 0.15,
		saturation = 0.06,
		storm = true,
		weather = {
			from = { 0.75, 0.95, 1 },
			to = { 0.55, 0.4, 1 },
			rate = 40,
			size = 0.12,
			speed = 42,
			rises = false,
			drift = 16,
			glow = 0.6,
		},
	},
	-- first light: a gold horizon under an ivory sky, dust in the sun
	DawnTemplar = {
		air = { 1, 0.93, 0.76 },
		decay = { 0.98, 0.72, 0.36 },
		density = 0.27,
		offset = 0.3,
		haze = 1.4,
		glare = 0.6,
		tint = { 1, 0.985, 0.955 },
		hue = shades(1.04, 1.01, 0.95),
		contrast = 0.05,
		saturation = 0.05,
		weather = {
			from = { 1, 0.97, 0.84 },
			to = { 1, 0.84, 0.46 },
			rate = 22,
			size = 0.2,
			speed = 2.5,
			rises = true,
			drift = 0.6,
			glow = 0.9,
		},
	},
	-- under the sea: teal air, a cerulean deep, mist
	TidalDuelist = {
		air = { 0.55, 0.88, 0.88 },
		decay = { 0.08, 0.36, 0.58 },
		density = 0.35,
		offset = 0.1,
		haze = 2.1,
		glare = 0.1,
		tint = { 0.935, 0.99, 1 },
		hue = shades(0.92, 1.02, 1.06),
		contrast = 0.08,
		saturation = 0.1,
		weather = {
			from = { 0.85, 1, 0.98 },
			to = { 0.3, 0.72, 0.8 },
			rate = 26,
			size = 0.5,
			speed = 5,
			rises = true,
			drift = 1.5,
			glow = 0.15,
		},
	},
	TempestDancer = {
		air = { 0.78, 0.95, 0.86 },
		decay = { 0.3, 0.58, 0.46 },
		density = 0.24,
		offset = 0.22,
		haze = 1.2,
		glare = 0.15,
		tint = { 0.965, 1, 0.975 },
		hue = shades(0.97, 1.05, 0.98),
		contrast = 0.06,
		saturation = 0.08,
		weather = {
			from = { 0.9, 1, 0.94 },
			to = { 0.5, 0.86, 0.66 },
			rate = 30,
			size = 0.2,
			speed = 26,
			rises = false,
			drift = 30,
			glow = 0.3,
		},
	},
	StoneWarden = {
		air = { 0.86, 0.76, 0.62 },
		decay = { 0.46, 0.32, 0.2 },
		density = 0.36,
		offset = 0.02,
		haze = 2.5,
		glare = 0.1,
		tint = { 1, 0.97, 0.93 },
		hue = shades(1.04, 1, 0.95),
		contrast = 0.09,
		saturation = -0.08,
		weather = {
			from = { 0.8, 0.7, 0.56 },
			to = { 0.5, 0.4, 0.3 },
			rate = 30,
			size = 0.3,
			speed = 6,
			rises = false,
			drift = 9,
			glow = 0,
		},
	},
	EclipseSovereign = {
		air = { 0.56, 0.46, 0.78 },
		decay = { 0.14, 0.06, 0.3 },
		density = 0.35,
		offset = 0,
		haze = 1.4,
		glare = 0,
		tint = { 0.96, 0.94, 1 },
		hue = shades(0.99, 0.94, 1.07),
		contrast = 0.14,
		saturation = -0.1,
		weather = {
			from = { 0.7, 0.55, 1 },
			to = { 0.2, 0.08, 0.4 },
			rate = 20,
			size = 0.24,
			speed = 3,
			rises = true,
			drift = 0,
			glow = 0.5,
		},
	},
}
for _, sky in SKIES do
	table.freeze(sky.weather)
	table.freeze(sky)
end
DomainModel.SKIES = table.freeze(SKIES)
DomainModel.DEFAULT = "InfernoBrawler"

type TierShape = {
	reach: number,
	affectsMap: boolean,
	particles: number,
	fadeIn: number,
	fadeOut: number,
}
local TIERS: { [string]: TierShape } = {
	Local = { reach = 0.14, affectsMap = false, particles = 0, fadeIn = 0.25, fadeOut = 1.2 },
	Sky = { reach = 0.7, affectsMap = false, particles = 0, fadeIn = 1.2, fadeOut = 3.5 },
	Domain = { reach = 1, affectsMap = true, particles = 1, fadeIn = 1.6, fadeOut = 5.0 },
}

local PROFILES: { [string]: Profile } = {}

function DomainModel.profile(tier: string, class: string?): Profile
	local shape = assert(TIERS[tier], "unknown ult tier " .. tostring(tier))
	local owner = if class and SKIES[class] then class else DomainModel.DEFAULT
	local key = tier .. " " .. owner
	local known = PROFILES[key]
	if known then
		return known
	end
	local made: Profile = {
		class = owner,
		tier = tier,
		sky = SKIES[owner],
		reach = shape.reach,
		affectsMap = shape.affectsMap,
		particles = shape.particles,
		fadeIn = shape.fadeIn,
		fadeOut = shape.fadeOut,
	}
	PROFILES[key] = table.freeze(made)
	return made
end

-- 0 -> 1 over fadeIn, hold, 1 -> 0 over fadeOut. Total length is exactly `duration`.
function DomainModel.envelope(t: number, duration: number, fadeIn: number, fadeOut: number): number
	if t ~= t or t <= 0 or t >= duration then
		return 0
	end
	local up = if fadeIn > 0 then math.min(1, t / fadeIn) else 1
	local down = if fadeOut > 0 then math.min(1, (duration - t) / fadeOut) else 1
	local w = math.min(up, down)
	return w * w * (3 - 2 * w) -- smoothstep: no visible start or end pop
end

-- Full effect inside 70% of the radius, fading to nothing at the edge.
function DomainModel.proximity(distance: number, radius: number): number
	if distance ~= distance or radius <= 0 then
		return 0
	end
	local inner = radius * 0.7
	if distance <= inner then
		return 1
	end
	return math.clamp(1 - (distance - inner) / (radius - inner), 0, 1)
end

local function mix(a: number, b: number, w: number): number
	return a + (b - a) * w
end

local function mixRgb(a: Rgb, b: Rgb, w: number): Rgb
	return { mix(a[1], b[1], w), mix(a[2], b[2], w), mix(a[3], b[3], w) }
end

function DomainModel.light(color: Rgb): number
	return (color[1] + color[2] + color[3]) / 3
end

-- A colour moved toward a hue at the brightness it had.
local function hued(color: Rgb, hue: Rgb, w: number): Rgb
	local light = DomainModel.light(color)
	return mixRgb(color, { light * hue[1], light * hue[2], light * hue[3] }, w)
end

-- `value` kept inside a limit the baseline itself respects: a place that is already past it is left where it is.
local function most(value: number, limit: number, own: number): number
	return math.min(value, math.max(limit, own))
end
local function least(value: number, limit: number, own: number): number
	return math.max(value, math.min(limit, own))
end

-- The look with every number inside LIMITS. `own` is the place's light before the ult.
function DomainModel.readable(look: Look, own: Look): Look
	local limits = DomainModel.LIMITS
	local out = table.clone(look)
	out.atmosphereDensity = most(look.atmosphereDensity, limits.densityMost, own.atmosphereDensity)
	out.atmosphereOffset = most(look.atmosphereOffset, limits.offsetMost, own.atmosphereOffset)
	out.atmosphereHaze = most(look.atmosphereHaze, limits.hazeMost, own.atmosphereHaze)
	out.atmosphereGlare = most(look.atmosphereGlare, limits.glareMost, own.atmosphereGlare)
	out.exposure = least(
		most(look.exposure, limits.exposureMost, own.exposure),
		limits.exposureLeast,
		own.exposure
	)
	out.contrast = math.clamp(look.contrast, 0, limits.contrastMost)
	out.saturation = math.clamp(look.saturation, limits.saturationLeast, limits.saturationMost)
	out.brightness = math.clamp(look.brightness, -limits.brightnessMost, limits.brightnessMost)
	out.tint = {
		math.clamp(look.tint[1], limits.tintLeast, 1),
		math.clamp(look.tint[2], limits.tintLeast, 1),
		math.clamp(look.tint[3], limits.tintLeast, 1),
	}
	return out
end

-- The place's light under a profile at `strength` (0..1). 0 is exactly the baseline.
function DomainModel.target(baseline: Look, profile: Profile, strength: number): Look
	local s = if strength ~= strength then 0 else math.clamp(strength, 0, 1)
	local w = s * profile.reach
	if w <= 0 then
		return baseline
	end
	local sky = profile.sky
	local look: Look = {
		atmosphereDensity = mix(baseline.atmosphereDensity, sky.density, w),
		atmosphereOffset = mix(baseline.atmosphereOffset, sky.offset, w),
		atmosphereColor = mixRgb(baseline.atmosphereColor, sky.air, w),
		atmosphereDecay = mixRgb(baseline.atmosphereDecay, sky.decay, w),
		atmosphereGlare = mix(baseline.atmosphereGlare, sky.glare, w),
		atmosphereHaze = mix(baseline.atmosphereHaze, sky.haze, w),
		tint = mixRgb(baseline.tint, sky.tint, w),
		contrast = mix(baseline.contrast, sky.contrast, w),
		saturation = mix(baseline.saturation, sky.saturation, w),
		brightness = baseline.brightness,
		exposure = baseline.exposure,
		ambient = baseline.ambient,
		outdoorAmbient = baseline.outdoorAmbient,
		diffuseScale = baseline.diffuseScale,
		shadowSoftness = baseline.shadowSoftness,
	}
	if profile.affectsMap then
		look.ambient = hued(baseline.ambient, sky.hue, w)
		look.outdoorAmbient = hued(baseline.outdoorAmbient, sky.hue, w)
	end
	return DomainModel.readable(look, baseline)
end

-- The same look with a flash of lightning on it: a little more exposure and glare, inside the same limits.
function DomainModel.flash(look: Look, baseline: Look, strength: number): Look
	local s = if strength ~= strength then 0 else math.clamp(strength, 0, 1)
	local lit = table.clone(look)
	lit.exposure += 0.1 * s
	lit.atmosphereGlare += 0.4 * s
	return DomainModel.readable(lit, baseline)
end

local TIER_RANK: { [string]: number } = { Local = 1, Sky = 2, Domain = 3 }

-- Strongest active effect wins; higher tier breaks ties so a Domain is never hidden by a weaker aura.
function DomainModel.dominant(weights: { { tier: string, weight: number } }): number?
	local best, bestScore = nil, 0
	for i, entry in weights do
		local score = entry.weight * 10 + TIER_RANK[entry.tier] * 0.01
		if entry.weight > 0 and score > bestScore then
			best, bestScore = i, score
		end
	end
	return best
end

return DomainModel
