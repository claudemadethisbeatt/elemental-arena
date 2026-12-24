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
local AwakeningScore = require("./AwakeningScore")
local ZoneScore = require("./ZoneScore")

export type SoundCategory =
	"Combat"
	| "Movement"
	| "Ability"
	| "Reaction"
	| "World"
	| "UI"
	| "Ambience"
	| "Music"

-- The volume slider a category answers to (Audio/Mixer).
export type Bus = "SFX" | "UI" | "WorldAmbient" | "Music"
-- Who a sound comes from: this player's own fighter, another's near by, or one far off.
export type Whose = "mine" | "theirs" | "distant"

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

SfxConfig.MAX_ACTIVE_VOICES = 24
-- Hard caps under that one (Audio/SfxEngine). One cue sounds at most this often at once: past it, its oldest voice makes
-- way for the next. And one category at most so often: past it, its least important, oldest voice does.
local CUE_MOST: { [string]: number } = {
	-- every fighter has one of either (Audio/Footsteps): four pairs of feet are all one can tell apart
	Footstep = 4,
	SprintStep = 4,
	-- there is one of these in the world, or for this player alone
	DiveWind = 1,
	RingOutWind = 1,
	CrowdRoar = 1,
	HubGong = 1,
	DistantThunder = 1,
	WorldSeal = 1,
}
local CUE_MOST_OF: { [SoundCategory]: number } = { UI = 1, Music = 1, Ambience = 1 }
local CUE_MOST_ELSE = 3
local SCORE_MOST = 2 -- each is several recordings at once
SfxConfig.CATEGORY_MOST = table.freeze({
	Combat = 8,
	Movement = 7,
	Ability = 6,
	Reaction = 3,
	World = 6,
	UI = 3,
	Ambience = 1,
	Music = 2,
}) :: { [SoundCategory]: number }
SfxConfig.LOOPS_MOST = 16 -- held sounds (SfxController.loopOn) at once
SfxConfig.LONGEST_MS = 8000 -- no one-shot lasts longer, whatever its recording holds
-- Interface sounds are never pitched above this, whatever a cue or a pool says: high ones pierce a fight.
SfxConfig.UI_MAX_PITCH = 1.15
local BUS_OF: { [SoundCategory]: Bus } = {
	Combat = "SFX",
	Movement = "SFX",
	Ability = "SFX",
	Reaction = "SFX",
	World = "SFX",
	UI = "UI",
	Ambience = "WorldAmbient",
	Music = "Music",
}
SfxConfig.BUS_OF = table.freeze(BUS_OF)

-- How many voices of one cue may sound at once.
function SfxConfig.mostOf(key: string): number
	if SfxConfig.SCORES[key] and SfxConfig.SOUNDS[key].category ~= "Ambience" then
		return SCORE_MOST
	end
	return CUE_MOST[key] or CUE_MOST_OF[SfxConfig.SOUNDS[key].category] or CUE_MOST_ELSE
end

local STEPS: { [string]: boolean } = { Footstep = true, SprintStep = true }
-- Cues of the Combat category that a body makes by itself: a blow swung is its own, a blow landed is an impact.
local SWUNG = table.freeze({ "Whoosh", "Swing", "Heavy" })

-- The mixer group a cue belongs in, by what it is and whose. Without an owner it is this player's own screen's.
function SfxConfig.groupOf(key: string, whose: Whose?): string
	local entry = SfxConfig.SOUNDS[key]
	local category = if entry then entry.category else "Combat"
	if STEPS[key] then
		return "Footsteps"
	elseif category == "World" then
		return "World"
	elseif category == "UI" or category == "Ambience" or category == "Music" then
		return BUS_OF[category]
	end
	local body = category == "Movement" or category == "Ability"
	if category == "Combat" and key ~= "HitConfirmHeavy" then
		for _, word in SWUNG do
			body = body or string.find(key, word, 1, true) ~= nil
		end
	end
	if not body then
		return "CombatImpacts"
	end
	return if whose == "theirs"
		then "CharacterRemote"
		elseif whose == "distant" then "CharacterDistant"
		else "CharacterLocal"
end

-- The point of a body (Feedback/Rig) a cue comes from when whoever plays it does not say.
SfxConfig.LIMBS = table.freeze({
	MeleeWhoosh1 = "LeftHand",
	MeleeWhoosh2 = "RightHand",
	MeleeWhoosh3 = "LeftHand",
	MeleeWhoosh4 = "RightHand",
	DashBurst = "Root",
	JumpBurst = "RightFoot",
	SlideScrape = "RightFoot",
	LandingStrike = "RightFoot",
	LandingRumble = "Root",
	FireCast = "RightHand",
	RushCast = "Chest",
	RoarCast = "Chest",
	FireBreath = "Chest",
	GuardRaise = "LeftForearm",
	BlockClang = "LeftForearm",
	BlockParry = "RightForearm",
	GuardBreak = "Chest",
	AwakeningActivate = "Chest",
	AwakeningExpire = "Chest",
	ClassLanding = "RightFoot",
	SkyDropImpact = "RightFoot",
	WorldAirJump = "RightFoot",
	PerfectDodge = "Chest",
}) :: { [string]: string }
SfxConfig.DEFAULT_DUCK_FACTOR = 0.55
SfxConfig.DEFAULT_DUCK_SECONDS = 0.18
SfxConfig.DEDUPE_WINDOW_SECONDS = 0.04 -- prevents Anim + VFX double-firing the same cue on one frame
-- A Sound that has not loaded this long after it started (a private, moderated or non-audio id) is dropped, so a
-- bad id can never sit in one of the MAX_ACTIVE_VOICES slots and push real sounds out.
SfxConfig.LOAD_TIMEOUT_SECONDS = 6
SfxConfig.TRIM_FADE_MS = 90 -- how long a recording that is cut short takes to fade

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

