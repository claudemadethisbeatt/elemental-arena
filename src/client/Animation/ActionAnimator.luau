--!strict
-- The local fighter's action timing: which action runs, when it may cancel into the next one, its hit-stop and its
-- sound cue (Hud/CombatActions drives it). It plays a track only for a slot that has an id; the poses come from
-- Animation/ProceduralAnimator and the server-event tracks from Animation/AnimationController (D-024, D-027).
--[[
	Client animation & combat-feel hook layer reading AnimationConfig, AnimationState, and FrameTimings.
	- Clean no-op for missing/empty AnimationIds ("[MISSING]") or missing Animator while still firing
	  SfxController triggers, cancel-window tracking, and bounded hit-stop callbacks.
	- Handles delayed Humanoid replication on respawn (tracked ChildAdded connection).
	- Pre-loads tracks per character Animator and disconnects/destroys everything cleanly on
	  character removal or stop(), leaving zero orphan threads, connections, or tracks.
	- Supports 30-second bulk AnimationId binding via applyManifest().
	- Presentation-only: never delays or gates server-authoritative damage.
]]

local AnimationConfig = require("./AnimationConfig")
local AnimationState = require("./AnimationState")
local OwnerLook = require("../Vfx/OwnerLook")
local SfxConfig = require("../Audio/SfxConfig")
local SfxController = require("../Audio/SfxController")

type TrackMap = { [string]: AnimationTrack }

local ActionAnimator = {}

local state = AnimationState.new()
local boundCharacter: Model? = nil
local boundAnimator: Animator? = nil
local tracks: TrackMap = {}
local activeTrack: AnimationTrack? = nil
local hitStopThread: thread? = nil
local ancestryConn: RBXScriptConnection? = nil
local waitingHumanoidConn: RBXScriptConnection? = nil

local PRIORITY_MAP: { [string]: Enum.AnimationPriority } = {
	Core = Enum.AnimationPriority.Core,
	Idle = Enum.AnimationPriority.Idle,
	Movement = Enum.AnimationPriority.Movement,
	Action = Enum.AnimationPriority.Action,
	Action2 = Enum.AnimationPriority.Action2,
	Action3 = Enum.AnimationPriority.Action3,
	Action4 = Enum.AnimationPriority.Action4,
}

local function cancelHitStop()
	if hitStopThread then
		if
			coroutine.running() ~= hitStopThread
			and coroutine.status(hitStopThread) == "suspended"
		then
			pcall(task.cancel, hitStopThread)
		end
		hitStopThread = nil
	end
	if activeTrack and activeTrack.IsPlaying then
		pcall(function()
			activeTrack:AdjustSpeed(1)
		end)
	end
end

local function clearTracks()
	cancelHitStop()
	if activeTrack then
		pcall(function()
			activeTrack:Stop(0.05)
		end)
		activeTrack = nil
	end
	for _, track in tracks do
		pcall(function()
			track:Stop(0)
			track:Destroy()
		end)
	end
	table.clear(tracks)
end

local function stopWaitingHumanoid()
	if waitingHumanoidConn then
		waitingHumanoidConn:Disconnect()
		waitingHumanoidConn = nil
	end
end

