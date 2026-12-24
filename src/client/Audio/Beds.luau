--!strict
--[[
	The sounds that stay: the wind of each biome, the cavern's hum, and music when there is some. One looped Sound per bed
	on its bus, always at the volume the blended biome mood asks for, so a walk from the snow into the cave is one long
	crossfade. A bed whose cue has no sound at all makes none, and starts by itself once its slot is filled.

	There is one Sound to a bed for good, so a bed cannot stack on itself. It is stopped by what it was told, not by whether
	it is heard: a loop that is still loading reports that it is not playing, and would otherwise start later, unasked.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local BiomeController = require("../World/BiomeController")
local Mixer = require("./Mixer")
local Ms = require(ReplicatedStorage.Shared.Ms)
local MusicDirector = require("./MusicDirector")
local PathAudio = require("./PathAudio")
local SfxConfig = require("./SfxConfig")
local SfxController = require("./SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local TornadoFx = require("../World/TornadoFx")
local WeatherFx = require("../World/WeatherFx")

type Bed = {
	cue: string,
	sound: Sound,
	full: number,
	level: number,
	running: boolean, -- told to play
	pitch: number,
	tuned: boolean, -- follows the biome's tuning (Audio/MusicModel)
	wanted: () -> number,
}

local Beds = {}

local beds: { Bed } = {}
local stepping: RBXScriptConnection? = nil

local function add(cue: string, wanted: () -> number)
	local entry = SfxConfig.SOUNDS[cue]
	local id, pitch, volume = SfxController.resolve(cue)
	if entry == nil or id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = cue
	sound.SoundId = id
	sound.Looped = true
	sound.PlaybackSpeed = entry.pitch * pitch
	sound.Volume = 0
	sound.SoundGroup = Mixer.group(SfxConfig.BUS_OF[entry.category])
	sound.Parent = SoundService
	table.insert(beds, {
		cue = cue,
		sound = sound,
		full = entry.volume * volume,
		level = 0,
		running = false,
		pitch = entry.pitch * pitch,
		tuned = entry.category == "Music",
		wanted = wanted,
	})
end

local function step(dt: number)
	MusicDirector.step(dt)
	local most = dt / Ms.seconds(Timings.ambienceFadeMs)
	for _, bed in beds do
		local wanted = math.clamp(bed.wanted(), 0, 1)
		if wanted ~= bed.level then
			bed.level += math.clamp(wanted - bed.level, -most, most)
			bed.sound.Volume = bed.full * bed.level
		end
		if bed.tuned and bed.level > 0 then
			bed.sound.PlaybackSpeed = bed.pitch * MusicDirector.tuning()
		end
		-- a silent loop costs a voice: stop it, and start it again when it is wanted
		local running = bed.level > 0
		if running ~= bed.running then
			bed.running = running
			if running then
				bed.sound:Play()
			else
				bed.sound:Stop()
			end
		end
	end
end

function Beds.start()
	if stepping then
		return
	end
	add("AmbienceWind", function()
		-- the wind of the next place begins before its border (Audio/PathAudio)
		local here, ahead = BiomeController.current.windSound, PathAudio.windAhead()
		return if ahead then here + (ahead - here) * 0.35 else here
	end)
	add("AmbienceRain", function()
		return BiomeController.current.drizzle * (if WeatherFx.sheltered() then 0.45 else 1)
	end)
	add("AmbienceTornado", TornadoFx.loudness)
	add("AmbienceCavern", function()
		return BiomeController.current.cavernSound
	end)
	add("MusicExplore", function()
		return MusicDirector.layers.explore
	end)
	add("MusicCombat", function()
		return MusicDirector.layers.combat
	end)
	add("MusicSudden", function()
		return MusicDirector.layers.sudden
	end)
	PathAudio.start()
	stepping = RunService.Heartbeat:Connect(step)
end

function Beds.stop()
	PathAudio.stop()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	for _, bed in beds do
		bed.sound:Stop()
		bed.sound:Destroy()
	end
	table.clear(beds)
end

return Beds