-- A cue whose slot is AssetManifest.SOUNDS[key]. `duck` and `duckSeconds` lower quieter sounds while it hits.
local function cue(
	key: string,
	category: SoundCategory,
	volume: number,
	pitch: number,
	pitchJitter: number,
	priority: number,
	maxDistance: number?,
	duck: number?,
	duckSeconds: number?,
	dedupeWindow: number?
): SfxEntry
	return {
		soundId = AssetManifest.SOUNDS[key],
		category = category,
		voiceGroup = category,
		volume = volume,
		volumeJitter = volume * 0.08,
		pitch = pitch,
		pitchJitter = pitchJitter,
		priority = priority,
		maxDistance = maxDistance,
		duckFactor = duck,
		duckSeconds = duckSeconds,
		dedupeWindow = dedupeWindow,
	}
end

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
	UiHover = {
		soundId = AssetManifest.SOUNDS.UiHover, -- [MISSING] "" (the UiHover pool below binds it)
		category = "UI",
		voiceGroup = "UI",
		volume = 0.22,
		volumeJitter = 0.02,
		pitch = 1.04,
		pitchJitter = 0.04,
		priority = 3,
	},
	SkyDropImpact = {
		soundId = AssetManifest.SOUNDS.SkyDropImpact, -- [MISSING] "" (the SkyDropImpact pool below binds it)
		category = "Combat",
		voiceGroup = "Combat",
		volume = 0.9,
		volumeJitter = 0.04,
		pitch = 1.0,
		pitchJitter = 0.05,
		priority = 30,
		-- a landing is felt, not a mute button: the rest of the fight stays at 70% for a quarter second
		duckFactor = 0.7,
		duckSeconds = 0.25,
		maxDistance = 160,
	},
	DiveWind = {
		soundId = AssetManifest.SOUNDS.DiveWind, -- [MISSING] "" (the DiveWind pool below binds it)
		category = "Movement",
		voiceGroup = "Movement",
		volume = 0.55,
		volumeJitter = 0.04,
		pitch = 1.0,
		pitchJitter = 0.04,
		priority = 9,
		maxDistance = 90,
	},
	FireBreath = {
		soundId = AssetManifest.SOUNDS.FireBreath, -- [MISSING] "" (the FireBreath pool below binds it)
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.7,
		volumeJitter = 0.04,
		pitch = 1.0,
		pitchJitter = 0.05,
		priority = 20,
		maxDistance = 100,
	},
	ShockBrace = {
		soundId = AssetManifest.SOUNDS.ShockBrace, -- [MISSING] "" (the ShockBrace pool below binds it)
		category = "Reaction",
		voiceGroup = "Reaction",
		volume = 0.6,
		volumeJitter = 0.03,
		pitch = 1.0,
		pitchJitter = 0.04,
		priority = 24,
		maxDistance = 70,
	},
	SprintStep = {
		soundId = AssetManifest.SOUNDS.SprintStep, -- [MISSING] "" (the SprintStep pool below binds it)
		category = "Movement",
		voiceGroup = "Movement",
		volume = 0.2,
		volumeJitter = 0.02,
		pitch = 0.96,
		pitchJitter = 0.04,
		priority = 4,
		-- two fighters may step together; one fighter's steps are kept apart by Audio/Footsteps
		dedupeWindow = 0,
		maxDistance = 42,
	},
	HaloHum = {
		soundId = AssetManifest.SOUNDS.HaloHum, -- [MISSING] "" (the HaloHum pool below binds it)
		category = "Ability",
		voiceGroup = "Ability",
		volume = 0.3,
		volumeJitter = 0.02,
		pitch = 1.0,
		pitchJitter = 0.02,
		priority = 20,
		maxDistance = 110,
	},

	-- Interface: soft, low and short. Nothing here may pierce a fight (UI_MAX_PITCH, the UI bus's treble cut).
	UiConfirm = cue("UiConfirm", "UI", 0.34, 1, 0.03, 7),
	UiDenied = cue("UiDenied", "UI", 0.26, 1, 0.02, 7),
	UiDiscover = cue("UiDiscover", "UI", 0.4, 1, 0.02, 8),
	-- Guard
	GuardRaise = cue("GuardRaise", "Combat", 0.4, 1, 0.04, 13, 45),
	GuardBreak = cue("GuardBreak", "Combat", 0.85, 1, 0.03, 34, 95, 0.55, 0.3),
	-- Every step of every fighter; Audio/FootstepController shapes it by the ground
	Footstep = cue("Footstep", "Movement", 0.18, 0.96, 0.04, 2, 38, nil, nil, 0),
	-- The world (client/World)
	WorldCrack = cue("WorldCrack", "World", 0.5, 1, 0.08, 8, 90),
	WorldShatter = cue("WorldShatter", "World", 0.6, 1, 0.1, 12, 140),
	WorldKnock = cue("WorldKnock", "World", 0.5, 1, 0.08, 6, 70),
	WorldReform = cue("WorldReform", "World", 0.25, 1, 0.05, 3, 60),
	WorldSplash = cue("WorldSplash", "World", 0.35, 1, 0.1, 4, 55),
	WorldBigSplash = cue("WorldBigSplash", "World", 0.4, 1, 0.1, 8, 100),
	WorldGround = cue("WorldGround", "World", 0.42, 1, 0.06, 10, 110),
	WorldFlare = cue("WorldFlare", "World", 0.4, 1, 0.06, 6, 80),
	WorldSeal = cue("WorldSeal", "World", 0.6, 1, 0, 16, 260),
	WorldShrine = cue("WorldShrine", "World", 0.5, 1, 0.04, 9, 110),
	WorldLaunch = cue("WorldLaunch", "World", 0.55, 1, 0.06, 9, 90),
	WorldAirJump = cue("WorldAirJump", "Movement", 0.5, 1, 0.08, 9, 70),
	WorldTreasure = cue("WorldTreasure", "World", 0.55, 1, 0.02, 14, 60),
	AmbienceRain = cue("AmbienceRain", "Ambience", 0.3, 1, 0, 2),
	AmbienceTornado = cue("AmbienceTornado", "Ambience", 0.7, 1, 0, 3),
	PerfectDodge = cue("PerfectDodge", "Movement", 0.5, 1, 0.04, 20),
	MusicSudden = cue("MusicSudden", "Music", 0.5, 1, 0, 1),
	MusicDrum = cue("MusicDrum", "Music", 0.42, 1, 0.01, 4),
	MusicTick = cue("MusicTick", "Music", 0.24, 1, 0.02, 3),
	ChargeHum = cue("ChargeHum", "Ability", 0.5, 1, 0, 8, 60),
	LandingRush = cue("LandingRush", "Movement", 0.42, 1, 0.04, 15, 60),
	ClashLock = cue("ClashLock", "Combat", 0.85, 1, 0.03, 35, 130, 0.5, 0.4),
	ClashSpark = cue("ClashSpark", "Combat", 0.5, 1, 0.12, 14, 80),
	ClashBreak = cue("ClashBreak", "Combat", 0.95, 1, 0.03, 36, 150, 0.45, 0.4),
	CrowdCheer = cue("CrowdCheer", "World", 0.4, 1, 0.08, 7, 170),
	CrowdRoar = cue("CrowdRoar", "World", 0.6, 1, 0.05, 12, 200),
	DuelIntro = cue("DuelIntro", "UI", 0.5, 1, 0.01, 12),
	DuelBell = cue("DuelBell", "UI", 0.55, 1, 0.01, 13),
	HubGong = cue("HubGong", "World", 0.8, 1, 0.02, 14, 220),
	HubBell = cue("HubBell", "World", 0.55, 1, 0.03, 9, 130),
	HubWings = cue("HubWings", "World", 0.4, 1, 0.1, 5, 110),
	HubSnore = cue("HubSnore", "World", 0.22, 1, 0.05, 3, 22),
	LevelUp = cue("LevelUp", "UI", 0.42, 1, 0.01, 9, 80),
	KoImpact = cue("KoImpact", "Combat", 0.95, 1, 0.03, 36, 130, 0.45, 0.45),
	RingOutWind = cue("RingOutWind", "Movement", 0.6, 1, 0.03, 15),
	-- what a fighter left in peace is heard doing, close by (Vfx/IdleFx)
	SlideScrape = cue("SlideScrape", "Movement", 0.5, 1, 0.06, 13, 60),
	-- a hard landing turned into a blow is two at once: the crack of it, and the ground underneath
	LandingStrike = cue("LandingStrike", "Combat", 0.85, 1, 0.05, 30, 150, 0.5, 0.25),
	LandingRumble = cue("LandingRumble", "Combat", 0.6, 1, 0.03, 24, 130),
	-- the Awakened ways of moving (Vfx/UltModeFx): a loop for each (the Templar's is HaloHum), and what they are heard to do
	UltFlight = cue("UltFlight", "Ability", 0.4, 1, 0, 20, 130),
	UltSignal = cue("UltSignal", "Ability", 0.34, 1, 0, 20, 160),
	UltSkate = cue("UltSkate", "Ability", 0.3, 1, 0, 20, 90),
	UltBeat = cue("UltBeat", "Ability", 0.6, 1, 0.01, 24, 260),
	UltChime = cue("UltChime", "Ability", 0.55, 1, 0, 24, 140),
	UltDive = cue("UltDive", "Ability", 0.7, 1, 0.03, 30, 160),
	DistantThunder = cue("DistantThunder", "World", 0.28, 1, 0.08, 6, 420),
	WayHum = cue("WayHum", "World", 0.16, 1, 0, 2, 95),
	TideChime = cue("TideChime", "World", 0.3, 1, 0.01, 5, 90),
	LanternClang = cue("LanternClang", "World", 0.3, 1, 0.03, 5, 60),
	ZoneWarm = cue("ZoneWarm", "Ambience", 0.34, 1, 0, 4),
	ZoneWater = cue("ZoneWater", "Ambience", 0.32, 1, 0, 4),
	ZoneEmber = cue("ZoneEmber", "Ambience", 0.42, 1, 0, 4),
	ZoneFrost = cue("ZoneFrost", "Ambience", 0.3, 1, 0, 4),
	ZoneDeep = cue("ZoneDeep", "Ambience", 0.36, 1, 0, 4),
	ZoneHigh = cue("ZoneHigh", "Ambience", 0.36, 1, 0, 4),
	ZoneGlass = cue("ZoneGlass", "Ambience", 0.3, 1, 0, 4),
	IdleVoice = cue("IdleVoice", "Ability", 0.1, 1, 0.08, 1, 26),
	VoltIdle = cue("VoltIdle", "Ability", 0.12, 1, 0.14, 1, 28),
	RimeIdle = cue("RimeIdle", "Ability", 0.1, 1, 0.03, 1, 26),
	DawnIdle = cue("DawnIdle", "Ability", 0.12, 1, 0.02, 1, 30),
	RushCast = cue("RushCast", "Ability", 0.7, 1, 0.06, 28, 80, 0.6, 0.22),
	RoarCast = cue("RoarCast", "Ability", 0.75, 1, 0.05, 29, 90, 0.6, 0.25),
	-- The voices of the three new classes (Audio/ClassVoice says which general cue each answers)
	VoltSwing = cue("VoltSwing", "Combat", 0.46, 1, 0.1, 11, 55),
	VoltHeavy = cue("VoltHeavy", "Combat", 0.66, 1, 0.06, 17, 80, 0.72, 0.15),
	VoltHit = cue("VoltHit", "Combat", 0.6, 1, 0.09, 20, 70),
	VoltRush = cue("VoltRush", "Ability", 0.72, 1, 0.05, 28, 95, 0.6, 0.2),
	VoltFinish = cue("VoltFinish", "Ability", 0.82, 1, 0.05, 30, 110, 0.55, 0.25),
	VoltUlt = cue("VoltUlt", "Ability", 0.9, 1, 0.03, 36, 170, 0.5, 0.4),
	VoltDash = cue("VoltDash", "Movement", 0.52, 1, 0.08, 14, 60),
	VoltCast = cue("VoltCast", "Ability", 0.7, 1, 0.07, 28, 90, 0.6, 0.2),
	VoltImpact = cue("VoltImpact", "Ability", 0.8, 1, 0.07, 32, 100, 0.5, 0.22),
	VoltLand = cue("VoltLand", "Combat", 0.7, 1, 0.05, 29, 150),
	VoltAwaken = cue("VoltAwaken", "Ability", 0.9, 1, 0.03, 38, 140, 0.45, 0.4),
	RimeSwing = cue("RimeSwing", "Combat", 0.44, 1, 0.08, 11, 55),
	RimeHeavy = cue("RimeHeavy", "Combat", 0.66, 1, 0.05, 17, 80, 0.72, 0.15),
	RimeHit = cue("RimeHit", "Combat", 0.58, 1, 0.06, 20, 70),
	RimeRush = cue("RimeRush", "Ability", 0.66, 1, 0.04, 28, 95, 0.6, 0.22),
	RimeFinish = cue("RimeFinish", "Ability", 0.78, 1, 0.04, 30, 105, 0.55, 0.25),
	RimeUlt = cue("RimeUlt", "Ability", 0.9, 1, 0.02, 36, 170, 0.5, 0.5),
	RimeDash = cue("RimeDash", "Movement", 0.46, 1, 0.06, 14, 55),
	RimeCast = cue("RimeCast", "Ability", 0.68, 1, 0.05, 28, 90, 0.6, 0.22),
	RimeImpact = cue("RimeImpact", "Ability", 0.8, 1, 0.08, 32, 100, 0.5, 0.25),
	RimeLand = cue("RimeLand", "Combat", 0.7, 1, 0.05, 29, 150),
	RimeAwaken = cue("RimeAwaken", "Ability", 0.88, 1, 0.03, 38, 130, 0.45, 0.4),
	DawnSwing = cue("DawnSwing", "Combat", 0.52, 1, 0.06, 11, 60),
	DawnHeavy = cue("DawnHeavy", "Combat", 0.72, 1, 0.04, 17, 85, 0.72, 0.18),
	DawnHit = cue("DawnHit", "Combat", 0.64, 1, 0.05, 20, 75),
	DawnRush = cue("DawnRush", "Ability", 0.74, 1, 0.04, 28, 95, 0.6, 0.25),
	DawnFinish = cue("DawnFinish", "Ability", 0.8, 1, 0.03, 30, 115, 0.55, 0.28),
	DawnUlt = cue("DawnUlt", "Ability", 0.9, 1, 0.02, 36, 180, 0.5, 0.5),
	DawnDash = cue("DawnDash", "Movement", 0.5, 1, 0.05, 14, 60),
	DawnCast = cue("DawnCast", "Ability", 0.72, 1, 0.04, 28, 95, 0.6, 0.25),
	DawnImpact = cue("DawnImpact", "Ability", 0.84, 1, 0.05, 32, 110, 0.5, 0.28),
	DawnLand = cue("DawnLand", "Combat", 0.75, 1, 0.04, 29, 160),
	DawnAwaken = cue("DawnAwaken", "Ability", 0.9, 1, 0.02, 38, 150, 0.45, 0.45),
	-- Loops (Audio/AmbiencePlayer): held for as long as their place lasts, faded in and out
	AmbienceWind = cue("AmbienceWind", "Ambience", 0.22, 1, 0, 1),
	AmbienceCavern = cue("AmbienceCavern", "Ambience", 0.26, 1, 0, 1),
	MusicExplore = cue("MusicExplore", "Music", 0.4, 1, 0, 1),
	MusicCombat = cue("MusicCombat", "Music", 0.45, 1, 0, 1),
}

for key, entry in SOUNDS do
	assert(AssetManifest.isValidAssetId(entry.soundId), "Invalid SoundId in SfxConfig: " .. key)
	table.freeze(entry)
end
table.freeze(SOUNDS)

SfxConfig.SOUNDS = SOUNDS

--[[
	SOUND POOLS: every asset id in the game, and nothing else has one (tests/AssetIds.spec). Each was uploaded or
	picked and reported by a human; a cue plays from its pool while its own slot (Config/AssetManifest) is empty, the
	first id most of the time and the others for variety.

	Two kinds, and docs/ASSET_SLOTS.md lists which is which:
	  own       reported FOR this cue
	  standIn   a sound reported for something else, re-pitched, shortened and quieter, so the moment is not silent
	            until its own sound is uploaded. Nobody has heard these in Studio yet
	An id in the cue's own slot, or in TEMP_OVERRIDES, always wins, and then none of the shaping here applies.
]]
export type Pool = {
	primary: string,
	alternates: { string },
	primaryChance: number, -- 0..1: how often the primary plays
	-- Shaping for a stand-in: multiplies the cue's pitch and volume, and fades it out after trimMs.
	pitchScale: number,
	volumeScale: number,
	trimMs: number?,
	standIn: boolean,
}

local function asset(id: number): string
	return "rbxassetid://" .. string.format("%d", id)
end

local function build(
	ids: { number },
	primaryChance: number,
	standIn: boolean,
	pitchScale: number,
	volumeScale: number,
	trimMs: number?
): Pool
	local alternates: { string } = {}
	for i = 2, #ids do
		table.insert(alternates, asset(ids[i]))
	end
	return table.freeze({
		primary = asset(ids[1]),
		alternates = table.freeze(alternates),
		primaryChance = primaryChance,
		pitchScale = pitchScale,
		volumeScale = volumeScale,
		trimMs = trimMs,
		standIn = standIn,
	})
end

-- `trimMs`: a recording that runs on is cut there (one footfall out of a long take).
local function own(ids: { number }, primaryChance: number, trimMs: number?): Pool
	return build(ids, primaryChance, false, 1, 1, trimMs)
end

local function standIn(
	ids: { number },
	pitchScale: number,
	volumeScale: number,
	trimMs: number?
): Pool
	return build(ids, 0.6, true, pitchScale, volumeScale, trimMs)
end

local ROAR = {
	111534933257180,
	102609652962425,
	96905976128912,
	18114313436,
	93863723684251,
	83922053056721,
	126204215632974,
}
local LANDING = {
	110601055482559,
	128384305055176,
	107057482387536,
	113139203846202,
	136905450915713,
	97614911796968,
	82382278695411,
}
local CLANG =
	{ 109675024264804, 131228981149448, 125538743065045, 112189190931420, 9116709512, 9116689192 }
-- A human's optional meme clang (off): when true it is one more alternate of the BlockParry pool.
SfxConfig.PARRY_MEME_ENABLED = false
if SfxConfig.PARRY_MEME_ENABLED then
	table.insert(CLANG, 83416379007273)
end
local BREATH = { 108835547890095, 89311124759426 }
local WIND = { 111725129353875, 95339405961319 }
local BRACE = { 106584707395314, 113014085174135, 139677421255702, 100811505949790 }
local STEP = { 100053646300082, 73223310244868, 3084278209 }
local HUM = {
	81426273373018,
	80427698985842,
	85048400862847,
	9119845261,
	9126086336,
	9113731775,
	6727494234,
	136256864824038,
}

local function family(ids: { number }): { string }
	local out: { string } = {}
	for _, id in ids do
		table.insert(out, asset(id))
	end
	return table.freeze(out)
end
-- The same recordings by family, for what is played from more than one of them (Audio/AwakeningScore).
SfxConfig.RECORDINGS = table.freeze({
	Roar = family(ROAR),
	Landing = family(LANDING),
	Clang = family(CLANG),
	Breath = family(BREATH),
	Wind = family(WIND),
	Brace = family(BRACE),
	Step = family(STEP),
	Hum = family(HUM),
}) :: { [string]: { string } }

-- cue key -> pool. The cue must exist in SOUNDS.
local POOLS: { [string]: Pool } = {
	-- Reported for these cues
	SkyDropImpact = own(LANDING, 0.6),
	AwakeningActivate = own(ROAR, 0.7), -- the Awakening roar
	UltRumble = own(ROAR, 0.5), -- the long low rumble under heavy ults
	FireBreath = own(BREATH, 0.7),
	DiveWind = own(WIND, 0.6),
	BlockParry = own(CLANG, 0.7),
	ShockBrace = own(BRACE, 0.6, 600),
	-- with the fade that follows the cut, each is over before the next foot comes down (Audio/FootstepModel.beat)
	SprintStep = own(STEP, 0.5, 120),
	Footstep = own(STEP, 0.5, 150),
	HaloHum = own(HUM, 0.5),

	-- Interface: a muffled step, a breath of air, a low thud. The menu bleeps these replaced are gone on purpose.
	UiClick = standIn(STEP, 0.78, 0.9, 170),
	UiToggle = standIn(WIND, 1.1, 0.7, 210),
	UiHover = standIn(STEP, 0.62, 0.5, 90),
	UiConfirm = standIn(LANDING, 1.1, 0.6, 320),
	UiDenied = standIn(BRACE, 0.7, 0.7, 220),
	UiDiscover = standIn(HUM, 0.9, 0.9, 1500),

	-- Melee, guard and movement
	MeleeWhoosh1 = standIn(WIND, 1.9, 0.8, 190),
	MeleeWhoosh2 = standIn(WIND, 2.0, 0.8, 190),
	MeleeWhoosh3 = standIn(WIND, 1.8, 0.85, 220),
	MeleeWhoosh4 = standIn(WIND, 1.5, 0.95, 320),
	HitConfirm = standIn(LANDING, 1.7, 0.75, 260),
	HitConfirmHeavy = standIn(LANDING, 1.25, 0.9, 520),
	StaggerHeavy = standIn(BRACE, 0.85, 0.7, 420),
	BlockClang = standIn(CLANG, 0.8, 0.8, 380),
	GuardRaise = standIn(BRACE, 1.2, 0.8, 240),
	GuardBreak = standIn(LANDING, 0.95, 0.9, 700),
	DashBurst = standIn(WIND, 1.45, 0.9, 340),
	JumpBurst = standIn(STEP, 1.1, 0.9, 220),
	SlideScrape = standIn(WIND, 0.78, 0.8, 700),
	LandingStrike = standIn(LANDING, 1.12, 1, 700),
	LandingRumble = standIn(LANDING, 0.6, 0.9, 1100),

	-- Abilities and reactions
	FireCast = standIn(BREATH, 1.3, 0.8, 460),
	RushCast = standIn(BREATH, 1.55, 0.85, 420),
	RoarCast = standIn(BREATH, 1.0, 0.95, 900),
	FireImpact = standIn(LANDING, 1.05, 0.85, 720),
	EvolvedFireCast = standIn(BREATH, 1.12, 0.85, 620),
	EvolvedFireImpact = standIn(LANDING, 0.9, 0.9, 900),
	EvolvedRushCast = standIn(BREATH, 1.05, 0.85, 700),
	EvolvedRoarCast = standIn(BREATH, 0.9, 0.9, 1000),
	EvolvedRoarImpact = standIn(LANDING, 0.85, 0.95, 1000),
	ImpactBass = standIn(LANDING, 0.85, 0.7, 640),
	AwakeningExpire = standIn(WIND, 0.85, 0.8, 900),
	SteamHiss = standIn(BREATH, 1.7, 0.6, 900),
	LowHealthCue = standIn(ROAR, 1.0, 0.45, 800),

	-- The world
	WorldCrack = standIn(CLANG, 0.62, 1, 420),
	WorldShatter = standIn(LANDING, 1.3, 1, 900),
	WorldKnock = standIn(STEP, 0.7, 1, 260),
	WorldReform = standIn(HUM, 1.4, 1, 900),
	WorldSplash = standIn(STEP, 0.55, 1, 300),
	WorldBigSplash = standIn(LANDING, 1.7, 0.9, 700),
	WorldGround = standIn(BRACE, 0.85, 1, 700),
	WorldFlare = standIn(BREATH, 1.15, 1, 700),
	WorldSeal = standIn(ROAR, 0.95, 1, 3200),
	WorldShrine = standIn(HUM, 1.2, 1, 2200),
	WorldLaunch = standIn(WIND, 1.1, 1, 700),
	WorldAirJump = standIn(WIND, 1.55, 1, 300),
	WorldTreasure = standIn(HUM, 1.35, 1, 1400),
	AmbienceRain = standIn(BREATH, 1.9, 0.6, nil),
	AmbienceTornado = standIn(WIND, 0.42, 1, nil),
	PerfectDodge = standIn(CLANG, 1.55, 0.6, 420), -- one clean ring of metal
	-- until there are tracks: low pads of the halo's hum, and a landing far away for a drum
	MusicExplore = standIn(HUM, 0.5, 0.45, nil),
	MusicCombat = standIn(HUM, 0.75, 0.6, nil),
	MusicSudden = standIn(HUM, 0.42, 1, nil),
	MusicDrum = standIn(LANDING, 0.6, 0.8, 320),
	MusicTick = standIn(STEP, 0.8, 0.8, 110),
	ChargeHum = standIn(HUM, 1.25, 0.7, nil),
	LandingRush = standIn(WIND, 1.6, 1, 340),
	StaggerLight = standIn(BRACE, 1.15, 0.6, 260),
	ClashLock = standIn(CLANG, 0.7, 1, 900),
	ClashSpark = standIn(CLANG, 1.6, 0.6, 120),
	ClashBreak = standIn(LANDING, 0.78, 1, 1200),
	CrowdCheer = standIn(WIND, 1.25, 0.8, 1600),
	CrowdRoar = standIn(ROAR, 1.25, 0.5, 2000),
	DuelIntro = standIn(LANDING, 0.8, 0.8, 900),
	DuelBell = standIn(CLANG, 0.75, 0.8, 1100),
	HubGong = standIn(HUM, 0.55, 1, 4200),
	HubBell = standIn(CLANG, 1.35, 0.6, 1300),
	HubWings = standIn(WIND, 1.7, 0.8, 900),
	HubSnore = standIn(BREATH, 0.7, 0.5, 1400),
	LevelUp = standIn(HUM, 1.1, 1, 1300),
	KoImpact = standIn(LANDING, 0.72, 0.95, 1100),
	RingOutWind = standIn(WIND, 1.35, 1, 1500),
	DistantThunder = standIn(LANDING, 0.38, 0.8, 3200),
	WayHum = standIn(HUM, 1.15, 0.8, nil),
	TideChime = standIn(HUM, 0.72, 1, 2600),
	LanternClang = standIn(CLANG, 1.2, 0.5, 300),
	-- played as scores (Audio/ZoneScore); these say which recording each is mostly made of
	ZoneWarm = standIn(WIND, 0.78, 1, 2000),
	ZoneWater = standIn(CLANG, 1.32, 1, 1800),
	ZoneEmber = standIn(LANDING, 0.42, 1, 2000),
	ZoneFrost = standIn(CLANG, 2.2, 1, 1600),
	ZoneDeep = standIn(HUM, 0.5, 1, 2000),
	ZoneHigh = standIn(WIND, 1.05, 1, 2000),
	ZoneGlass = standIn(HUM, 1.5, 1, 2000),
	UltFlight = standIn(BREATH, 0.75, 0.9, nil),
	UltSignal = standIn(HUM, 1.7, 0.8, nil),
	UltSkate = standIn(WIND, 2.2, 0.7, nil),
	UltBeat = standIn(LANDING, 0.62, 0.8, 420),
	UltChime = standIn(HUM, 1.6, 1, 1100),
	UltDive = standIn(BREATH, 0.95, 1, 900),
	IdleVoice = standIn(BREATH, 1.8, 0.6, 420),
	VoltIdle = standIn(HUM, 2.2, 0.8, 380),
	RimeIdle = standIn(BREATH, 0.8, 0.5, 1100),
	DawnIdle = standIn(HUM, 1.3, 0.8, 1700),
	-- Classes: metal, high and very short, for lightning; the same metal lower and longer for ice; hums for the sun
	VoltSwing = standIn(CLANG, 2.1, 0.55, 90),
	VoltHeavy = standIn(CLANG, 1.75, 0.7, 170),
	VoltHit = standIn(BRACE, 2.2, 0.7, 120),
	VoltRush = standIn(WIND, 2.8, 0.9, 260),
	VoltFinish = standIn(LANDING, 1.6, 0.9, 520),
	VoltUlt = standIn(ROAR, 1.7, 0.7, 2600),
	VoltDash = standIn(WIND, 2.4, 0.9, 200),
	VoltCast = standIn(CLANG, 2.3, 0.6, 240),
	VoltImpact = standIn(LANDING, 1.9, 0.9, 320),
	VoltLand = standIn(CLANG, 1.9, 0.7, 420),
	VoltAwaken = standIn(LANDING, 1.15, 1, 1400),
	RimeSwing = standIn(CLANG, 1.4, 0.4, 200),
	RimeHeavy = standIn(CLANG, 1.15, 0.6, 420),
	RimeHit = standIn(CLANG, 1.55, 0.5, 240),
	RimeRush = standIn(BRACE, 1.35, 0.9, 480),
	RimeFinish = standIn(HUM, 1.75, 1, 900),
	RimeUlt = standIn(CLANG, 0.5, 1, 5200),
	RimeDash = standIn(BRACE, 1.6, 0.7, 320),
	RimeCast = standIn(HUM, 2.0, 0.8, 620),
	RimeImpact = standIn(CLANG, 1.25, 0.85, 700),
	RimeLand = standIn(CLANG, 1.05, 0.8, 900),
	RimeAwaken = standIn(HUM, 1.5, 1, 2200),
	DawnSwing = standIn(WIND, 0.95, 0.9, 340),
	DawnHeavy = standIn(HUM, 0.8, 1, 520),
	DawnHit = standIn(BRACE, 0.9, 0.8, 300),
	DawnRush = standIn(WIND, 0.8, 1, 620),
	DawnFinish = standIn(HUM, 1.25, 1, 1200),
	DawnUlt = standIn(HUM, 0.62, 1, 6000),
	DawnDash = standIn(WIND, 0.9, 0.9, 420),
	DawnCast = standIn(HUM, 1.05, 1, 760),
	DawnImpact = standIn(CLANG, 0.62, 0.9, 900),
	DawnLand = standIn(HUM, 0.7, 1, 1600),
	DawnAwaken = standIn(HUM, 0.9, 1, 3000),
	AmbienceWind = standIn(WIND, 0.6, 1, nil),
	AmbienceCavern = standIn(HUM, 0.6, 1, nil),
}
SfxConfig.POOLS = table.freeze(POOLS)

-- The id a pool plays for `roll` (0 up to but not including 1) and `pick` (the same, to choose among the
-- alternates). Pure, so it can be tested; SfxEngine feeds it the controller's random numbers. A roll or a pick
-- that is not a number is the primary / the first alternate, never an error.
function SfxConfig.pickFromPool(poolDef: Pool, roll: number, pick: number): string
	local count = #poolDef.alternates
	if count == 0 or not (roll >= poolDef.primaryChance) then
		return poolDef.primary
	end
	local unit = if pick == pick then math.clamp(pick, 0, 0.999999) else 0
	return poolDef.alternates[math.floor(unit * count) + 1]
end

for key, poolDef in POOLS do
	assert(SOUNDS[key] ~= nil, "SFX pool for an unknown cue: " .. key)
	assert(
		AssetManifest.isValidAssetId(poolDef.primary),
		"bad primary id in the " .. key .. " pool"
	)
	for _, id in poolDef.alternates do
		assert(AssetManifest.isValidAssetId(id), "bad id in the " .. key .. " pool")
	end
end

-- The cues that are more than one recording at a time.
local scores: { [string]: AwakeningScore.Score } = {}
for _, list in { AwakeningScore.OF, ZoneScore.OF } do
	for key, score in list do
		assert(SOUNDS[key], "a score for an unknown cue: " .. key)
		scores[key] = score
	end
end
SfxConfig.SCORES = table.freeze(scores)

-- Every recording the game can play, once each, in the order they should be there: the Awakenings', then by how much a
-- cue matters. `chosen` is what a cue plays instead of its pool (a bound id).
function SfxConfig.recordings(chosen: { [string]: string }?): { string }
	local out: { string } = {}
	local known: { [string]: boolean } = {}
	local function add(id: string?)
		if id and id ~= "" and not known[id] then
			known[id] = true
			table.insert(out, id)
		end
	end
	local scored: { string } = {}
	for key in SfxConfig.SCORES do
		table.insert(scored, key)
	end
	-- the Awakenings' before the lands'
	table.sort(scored, function(a, b)
		local one, two = AwakeningScore.OF[a] ~= nil, AwakeningScore.OF[b] ~= nil
		return if one == two then a < b else one
	end)
	for _, key in scored do
		for _, layer in SfxConfig.SCORES[key].layers do
			add(SfxConfig.RECORDINGS[layer.from][layer.take])
		end
	end
	local keys: { string } = {}
	for key in SOUNDS do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		local one, two = SOUNDS[a].priority, SOUNDS[b].priority
		return if one == two then a < b else one > two
	end)
	for _, key in keys do
		add(if chosen and chosen[key] then chosen[key] else SOUNDS[key].soundId)
		local pool = POOLS[key]
		if pool then
			add(pool.primary)
		end
	end
	for _, key in keys do
		local pool = POOLS[key]
		if pool then
			for _, id in pool.alternates do
				add(id)
			end
		end
	end
	return out
end

return table.freeze(SfxConfig)
