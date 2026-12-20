--!strict
--[[
	Inferno Brawler VFX configuration, budgets, and palette.
	Pure module: no Roblox APIs, safe to require under Lune.

	ASSET HYGIENE: Never invent fake Roblox AssetIds. Every textureId and meshId starts empty ("")
	and is marked [MISSING] until original assets are uploaded. InfernoVfx uses clean native
	Studio primitives as readable fallbacks whenever IDs are empty.
]]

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

-- Cohesive Inferno Brawler warm palette (designed to pop against Confluence cool-neutral #586375/#2D3340).
VfxConfig.PALETTE = table.freeze({
	coreOrange = "#FF6A1A",
	emberGold = "#FFB627",
	crimson = "#D7263D",
	charSmoke = "#3A1612",
	whiteHot = "#FFF4D6",
})

-- Optional custom texture/mesh asset slots (all [MISSING]; native primitives render cleanly without them).
VfxConfig.ASSETS = table.freeze({
	sparkTextureId = "", -- [MISSING] upload original soft ember spark texture
	flameRibbonTextureId = "", -- [MISSING] upload original flame ribbon/flipbook
	smokeTextureId = "", -- [MISSING] upload original high-transparency heat smoke puff
	arcMeshId = "", -- [MISSING] upload original curved slash arc mesh
	ringMeshId = "", -- [MISSING] upload original shockwave ring mesh
})

VfxConfig.SILHOUETTES = table.freeze({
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
})

return table.freeze(VfxConfig)
