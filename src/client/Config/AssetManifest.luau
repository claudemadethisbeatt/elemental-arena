--!strict
--[[
	Central Dev 2 asset manifest for R15 animations, combat SFX, and optional VFX textures/meshes.
	Pure module: no Roblox APIs, safe to require under Lune.

	ASSET HYGIENE: Never invent fake Roblox AssetIds. Every slot starts as "" ([MISSING]) until
	an original asset is uploaded in Roblox Studio and its real "rbxassetid://<digits>" string is
	pasted here. Pass sub-tables to ActionAnimator.applyManifest, SfxController.applyManifest,
	and InfernoVfx.applyManifest (or edit the defaults here) for 30-second bulk binding.
]]

export type ManifestValidation = {
	valid: boolean,
	invalidKeys: { string },
}

local AssetManifest = {}

AssetManifest.ANIMATIONS = table.freeze({
	MeleeHit1 = "", -- [MISSING] Elemental_Melee_Hit1 (R15, Action2, 23f @ 60Hz)
	MeleeHit2 = "", -- [MISSING] Elemental_Melee_Hit2 (R15, Action2, 23f @ 60Hz)
	MeleeHit3 = "", -- [MISSING] Elemental_Melee_Hit3 (R15, Action2, 28f @ 60Hz)
	MeleeHit4 = "", -- [MISSING] Elemental_Melee_Hit4 (R15, Action3, 41f @ 60Hz)
	Block = "", -- [MISSING] Elemental_Block_Loop (R15, Action2, looped)
	DirectionalDash = "", -- [MISSING] Elemental_Dash_Forward (R15, Action3, 26f @ 60Hz)
	Slide = "", -- [MISSING] Elemental_Slide_Loop (R15, Action3, looped)
	LandingStrike = "", -- [MISSING] Elemental_Landing_Strike (R15, Action3, 30f @ 60Hz)
	Fire1EmberBurst = "", -- [MISSING] Elemental_Fire1_EmberBurst (R15, Action3, 57f @ 60Hz)
	Fire2BrawlerRush = "", -- [MISSING] Elemental_Fire2_BrawlerRush (R15, Action3, 42f @ 60Hz)
	Fire3FlameUpper = "", -- [MISSING] Elemental_Fire3_FlameUpper (R15, Action4, 40f @ 60Hz)
	HitReactLight = "", -- [MISSING] Elemental_HitReact_Light (R15, Action4, 12f @ 60Hz)
	HitReactHeavy = "", -- [MISSING] Elemental_HitReact_Heavy (R15, Action4, 20f @ 60Hz)
	HitReactStun = "", -- [MISSING] Elemental_HitReact_StunLoop (R15, Action4, looped)
})

-- Optional directional dash variant slots for 4-way strafe leans once dash direction is passed.
AssetManifest.DASH_DIRECTIONAL = table.freeze({
	Forward = "", -- [MISSING] Elemental_Dash_Forward
	Backward = "", -- [MISSING] Elemental_Dash_Backward
	Left = "", -- [MISSING] Elemental_Dash_Left
	Right = "", -- [MISSING] Elemental_Dash_Right
})