local function adoptHumanoid(humanoid: Humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		boundAnimator = animator
	else
		local created = Instance.new("Animator")
		created.Parent = humanoid
		boundAnimator = created
	end
	AnimationState.setAnimatorAvailable(state, boundAnimator ~= nil)
end

local function loadTrack(animator: Animator, actionKey: string, resolvedId: string): AnimationTrack?
	local existing = tracks[actionKey]
	if existing then
		return existing
	end
	local entry = AnimationConfig.ANIMATIONS[actionKey]
	if not entry or resolvedId == "" then
		return nil
	end
	local anim = Instance.new("Animation")
	anim.Name = actionKey
	anim.AnimationId = resolvedId
	local ok, loaded = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	anim:Destroy()
	if not ok or not loaded then
		return nil
	end
	loaded.Looped = entry.looped
	loaded.Priority = PRIORITY_MAP[entry.priority] or Enum.AnimationPriority.Action2
	tracks[actionKey] = loaded
	return loaded
end

function ActionAnimator.unbind()
	stopWaitingHumanoid()
	clearTracks()
	AnimationState.reset(state)
	if ancestryConn then
		ancestryConn:Disconnect()
		ancestryConn = nil
	end
	boundCharacter = nil
	boundAnimator = nil
end

function ActionAnimator.bindCharacter(character: Model)
	ActionAnimator.unbind()
	boundCharacter = character
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		adoptHumanoid(humanoid)
	else
		-- Humanoid may replicate after the Character Model; wait cleanly and cancel on unbind.
		waitingHumanoidConn = character.ChildAdded:Connect(function()
			local found = character:FindFirstChildOfClass("Humanoid")
			if found and boundCharacter == character then
				stopWaitingHumanoid()
				adoptHumanoid(found)
			end
		end)
	end
	ancestryConn = character.AncestryChanged:Connect(function()
		if not character:IsDescendantOf(game) then
			ActionAnimator.unbind()
		end
	end)
end

function ActionAnimator.getActiveAction(): string?
	AnimationState.settle(state, os.clock())
	return state.activeKey
end

function ActionAnimator.canCancelInto(targetKey: string): boolean
	return AnimationState.canCancelInto(state, targetKey, os.clock())
end

-- Play an action hook (track if AnimationId is wired, always updates state & plays SFX hook).
-- Returns true if the action was accepted (no active action, completed action, or inside cancel window).
function ActionAnimator.play(actionKey: string, force: boolean?): boolean
	local prevKey = state.activeKey
	local decision = AnimationState.play(state, actionKey, os.clock(), force)
	if not decision.accepted then
		return false
	end
	if decision.noopSameLooped then
		return true
	end

	cancelHitStop()
	if activeTrack and activeTrack.IsPlaying then
		local prevEntry = prevKey and AnimationConfig.ANIMATIONS[prevKey]
		local fadeOut = if prevEntry then prevEntry.fadeOutSeconds else 0.08
		pcall(function()
			activeTrack:Stop(fadeOut)
		end)
	end
	activeTrack = nil

	local entry = AnimationConfig.ANIMATIONS[actionKey]
	if decision.shouldLoadTrack and boundAnimator and entry then
		local track = loadTrack(boundAnimator, actionKey, decision.animationId)
		if track then
			activeTrack = track
			pcall(function()
				track:Play(entry.fadeInSeconds, 1, 1)
			end)
		end
	end

	if decision.sfxKey then
		local character = boundCharacter
		if character then
			SfxController.at(
				character,
				SfxConfig.LIMBS[decision.sfxKey],
				OwnerLook.of(character).cue(decision.sfxKey)
			)
		end
	end

	return true
end

-- Trigger a bounded hit-stop freeze pulse ([0, 0.25 s]) on the active track; rejects NaN/inf.
function ActionAnimator.triggerHitStop(durationSeconds: number?): number
	local duration = AnimationState.triggerHitStop(state, durationSeconds, os.clock())
	if duration <= 0 then
		return 0
	end
	cancelHitStop()
	local track = activeTrack
	if not track or not track.IsPlaying then
		return duration
	end
	local capturedTrack = track
	pcall(function()
		capturedTrack:AdjustSpeed(0)
	end)
	hitStopThread = task.delay(duration, function()
		hitStopThread = nil
		if capturedTrack.IsPlaying then
			pcall(function()
				capturedTrack:AdjustSpeed(1)
			end)
		end
	end)
	return duration
end

-- Stop the currently playing action cleanly (e.g. releasing Block or clearing Stun).
function ActionAnimator.stopAction(fadeOutSeconds: number?)
	local prevKey = state.activeKey
	cancelHitStop()
	AnimationState.stopAction(state)
	if activeTrack and activeTrack.IsPlaying then
		local entry = prevKey and AnimationConfig.ANIMATIONS[prevKey]
		local fade = fadeOutSeconds or (if entry then entry.fadeOutSeconds else 0.08)
		pcall(function()
			activeTrack:Stop(fade)
		end)
	end
	activeTrack = nil
end

-- Bulk-bind { [actionKey]: "rbxassetid://..." | "" } overrides and refresh cached tracks.
function ActionAnimator.applyManifest(manifest: { [string]: unknown }): (number, { string })
	clearTracks()
	return AnimationState.applyManifest(state, manifest)
end

function ActionAnimator.stop()
	ActionAnimator.unbind()
end

return ActionAnimator
