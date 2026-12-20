--!strict
--[[
	Pure, deterministic state machine backing AnimationController.
	Zero Roblox APIs and clock-injected (`now`), so Lune unit-tests double-play guards,
	finite-action auto-settling, hit-stop clamping, missing Animator / missing AnimationId
	no-ops, stop/teardown, and bulk AssetId manifest binding directly.
]]

local AnimationConfig = require("./AnimationConfig")
local AssetManifest = require("../Config/AssetManifest")

export type PlayDecision = {
	accepted: boolean,
	noopSameLooped: boolean, -- true when an already-active looped state (e.g. Block) continues uninterrupted
	shouldLoadTrack: boolean, -- true only when hasAnimator == true AND animationId ~= ""
	animationId: string,
	sfxKey: string?,
}

export type State = {
	activeKey: string?,
	startedAt: number,
	hitStopEndsAt: number,
	hasAnimator: boolean,
	overrides: { [string]: string },
	at: number,
}

local AnimationState = {}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function AnimationState.new(): State
	return {
		activeKey = nil,
		startedAt = 0,
		hitStopEndsAt = 0,
		hasAnimator = false,
		overrides = {},
		at = 0,
	}
end

function AnimationState.setAnimatorAvailable(state: State, available: boolean)
	state.hasAnimator = available == true
end

-- Settle elapsed hit-stop and completed finite (non-looped) actions up to monotonic `now`.
function AnimationState.settle(state: State, now: number)
	if isFinite(now) and now > state.at then
		state.at = now
	end
	if state.hitStopEndsAt > 0 and state.at >= state.hitStopEndsAt then
		state.hitStopEndsAt = 0
	end
	local current = state.activeKey
	if current ~= nil then
		local entry = AnimationConfig.ANIMATIONS[current]
		if not entry then
			state.activeKey = nil
			state.hitStopEndsAt = 0
		elseif not entry.looped then
			local duration = AnimationConfig.totalDurationSeconds(current)
			if state.at - state.startedAt >= duration then
				state.activeKey = nil
				state.hitStopEndsAt = 0
			end
		end
	end
end

function AnimationState.resolveAnimationId(state: State, actionKey: string): string
	local override = state.overrides[actionKey]
	if override ~= nil then
		return override
	end
	local entry = AnimationConfig.ANIMATIONS[actionKey]
	return if entry then entry.animationId else ""
end

function AnimationState.canCancelInto(state: State, targetKey: string, now: number): boolean
	AnimationState.settle(state, now)
	if state.activeKey == nil then
		return AnimationConfig.ANIMATIONS[targetKey] ~= nil or targetKey == "Idle"
	end
	return AnimationConfig.canCancel(state.activeKey, state.at - state.startedAt, targetKey)
end

function AnimationState.play(
	state: State,
	actionKey: string,
	now: number,
	force: boolean?
): PlayDecision
	local entry = AnimationConfig.ANIMATIONS[actionKey]
	if not entry then
		return {
			accepted = false,
			noopSameLooped = false,
			shouldLoadTrack = false,
			animationId = "",
			sfxKey = nil,
		}
	end

	AnimationState.settle(state, now)

	-- Re-triggering an already-active looped action (Block / HitReactStun) without force keeps it
	-- playing smoothly without restarting the fade or double-firing SFX.
	if not force and state.activeKey == actionKey and entry.looped then
		return {
			accepted = true,
			noopSameLooped = true,
			shouldLoadTrack = false,
			animationId = AnimationState.resolveAnimationId(state, actionKey),
			sfxKey = nil,
		}
	end

	if not force and not AnimationState.canCancelInto(state, actionKey, state.at) then
		return {
			accepted = false,
			noopSameLooped = false,
			shouldLoadTrack = false,
			animationId = "",
			sfxKey = nil,
		}
	end

	state.activeKey = actionKey
	state.startedAt = state.at
	state.hitStopEndsAt = 0

	local animId = AnimationState.resolveAnimationId(state, actionKey)
	local shouldLoad = state.hasAnimator and animId ~= ""
	return {
		accepted = true,
		noopSameLooped = false,
		shouldLoadTrack = shouldLoad,
		animationId = animId,
		sfxKey = entry.sfxKey,
	}
end

-- Starts or replaces a bounded hit-stop window on the active action. Returns clamped duration (0 if ignored).
function AnimationState.triggerHitStop(state: State, requestedSeconds: unknown, now: number): number
	AnimationState.settle(state, now)
	if state.activeKey == nil then
		return 0
	end
	local duration = AnimationConfig.clampHitStop(requestedSeconds, state.activeKey)
	if duration <= 0 then
		return 0
	end
	state.hitStopEndsAt = state.at + duration
	return duration
end

function AnimationState.isHitStopped(state: State, now: number): boolean
	AnimationState.settle(state, now)
	return state.hitStopEndsAt > state.at
end

function AnimationState.stopAction(state: State)
	state.activeKey = nil
	state.startedAt = 0
	state.hitStopEndsAt = 0
end

function AnimationState.reset(state: State)
	AnimationState.stopAction(state)
	state.hasAnimator = false
end

-- Bulk-binds { [actionKey]: "rbxassetid://..." | "" } overrides. Rejects unknown keys or fake IDs.
function AnimationState.applyManifest(
	state: State,
	manifest: { [string]: unknown }
): (number, { string })
	local applied = 0
	local rejected: { string } = {}
	for key, rawId in manifest do
		if AnimationConfig.ANIMATIONS[key] ~= nil and AssetManifest.isValidAssetId(rawId) then
			state.overrides[key] = rawId :: string
			applied += 1
		else
			table.insert(rejected, tostring(key))
		end
	end
	table.sort(rejected)
	return applied, rejected
end

return table.freeze(AnimationState)