AssetManifest.SOUNDS = table.freeze({
	MeleeWhoosh1 = "", -- [MISSING] light jab whoosh
	MeleeWhoosh2 = "", -- [MISSING] cross swing whoosh
	MeleeWhoosh3 = "", -- [MISSING] hook swing whoosh
	MeleeWhoosh4 = "", -- [MISSING] heavy finisher whoosh
	HitConfirm = "", -- [MISSING] crisp martial impact (combo stages 1-3)
	HitConfirmHeavy = "", -- [MISSING] heavy combo finisher / guard-crush impact (stage 4)
	BlockClang = "", -- [MISSING] guarded forearm/brace impact
	BlockParry = "", -- [MISSING] crisp perfect-block / parry ring
	DashBurst = "", -- [MISSING] footwork step burst
	JumpBurst = "", -- [MISSING] upward jump push-off cue
	SlideScrape = "", -- [MISSING] a body going low over stone: 0.7 s, dying away
	LandingStrike = "", -- [MISSING] the crack of a heavy landing blow
	LandingRumble = "", -- [MISSING] the ground under it, a second long
	FireCast = "", -- [MISSING] Inferno Brawler ignition burst
	RushCast = "", -- [MISSING] a flame drawn in behind a charge
	RoarCast = "", -- [MISSING] a long breath before the roar
	FireImpact = "", -- [MISSING] Ember/Flame detonation impact
	EvolvedFireCast = "", -- [MISSING] Lv50+ evolved Ability1 cast (Solar Lance)
	EvolvedFireImpact = "", -- [MISSING] Lv50+ evolved Ability1 impact (Solar Lance)
	EvolvedRushCast = "", -- [MISSING] Lv50+ evolved Ability2 rush (Cataclysm Stride)
	EvolvedRoarCast = "", -- [MISSING] Lv50+ evolved Ability3 roar buildup (Supernova Roar)
	EvolvedRoarImpact = "", -- [MISSING] Lv50+ evolved Ability3 roar shockwave (Supernova Roar)
	SteamHiss = "", -- [MISSING] pressurized Steam reaction hiss
	AwakeningActivate = "", -- [MISSING] Awakening [G] activation burst
	AwakeningExpire = "", -- [MISSING] Awakening [G] dissipation cue
	ImpactBass = "", -- [MISSING] deep sub-bass thump layered under heavy hits
	UltRumble = "", -- [MISSING] long low rumble under heavy ult beams and domains
	StaggerLight = "", -- [MISSING] light hit-react flinch / body snap
	StaggerHeavy = "", -- [MISSING] heavy hit-react stagger / knockback thud
	LowHealthCue = "", -- [MISSING] low-HP heartbeat/focus cue
	UiClick = "", -- [MISSING] subtle UI slot cue
	UiToggle = "", -- [MISSING] HUD layout drawer open/close toggle cue
	-- Cues bound by the reported pools in Audio/SfxConfig (POOLS); the slot itself stays empty
	UiHover = "", -- [MISSING] menu hover tick
	SkyDropImpact = "", -- [MISSING] sky-drop landing and drop-blast impact
	DiveWind = "", -- [MISSING] wind rush while diving in
	FireBreath = "", -- [MISSING] sweeping mouth-fire breath
	ShockBrace = "", -- [MISSING] shockwave brace / warning
	SprintStep = "", -- [MISSING] sprint footsteps
	HaloHum = "", -- [MISSING] loop: the Dawn Templar's halo, for as long as the Awakening lasts
	UiConfirm = "", -- [MISSING] a choice taken: low, short thud
	UiDenied = "", -- [MISSING] a choice refused: dull knock
	UiDiscover = "", -- [MISSING] a shrine or treasure found: warm swell
	GuardRaise = "", -- [MISSING] forearms coming up
	GuardBreak = "", -- [MISSING] a guard shattering
	Footstep = "", -- [MISSING] one neutral footstep, shaped by the ground it lands on
	WorldCrack = "", -- [MISSING] stone cracking
	WorldShatter = "", -- [MISSING] a pillar breaking apart
	WorldKnock = "", -- [MISSING] wood struck
	WorldReform = "", -- [MISSING] stone knitting back together
	WorldSplash = "", -- [MISSING] a step through shallow water
	WorldBigSplash = "", -- [MISSING] a body or blast hitting water
	WorldGround = "", -- [MISSING] ground cratering
	WorldFlare = "", -- [MISSING] a brazier flaring up
	WorldSeal = "", -- [MISSING] an ancient seal breaking
	WorldShrine = "", -- [MISSING] a shrine waking
	WorldLaunch = "", -- [MISSING] a wind pad throwing a fighter
	WorldAirJump = "", -- [MISSING] the second jump, in the air
	WorldTreasure = "", -- [MISSING] an XP treasure collected
	LevelUp = "", -- [MISSING] a level gained: two notes rising, warm
	AmbienceRain = "", -- [MISSING] steady soft rain, loops
	AmbienceTornado = "", -- [MISSING] a deep howling wind, loops
	PerfectDodge = "", -- [MISSING] one clean chime of metal as a blow goes by
	MusicSudden = "", -- [MISSING] loop: sudden death, over the combat track
	MusicDrum = "", -- [MISSING] one low drum, struck by the game on the beat
	MusicTick = "", -- [MISSING] one light drum between two low ones
	ChargeHum = "", -- [MISSING] loop: energy gathering while a fighter charges
	LandingRush = "", -- [MISSING] air rushing by just before a heavy landing
	ClashLock = "", -- [MISSING] two blows locking: metal under strain
	ClashSpark = "", -- [MISSING] one answer in a clash: a short spark
	ClashBreak = "", -- [MISSING] the lock giving way
	CrowdCheer = "", -- [MISSING] a small crowd, pleased
	CrowdRoar = "", -- [MISSING] the same crowd on its feet
	DuelIntro = "", -- [MISSING] two drums before a duel
	DuelBell = "", -- [MISSING] the bell that starts a round
	HubGong = "", -- [MISSING] a stone gong, struck
	HubBell = "", -- [MISSING] a small bell in the air
	HubWings = "", -- [MISSING] birds going up
	HubSnore = "", -- [MISSING] a very small snore
	KoImpact = "", -- [MISSING] a body going down: deep, short, final
	RingOutWind = "", -- [MISSING] wind whistling past a long fall
	DistantThunder = "", -- [MISSING] thunder from over the hills, nearly all bass
	WayHum = "", -- [MISSING] loop: pipes in a light wind
	TideChime = "", -- [MISSING] one bell under water
	LanternClang = "", -- [MISSING] a paper lantern knocked on its hook: a soft clink of iron and wood
	-- Two quiet seconds on walking into a land (Audio/ZoneStinger)
	ZoneWarm = "", -- [MISSING] a warm swell of wind
	ZoneWater = "", -- [MISSING] one distant note over water
	ZoneEmber = "", -- [MISSING] basalt, far down
	ZoneFrost = "", -- [MISSING] a shimmer of frost
	ZoneDeep = "", -- [MISSING] roots and a drop in the dark
	ZoneHigh = "", -- [MISSING] a gust at a great height
	ZoneGlass = "", -- [MISSING] glass, singing
	UltFlight = "", -- [MISSING] loop: a jet of flame under a flying body
	UltSignal = "", -- [MISSING] loop: interference, close and low
	UltSkate = "", -- [MISSING] loop: a blade over ice
	UltBeat = "", -- [MISSING] one beat of a broadcast nobody asked for: a dull boom with static on it
	UltChime = "", -- [MISSING] one clear bell, long
	UltDive = "", -- [MISSING] flame drawing in before a fall
	IdleVoice = "", -- [MISSING] the Brawler at rest: embers settling, very quiet
	-- One voice for each new class (Audio/ClassVoice); the Inferno Brawler keeps the cues above
	VoltSwing = "", -- [MISSING] a dry electric snap
	VoltHeavy = "", -- [MISSING] a snap with a crack of thunder in it
	VoltHit = "", -- [MISSING] a static shock, dry and close
	VoltDash = "", -- [MISSING] an arc jumping a gap
	VoltCast = "", -- [MISSING] charge gathering, high and quick
	VoltRush = "", -- [MISSING] a body turning into a bolt: air torn open
	VoltFinish = "", -- [MISSING] a bell of thunder struck
	VoltImpact = "", -- [MISSING] a bolt striking
	VoltLand = "", -- [MISSING] static running out over stone
	VoltAwaken = "", -- [MISSING] a storm breaking overhead
	VoltIdle = "", -- [MISSING] interference, half a second of it, very quiet
	VoltUlt = "", -- [MISSING] rolling thunder, close, without a pause
	RimeSwing = "", -- [MISSING] a palm through cold air, a thin chime
	RimeHeavy = "", -- [MISSING] ice under strain
	RimeHit = "", -- [MISSING] a knuckle on thick glass
	RimeDash = "", -- [MISSING] a glide over ice
	RimeCast = "", -- [MISSING] frost growing
	RimeRush = "", -- [MISSING] a spear of ice drawn out of water
	RimeFinish = "", -- [MISSING] the air holding its breath, then a high ring
	RimeImpact = "", -- [MISSING] a pane of ice shattering
	RimeLand = "", -- [MISSING] a lake cracking under a landing
	RimeAwaken = "", -- [MISSING] a glacier calving
	RimeIdle = "", -- [MISSING] one cold breath
	RimeUlt = "", -- [MISSING] a frozen lake groaning, very low, very long
	DawnSwing = "", -- [MISSING] a heavy blade turning, a low hum behind it
	DawnHeavy = "", -- [MISSING] the same, with brass in it
	DawnHit = "", -- [MISSING] a flat blow on a shield boss
	DawnDash = "", -- [MISSING] a shield pushed through wind
	DawnCast = "", -- [MISSING] a held brass note rising
	DawnRush = "", -- [MISSING] a banner filling with wind
	DawnFinish = "", -- [MISSING] a choir taking one note
	DawnImpact = "", -- [MISSING] a struck gong, short
	DawnLand = "", -- [MISSING] a bell in stone
	DawnAwaken = "", -- [MISSING] a choir of brass at sunrise
	DawnIdle = "", -- [MISSING] one low, warm note, held and let go
	DawnUlt = "", -- [MISSING] an organ under open sky
	AmbienceWind = "", -- [MISSING] loop: open wind over the valley and the cliffs
	AmbienceCavern = "", -- [MISSING] loop: the deep hum of the cavern
	MusicExplore = "", -- [MISSING] loop: exploration theme
	MusicCombat = "", -- [MISSING] loop: combat theme
})

