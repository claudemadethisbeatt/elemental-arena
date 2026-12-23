--!strict
--[[
	Pure maths for level-scaling ult environments. Roblox-free so Lune can test it.

	A profile is the full look at 100% strength; the live look is baseline blended toward it by
	weight = envelope(time) * proximity(distance) * strength. At weight 0 the result is exactly the
	baseline, which is what guarantees a clean restore.

	  Local   micro-tint only, near the caster, ~2.5 s
	  Sky     amber/ember sky shift (atmosphere, glare, colour grade); map lighting is NOT touched
	  Domain  blood-red sky AND map transformation (ambient, shadows, contrast) + firestorm particles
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

export type Profile = {
	look: Look,
	affectsMap: boolean, -- Domain only: changes ambient/shadows/diffuse, not just the sky
	particles: number, -- 0..1 firestorm/ash intensity
	fadeIn: number,
	fadeOut: number,
}

local DomainModel = {}

local WHITE: Rgb = { 1, 1, 1 }

local LOOKS = {
	Local = {
		atmosphereDensity = 0.04,
		atmosphereOffset = 0,
		atmosphereColor = { 1, 0.78, 0.5 },
		atmosphereDecay = { 1, 0.6, 0.35 },
		atmosphereGlare = 0.2,
		atmosphereHaze = 0.2,
		tint = { 1, 0.93, 0.85 },
		contrast = 0.04,
		saturation = 0.05,
		brightness = 0,
		exposure = 0,
		ambient = WHITE,
		outdoorAmbient = WHITE,
		diffuseScale = 1,
		shadowSoftness = 0,
	},
	Sky = {
		atmosphereDensity = 0.55,
		atmosphereOffset = 0.85, -- high offset hides the stars/skybox so the amber reads as THE sky
		atmosphereColor = { 1, 0.5, 0.12 },
		atmosphereDecay = { 0.9, 0.3, 0.08 },
		atmosphereGlare = 3,
		atmosphereHaze = 3.2,
		tint = { 1, 0.78, 0.5 },
		contrast = 0.14,
		saturation = 0.22,
		brightness = 0,
		exposure = 0.1,
		ambient = WHITE,
		outdoorAmbient = WHITE,
		diffuseScale = 1,
		shadowSoftness = 0,
	},
	Domain = {
		atmosphereDensity = 0.76,
		atmosphereOffset = 1, -- sky objects fully hidden: the whole dome is blood red
		atmosphereColor = { 0.86, 0.05, 0.03 },
		atmosphereDecay = { 0.56, 0.04, 0.02 },
		atmosphereGlare = 7.2,
		atmosphereHaze = 8.0,
		tint = { 1, 0.28, 0.22 },
		contrast = 0.62,
		saturation = 0.34,
		brightness = -0.06,
		exposure = -0.24,
		ambient = { 0.26, 0.04, 0.03 },
		outdoorAmbient = { 0.36, 0.06, 0.04 },
		diffuseScale = 0.34,
		shadowSoftness = 0.9,
	},
}

local PROFILES: { [string]: Profile } = {
	Local = { look = LOOKS.Local, affectsMap = false, particles = 0, fadeIn = 0.25, fadeOut = 1.2 },
	Sky = { look = LOOKS.Sky, affectsMap = false, particles = 0, fadeIn = 1.2, fadeOut = 3.5 },
	Domain = { look = LOOKS.Domain, affectsMap = true, particles = 1, fadeIn = 1.6, fadeOut = 5.0 },
}

function DomainModel.profile(tier: string): Profile
	return assert(PROFILES[tier], "unknown ult tier " .. tostring(tier))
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

-- Baseline lerped toward the profile. weight is clamped 0..1; weight 0 returns the baseline values.
function DomainModel.blend(baseline: Look, target: Look, weight: number): Look
	local w = if weight ~= weight then 0 else math.clamp(weight, 0, 1)
	return {
		atmosphereDensity = mix(baseline.atmosphereDensity, target.atmosphereDensity, w),
		atmosphereOffset = mix(baseline.atmosphereOffset, target.atmosphereOffset, w),
		atmosphereColor = mixRgb(baseline.atmosphereColor, target.atmosphereColor, w),
		atmosphereDecay = mixRgb(baseline.atmosphereDecay, target.atmosphereDecay, w),
		atmosphereGlare = mix(baseline.atmosphereGlare, target.atmosphereGlare, w),
		atmosphereHaze = mix(baseline.atmosphereHaze, target.atmosphereHaze, w),
		tint = mixRgb(baseline.tint, target.tint, w),
		contrast = mix(baseline.contrast, target.contrast, w),
		saturation = mix(baseline.saturation, target.saturation, w),
		brightness = mix(baseline.brightness, target.brightness, w),
		exposure = mix(baseline.exposure, target.exposure, w),
		ambient = mixRgb(baseline.ambient, target.ambient, w),
		outdoorAmbient = mixRgb(baseline.outdoorAmbient, target.outdoorAmbient, w),
		diffuseScale = mix(baseline.diffuseScale, target.diffuseScale, w),
		shadowSoftness = mix(baseline.shadowSoftness, target.shadowSoftness, w),
	}
end

-- Sky-only profiles keep the map's own lighting: their map fields are copied from the baseline.
function DomainModel.target(baseline: Look, profile: Profile, strength: number): Look
	local look = profile.look
	local s = math.clamp(strength, 0, 1)
	local scaled = DomainModel.blend(baseline, look, s)
	if not profile.affectsMap then
		scaled.ambient = baseline.ambient
		scaled.outdoorAmbient = baseline.outdoorAmbient
		scaled.diffuseScale = baseline.diffuseScale
		scaled.shadowSoftness = baseline.shadowSoftness
	end
	return scaled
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
