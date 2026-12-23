--!strict
--[[
	Pure ult rules: weight, cooldown, charge requirement and environment tier by level.
	PROVISIONAL design. The server alone should decide readiness and cooldowns (docs/ARCHITECTURE.md);
	the client uses these numbers for HUD display and presentation until the server runtime adopts them.

	Weights
	  Light  fast cooldown, cheap charge, small footprint even at high level
	  Heavy  long cooldown, expensive charge, full spectacle, can open a Domain

	Environment tiers (by caster level)
	  Local   1-99    local aura, ground ring, brief micro-tint near the caster
	  Sky     100-249 sky shift (amber/ember) without touching the map
	  Domain  250+    blood-red sky AND environment takeover for everyone inside the radius
	Light ults never open a Domain: they cap at Sky with reduced strength.
]]

local Classes = require("./Config/Classes")
local PlayerLevel = require("./PlayerLevel")

export type Weight = Classes.UltWeight
export type Tier = "Local" | "Sky" | "Domain"

local MAX_LEVEL = PlayerLevel.MAX
local SKY_LEVEL = 100
local DOMAIN_LEVEL = 250
-- Charge points that fill the meter at level 1 for a Heavy ult (the HUD meter is 0-100)
local REFERENCE_CHARGE = 100

local UltRules = {}

UltRules.MAX_LEVEL = MAX_LEVEL
-- Meter value (0-100) at which the quarantined UltState lets an ult cast. The live Awakening is Config/Awakening meterMax.
UltRules.READY_METER = 75
UltRules.SKY_LEVEL = SKY_LEVEL
UltRules.DOMAIN_LEVEL = DOMAIN_LEVEL

-- How long the Inferno Awakening transformation lasts, counted from the cast: the HUD timer, every
-- client's Inferno Ascension overlay and the Level 250 crimson Domain sky all run for exactly this long.
UltRules.AWAKENED_SECONDS = 25
-- Heavy ult choreography (seconds from the cast): the cutscene ends one second BEFORE the beam stops, so the
-- player has their camera back while the last second of the beam still roars into the sky.
UltRules.CUTSCENE_SECONDS = 9.0
UltRules.BEAM_STOP_SECONDS = UltRules.CUTSCENE_SECONDS + 1.0
UltRules.BEAM_FADE_SECONDS = 0.5 -- the Heavy beam shuts off over this long, finishing at BEAM_STOP_SECONDS

local clampLevel = PlayerLevel.clamp

local function levelFraction(level: number): number
	return (level - 1) / (MAX_LEVEL - 1)
end

UltRules.clampLevel = clampLevel

function UltRules.environmentTier(level: unknown, weight: Weight): Tier
	local l = clampLevel(level)
	if l >= DOMAIN_LEVEL and weight == "Heavy" then
		return "Domain"
	elseif l >= SKY_LEVEL then
		return "Sky"
	end
	return "Local"
end

-- 0..1 footprint multiplier: Light ults stay small even in the biggest tier.
function UltRules.environmentStrength(weight: Weight, tier: Tier): number
	if weight == "Heavy" then
		return 1.0
	end
	return if tier == "Local" then 0.6 else 0.45
end

local COOLDOWN_BASE: { [string]: number } = { Light = 24, Heavy = 110 }
local COOLDOWN_TIER_MULT: { [string]: { [string]: number } } = {
	Light = { Local = 1.0, Sky = 1.1, Domain = 1.2 },
	Heavy = { Local = 1.0, Sky = 1.25, Domain = 1.6 },
}

function UltRules.cooldownSeconds(weight: Weight, level: unknown): number
	local tier = UltRules.environmentTier(level, weight)
	return COOLDOWN_BASE[weight] * COOLDOWN_TIER_MULT[weight][tier]
end

-- Charge points needed to fill the meter. Grows with level so high-level ults feel earned.
function UltRules.chargeRequired(weight: Weight, level: unknown): number
	local t = levelFraction(clampLevel(level))
	if weight == "Light" then
		return 60 * (1 + 0.9 * t)
	end
	return 100 * (1 + 3.0 * t)
end

