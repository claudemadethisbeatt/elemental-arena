--!strict
--[[
	Client SFX configuration table for combat, Inferno Brawler / Fire VFX, Steam, and UI cues.
	Pure module: no Roblox APIs, safe to require under Lune.

	ASSET HYGIENE: Never invent fake Roblox AssetIds. Every SoundId starts empty ("") in
	Config/AssetManifest and is marked [MISSING] until an original sound is uploaded by the
	experience owner. SfxEngine and SfxController treat empty/nil SoundIds as clean no-ops.

	PLUG-AND-PLAY DROP-IN FORMAT (paste real IDs here — ZERO controller/gameplay edits needed):
	    JumpBurst = {
	        soundId = "rbxassetid://1234567890", -- replace "" with uploaded ID
	        category = "Movement",
	        voiceGroup = "Movement",
	        volume = 0.42,
	        volumeJitter = 0.05,
	        pitch = 1.00,
	        pitchJitter = 0.07,
	        priority = 12,
	        dedupeWindow = 0.04,
	        maxDistance = 45,
	    },
]]

local AssetManifest = require("../Config/AssetManifest")

export type SoundCategory = "Combat" | "Movement" | "Ability" | "Reaction" | "UI"

export type SfxEntry = {
	soundId: string, -- "" until uploaded; never invent IDs
	category: SoundCategory,
	voiceGroup: SoundCategory, -- logical voice group for budgeting/mix review
	volume: number, -- base volume (0 to 1)
	volumeJitter: number, -- +/- random offset applied to volume
	pitch: number, -- base PlaybackSpeed
	pitchJitter: number, -- +/- random offset applied to PlaybackSpeed
	priority: number, -- higher priority ducks lower-priority active sounds
	dedupeWindow: number?, -- per-cue override for DEDUPE_WINDOW_SECONDS (default 0.04s)
	duckFactor: number?, -- multiplier applied to lower-priority sounds while active (0..1)
	duckSeconds: number?, -- how long ducking lasts when this sound plays
	maxDistance: number?, -- 3D RollOffMaxDistance in studs (ignored for 2D UI sounds)
}

local SfxConfig = {}

SfxConfig.MAX_ACTIVE_VOICES = 16
SfxConfig.DEFAULT_DUCK_FACTOR = 0.55
SfxConfig.DEFAULT_DUCK_SECONDS = 0.18
SfxConfig.DEDUPE_WINDOW_SECONDS = 0.04 -- prevents Anim + VFX double-firing the same cue on one frame

--[[
	OPTIONAL PLAYTEST OVERRIDES (default empty so Dev2Feel.spec stays 100% green).
	Paste real public Creator Store rbxassetid:// IDs here for temporary Studio playtesting —
	no code changes needed anywhere else. Leave empty ("") for clean no-ops in production.

	Example:
	    MeleeWhoosh1 = "rbxassetid://1234567890",
	    HitConfirm   = "rbxassetid://1234567891",
]]
local TEMP_OVERRIDES: { [string]: string } = {
	-- MeleeWhoosh1 = "",
	-- MeleeWhoosh2 = "",
	-- MeleeWhoosh3 = "",
	-- MeleeWhoosh4 = "",
	-- HitConfirm = "",
	-- HitConfirmHeavy = "",
	-- BlockClang = "",
	-- DashBurst = "",
	-- JumpBurst = "",
}
SfxConfig.TEMP_OVERRIDES = table.freeze(TEMP_OVERRIDES)

