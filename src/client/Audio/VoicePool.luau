--!strict
--[[
	Sounds that are ready before they are wanted. The first time a recording is heard Roblox has to fetch and decode it, and
	the blow it belongs to is long over by then. So at the start every recording the game can play is loaded once, those of
	the Awakenings first, and each keeps a Sound that has it: a play takes that one, and gives it back when it is over.

	A Sound is lent: `take` hands it out, and exactly one `give` or `drop` ends that. A second one does nothing, so no
	Sound can ever be lent to two voices at once, and `lent` says how many are out: none, when the game is quiet.

	Nothing waits for it. A cue asked for while its recording is still coming is started as always, and is heard as soon
	as it is there.
]]

local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")

export type State = { ready: number, all: number, done: boolean }

local VoicePool = {}

local IDLE_EACH = 3 -- Sounds kept for one recording
local IDLE_MOST = 110
local BATCH = 6 -- loaded at once: the first of them are usable while the rest still come

local idle: { [string]: { Sound } } = {}
local count = 0
local out: { [Sound]: true } = {} -- lent now
local lentNow = 0
local folder: Folder? = nil
local state: State = { ready = 0, all = 0, done = false }
local warming = false
local listeners: { (State) -> () } = {}

local function home(): Folder
	local known = folder
	if known and known.Parent then
		return known
	end
	local made = Instance.new("Folder")
	made.Name = "WarmSounds"
	made.Parent = SoundService
	folder = made
	return made
end

local function lend(sound: Sound): Sound
	out[sound] = true
	lentNow += 1
	return sound
end

-- Whether it was out at all; it no longer is.
local function returned(sound: Sound): boolean
	if not out[sound] then
		return false
	end
	out[sound] = nil
	lentNow -= 1
	return true
end

-- A Sound that has this recording, if one is free: the one that has rested longest, so that what its last voice still
-- has to say (a queued Stopped) is not taken for the next one's. Else a new one.
function VoicePool.take(id: string): Sound
	local list = idle[id]
	while list and #list > 0 do
		local sound = table.remove(list, 1) :: Sound
		count -= 1
		if sound.Parent then
			return lend(sound)
		end
	end
	local made = Instance.new("Sound")
	made.SoundId = id
	return lend(made)
end

-- Gone for good: the body it hung on takes it along.
function VoicePool.drop(sound: Sound)
	if returned(sound) then
		sound:Destroy()
	end
end

function VoicePool.lent(): number
	return lentNow
end

-- Back as it came. One too many is destroyed.
function VoicePool.give(sound: Sound)
	if not returned(sound) then
		return
	end
	local id = sound.SoundId
	local list = idle[id] or {}
	idle[id] = list
	if #list >= IDLE_EACH or count >= IDLE_MOST then
		sound:Destroy()
		return
	end
	sound:Stop()
	sound:ClearAllChildren()
	sound.Looped = false
	sound.TimePosition = 0
	sound.PlaybackSpeed = 1
	sound.Volume = 0
	sound.RollOffMode = Enum.RollOffMode.Inverse
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = 10000
	sound.Name = "Idle"
	sound.Parent = home()
	table.insert(list, sound)
	count += 1
end

function VoicePool.state(): State
	return state
end

local function turn(now: State)
	state = now
	for _, listener in listeners do
		listener(now)
	end
end

-- Told how far the loading is, now and whenever that changes.
function VoicePool.onChanged(listener: (State) -> ())
	table.insert(listeners, listener)
	listener(state)
end

-- Loads these recordings, in this order, behind the player's back.
function VoicePool.warm(ids: { string })
	if warming then
		return
	end
	warming = true
	local sounds: { Sound } = {}
	for _, id in ids do
		local sound = VoicePool.take(id)
		table.insert(sounds, sound)
		VoicePool.give(sound)
	end
	turn({ ready = 0, all = #sounds, done = false })
	task.spawn(function()
		for from = 1, #sounds, BATCH do
			local batch: { Instance } = {}
			for i = from, math.min(#sounds, from + BATCH - 1) do
				table.insert(batch, sounds[i])
			end
			-- offline, or an id Roblox no longer serves: the rest still load
			pcall(function()
				ContentProvider:PreloadAsync(batch)
			end)
			turn({ ready = state.ready + #batch, all = #sounds, done = false })
		end
		turn({ ready = state.ready, all = #sounds, done = true })
	end)
end

function VoicePool.clear()
	for _, list in idle do
		for _, sound in list do
			sound:Destroy()
		end
	end
	table.clear(idle)
	count = 0
	warming = false
	turn({ ready = 0, all = 0, done = false })
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return VoicePool
