--!strict
--[[
	Client animation configuration table keyed to FrameTimings.ACTIONS.
	Pure module: no Roblox APIs, safe to require under Lune.

	ASSET HYGIENE: Never invent fake Roblox AssetIds. Every animationId starts empty ("") and is
	marked [MISSING] until an original R15 animation is uploaded by the experience owner and its
	real rbxassetid:// ID is recorded here. AnimationController treats empty IDs as clean no-ops
	while still driving blend/cancel/hit-stop state hooks and SFX triggers.
]]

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
	return table.freeze({
		animationId = "", -- [MISSING] upload original R15 animation: Elemental_<Action>
		priority = priority,
		fadeInSeconds = fadeIn,
		fadeOutSeconds = fadeOut,
		looped = looped,
		hitStopSeconds = hitStop,
		sfxKey = sfxKey,
		timingKey = timingKey,
	})
end

local AnimationConfig = {}

local ANIMATIONS: { [string]: AnimationEntry } = {
	MeleeHit1 = makeEntry("MeleeHit1", "Action2", 0.04, 0.08, false, 0.045, "MeleeWhoosh1"),
	MeleeHit2 = makeEntry("MeleeHit2", "Action2", 0.04, 0.08, false, 0.045, "MeleeWhoosh2"),
	MeleeHit3 = makeEntry("MeleeHit3", "Action2", 0.05, 0.08, false, 0.055, "MeleeWhoosh3"),
	MeleeHit4 = makeEntry("MeleeHit4", "Action3", 0.05, 0.12, false, 0.085, "MeleeWhoosh4"),
	Block = makeEntry("Block", "Action2", 0.06, 0.08, true, 0, nil),
	DirectionalDash = makeEntry("DirectionalDash", "Action3", 0.03, 0.07, false, 0, "DashBurst"),
	Fire1EmberBurst = makeEntry("Fire1EmberBurst", "Action3", 0.05, 0.10, false, 0, "FireCast"),
	Fire2BrawlerRush = makeEntry(
		"Fire2BrawlerRush",
		"Action3",
		0.05,
		0.10,
		false,
		0.05,
		"FireCast"
	),
	Fire3FlameUpper = makeEntry("Fire3FlameUpper", "Action4", 0.06, 0.12, false, 0.075, "FireCast"),
	HitReactLight = makeEntry("HitReactLight", "Action4", 0.02, 0.08, false, 0.04, "HitConfirm"),
	HitReactHeavy = makeEntry("HitReactHeavy", "Action4", 0.02, 0.10, false, 0.07, "HitConfirm"),
	HitReactStun = makeEntry("HitReactStun", "Action4", 0.04, 0.10, true, 0, nil),
}

table.freeze(ANIMATIONS)
AnimationConfig.ANIMATIONS = ANIMATIONS

-- Pure helper: checks whether currentAction can cancel into targetAction at elapsedSeconds.
function AnimationConfig.canCancel(
	currentKey: string?,
	elapsedSeconds: number,
	targetKey: string
): boolean
	if currentKey == nil then
		return true
	end
	local timing = FrameTimings.ACTIONS[currentKey]
	if not timing then
		return true
	end
	local cancel = timing.cancel
	if cancel.phase == "none" then
		return false
	end
	local totalSeconds = timing.windupSeconds + timing.activeSeconds + timing.recoverySeconds
	if elapsedSeconds >= totalSeconds and not AnimationConfig.ANIMATIONS[currentKey].looped then
		return true
	end
	local windowStart = 0
	if cancel.phase == "active" then
		windowStart = timing.windupSeconds + (cancel.startsAtFrame / FrameTimings.FPS)
	elseif cancel.phase == "recovery" then
		windowStart = timing.windupSeconds
			+ timing.activeSeconds
			+ (cancel.startsAtFrame / FrameTimings.FPS)
	end
	if elapsedSeconds < windowStart then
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

return table.freeze(AnimationConfig)
