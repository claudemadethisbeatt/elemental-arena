--!strict
--[[
	Combat & Inferno Brawler VFX configuration, budgets, and readable contrast palette.
	Pure module: no Roblox APIs, safe to require under Lune.

	ASSET HYGIENE: Never invent fake Roblox AssetIds. Every textureId and meshId starts empty ("")
	in Config/AssetManifest and is marked [MISSING] until original assets are uploaded. InfernoVfx
	uses clean native Studio primitives as readable fallbacks whenever IDs are empty.
]]

local AssetManifest = require("../Config/AssetManifest")

export type VfxSilhouetteSpec = {
	lifetimeSeconds: number,
	maxParts: number,
	emitterRate: number,
	usesLight: boolean,
	lightRange: number,
	lightBrightness: number,
	sfxCast: string,
	sfxImpact: string?,
}

local VfxConfig = {}

-- Hard runtime budgets to prevent frame-time spikes on mid/low hardware.
VfxConfig.MAX_ACTIVE_EFFECTS = 12
VfxConfig.MAX_ACTIVE_LIGHTS = 4
VfxConfig.MAX_PARTS_PER_EFFECT = 8

-- Cohesive combat + Inferno Brawler palette (warm martial fire + crisp neutral/reaction accents).
VfxConfig.PALETTE = table.freeze({
	coreOrange = "#FF6A1A",
	emberGold = "#FFB627",
	crimson = "#D7263D",
	charSmoke = "#3A1612",
	whiteHot = "#FFF4D6",
	pureWhite = "#F8FAFC",
	impactAmber = "#FACC15",
	guardCyan = "#38BDF8",
	slipstreamSlate = "#CBD5E1",
	steamMist = "#E2E8F0",
})

-- Optional custom texture/mesh asset slots (all [MISSING] ""; native primitives render cleanly).
VfxConfig.ASSETS = AssetManifest.VFX

local SILHOUETTES: { [string]: VfxSilhouetteSpec } = {
	-- Melee combo escalation (stages 1-4)
	MeleeHit1 = table.freeze({
		lifetimeSeconds = 0.22,
		maxParts = 3,
		emitterRate = 10,
		usesLight = false,
		lightRange = 0,
		lightBrightness = 0,
		sfxCast = "MeleeWhoosh1",
		sfxImpact = "HitConfirm",
	}),
	MeleeHit2 = table.freeze({
		lifetimeSeconds = 0.24,
		maxParts = 4,
		emitterRate = 12,
		usesLight = false,
		lightRange = 0,
		lightBrightness = 0,
		sfxCast = "MeleeWhoosh2",
		sfxImpact = "HitConfirm",
	}),
	MeleeHit3 = table.freeze({
		lifetimeSeconds = 0.28,
		maxParts = 5,
		emitterRate = 14,
		usesLight = false,
		lightRange = 0,
		lightBrightness = 0,
		sfxCast = "MeleeWhoosh3",
		sfxImpact = "HitConfirm",
	}),
	MeleeHit4 = table.freeze({
		lifetimeSeconds = 0.38,
		maxParts = 6,
		emitterRate = 18,
		usesLight = true,
		lightRange = 11,
		lightBrightness = 1.9,
		sfxCast = "MeleeWhoosh4",
		sfxImpact = "HitConfirmHeavy",
	}),

	-- Guard / block impact: upright hollow hex shield flash + tangential spark burst
	BlockClang = table.freeze({
		lifetimeSeconds = 0.28,
		maxParts = 7,
		emitterRate = 14,
		usesLight = true,
		lightRange = 9,
		lightBrightness = 1.5,
		sfxCast = "BlockClang",
		sfxImpact = nil,
	}),

	-- Directional dash: wind-shear chevron + twin slipstream ribbons + afterimage block
	DashBurst = table.freeze({
		lifetimeSeconds = 0.30,
		maxParts = 6,
		emitterRate = 10,
		usesLight = false,
		lightRange = 0,
		lightBrightness = 0,
		sfxCast = "DashBurst",
		sfxImpact = nil,
	}),

	-- Elemental reaction (Steam): expanding ground perimeter vapor ring + rising high-transparency mist
	SteamBurst = table.freeze({
		lifetimeSeconds = 0.95,
		maxParts = 8,
		emitterRate = 14,
		usesLight = false,
		lightRange = 0,
		lightBrightness = 0,
		sfxCast = "SteamHiss",
		sfxImpact = nil,
	}),

	-- Hit reactions: light flinch needles vs heavy stagger spikes
	HitReactLight = table.freeze({
		lifetimeSeconds = 0.22,
		maxParts = 4,
		emitterRate = 8,
		usesLight = false,
		lightRange = 0,
		lightBrightness = 0,
		sfxCast = "StaggerLight",
		sfxImpact = nil,
	}),
	HitReactHeavy = table.freeze({
		lifetimeSeconds = 0.38,
		maxParts = 6,
		emitterRate = 16,
		usesLight = true,
		lightRange = 10,
		lightBrightness = 1.8,
		sfxCast = "StaggerHeavy",
		sfxImpact = nil,
	}),

	-- Fire 1: tight focused directional projectile/lance (40 st @ 80 st/s = 0.50 s flight)
	EmberBurst = table.freeze({
		lifetimeSeconds = 0.55,
		maxParts = 4,
		emitterRate = 18,
		usesLight = true,
		lightRange = 12,
		lightBrightness = 2.0,
		sfxCast = "FireCast",
		sfxImpact = "FireImpact",
	}),
	-- Fire 2: sweeping horizontal arc/ring trail with clear readable boundary
	BrawlerRush = table.freeze({
		lifetimeSeconds = 0.42,
		maxParts = 7,
		emitterRate = 12,
		usesLight = true,
		lightRange = 14,
		lightBrightness = 1.6,
		sfxCast = "FireCast",
		sfxImpact = nil,
	}),
	-- Fire 3: grounded buildup ring -> vertical eruption column + short-linger embers
	FlameUpper = table.freeze({
		lifetimeSeconds = 0.85,
		maxParts = 8,
		emitterRate = 16,
		usesLight = true,
		lightRange = 16,
		lightBrightness = 2.4,
		sfxCast = "FireCast",
		sfxImpact = "FireImpact",
	}),
	-- Awakening [G]: dramatic multi-ring expanding shockwave + vertical aura pillar
	AwakeningBurst = table.freeze({
		lifetimeSeconds = 1.25,
		maxParts = 8,
		emitterRate = 20,
		usesLight = true,
		lightRange = 15,
		lightBrightness = 1.65,
		sfxCast = "AwakeningActivate",
		sfxImpact = nil,
	}),
	-- Heavy hit-confirm layer: bright core flash, sharp ring, ground dust, debris (8 parts <= 8)
	ImpactKick = table.freeze({
		lifetimeSeconds = 0.4,
		maxParts = 8,
		emitterRate = 0,
		usesLight = false,
		lightRange = 0,
		lightBrightness = 0,
		sfxCast = "ImpactBass",
		sfxImpact = nil,
	}),
	-- Ambient charging wisps while AwakeningMeter builds (silent, ultra-low part cost)
	ChargeWisp = table.freeze({
		lifetimeSeconds = 0.45,
		maxParts = 2,
		emitterRate = 6,
		usesLight = false,
		lightRange = 0,
		lightBrightness = 0,
		sfxCast = "FireCast",
		sfxImpact = nil,
	}),
}

VfxConfig.SILHOUETTES = table.freeze(SILHOUETTES)

return table.freeze(VfxConfig)