local VFX_SLOTS: { [string]: string } = {
	sparkTextureId = "", -- [MISSING] optional ember spark particle texture
	flameRibbonTextureId = "", -- [MISSING] optional flame arc flipbook/texture
	smokeTextureId = "", -- [MISSING] optional warm char smoke puff texture
	arcMeshId = "", -- [MISSING] optional curved sweep arc mesh
	ringMeshId = "", -- [MISSING] optional grounded eruption ring mesh
}
AssetManifest.VFX = table.freeze(VFX_SLOTS)

-- Accepts "" (explicitly missing placeholder) or "rbxassetid://<non-zero digits>".
-- Rejects fake formats, bare numbers, "rbxassetid://0", whitespace, and non-strings.
function AssetManifest.isValidAssetId(value: unknown): boolean
	if type(value) ~= "string" then
		return false
	end
	if value == "" then
		return true
	end
	local digits = string.match(value, "^rbxassetid://(%d+)$")
	if not digits then
		return false
	end
	return string.match(digits, "^0+$") == nil
end

-- Validates a table of { [key]: assetId } against an allowed schema table.
function AssetManifest.validateMap(
	candidate: { [string]: unknown },
	schema: { [string]: unknown }
): ManifestValidation
	local invalid: { string } = {}
	for key, value in candidate do
		if schema[key] == nil or not AssetManifest.isValidAssetId(value) then
			table.insert(invalid, tostring(key))
		end
	end
	table.sort(invalid)
	return {
		valid = #invalid == 0,
		invalidKeys = invalid,
	}
end

return table.freeze(AssetManifest)
