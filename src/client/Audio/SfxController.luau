--!strict
--[[
	Lightweight client SFX controller reading SfxConfig and pure SfxEngine.
	Features:
	- Clean no-op when a SoundId is nil or empty ("[MISSING]") so gameplay/testing never warns.
	- Same-frame cue deduplication (0.04 s) so Anim + VFX hooks firing FireCast together play once.
	- Per-play pitch and volume jitter, priority-based ducking, and hard 16-voice cap eviction.
	- Leak-proof voice teardown on Ended, Stopped, AND AncestryChanged (e.g. parent BasePart destroyed).
	- 3D world-point playback via playAtPosition() using a self-cleaning Terrain Attachment so
	  short-lived VFX destruction never chops off audio tails.
	- Presentation-only: zero remotes, zero gameplay state.
]]

local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")

local SfxConfig = require("./SfxConfig")
local SfxEngine = require("./SfxEngine")

type LiveVoice = {
	id: number,
	sound: Sound,
	ownedHost: Instance?, -- optional Terrain Attachment destroyed with the voice
	connections: { RBXScriptConnection },
}

local SfxController = {}

local rng = Random.new()
local engine = SfxEngine.new()
local liveVoices: { [number]: LiveVoice } = {}
local soundFolder: Folder? = nil
local warnedFailedIds: { [string]: boolean } = {}

-- Apply any non-empty temp Creator Store overrides from SfxConfig.TEMP_OVERRIDES immediately
-- while keeping AssetManifest.SOUNDS / SfxConfig.SOUNDS defaults strictly "".
do
	local nonEmpty: { [string]: unknown } = {}
	for key, id in SfxConfig.TEMP_OVERRIDES do
		if type(id) == "string" and id ~= "" then
			nonEmpty[key] = id
		end
	end
	if next(nonEmpty) ~= nil then
		SfxEngine.applyManifest(engine, nonEmpty)
	end
end

local function checkLoadFailureOnce(key: string, sound: Sound, soundId: string)
	if warnedFailedIds[soundId] then
		return
	end
	task.spawn(function()
		local ok, err = pcall(function()
			ContentProvider:PreloadAsync({ sound })
		end)
		if (not ok or not sound.IsLoaded) and not warnedFailedIds[soundId] then
			warnedFailedIds[soundId] = true
			warn(
				string.format(
					"[SfxController] Failed to load SFX '%s' (%s)%s",
					key,
					soundId,
					if err then ": " .. tostring(err) else ""
				)
			)
		end
	end)
end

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

local function destroyLiveVoice(voiceId: number)
	local live = liveVoices[voiceId]
	if not live then
		SfxEngine.release(engine, voiceId)
		return
	end
	liveVoices[voiceId] = nil
	SfxEngine.release(engine, voiceId)
	for _, conn in live.connections do
		conn:Disconnect()
	end
	table.clear(live.connections)
	if live.sound.Parent then
		live.sound:Destroy()
	end
	if live.ownedHost and live.ownedHost.Parent then
		live.ownedHost:Destroy()
	end
end

local function pruneDeadVoices()
	local deadIds: { number } = {}
	for id, live in liveVoices do
		if not live.sound:IsDescendantOf(game) then
			table.insert(deadIds, id)
		end
	end
	for _, id in deadIds do
		destroyLiveVoice(id)
	end
end

local function syncLiveVolumes()
	for _, record in engine.voices do
		local live = liveVoices[record.id]
		if live and live.sound.Parent then
			live.sound.Volume = record.effectiveVolume
		end
	end
end

