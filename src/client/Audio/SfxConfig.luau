--!strict
--[[
	Client SFX configuration table for combat, Inferno Brawler / Fire VFX, Steam, and UI cues.
	Pure module: no Roblox APIs, safe to require under Lune.

	ASSET HYGIENE: Never invent fake Roblox AssetIds. Every SoundId starts empty ("") in
	Config/AssetManifest and is marked [MISSING] until an original sound is uploaded by the
	experience owner. SfxEngine and SfxController treat empty/nil SoundIds as clean no-ops.
]]

local AssetManifest = require("../Config/AssetManifest")

export type SoundCategory = "Combat" | "Ability" | "Reaction" | "UI"

export type SfxEntry = {
	soundId: string, -- "" until uploaded; never invent IDs
	category: SoundCategory,
	volume: number, -- base volume (0 to 1)
	volumeJitter: number, -- +/- random offset applied to volume
	pitch: number, -- base PlaybackSpeed
	pitchJitter: number, -- +/- random offset applied to PlaybackSpeed
	priority: number, -- higher priority ducks lower-priority active sounds
	duckFactor: number?, -- multiplier applied to lower-priority sounds while active (0..1)
	duckSeconds: number?, -- how long ducking lasts when this sound plays
	maxDistance: number?, -- 3D RollOffMaxDistance in studs (ignored for 2D UI sounds)
}

local SfxConfig = {}

SfxConfig.MAX_ACTIVE_VOICES = 16
SfxConfig.DEFAULT_DUCK_FACTOR = 0.55
SfxConfig.DEFAULT_DUCK_SECONDS = 0.18
SfxConfig.DEDUPE_WINDOW_SECONDS = 0.04 -- prevents Anim + VFX double-firing the same cue on one frame

local SOUNDS: { [string]: SfxEntry } = {
	MeleeWhoosh1 = {
		soundId = AssetManifest.SOUNDS.MeleeWhoosh1, -- [MISSING] ""
		category = "Combat",
		volume = 0.45,
		volumeJitter = 0.06,
		pitch = 1.00,
		pitchJitter = 0.08,
		priority = 10,
		maxDistance = 55,
	},
	MeleeWhoosh2 = {
		soundId = AssetManifest.SOUNDS.MeleeWhoosh2, -- [MISSING] ""
		category = "Combat",
		volume = 0.48,
		volumeJitter = 0.06,
		pitch = 1.06,
		pitchJitter = 0.08,
		priority = 10,
		maxDistance = 55,
	},
	MeleeWhoosh3 = {
		soundId = AssetManifest.SOUNDS.MeleeWhoosh3, -- [MISSING] ""
		category = "Combat",
		volume = 0.52,
		volumeJitter = 0.06,
		pitch = 0.96,
		pitchJitter = 0.07,
		priority = 12,
		maxDistance = 60,
	},
	MeleeWhoosh4 = {
		soundId = AssetManifest.SOUNDS.MeleeWhoosh4, -- [MISSING] ""
		category = "Combat",
		volume = 0.65,
		volumeJitter = 0.05,
		pitch = 0.88,
		pitchJitter = 0.05,
		priority = 16,
		duckFactor = 0.75,
		duckSeconds = 0.15,
		maxDistance = 75,
	},
	HitConfirm = {
		soundId = AssetManifest.SOUNDS.HitConfirm, -- [MISSING] ""
		category = "Combat",
		volume = 0.70,
		volumeJitter = 0.05,
		pitch = 1.00,
		pitchJitter = 0.09,
		priority = 22,
		duckFactor = 0.65,
		duckSeconds = 0.14,
		maxDistance = 65,
	},
	HitConfirmHeavy = {
		soundId = AssetManifest.SOUNDS.HitConfirmHeavy, -- [MISSING] ""
		category = "Combat",
		volume = 0.82,
		volumeJitter = 0.04,
		pitch = 0.92,
		pitchJitter = 0.06,
		priority = 26,
		duckFactor = 0.55,
		duckSeconds = 0.20,
		maxDistance = 80,
	},
	BlockClang = {
		soundId = AssetManifest.SOUNDS.BlockClang, -- [MISSING] ""
		category = "Combat",
		volume = 0.68,
		volumeJitter = 0.04,
		pitch = 1.04,
		pitchJitter = 0.07,
		priority = 20,
		duckFactor = 0.70,
		duckSeconds = 0.12,
		maxDistance = 65,
	},
	DashBurst = {
		soundId = AssetManifest.SOUNDS.DashBurst, -- [MISSING] ""
		category = "Combat",
		volume = 0.50,
		volumeJitter = 0.05,
		pitch = 1.00,
		pitchJitter = 0.08,
		priority = 14,
		maxDistance = 55,
	},
	StaggerLight = {
		soundId = AssetManifest.SOUNDS.StaggerLight, -- [MISSING] ""
		category = "Combat",
		volume = 0.58,
		volumeJitter = 0.05,
		pitch = 1.05,
		pitchJitter = 0.08,
		priority = 18,
		maxDistance = 60,
	},
	StaggerHeavy = {
		soundId = AssetManifest.SOUNDS.StaggerHeavy, -- [MISSING] ""
		category = "Combat",
		volume = 0.76,
		volumeJitter = 0.04,
		pitch = 0.90,
		pitchJitter = 0.06,
		priority = 25,
		duckFactor = 0.60,
		duckSeconds = 0.18,
		maxDistance = 75,
	},
	FireCast = {
		soundId = AssetManifest.SOUNDS.FireCast, -- [MISSING] ""
		category = "Ability",
		volume = 0.72,
		volumeJitter = 0.05,
		pitch = 1.00,
		pitchJitter = 0.07,
		priority = 28,
		duckFactor = 0.60,
		duckSeconds = 0.22,
		maxDistance = 90,
	},
	FireImpact = {
		soundId = AssetManifest.SOUNDS.FireImpact, -- [MISSING] ""
		category = "Ability",
		volume = 0.80,
		volumeJitter = 0.04,
		pitch = 0.96,
		pitchJitter = 0.06,
		priority = 32,
		duckFactor = 0.50,
		duckSeconds = 0.25,
		maxDistance = 100,
	},
	SteamHiss = {
		soundId = AssetManifest.SOUNDS.SteamHiss, -- [MISSING] ""
		category = "Reaction",
		volume = 0.65,
		volumeJitter = 0.05,
		pitch = 1.00,
		pitchJitter = 0.06,
		priority = 30,
		duckFactor = 0.55,
		duckSeconds = 0.28,
		maxDistance = 95,
	},
	LowHealthCue = {
		soundId = AssetManifest.SOUNDS.LowHealthCue, -- [MISSING] ""
		category = "UI",
		volume = 0.45,
		volumeJitter = 0.0,
		pitch = 1.00,
		pitchJitter = 0.0,
		priority = 40,
		duckFactor = 0.50,
		duckSeconds = 0.30,
	},
	UiClick = {
		soundId = AssetManifest.SOUNDS.UiClick, -- [MISSING] ""
		category = "UI",
		volume = 0.35,
		volumeJitter = 0.02,
		pitch = 1.00,
		pitchJitter = 0.04,
		priority = 5,
	},
}

for key, entry in SOUNDS do
	assert(AssetManifest.isValidAssetId(entry.soundId), "Invalid SoundId in SfxConfig: " .. key)
	table.freeze(entry)
end
table.freeze(SOUNDS)

SfxConfig.SOUNDS = SOUNDS

return table.freeze(SfxConfig)
