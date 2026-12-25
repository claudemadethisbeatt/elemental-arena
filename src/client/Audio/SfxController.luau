--!strict
--[[
	Lightweight client SFX controller reading SfxConfig and pure SfxEngine.
	Features:
	- Clean no-op when a SoundId is nil or empty ("[MISSING]") so gameplay/testing never warns.
	- Same-frame cue deduplication (0.04 s) so Anim + VFX hooks firing FireCast together play once.
	- Per-play pitch and volume jitter, priority-based ducking, and hard voice caps by cue, by category and in all
	  (Audio/SfxEngine): the voice that has to go fades over HANDOVER_MS, it is never chopped.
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
	- Every voice of a fighter holds a slot of that fighter's: the `channel` the play names, or else its cue. A slot holds
	  one voice, and the next takes it over, so asking again never stacks. A voice id is never used twice, which makes it
	  the slot's generation: whatever was put off for later (a trim, a layer of a score, a fade) asks `current` first and
	  does nothing for a voice that has been replaced, stopped or is already fading.
	- What a body made ends with the body: when it leaves the game, everything it hung, owned or held goes (stopBody).
	- Held sounds (loop, loopOn) are kept here too: one of a cue on one point, SfxConfig.LOOPS_OF_CUE of a cue and
	  LOOPS_MOST at once. And of voices that are fading there are FADING_MOST, or the oldest is cut.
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
local HANDOVER_MS = 45 -- how long a voice takes to leave its slot to the next
local SCORE_HANDOVER_MS = 180 -- the same to a score, which is no blow: the two pass into one another
local GONE_MS = 120 -- how long what a body leaves behind takes to go
local BUZZ_DEPTH = 0.5
local NEAR = 45 -- studs from the camera within which another fighter counts as part of this fight

-- `channel`: at most one voice of that name sounds from one body (or, without a body, at all). `owner`: the fighter it
-- comes from, when it does not hang on one. `id`: a recording of its own in place of the cue's.
export type Shape = {
	pitch: number?,
	volume: number?,
	channel: string?,
	owner: Model?,
	id: string?,
}

type LiveVoice = {
	id: number,
	key: string,
	sound: Sound,
	ownedHost: Instance?, -- optional Terrain Attachment destroyed with the voice
	connections: { RBXScriptConnection },
	body: Model?, -- whose it is
	slot: string?, -- what it holds of that body's, or of the screen's
	ending: boolean, -- fading: no longer counted, and nothing may touch it again
	-- a score's: its bus, whose volume is the voice's, and the layers beside `sound`
	bus: SoundGroup?,
	layers: { Sound }?,
}

local SfxController = {}

local rng = Random.new()
local engine = SfxEngine.new()
local liveVoices: { [number]: LiveVoice } = {}
local fading: { number } = {} -- the voices on their way out, the oldest first
local SCREEN = table.freeze({}) -- whose the slots of no body are
local slots: { [any]: { [string]: number } } = {} -- the voice in each slot of each body
local leaving: { [Model]: RBXScriptConnection } = {} -- for the bodies that have slots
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

-- The voice of this id, if it still is what it was started as.
local function current(voiceId: number, sound: Sound?): LiveVoice?
	local live = liveVoices[voiceId]
	if live and not live.ending and (sound == nil or live.sound == sound) then
		return live
	end
	return nil
end

local function holder(body: Model?, slot: string): number?
	local own = slots[body or SCREEN]
	return if own then own[slot] else nil
end

local function vacate(live: LiveVoice)
	local own = slots[live.body or SCREEN]
	if own and live.slot and own[live.slot] == live.id then
		own[live.slot] = nil
	end
end

-- The body a sound comes from: the fighter it was given to, or the one it hangs on.
local function bodyOf(host: Instance?, owner: Model?): Model?
	return owner or (if host then host:FindFirstAncestorOfClass("Model") else nil)
end

-- `lost`: the body it hung on is going, and takes the Sound with it.
local function destroyLiveVoice(voiceId: number, lost: boolean?)
	local live = liveVoices[voiceId]
	if not live then
		SfxEngine.release(engine, voiceId)
		return
	end
	liveVoices[voiceId] = nil
	local out = table.find(fading, voiceId)
	if out then
		table.remove(fading, out)
	end
	local moving = gliding[voiceId]
	if moving then
		gliding[voiceId] = nil
		for _, tween in moving do
			tween:Cancel()
		end
	end
	vacate(live)
	SfxEngine.release(engine, voiceId)
	for _, conn in live.connections do
		conn:Disconnect()
	end
	table.clear(live.connections)
	local function let(sound: Sound)
		if lost == true or sound.Parent == nil then
			VoicePool.drop(sound)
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

-- Release a voice's slot now and let its sound fade away. A voice that already does goes on doing so.
local function fadeOut(voiceId: number, seconds: number)
	local live = current(voiceId)
	if not live then
		return
	end
	live.ending = true
	vacate(live)
	SfxEngine.release(engine, voiceId) -- no duck or volume sync may bring it back while it fades
	if seconds > 0 and live.sound.Parent then
		glide(voiceId, live.bus or live.sound, seconds, { Volume = 0 })
		table.insert(fading, voiceId)
		if #fading > SfxConfig.FADING_MOST then
			destroyLiveVoice(fading[1])
		end
		task.delay(seconds, destroyLiveVoice, voiceId)
	else
		destroyLiveVoice(voiceId)
	end
end

-- Whose sound this is.
local function whose(host: Instance?, owner: Model?): SfxConfig.Whose?
	local body = bodyOf(host, owner)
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
-- voice of the engine's: it neither counts against the one-shots nor gives way to them, but there is one of a cue on one
-- point, and past SfxConfig.LOOPS_OF_CUE of its cue, or LOOPS_MOST in all, the least important, oldest one ends. nil when
-- the cue has no sound, or no room. `tune` makes it louder and higher than it began, by these factors, once it is in.
export type Loop = {
	sound: Sound,
	stop: (seconds: number) -> (),
	tune: (volume: number, pitch: number) -> (),
}
type Held = {
	sound: Sound,
	key: string,
	point: Instance,
	body: Model?,
	rank: number,
	rise: Tween,
	gone: RBXScriptConnection,
}
local held: { [number]: Held } = {}
local fadingLoops: { Sound } = {} -- on their way out, the oldest first
local loopsMade = 0 -- also the generation of a loop: a stop that comes late, or twice, finds nothing

local function endLoop(loopId: number, seconds: number)
	local loop = held[loopId]
	if not loop then
		return
	end
	held[loopId] = nil
	loop.gone:Disconnect()
	loop.rise:Cancel()
	local sound = loop.sound
	if seconds <= 0 or sound.Parent == nil then
		sound:Destroy()
		return
	end
	TweenService:Create(sound, TweenInfo.new(seconds), { Volume = 0 }):Play()
	local function gone()
		local place = table.find(fadingLoops, sound)
		if place then
			table.remove(fadingLoops, place)
			sound:Destroy()
		end
	end
	table.insert(fadingLoops, sound)
	if #fadingLoops > SfxConfig.LOOPS_OF_CUE then
		local oldest = fadingLoops[1]
		table.remove(fadingLoops, 1)
		oldest:Destroy()
	end
	task.delay(seconds, gone)
end

-- Makes room for a loop of `key` on `point`; false when every one there is matters more.
local function roomForLoop(key: string, point: Instance, rank: number): boolean
	for id, loop in held do
		if loop.key == key and loop.point == point then
			endLoop(id, Ms.seconds(HANDOVER_MS))
			return true
		end
	end
	local function room(most: number, ofCue: boolean): boolean
		local count, lowest = 0, nil :: number?
		for id, loop in held do
			if ofCue and loop.key ~= key then
				continue
			end
			count += 1
			local least = if lowest then held[lowest] else nil
			if
				least == nil
				or loop.rank < least.rank
				or (loop.rank == least.rank and id < (lowest :: number))
			then
				lowest = id
			end
		end
		if count < most or lowest == nil then
			return true
		elseif held[lowest].rank > rank then
			return false
		end
		endLoop(lowest, Ms.seconds(HANDOVER_MS))
		return true
	end
	return room(SfxConfig.LOOPS_OF_CUE, true) and room(SfxConfig.LOOPS_MOST, false)
end

function SfxController.loop(character: Model, limb: string, key: string, shape: Shape?): Loop?
	local point = Rig.point(character, limb)
	return if point then SfxController.loopOn(point, key, character, shape) else nil
end

-- The same on anything in the world: a part, a point. `owner` is whose it is, when it is somebody's.
function SfxController.loopOn(point: Instance, key: string, owner: Model?, shape: Shape?): Loop?
	local entry = SfxConfig.SOUNDS[key]
	local id, pitch, volume = SfxController.resolve(key)
	if shape then
		id = shape.id or id
		pitch *= shape.pitch or 1
		volume *= shape.volume or 1
	end
	local near: SfxConfig.Whose? = whose(point, owner)
	if entry == nil or id == "" then
		return nil
	end
	local rank = entry.priority + (if near then SfxConfig.NEARNESS[near] else 0)
	if not roomForLoop(key, point, rank) then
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
	sound.SoundGroup = Mixer.group(SfxConfig.groupOf(key, near))
	sound.Parent = point
	local full, speed = entry.volume * volume, sound.PlaybackSpeed
	local risen = os.clock() + Ms.seconds(LOOP_IN_MS)
	sound:Play()
	local rise =
		TweenService:Create(sound, TweenInfo.new(Ms.seconds(LOOP_IN_MS)), { Volume = full })
	rise:Play()
	loopsMade += 1
	local loopId = loopsMade
	held[loopId] = {
		sound = sound,
		key = key,
		point = point,
		body = bodyOf(point, owner),
		rank = rank,
		rise = rise,
		gone = sound.AncestryChanged:Connect(function()
			if not sound:IsDescendantOf(game) then
				endLoop(loopId, 0)
			end
		end),
	}
	return {
		sound = sound,
		stop = function(seconds)
			endLoop(loopId, seconds)
		end,
		tune = function(louder, higher)
			if held[loopId] and os.clock() >= risen then
				sound.Volume = full * louder
				sound.PlaybackSpeed = speed * higher
			end
		end,
	}
end

-- Ends what a channel holds: `body`'s, or the screen's own.
function SfxController.stopChannel(channel: string, body: Model?, fadeSeconds: number?)
	local voiceId = holder(body, channel)
	if voiceId then
		fadeOut(voiceId, fadeSeconds or Ms.seconds(HANDOVER_MS))
	end
end

function SfxController.holds(channel: string, body: Model?): boolean
	return holder(body, channel) ~= nil
end

-- Ends everything a body makes: what hangs on it, what it left somewhere, what it holds.
function SfxController.stopBody(body: Model, fadeSeconds: number?)
	local fade = fadeSeconds or Ms.seconds(GONE_MS)
	local ids: { number } = {}
	for id, live in liveVoices do
		if live.body == body then
			table.insert(ids, id)
		end
	end
	for _, id in ids do
		fadeOut(id, fade)
	end
	table.clear(ids)
	for id, loop in held do
		if loop.body == body then
			table.insert(ids, id)
		end
	end
	for _, id in ids do
		endLoop(id, fade)
	end
end

-- Gives the slot to a voice. The first one of a body also sees to it that the body's sounds go when it does.
local function occupy(live: LiveVoice)
	local slot, body = live.slot, live.body
	if slot == nil then
		return
	end
	local whom: any = body or SCREEN
	slots[whom] = slots[whom] or {}
	slots[whom][slot] = live.id
	if body and not leaving[body] then
		leaving[body] = body.AncestryChanged:Connect(function()
			if body:IsDescendantOf(game) then
				return
			end
			SfxController.stopBody(body)
			slots[body] = nil
			leaving[body]:Disconnect()
			leaving[body] = nil
		end)
	end
end

-- The Sound of a voice was taken out of the game: the body it hung on respawned, left, or was let go.
local function whenLost(voiceId: number, sound: Sound): { RBXScriptConnection }
	return {
		sound.AncestryChanged:Connect(function()
			if not sound:IsDescendantOf(game) then
				destroyLiveVoice(voiceId, true)
			end
		end),
		sound.Destroying:Once(function()
			destroyLiveVoice(voiceId, true)
		end),
	}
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
		tremble.Depth = BUZZ_DEPTH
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
	body: Model?,
	slot: string?
)
	local bus = Instance.new("SoundGroup")
	bus.Name = key
	bus.Volume = record.effectiveVolume
	bus.Parent = Mixer.group(SfxConfig.groupOf(key, whose(host, body)))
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
				if current(voiceId) and sound.Parent then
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
	local live: LiveVoice = {
		id = voiceId,
		key = key,
		sound = first,
		ownedHost = ownedHost,
		connections = whenLost(voiceId, first),
		body = body,
		slot = slot,
		ending = false,
		bus = bus,
		layers = sounds,
	}
	liveVoices[voiceId] = live
	occupy(live)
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
	local body = bodyOf(hostParent, if shape then shape.owner else nil)
	local slot = (if shape then shape.channel else nil) or (if body then key else nil)
	if body and not body:IsDescendantOf(game) then
		slot = nil -- it is gone already: nobody would ever clear its slots
	end

	local near: SfxConfig.Whose? = whose(hostParent, body)
	local result = SfxEngine.acquire(
		engine,
		key,
		os.clock(),
		rng:NextNumber(-1, 1),
		rng:NextNumber(-1, 1),
		rng:NextNumber(),
		rng:NextNumber(),
		{
			pitch = if shape then shape.pitch else nil,
			volume = if shape then shape.volume else nil,
			replaces = if slot then holder(body, slot) else nil,
			body = body,
			whose = near,
			id = if shape then shape.id else nil,
		}
	)
	local score = if engine.overrides[key] == nil
			and (shape == nil or shape.id == nil)
			and result.accepted
			and SfxConfig.SOUNDS[key].soundId == ""
		then SfxConfig.SCORES[key]
		else nil
	if result.evictedVoiceId ~= nil then
		fadeOut(result.evictedVoiceId, Ms.seconds(if score then SCORE_HANDOVER_MS else HANDOVER_MS))
	end
	if not result.accepted or not result.voice then
		if ownedHost and ownedHost.Parent then
			ownedHost:Destroy()
		end
		return false
	end

	local record = result.voice
	local soundId = result.soundId
	if score then
		startScore(
			key,
			score,
			record,
			hostParent or getSoundFolder(),
			ownedHost,
			if hostParent then result.maxDistance else nil,
			body,
			slot
		)
		syncLiveVolumes()
		scheduleDuckRelease()
		return true
	end
	local sound = VoicePool.take(soundId)
	sound.Name = key
	sound.PlaybackSpeed = record.pitch
	sound.Volume = record.effectiveVolume
	sound.SoundGroup = Mixer.group(SfxConfig.groupOf(key, near))
	if result.maxDistance and hostParent then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 8
		sound.RollOffMaxDistance = result.maxDistance
	end
	sound.Parent = hostParent or getSoundFolder()

	local voiceId = record.id
	local connections = whenLost(voiceId, sound)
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
	local live: LiveVoice = {
		id = voiceId,
		key = key,
		sound = sound,
		ownedHost = ownedHost,
		connections = connections,
		body = body,
		slot = slot,
		ending = false,
	}
	liveVoices[voiceId] = live
	occupy(live)

	syncLiveVolumes()
	scheduleDuckRelease()
	task.delay(SfxConfig.LOAD_TIMEOUT_SECONDS, function()
		if current(voiceId, sound) and not sound.IsLoaded then
			warnLoadFailureOnce(key, soundId)
			destroyLiveVoice(voiceId)
		end
	end)
	task.delay(Ms.seconds(result.trimMs or SfxConfig.LONGEST_MS), function()
		if current(voiceId, sound) then
			fadeOut(voiceId, Ms.seconds(SfxConfig.TRIM_FADE_MS))
		end
	end)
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

-- How many held sounds there are.
function SfxController.getLoopCount(): number
	local count = 0
	for _ in held do
		count += 1
	end
	return count
end

-- Stop and destroy all active SFX voices, held sounds, owned attachments, and ducking state.
function SfxController.stop()
	local ids: { number } = {}
	for id in liveVoices do
		table.insert(ids, id)
	end
	for _, id in ids do
		destroyLiveVoice(id)
	end
	table.clear(ids)
	for id in held do
		table.insert(ids, id)
	end
	for _, id in ids do
		endLoop(id, 0)
	end
	for _, connection in leaving do
		connection:Disconnect()
	end
	table.clear(leaving)
	table.clear(slots)
	SfxEngine.reset(engine)
	if soundFolder then
		soundFolder:Destroy()
		soundFolder = nil
	end
end

return SfxController