local function startSound(key: string, hostParent: Instance?, ownedHost: Instance?): boolean
	pruneDeadVoices()

	local result =
		SfxEngine.acquire(engine, key, os.clock(), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1))
	if result.evictedVoiceId ~= nil then
		destroyLiveVoice(result.evictedVoiceId)
	end
	if not result.accepted or not result.voice then
		if ownedHost and ownedHost.Parent then
			ownedHost:Destroy()
		end
		return false
	end

	local record = result.voice
	local sound = Instance.new("Sound")
	sound.Name = key
	sound.SoundId = result.soundId
	sound.PlaybackSpeed = record.pitch
	sound.Volume = record.effectiveVolume
	if result.maxDistance and hostParent then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 10
		sound.RollOffMaxDistance = result.maxDistance
	end
	sound.Parent = hostParent or getSoundFolder()

	local connections: { RBXScriptConnection } = {}
	local voiceId = record.id
	table.insert(
		connections,
		sound.Ended:Connect(function()
			destroyLiveVoice(voiceId)
		end)
	)
	table.insert(
		connections,
		sound.Stopped:Connect(function()
			destroyLiveVoice(voiceId)
		end)
	)
	table.insert(
		connections,
		sound.AncestryChanged:Connect(function()
			if not sound:IsDescendantOf(game) then
				destroyLiveVoice(voiceId)
			end
		end)
	)

	liveVoices[voiceId] = {
		id = voiceId,
		sound = sound,
		ownedHost = ownedHost,
		connections = connections,
	}

	syncLiveVolumes()
	if SfxConfig.TEMP_OVERRIDES[key] == result.soundId and not sound.IsLoaded then
		checkLoadFailureOnce(key, sound, result.soundId)
	end
	sound:Play()
	return true
end

-- A cue with a reported pool and no SoundId of its own plays one of the pool's sounds (SfxConfig.POOLS): the
-- primary most of the time, an alternate for variety. A cue that has its own id keeps it.
local function bindPool(key: string)
	local entry = SfxConfig.SOUNDS[key]
	local poolDef = SfxConfig.POOLS[key]
	if not poolDef or not entry or entry.soundId ~= "" or SfxConfig.TEMP_OVERRIDES[key] ~= nil then
		return
	end
	local id = SfxConfig.pickFromPool(poolDef, rng:NextNumber(), rng:NextNumber())
	if
		key == "BlockParry"
		and SfxConfig.PARRY_MEME_ENABLED
		and rng:NextNumber() < 1 / (#poolDef.alternates + 2)
	then
		id = SfxConfig.PARRY_MEME_ID
	end
	SfxEngine.applyManifest(engine, { [key] = id })
end

-- Play a configured SFX key. Optional parent attaches 3D audio to a BasePart/Attachment.
-- Returns true if a sound was started, false if skipped (unknown key, [MISSING] ID, or deduped).
function SfxController.play(key: string, parent: Instance?): boolean
	bindPool(key)
	return startSound(key, parent, nil)
end

-- Play a 3D positional SFX at a world Vector3 using a self-cleaning Terrain Attachment, so
-- destroying a short-lived VFX projectile/eruption never chops off the sound tail.
function SfxController.playAtPosition(key: string, worldPosition: Vector3): boolean
	bindPool(key)
	local terrain = workspace.Terrain
	if not terrain then
		return startSound(key, nil, nil)
	end
	-- Avoid creating an Attachment if the SoundId is currently [MISSING] ("")
	if SfxEngine.resolveSoundId(engine, key) == "" then
		return false
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "SfxPoint_" .. key
	attachment.WorldPosition = worldPosition
	attachment.Parent = terrain
	return startSound(key, attachment, attachment)
end

function SfxController.getActiveVoiceCount(): number
	pruneDeadVoices()
	return #engine.voices
end

-- Bulk-bind { [sfxKey]: "rbxassetid://..." | "" } overrides at runtime.
function SfxController.applyManifest(manifest: { [string]: unknown }): (number, { string })
	return SfxEngine.applyManifest(engine, manifest)
end

-- Stop and destroy all active SFX voices, owned attachments, and ducking state.
function SfxController.stop()
	local ids: { number } = {}
	for id in liveVoices do
		table.insert(ids, id)
	end
	for _, id in ids do
		destroyLiveVoice(id)
	end
	SfxEngine.reset(engine)
	if soundFolder then
		soundFolder:Destroy()
		soundFolder = nil
	end
end

return SfxController
