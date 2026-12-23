--!strict
--[[
	Lightweight client SFX controller reading SfxConfig and pure SfxEngine.
	Features:
	- Clean no-op when a SoundId is nil or empty ("[MISSING]") so gameplay/testing never warns.
	- Same-frame cue deduplication (0.04 s) so Anim + VFX hooks firing FireCast together play once.
	- Per-play pitch and volume jitter, priority-based ducking, and hard voice cap eviction (SfxConfig.MAX_ACTIVE_VOICES).
	- A Sound that has its recording already is taken from Audio/VoicePool and given back, so nothing waits to be loaded.
	- An Awakening's cues and a land's are scores (SfxConfig.SCORES): several recordings on one bus of their own, one voice.
	- Every play is its own Sound instance, so playing a cue again (or picking a different sound from its
	  reported pool) never touches one that is still sounding. A voice ends on Ended, Stopped, AND
	  AncestryChanged (e.g. parent BasePart destroyed), and a Sound that never loads (a private, moderated or
	  non-audio id) is dropped after SfxConfig.LOAD_TIMEOUT_SECONDS, so a bad id cannot hold a slot.
	- A duck is lifted by the clock, not by the next sound: when it runs out, every voice goes back to its volume.
	- What a fighter does sounds from the part of the body that does it: at() hangs the sound on a point of the character
	  (Feedback/Rig), so it moves with the hand or the foot. What happens to a PLACE is playAtPosition(), on a
	  self-cleaning Terrain Attachment, so short-lived VFX destruction never chops off audio tails.
	- A play may name a `channel`: one voice at a time, the next takes it over. Every fighter's steps have one.
	- Each voice goes to the mixer group of what it is and whose (SfxConfig.groupOf, Audio/Mixer).
	- Presentation-only: zero remotes, zero gameplay state.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Ms = require(ReplicatedStorage.Shared.Ms)

local AwakeningScore = require("./AwakeningScore")
local Mixer = require("./Mixer")
local Rig = require("../Feedback/Rig")
local SfxConfig = require("./SfxConfig")
local SfxEngine = require("./SfxEngine")
local VoicePool = require("./VoicePool")

local LOOP_IN_MS = 350
local HANDOVER_MS = 45 -- how long a voice takes to leave its channel to the next
local NEAR = 45 -- studs from the camera within which another fighter counts as part of this fight

-- `channel`: at most one voice of that name sounds. `owner`: the fighter it comes from, when it does not hang on one.
export type Shape = { pitch: number?, volume: number?, channel: string?, owner: Model? }

type LiveVoice = {
	id: number,
	key: string,
	sound: Sound,
	ownedHost: Instance?, -- optional Terrain Attachment destroyed with the voice
	connections: { RBXScriptConnection },
	channel: string?,
	-- a score's: its bus, whose volume is the voice's, and the layers beside `sound`
	bus: SoundGroup?,
	layers: { Sound }?,
}

local SfxController = {}

local rng = Random.new()
local engine = SfxEngine.new()
local liveVoices: { [number]: LiveVoice } = {}
local channels: { [string]: number } = {} -- the voice each channel holds
local gliding: { [number]: { Tween } } = {} -- what still moves of each voice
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

local function warnLoadFailureOnce(key: string, soundId: string)
	if warnedFailedIds[soundId] then
		return
	end
	warnedFailedIds[soundId] = true
	warn(string.format("[SfxController] SFX '%s' (%s) did not load; dropped", key, soundId))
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

-- Moves something of a voice. It stops with the voice: a Sound that is given back and taken again must not be turned down
-- by the last blow's fade.
local function glide(
	voiceId: number,
	what: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?
)
	local tween = TweenService:Create(what, TweenInfo.new(seconds, style), goal)
	local list = gliding[voiceId] or {}
	gliding[voiceId] = list
	table.insert(list, tween)
	tween:Play()
end

-- `lost`: the body it hung on is going, and takes the Sound with it.
local function destroyLiveVoice(voiceId: number, lost: boolean?)
	local live = liveVoices[voiceId]
	if not live then
		SfxEngine.release(engine, voiceId)
		return
	end
	liveVoices[voiceId] = nil
	local moving = gliding[voiceId]
	if moving then
		gliding[voiceId] = nil
		for _, tween in moving do
			tween:Cancel()
		end
	end
	if live.channel and channels[live.channel] == voiceId then
		channels[live.channel] = nil
	end
	SfxEngine.release(engine, voiceId)
	for _, conn in live.connections do
		conn:Disconnect()
	end
	table.clear(live.connections)
	local function let(sound: Sound)
		if lost == true or sound.Parent == nil then
			sound:Destroy()
		else
			VoicePool.give(sound)
		end
	end
	if live.layers then
		for _, layer in live.layers do
			let(layer)
		end
	end
	let(live.sound)
	if live.bus then
		live.bus:Destroy()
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
		destroyLiveVoice(id, true)
	end
end

local function syncLiveVolumes()
	for _, record in engine.voices do
		local live = liveVoices[record.id]
		if live and live.bus then
			live.bus.Volume = record.effectiveVolume
		elseif live and live.sound.Parent then
			live.sound.Volume = record.effectiveVolume
		end
	end
end

-- Lifts a duck when it runs out: SfxEngine only recomputes volumes when told the time, and nothing else
-- would tell it until the next cue, so a long roar ducked by an impact would stay quiet for its whole length.
local function scheduleDuckRelease()
	local remaining = engine.duckUntil - os.clock()
	if remaining <= 0 then
		return
	end
	task.delay(remaining + 0.02, function()
		SfxEngine.step(engine, os.clock())
		syncLiveVolumes()
	end)
end

-- Release a voice's slot now and let its sound fade away.
local function fadeOut(voiceId: number, seconds: number)
	local live = liveVoices[voiceId]
	if not live then
		return
	end
	SfxEngine.release(engine, voiceId) -- no duck or volume sync may bring it back while it fades
	if seconds > 0 and live.sound.Parent then
		glide(voiceId, live.bus or live.sound, seconds, { Volume = 0 })
		task.delay(seconds, destroyLiveVoice, voiceId)
	else
		destroyLiveVoice(voiceId)
	end
end

-- Whose sound this is: the fighter it was given to, or the one it hangs on.
local function whose(host: Instance?, owner: Model?): SfxConfig.Whose?
	local body = owner
	if body == nil and host then
		body = host:FindFirstAncestorOfClass("Model")
	end
	if body == nil then
		return nil
	end
	if body == Players.LocalPlayer.Character then
		return "mine"
	end
	local root = body:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if not (root and root:IsA("BasePart") and camera) then
		return nil
	end
	return if (root.Position - camera.CFrame.Position).Magnitude < NEAR then "theirs" else "distant"
end

-- A sound that lasts as long as what makes it: looped, on a point of a body, faded in, and faded out by `stop`. It is no
-- voice of the engine's: it neither counts against the others nor gives way to them. nil when the cue has no sound.
export type Loop = { sound: Sound, stop: (seconds: number) -> () }
function SfxController.loop(character: Model, limb: string, key: string): Loop?
	local point = Rig.point(character, limb)
	return if point then SfxController.loopOn(point, key, character) else nil
end

-- The same on anything in the world: a part, a point. `owner` is whose it is, when it is somebody's.
function SfxController.loopOn(point: Instance, key: string, owner: Model?): Loop?
	local entry = SfxConfig.SOUNDS[key]
	local id, pitch, volume = SfxController.resolve(key)
	if entry == nil or id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = key
	sound.SoundId = id
	sound.Looped = true
	sound.PlaybackSpeed = entry.pitch * pitch
	sound.Volume = 0
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = entry.maxDistance or 80
	sound.SoundGroup = Mixer.group(SfxConfig.groupOf(key, whose(point, owner)))
	sound.Parent = point
	sound:Play()
	TweenService
		:Create(sound, TweenInfo.new(Ms.seconds(LOOP_IN_MS)), { Volume = entry.volume * volume })
		:Play()
	return {
		sound = sound,
		stop = function(seconds)
			if sound.Parent then
				local fade = TweenService:Create(sound, TweenInfo.new(seconds), { Volume = 0 })
				fade.Completed:Once(function()
					sound:Destroy()
				end)
				fade:Play()
			end
		end,
	}
end

function SfxController.stopChannel(channel: string)
	local held = channels[channel]
	if held then
		channels[channel] = nil
		fadeOut(held, Ms.seconds(HANDOVER_MS))
	end
end

-- One layer of a score, on its bus: struck or swelled, held, and let go.
local function layer(
	voiceId: number,
	host: Instance,
	bus: SoundGroup,
	key: string,
	part: AwakeningScore.Layer
): (Sound, () -> ())
	local sound = VoicePool.take(SfxConfig.RECORDINGS[part.from][part.take])
	sound.Name = key
	sound.SoundGroup = bus
	sound.Looped = part.loop == true
	sound.PlaybackSpeed = part.pitch
	local swell = Ms.seconds(part.swellMs or 0)
	sound.Volume = if swell > 0 then 0 else part.volume
	if part.buzz then
		local tremble = Instance.new("TremoloSoundEffect")
		tremble.Frequency = part.buzz
		tremble.Depth = 0.85
		tremble.Duty = 0.5
		tremble.Parent = sound
	end
	if part.grit then
		local grit = Instance.new("DistortionSoundEffect")
		grit.Level = part.grit
		grit.Parent = sound
	end
	sound.Parent = host
	local function on()
		sound:Play()
		if swell > 0 then
			glide(voiceId, sound, swell, { Volume = part.volume }, Enum.EasingStyle.Sine)
		end
		local whole = AwakeningScore.ends(part) - (part.waitMs or 0)
		if part.to then
			glide(
				voiceId,
				sound,
				Ms.seconds(whole),
				{ PlaybackSpeed = part.to },
				Enum.EasingStyle.Sine
			)
		end
	end
	return sound, on
end

-- A whole score as one voice. It is over by the clock, not when its first recording ends.
local function startScore(
	key: string,
	score: AwakeningScore.Score,
	record: SfxEngine.VoiceRecord,
	host: Instance,
	ownedHost: Instance?,
	maxDistance: number?,
	shape: Shape?
)
	local bus = Instance.new("SoundGroup")
	bus.Name = key
	bus.Volume = record.effectiveVolume
	bus.Parent =
		Mixer.group(SfxConfig.groupOf(key, whose(host, if shape then shape.owner else nil)))
	local tone = Instance.new("EqualizerSoundEffect")
	tone.LowGain, tone.MidGain, tone.HighGain = score.low, score.mid, score.high
	tone.Parent = bus
	if score.room then
		local room = Instance.new("ReverbSoundEffect")
		room.DecayTime = score.room.seconds
		room.WetLevel = score.room.wet
		room.DryLevel = 0
		room.Parent = bus
	end
	local voiceId = record.id
	local sounds: { Sound } = {}
	for _, part in score.layers do
		local sound, on = layer(voiceId, host, bus, key, part)
		if maxDistance then
			sound.RollOffMode = Enum.RollOffMode.InverseTapered
			sound.RollOffMinDistance = 12
			sound.RollOffMaxDistance = maxDistance
		end
		table.insert(sounds, sound)
		local function still(work: () -> ()): () -> ()
			return function()
				local live = liveVoices[voiceId]
				if live and live.bus == bus and sound.Parent then
					work()
				end
			end
		end
		local decay = Ms.seconds(part.decayMs)
		task.delay(
			Ms.seconds(AwakeningScore.ends(part)) - decay,
			still(function()
				glide(voiceId, sound, decay, { Volume = 0 })
			end)
		)
		if part.waitMs then
			task.delay(Ms.seconds(part.waitMs), still(on))
		else
			on() -- in this very frame
		end
	end
	local first = table.remove(sounds, 1) :: Sound
	local channel = if shape then shape.channel else nil
	liveVoices[voiceId] = {
		id = voiceId,
		key = key,
		sound = first,
		ownedHost = ownedHost,
		connections = {
			first.Destroying:Once(function()
				destroyLiveVoice(voiceId, true)
			end),
		},
		channel = channel,
		bus = bus,
		layers = sounds,
	}
	if channel then
		channels[channel] = voiceId
	end
	task.delay(Ms.seconds(AwakeningScore.length(score)) + 0.05, function()
		destroyLiveVoice(voiceId)
	end)
end

local function startSound(
	key: string,
	hostParent: Instance?,
	ownedHost: Instance?,
	shape: Shape?
): boolean
	pruneDeadVoices()
	local channel = if shape then shape.channel else nil
	if channel then
		SfxController.stopChannel(channel)
	end

	local result = SfxEngine.acquire(
		engine,
		key,
		os.clock(),
		rng:NextNumber(-1, 1),
		rng:NextNumber(-1, 1),
		rng:NextNumber(),
		rng:NextNumber(),
		if shape then { pitch = shape.pitch, volume = shape.volume } else nil
	)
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
	local soundId = result.soundId
	local score = if engine.overrides[key] == nil and SfxConfig.SOUNDS[key].soundId == ""
		then SfxConfig.SCORES[key]
		else nil
	if score then
		startScore(
			key,
			score,
			record,
			hostParent or getSoundFolder(),
			ownedHost,
			if hostParent then result.maxDistance else nil,
			shape
		)
		syncLiveVolumes()
		scheduleDuckRelease()
		return true
	end
	local sound = VoicePool.take(soundId)
	sound.Name = key
	sound.PlaybackSpeed = record.pitch
	sound.Volume = record.effectiveVolume
	sound.SoundGroup =
		Mixer.group(SfxConfig.groupOf(key, whose(hostParent, if shape then shape.owner else nil)))
	if result.maxDistance and hostParent then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 8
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
				destroyLiveVoice(voiceId, true)
			end
		end)
	)

	-- the body it hung on is gone: respawned, left, or let go
	table.insert(
		connections,
		sound.Destroying:Once(function()
			destroyLiveVoice(voiceId, true)
		end)
	)

	liveVoices[voiceId] = {
		id = voiceId,
		key = key,
		sound = sound,
		ownedHost = ownedHost,
		connections = connections,
		channel = channel,
	}
	if channel then
		channels[channel] = voiceId
	end

	syncLiveVolumes()
	scheduleDuckRelease()
	task.delay(SfxConfig.LOAD_TIMEOUT_SECONDS, function()
		local live = liveVoices[voiceId]
		if live and live.sound == sound and not sound.IsLoaded then
			warnLoadFailureOnce(key, soundId)
			destroyLiveVoice(voiceId)
		end
	end)
	local trimMs = result.trimMs
	if trimMs then
		task.delay(Ms.seconds(trimMs), function()
			local live = liveVoices[voiceId]
			if live and live.sound == sound then
				fadeOut(voiceId, Ms.seconds(SfxConfig.TRIM_FADE_MS))
			end
		end)
	end
	sound:Play()
	return true
