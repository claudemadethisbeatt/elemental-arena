--!strict
--[[
	Client animation & combat-feel hook layer reading AnimationConfig and FrameTimings.
	- Clean no-op for missing/empty AnimationIds ("[MISSING]") while still firing optional
	  SfxController triggers, cancel-window tracking, and hit-stop callbacks.
	- Pre-loads tracks per character Animator on bind and disconnects/stops everything cleanly
	  on character removal or stop(), leaving zero orphan threads or tracks.
	- Presentation-only: never delays or gates server-authoritative damage.
]]

local AnimationConfig = require("./AnimationConfig")
local SfxController = require("../Audio/SfxController")

type TrackMap = { [string]: AnimationTrack }

local AnimationController = {}

local boundCharacter: Model? = nil
local boundAnimator: Animator? = nil
local tracks: TrackMap = {}
local activeKey: string? = nil
local activeStartedAt = 0
local activeTrack: AnimationTrack? = nil
local hitStopThread: thread? = nil
local ancestryConn: RBXScriptConnection? = nil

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
	activeKey = nil
	activeStartedAt = 0
end

local function loadTrack(animator: Animator, actionKey: string): AnimationTrack?
	local existing = tracks[actionKey]
	if existing then
		return existing
	end
	local entry = AnimationConfig.ANIMATIONS[actionKey]
	if not entry or entry.animationId == "" then
		return nil
	end
	local anim = Instance.new("Animation")
	anim.Name = actionKey
	anim.AnimationId = entry.animationId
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

function AnimationController.unbind()
	clearTracks()
	if ancestryConn then
		ancestryConn:Disconnect()
		ancestryConn = nil
	end
	boundCharacter = nil
	boundAnimator = nil
end

function AnimationController.bindCharacter(character: Model)
	AnimationController.unbind()
	boundCharacter = character
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			boundAnimator = animator
		else
			local created = Instance.new("Animator")
			created.Parent = humanoid
			boundAnimator = created
		end
	end
	ancestryConn = character.AncestryChanged:Connect(function()
		if not character:IsDescendantOf(game) then
			AnimationController.unbind()
		end
	end)
end

function AnimationController.getActiveAction(): string?
	return activeKey
end

function AnimationController.canCancelInto(targetKey: string): boolean
	if activeKey == nil then
		return true
	end
	return AnimationConfig.canCancel(activeKey, os.clock() - activeStartedAt, targetKey)
end

-- Play an action hook (track if AnimationId is wired, always records state & plays SFX hook).
-- Returns true if the action was accepted (either no active action or inside its cancel window).
function AnimationController.play(actionKey: string, force: boolean?): boolean
	local entry = AnimationConfig.ANIMATIONS[actionKey]
	if not entry then
		return false
	end
	if not force and not AnimationController.canCancelInto(actionKey) then
		return false
	end

	cancelHitStop()
	if activeTrack and activeTrack.IsPlaying then
		local prevEntry = activeKey and AnimationConfig.ANIMATIONS[activeKey]
		local fadeOut = if prevEntry then prevEntry.fadeOutSeconds else 0.08
		pcall(function()
			activeTrack:Stop(fadeOut)
		end)
	end

	activeKey = actionKey
	activeStartedAt = os.clock()
	activeTrack = nil

	if boundAnimator then
		local track = loadTrack(boundAnimator, actionKey)
		if track then
			activeTrack = track
			pcall(function()
				track:Play(entry.fadeInSeconds, 1, 1)
			end)
		end
	end

	if entry.sfxKey then
		local parent = boundCharacter and boundCharacter:FindFirstChild("HumanoidRootPart")
		SfxController.play(entry.sfxKey, parent)
	end

	return true
end

-- Trigger a brief hit-stop freeze pulse on the currently active track (never permanently freezes).
function AnimationController.triggerHitStop(durationSeconds: number?)
	local entry = activeKey and AnimationConfig.ANIMATIONS[activeKey]
	local duration = durationSeconds or (if entry then entry.hitStopSeconds else 0)
	if duration <= 0 then
		return
	end
	cancelHitStop()
	local track = activeTrack
	if not track or not track.IsPlaying then
		return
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
end

-- Stop the currently playing action cleanly (e.g. releasing Block).
function AnimationController.stopAction(fadeOutSeconds: number?)
	cancelHitStop()
	if activeTrack and activeTrack.IsPlaying then
		local entry = activeKey and AnimationConfig.ANIMATIONS[activeKey]
		local fade = fadeOutSeconds or (if entry then entry.fadeOutSeconds else 0.08)
		pcall(function()
			activeTrack:Stop(fade)
		end)
	end
	activeTrack = nil
	activeKey = nil
	activeStartedAt = 0
end

function AnimationController.stop()
	AnimationController.unbind()
end

return AnimationController
