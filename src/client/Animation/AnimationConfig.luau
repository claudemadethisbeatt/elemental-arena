--!strict
--[[
	Client animation configuration table keyed to FrameTimings.ACTIONS.
	Pure module: no Roblox APIs, safe to require under Lune.

	ASSET HYGIENE: Never invent fake Roblox AssetIds. Every animationId starts empty ("") and is
	marked [MISSING] until an original R15 animation is uploaded by the experience owner and its
	real rbxassetid:// ID is recorded here or in Config/AssetManifest. AnimationController treats
	empty IDs as clean no-ops while still driving blend/cancel/hit-stop state hooks and SFX triggers.
]]

local AssetManifest = require("../Config/AssetManifest")
local FrameTimings = require("../Config/FrameTimings")

export type AnimationEntry = {
	animationId: string, -- "" until uploaded; never invent IDs
	priority: string, -- maps to Enum.AnimationPriority name
	fadeInSeconds: number,
	fadeOutSeconds: number,
	looped: boolean,
	hitStopSeconds: number, -- brief freeze-frame feel pulse on impact (0 = none)
	sfxKey: string?, -- optional SfxConfig key fired when the action starts
	timingKey: string, -- key in FrameTimings.ACTIONS
}

local MAX_HIT_STOP_SECONDS = 0.25

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function makeEntry(
	timingKey: string,
	priority: string,
	fadeIn: number,
	fadeOut: number,
	looped: boolean,
	hitStop: number,
	sfxKey: string?
): AnimationEntry
	assert(FrameTimings.ACTIONS[timingKey] ~= nil, "Unknown FrameTimings key: " .. timingKey)
	local manifestId = AssetManifest.ANIMATIONS[timingKey] or ""
	assert(
		AssetManifest.isValidAssetId(manifestId),
		"Invalid AssetId in AssetManifest: " .. timingKey
	)
	return table.freeze({
		animationId = manifestId, -- [MISSING] "" until uploaded in AssetManifest.ANIMATIONS
		priority = priority,
		fadeInSeconds = fadeIn,
		fadeOutSeconds = fadeOut,
		looped = looped,
		hitStopSeconds = math.clamp(hitStop, 0, MAX_HIT_STOP_SECONDS),
		sfxKey = sfxKey,
		timingKey = timingKey,
	})
end

local AnimationConfig = {}

AnimationConfig.MAX_HIT_STOP_SECONDS = MAX_HIT_STOP_SECONDS

local ANIMATIONS: { [string]: AnimationEntry } = {
	MeleeHit1 = makeEntry("MeleeHit1", "Action2", 0.04, 0.08, false, 0.045, "MeleeWhoosh1"),
	MeleeHit2 = makeEntry("MeleeHit2", "Action2", 0.04, 0.08, false, 0.045, "MeleeWhoosh2"),
	MeleeHit3 = makeEntry("MeleeHit3", "Action2", 0.05, 0.08, false, 0.055, "MeleeWhoosh3"),
	MeleeHit4 = makeEntry("MeleeHit4", "Action3", 0.05, 0.12, false, 0.085, "MeleeWhoosh4"),
	Block = makeEntry("Block", "Action2", 0.06, 0.08, true, 0, nil),
	DirectionalDash = makeEntry("DirectionalDash", "Action3", 0.03, 0.07, false, 0, "DashBurst"),
	-- its sound and its trail are Vfx/SlideFx's
	Slide = makeEntry("Slide", "Action3", 0.05, 0.12, true, 0, nil),
	-- its sounds are Vfx/ShockwaveFx's
	LandingStrike = makeEntry("LandingStrike", "Action3", 0.03, 0.12, false, 0.08, nil),
	Fire1EmberBurst = makeEntry("Fire1EmberBurst", "Action3", 0.05, 0.10, false, 0, "FireCast"),
	Fire2BrawlerRush = makeEntry(
		"Fire2BrawlerRush",
		"Action3",
		0.05,
		0.10,
		false,
		0.05,
		"RushCast"
	),
	Fire3FlameUpper = makeEntry("Fire3FlameUpper", "Action4", 0.06, 0.12, false, 0.075, "RoarCast"),
	HitReactLight = makeEntry("HitReactLight", "Action4", 0.02, 0.08, false, 0.04, "HitConfirm"),
	HitReactHeavy = makeEntry("HitReactHeavy", "Action4", 0.02, 0.10, false, 0.07, "HitConfirm"),
	HitReactStun = makeEntry("HitReactStun", "Action4", 0.04, 0.10, true, 0, nil),
}

table.freeze(ANIMATIONS)
AnimationConfig.ANIMATIONS = ANIMATIONS

function AnimationConfig.totalDurationSeconds(actionKey: string): number
	local timing = FrameTimings.ACTIONS[actionKey]
	if not timing then
		return 0
	end
	return timing.windupSeconds + timing.activeSeconds + timing.recoverySeconds
end

-- Pure helper: checks whether currentKey can transition/cancel into targetKey at elapsedSeconds.
-- Finite non-looped actions always unlock once their full windup + active + recovery has elapsed,
-- even when cancel.phase == "none" (preventing permanent lockout after Fire1/Fire3/HitReact).
function AnimationConfig.canCancel(
	currentKey: string?,
	elapsedSeconds: number,
	targetKey: string
): boolean
	local target: string = targetKey
	local isKnownTarget = (ANIMATIONS[target] ~= nil) or (target == "Idle")
	if not isKnownTarget then
		return false
	end
	if currentKey == nil then
		return true
	end
	local entry = ANIMATIONS[currentKey]
	local timing = FrameTimings.ACTIONS[currentKey]
	if not entry or not timing then
		return true
	end

	local elapsed = 0
	if type(elapsedSeconds) == "number" and elapsedSeconds == elapsedSeconds then
		elapsed = math.max(0, elapsedSeconds)
	end

	local totalSeconds = timing.windupSeconds + timing.activeSeconds + timing.recoverySeconds
	if not entry.looped and elapsed >= totalSeconds then
		return true
	end

	local cancel = timing.cancel
	if cancel.phase == "none" then
		return false
	end

	local windowStart = 0
	if cancel.phase == "active" then
		windowStart = timing.windupSeconds + (cancel.startsAtFrame / FrameTimings.FPS)
	elseif cancel.phase == "recovery" then
		windowStart = timing.windupSeconds
			+ timing.activeSeconds
			+ (cancel.startsAtFrame / FrameTimings.FPS)
	end
	if elapsed < windowStart then
		return false
	end
	for _, allowed in cancel.targets do
		if allowed == targetKey or (allowed == "Dash" and targetKey == "DirectionalDash") then
			return true
		end
		if allowed == "Ability" and string.sub(targetKey, 1, 4) == "Fire" then
			return true
		end
	end
	return false
end

-- Clamps a requested hit-stop duration to [0, MAX_HIT_STOP_SECONDS]; NaN/inf/<=0 yield 0.
function AnimationConfig.clampHitStop(requestedSeconds: unknown, fallbackKey: string?): number
	local raw: unknown = requestedSeconds
	if raw == nil and fallbackKey ~= nil then
		local entry = ANIMATIONS[fallbackKey]
		raw = if entry then entry.hitStopSeconds else 0
	end
	if not isFinite(raw) then
		return 0
	end
	local value = raw :: number
	if value <= 0 then
		return 0
	end
	return math.min(value, MAX_HIT_STOP_SECONDS)
end

return table.freeze(AnimationConfig)
