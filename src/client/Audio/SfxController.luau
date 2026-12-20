--!strict
--[[
	Lightweight client SFX controller reading SfxConfig.
	Features:
	- Clean no-op when a SoundId is nil or empty ("[MISSING]") so gameplay/testing never warns.
	- Per-play pitch and volume jitter for non-repetitive combat feel.
	- Priority-based ducking: higher-priority cues briefly attenuate lower-priority active voices.
	- Hard active-voice cap (SfxConfig.MAX_ACTIVE_VOICES) and full teardown in stop().
	- Presentation-only: zero remotes, zero gameplay state.
]]

local SoundService = game:GetService("SoundService")

local SfxConfig = require("./SfxConfig")

type ActiveVoice = {
	sound: Sound,
	baseVolume: number,
	priority: number,
	endsConnection: RBXScriptConnection,
	startedAt: number,
}

local SfxController = {}

local rng = Random.new()
local activeVoices: { ActiveVoice } = {}
local activeDuckPriority = 0
local activeDuckFactor = 1
local activeDuckUntil = 0
local soundFolder: Folder? = nil

local function getSoundFolder(): Folder
	local existing = soundFolder
	if existing and existing.Parent then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "CombatSfxVoices"
	folder.Parent = SoundService
	soundFolder = folder
	return folder
end

local function effectiveDuckFor(priority: number, now: number): number
	if now < activeDuckUntil and priority < activeDuckPriority then
		return activeDuckFactor
	end
	return 1
end

local function removeVoice(voice: ActiveVoice)
	voice.endsConnection:Disconnect()
	local idx = table.find(activeVoices, voice)
	if idx then
		table.remove(activeVoices, idx)
	end
	voice.sound:Destroy()
end

local function applyDucking(priority: number, factor: number, duration: number, now: number)
	if duration <= 0 or factor >= 1 then
		return
	end
	if now >= activeDuckUntil or priority >= activeDuckPriority then
		activeDuckPriority = priority
		activeDuckFactor = math.clamp(factor, 0.1, 1)
		activeDuckUntil = now + duration
	end
	for _, voice in activeVoices do
		voice.sound.Volume = voice.baseVolume * effectiveDuckFor(voice.priority, now)
	end
end

local function enforceVoiceCap()
	while #activeVoices >= SfxConfig.MAX_ACTIVE_VOICES do
		local lowestIndex = 1
		local lowest = activeVoices[1]
		for i = 2, #activeVoices do
			local candidate = activeVoices[i]
			if
				candidate.priority < lowest.priority
				or (
					candidate.priority == lowest.priority
					and candidate.startedAt < lowest.startedAt
				)
			then
				lowestIndex = i
				lowest = candidate
			end
		end
		removeVoice(activeVoices[lowestIndex])
	end
end

-- Play a configured SFX key. Optional parent attaches 3D audio to a BasePart/Attachment.
-- Returns true if a sound was started, false if skipped (unknown key or [MISSING] SoundId).
function SfxController.play(key: string, parent: Instance?): boolean
	local entry = SfxConfig.SOUNDS[key]
	if not entry or type(entry.soundId) ~= "string" or entry.soundId == "" then
		return false
	end

	local now = os.clock()
	enforceVoiceCap()

	local volumeOffset = if entry.volumeJitter > 0
		then rng:NextNumber(-entry.volumeJitter, entry.volumeJitter)
		else 0
	local pitchOffset = if entry.pitchJitter > 0
		then rng:NextNumber(-entry.pitchJitter, entry.pitchJitter)
		else 0
	local baseVolume = math.clamp(entry.volume + volumeOffset, 0, 1)
	local pitch = math.max(0.25, entry.pitch + pitchOffset)

	local sound = Instance.new("Sound")
	sound.Name = key
	sound.SoundId = entry.soundId
	sound.PlaybackSpeed = pitch
	sound.Volume = baseVolume * effectiveDuckFor(entry.priority, now)
	if entry.maxDistance and parent then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 10
		sound.RollOffMaxDistance = entry.maxDistance
	end
	sound.Parent = parent or getSoundFolder()

	local voice: ActiveVoice
	local endsConnection = sound.Ended:Connect(function()
		removeVoice(voice)
	end)
	voice = {
		sound = sound,
		baseVolume = baseVolume,
		priority = entry.priority,
		endsConnection = endsConnection,
		startedAt = now,
	}
	table.insert(activeVoices, voice)

	if entry.duckFactor then
		applyDucking(
			entry.priority,
			entry.duckFactor,
			entry.duckSeconds or SfxConfig.DEFAULT_DUCK_SECONDS,
			now
		)
	end

	sound:Play()
	return true
end

-- Stop and destroy all active SFX voices and reset ducking state.
function SfxController.stop()
	while #activeVoices > 0 do
		removeVoice(activeVoices[#activeVoices])
	end
	activeDuckPriority = 0
	activeDuckFactor = 1
	activeDuckUntil = 0
	if soundFolder then
		soundFolder:Destroy()
		soundFolder = nil
	end
end

return SfxController
