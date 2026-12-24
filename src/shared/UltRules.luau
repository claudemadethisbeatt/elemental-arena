--!strict
--[[
	Pure ult presentation rules: how big an ult LOOKS by the caster's level. Readiness, damage and timing are the
	server's (Config/Awakening, Server/Combat) and never read the level.

	Environment tiers (by caster level)
	  Local   1-99    local aura, ground ring, brief micro-tint near the caster
	  Sky     100-249 the horizon takes the class's colour, without touching the map
	  Domain  250+    the class's whole sky and its weather, for everyone inside the radius
]]

local AwakeningConfig = require("./Config/Awakening")
local PlayerLevel = require("./PlayerLevel")

export type Tier = "Local" | "Sky" | "Domain"

local MAX_LEVEL = PlayerLevel.MAX
local SKY_LEVEL = 100
local DOMAIN_LEVEL = 250

local UltRules = {}

UltRules.MAX_LEVEL = MAX_LEVEL
UltRules.SKY_LEVEL = SKY_LEVEL
UltRules.DOMAIN_LEVEL = DOMAIN_LEVEL

-- How long the Inferno Awakening transformation lasts, counted from the cast: the HUD timer, every
-- client's awakened form and the Level 250+ Domain sky all end with it.
UltRules.AWAKENED_SECONDS = AwakeningConfig.durationSeconds
-- The choreography (seconds from the cast): the cutscene ends one second BEFORE the beam stops, so the
-- player has their camera back while the last second of the beam still roars into the sky.
UltRules.CUTSCENE_SECONDS = 9.0
UltRules.BEAM_STOP_SECONDS = UltRules.CUTSCENE_SECONDS + 1.0
-- Until the beam is released: the crouched one-fist slam while the energy condenses.
UltRules.CHARGE_SECONDS = 3.4
UltRules.BEAM_FADE_SECONDS = 0.5 -- the beam shuts off over this long, finishing at BEAM_STOP_SECONDS
-- How long the released beam stands at full strength: charge + hold + fade = BEAM_STOP_SECONDS exactly.
UltRules.BEAM_HOLD_SECONDS = UltRules.BEAM_STOP_SECONDS
	- UltRules.CHARGE_SECONDS
	- UltRules.BEAM_FADE_SECONDS
UltRules.SHAKE_SECONDS = 2.6

local clampLevel = PlayerLevel.clamp

-- How far up the spectacle a level is: 1 at the Domain level, a little past it at the cap.
function UltRules.levelFraction(level: number): number
	local toDomain = (math.min(level, DOMAIN_LEVEL) - 1) / (DOMAIN_LEVEL - 1)
	return toDomain + 0.12 * math.max(0, level - DOMAIN_LEVEL) / (MAX_LEVEL - DOMAIN_LEVEL)
end
local levelFraction = UltRules.levelFraction

UltRules.clampLevel = clampLevel

function UltRules.environmentTier(level: unknown): Tier
	local l = clampLevel(level)
	if l >= DOMAIN_LEVEL then
		return "Domain"
	elseif l >= SKY_LEVEL then
		return "Sky"
	end
	return "Local"
end

-- Camera shake strength (0..1.5); distance falls off smoothly.
function UltRules.shakeIntensity(level: unknown, distanceStuds: number?): number
	local l = clampLevel(level)
	local strength = 1 + 0.35 * levelFraction(l)
	if UltRules.environmentTier(l) == "Domain" then
		strength *= 1.1
	end
	if distanceStuds ~= nil and distanceStuds == distanceStuds then
		local d = math.max(0, distanceStuds) / 140
		strength /= 1 + d * d
	end
	return strength
end

-- Studs around the caster whose Lighting/atmosphere (or aura) the ult affects.
function UltRules.radius(level: unknown): number
	local l = clampLevel(level)
	local tier = UltRules.environmentTier(l)
	return if tier == "Domain" then 300 elseif tier == "Sky" then 220 else 36 + 0.36 * l
end

function UltRules.durationSeconds(level: unknown): number
	local tier = UltRules.environmentTier(level)
	return if tier == "Domain" then UltRules.AWAKENED_SECONDS elseif tier == "Sky" then 8 else 2.5
end

export type Plan = { level: number, tier: Tier, radius: number, duration: number }

-- Everything a cast's environment needs, from the caster's level alone.
function UltRules.plan(level: unknown): Plan
	local l = clampLevel(level)
	return {
		level = l,
		tier = UltRules.environmentTier(l),
		radius = UltRules.radius(l),
		duration = UltRules.durationSeconds(l),
	}
end

return UltRules