-- Multiplier on the existing 0-100 meter gain: Heavy at level 1 is exactly 1.0 (today's behaviour).
function UltRules.gainScale(weight: Weight, level: unknown): number
	return REFERENCE_CHARGE / UltRules.chargeRequired(weight, level)
end

-- Camera shake strength (0..1.5). Light stays under 0.55 at every level; distance falls off smoothly.
function UltRules.shakeIntensity(weight: Weight, level: unknown, distanceStuds: number?): number
	local l = clampLevel(level)
	local t = levelFraction(l)
	local strength
	if weight == "Light" then
		strength = math.min(0.55, 0.3 * (1 + 0.5 * t))
	else
		strength = 1.0 * (1 + 0.35 * t)
		if UltRules.environmentTier(l, weight) == "Domain" then
			strength *= 1.1
		end
	end
	if distanceStuds ~= nil and distanceStuds == distanceStuds then
		local ref = if weight == "Light" then 60 else 140
		local d = math.max(0, distanceStuds) / ref
		strength /= 1 + d * d
	end
	return strength
end

function UltRules.shakeSeconds(weight: Weight): number
	return if weight == "Light" then 0.9 else 2.6
end

-- Studs around the caster whose Lighting/atmosphere (or aura) the ult affects.
function UltRules.radius(weight: Weight, level: unknown): number
	local l = clampLevel(level)
	local tier: Tier = UltRules.environmentTier(l, weight)
	if tier == "Domain" then
		return 300
	elseif tier == "Sky" then
		return if weight == "Heavy" then 220 else 120
	end
	return (30 + 0.3 * l) * (if weight == "Heavy" then 1.2 else 0.8)
end

function UltRules.durationSeconds(weight: Weight, level: unknown): number
	local tier = UltRules.environmentTier(level, weight)
	local base = if tier == "Domain"
		then UltRules.AWAKENED_SECONDS
		elseif tier == "Sky" then 8
		else 2.5
	return if weight == "Heavy" then base else base * 0.6
end

-- Studs from the caster that the shockwave shoves players: 60% of the ult radius, never beyond 140.
function UltRules.shockRadius(weight: Weight, level: unknown): number
	return math.min(UltRules.radius(weight, level) * 0.6, 140)
end

-- Seconds from the cast until the beam is released (the charge stage). The client plays exactly this
-- stage, and the server holds the shockwave back by it so victims brace when the blast really lands.
-- Heavy is the Awakening build-up: the crouched one-fist slam while the energy condenses, 3.4 s.
function UltRules.chargeSeconds(weight: Weight): number
	return if weight == "Heavy" then 3.4 else 0.25
end

-- Seconds the released beam stands at full strength before it starts to shut off. A Heavy beam is timed
-- so that release + hold + fade = BEAM_STOP_SECONDS exactly (it does NOT run for the whole Awakening).
function UltRules.beamHoldSeconds(weight: Weight, tier: Tier): number
	if weight == "Heavy" then
		return UltRules.BEAM_STOP_SECONDS
			- UltRules.chargeSeconds(weight)
			- UltRules.BEAM_FADE_SECONDS
	end
	return if tier == "Domain" then 5 else 0.9
end

local WAVE_SPEED = 140 -- studs/s the ring travels outward

-- When a target `distanceStuds` away should react, counted from the cast
function UltRules.shockDelay(weight: Weight, distanceStuds: number): number
	local d = if distanceStuds ~= distanceStuds then 0 else math.max(0, distanceStuds)
	return UltRules.chargeSeconds(weight) + d / WAVE_SPEED
end

export type Plan = {
	level: number,
	tier: Tier,
	strength: number,
	radius: number,
	duration: number,
	shake: number, -- at the caster; fade with distance via shakeIntensity
	shakeSeconds: number,
}

-- Everything a cast needs, from the weight and the caster's level alone. The presentation builds its
-- environment from this, so "level 250 + Heavy = Domain" is one tested decision, not scattered.
function UltRules.plan(weight: Weight, level: unknown): Plan
	local l = clampLevel(level)
	local tier: Tier = UltRules.environmentTier(l, weight)
	return {
		level = l,
		tier = tier,
		strength = UltRules.environmentStrength(weight, tier),
		radius = UltRules.radius(weight, l),
		duration = UltRules.durationSeconds(weight, l),
		shake = UltRules.shakeIntensity(weight, l),
		shakeSeconds = UltRules.shakeSeconds(weight),
	}
end

return UltRules