end

-- Play a configured SFX key. Optional parent attaches 3D audio to a BasePart/Attachment.
-- Returns true if a sound was started, false if skipped (unknown key, [MISSING] ID, deduped, or a full house
-- of louder sounds). A cue with a reported pool and no SoundId of its own plays one of the pool's sounds.
function SfxController.play(key: string, parent: Instance?, shape: Shape?): boolean
	return startSound(key, parent, nil, shape)
end

-- Play an SFX on a fighter, from the part of the body that makes it: `limb` is a point of Feedback/Rig, or nil for the one
-- the cue usually comes from (SfxConfig.LIMBS). A body without that part sounds from its middle.
function SfxController.at(character: Model, limb: string?, key: string, shape: Shape?): boolean
	local point = Rig.point(character, limb or SfxConfig.LIMBS[key] or "Chest")
		or Rig.point(character, "Root")
	if point == nil then
		return false
	end
	return startSound(key, point, nil, shape)
end

-- Play a 3D positional SFX at a world Vector3 using a self-cleaning Terrain Attachment, so
-- destroying a short-lived VFX projectile/eruption never chops off the sound tail.
function SfxController.playAtPosition(key: string, worldPosition: Vector3, shape: Shape?): boolean
	local terrain = workspace.Terrain
	if not terrain then
		return startSound(key, nil, nil, shape)
	end
	-- Avoid creating an Attachment if the SoundId is currently [MISSING] ("")
	if (SfxEngine.resolveSoundId(engine, key)) == "" then
		return false
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "SfxPoint_" .. key
	attachment.WorldPosition = worldPosition
	attachment.Parent = terrain
	return startSound(key, attachment, attachment, shape)
end

-- Fade out and remove every voice of `key` now playing (a wind that must end when the dive does).
function SfxController.stopCue(key: string, fadeSeconds: number?)
	local fade = math.clamp(fadeSeconds or 0.25, 0, 2)
	local ids: { number } = {}
	for id, live in liveVoices do
		if live.key == key then
			table.insert(ids, id)
		end
	end
	for _, id in ids do
		fadeOut(id, fade)
	end
end

-- What a cue would play now, for a bed that loops it: its id ("" for none) and the pitch and volume its pool shapes.
function SfxController.resolve(key: string): (string, number, number)
	local id, pool = SfxEngine.resolveSoundId(engine, key)
	return id, if pool then pool.pitchScale else 1, if pool then pool.volumeScale else 1
end

function SfxController.getActiveVoiceCount(): number
	pruneDeadVoices()
	return #engine.voices
end

-- Loads every recording there is, behind the player's back (Audio/VoicePool).
function SfxController.warm()
	VoicePool.warm(SfxConfig.recordings(engine.overrides))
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
	table.clear(channels)
	SfxEngine.reset(engine)
	if soundFolder then
		soundFolder:Destroy()
		soundFolder = nil
	end
end

return SfxController