local SOUNDS: { [string]: SfxEntry } = {
	MeleeWhoosh1 = {
		soundId = AssetManifest.SOUNDS.MeleeWhoosh1, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.45,
		volumeJitter = 0.06,
		pitch = 1.00,
		pitchJitter = 0.08,
		priority = 10,
		dedupeWindow = 0.03,
		maxDistance = 55,
	},
	MeleeWhoosh2 = {
		soundId = AssetManifest.SOUNDS.MeleeWhoosh2, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.48,
		volumeJitter = 0.06,
		pitch = 1.06,
		pitchJitter = 0.08,
		priority = 10,
		dedupeWindow = 0.03,
		maxDistance = 55,
	},
	MeleeWhoosh3 = {
		soundId = AssetManifest.SOUNDS.MeleeWhoosh3, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.52,
		volumeJitter = 0.06,
		pitch = 0.96,
		pitchJitter = 0.07,
		priority = 12,
		dedupeWindow = 0.03,
		maxDistance = 60,
	},
	MeleeWhoosh4 = {
		soundId = AssetManifest.SOUNDS.MeleeWhoosh4, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.65,
		volumeJitter = 0.05,
		pitch = 0.88,
		pitchJitter = 0.05,
		priority = 16,
		dedupeWindow = 0.03,
		duckFactor = 0.75,
		duckSeconds = 0.15,
		maxDistance = 75,
	},
	HitConfirm = {
		soundId = AssetManifest.SOUNDS.HitConfirm, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.70,
		volumeJitter = 0.05,
		pitch = 1.00,
		pitchJitter = 0.09,
		priority = 22,
		dedupeWindow = 0.03,
		duckFactor = 0.65,
		duckSeconds = 0.14,
		maxDistance = 65,
	},
	HitConfirmHeavy = {
		soundId = AssetManifest.SOUNDS.HitConfirmHeavy, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.82,
		volumeJitter = 0.04,
		pitch = 0.92,
		pitchJitter = 0.06,
		priority = 26,
		dedupeWindow = 0.03,
		duckFactor = 0.55,
		duckSeconds = 0.20,
		maxDistance = 80,
	},
	BlockClang = {
		soundId = AssetManifest.SOUNDS.BlockClang, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.68,
		volumeJitter = 0.04,
		pitch = 1.04,
		pitchJitter = 0.07,
		priority = 20,
		duckFactor = 0.70,
		duckSeconds = 0.12,
		maxDistance = 65,
	},
	BlockParry = {
		soundId = AssetManifest.SOUNDS.BlockParry, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.78,
		volumeJitter = 0.03,
		pitch = 1.08,
		pitchJitter = 0.05,
		priority = 28,
		duckFactor = 0.55,
		duckSeconds = 0.16,
		maxDistance = 75,
	},
	DashBurst = {
		soundId = AssetManifest.SOUNDS.DashBurst, -- [MISSING] ""
		category = "Movement",
		voiceGroup = "Movement",
		volume = 0.50,
		volumeJitter = 0.05,
		pitch = 1.00,
		pitchJitter = 0.08,
		priority = 14,
		maxDistance = 55,
	},
	JumpBurst = {
		soundId = AssetManifest.SOUNDS.JumpBurst, -- [MISSING] ""
		category = "Movement",
		voiceGroup = "Movement",
		volume = 0.42,
		volumeJitter = 0.05,
		pitch = 1.00,
		pitchJitter = 0.07,
		priority = 12,
		maxDistance = 45,
	},
	StaggerLight = {
		soundId = AssetManifest.SOUNDS.StaggerLight, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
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
		voiceGroup = "Combat",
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
		voiceGroup = "Ability",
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
		voiceGroup = "Ability",
		volume = 0.80,
		volumeJitter = 0.04,
		pitch = 0.96,
		pitchJitter = 0.06,
		priority = 32,
		duckFactor = 0.50,
		duckSeconds = 0.25,
		maxDistance = 100,
	},
	EvolvedFireCast = {
		soundId = AssetManifest.SOUNDS.EvolvedFireCast, -- [MISSING] ""
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.78,
		volumeJitter = 0.04,
		pitch = 1.04,
		pitchJitter = 0.05,
		priority = 31,
		duckFactor = 0.55,
		duckSeconds = 0.24,
		maxDistance = 100,
	},
	EvolvedFireImpact = {
		soundId = AssetManifest.SOUNDS.EvolvedFireImpact, -- [MISSING] ""
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.86,
		volumeJitter = 0.03,
		pitch = 0.94,
		pitchJitter = 0.05,
		priority = 35,
		duckFactor = 0.48,
		duckSeconds = 0.28,
		maxDistance = 110,
	},
	EvolvedRushCast = {
		soundId = AssetManifest.SOUNDS.EvolvedRushCast, -- [MISSING] ""
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.82,
		volumeJitter = 0.04,
		pitch = 0.92,
		pitchJitter = 0.05,
		priority = 33,
		duckFactor = 0.52,
		duckSeconds = 0.26,
		maxDistance = 105,
	},
	EvolvedRoarCast = {
		soundId = AssetManifest.SOUNDS.EvolvedRoarCast, -- [MISSING] ""
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.84,
		volumeJitter = 0.03,
		pitch = 0.90,
		pitchJitter = 0.04,
		priority = 34,
		duckFactor = 0.50,
		duckSeconds = 0.30,
		maxDistance = 115,
	},
	EvolvedRoarImpact = {
		soundId = AssetManifest.SOUNDS.EvolvedRoarImpact, -- [MISSING] ""
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.90,
		volumeJitter = 0.03,
		pitch = 0.88,
		pitchJitter = 0.04,
		priority = 37,
		duckFactor = 0.45,
		duckSeconds = 0.32,
		maxDistance = 120,
	},
	AwakeningActivate = {
		soundId = AssetManifest.SOUNDS.AwakeningActivate, -- [MISSING] ""
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.88,
		volumeJitter = 0.02,
		pitch = 1.00,
		pitchJitter = 0.03,
		priority = 38,
		duckFactor = 0.45,
		duckSeconds = 0.35,
		maxDistance = 110,
	},
	ImpactBass = {
		soundId = AssetManifest.SOUNDS.ImpactBass, -- [MISSING] ""
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.8,
		volumeJitter = 0.04,
		pitch = 0.82,
		pitchJitter = 0.05,
		priority = 30,
		duckFactor = 0.7,
		duckSeconds = 0.2,
		maxDistance = 90,
	},
	UltRumble = {
		soundId = AssetManifest.SOUNDS.UltRumble, -- [MISSING] ""
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.95,
		volumeJitter = 0.02,
		pitch = 0.75,
		pitchJitter = 0.03,
		priority = 42,
		duckFactor = 0.5,
		duckSeconds = 1.0,
		maxDistance = 420,
	},
	AwakeningExpire = {
		soundId = AssetManifest.SOUNDS.AwakeningExpire, -- [MISSING] ""
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.55,
		volumeJitter = 0.03,
		pitch = 0.96,
		pitchJitter = 0.04,
		priority = 22,
		maxDistance = 75,
	},
	SteamHiss = {
		soundId = AssetManifest.SOUNDS.SteamHiss, -- [MISSING] ""
		category = "Reaction",
		voiceGroup = "Reaction",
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
		voiceGroup = "UI",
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
		voiceGroup = "UI",
		volume = 0.35,
		volumeJitter = 0.02,
		pitch = 1.00,
		pitchJitter = 0.04,
		priority = 5,
	},
	UiToggle = {
		soundId = AssetManifest.SOUNDS.UiToggle, -- [MISSING] ""
		category = "UI",
		voiceGroup = "UI",
		volume = 0.38,
		volumeJitter = 0.02,
		pitch = 1.02,
		pitchJitter = 0.03,
		priority = 6,
	},
}

for key, entry in SOUNDS do
	assert(AssetManifest.isValidAssetId(entry.soundId), "Invalid SoundId in SfxConfig: " .. key)
	table.freeze(entry)
end
table.freeze(SOUNDS)

SfxConfig.SOUNDS = SOUNDS

return table.freeze(SfxConfig)
