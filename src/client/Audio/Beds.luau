--!strict
--[[
	The sounds that stay: the wind of each biome, the cavern's hum, and music when there is some. One looped Sound per bed
	on its bus, always at the volume the blended biome mood asks for, so a walk from the snow into the cave is one long
	crossfade. A bed whose cue has no sound at all makes none, and starts by itself once its slot is filled.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local BiomeController = require("../World/BiomeController")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local Mixer = require("./Mixer")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Players = game:GetService("Players")
local SfxConfig = require("./SfxConfig")
local SfxController = require("./SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local TornadoFx = require("../World/TornadoFx")
local WeatherFx = require("../World/WeatherFx")

type Bed = { cue: string, sound: Sound, full: number, level: number, wanted: () -> number }

local Beds = {}

local beds: { Bed } = {}
local stepping: RBXScriptConnection? = nil

local function inCombat(): boolean
	local character = Players.LocalPlayer.Character
	local untilTime = character and character:GetAttribute(CombatLock.ATTRIBUTE)
	return type(untilTime) == "number" and untilTime > workspace:GetServerTimeNow()
end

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
		wanted = wanted,
	})
end

local function step(dt: number)
	local most = dt / Ms.seconds(Timings.ambienceFadeMs)
	for _, bed in beds do
		local wanted = math.clamp(bed.wanted(), 0, 1)
		if wanted ~= bed.level then
			bed.level += math.clamp(wanted - bed.level, -most, most)
			bed.sound.Volume = bed.full * bed.level
		end
		-- a silent loop costs a voice: stop it, and start it again when it is wanted
		if bed.level > 0 and not bed.sound.IsPlaying then
			bed.sound:Play()
		elseif bed.level <= 0 and bed.sound.IsPlaying then
			bed.sound:Stop()
		end
	end
end

function Beds.start()
	if stepping then
		return
	end
	add("AmbienceWind", function()
		return BiomeController.current.windSound
	end)
	add("AmbienceRain", function()
		return BiomeController.current.drizzle * (if WeatherFx.sheltered() then 0.45 else 1)
	end)
	add("AmbienceTornado", TornadoFx.loudness)
	add("AmbienceCavern", function()
		return BiomeController.current.cavernSound
	end)
	add("MusicExplore", function()
		return if inCombat() then 0 else 1
	end)
	add("MusicCombat", function()
		return if inCombat() then 1 else 0
	end)
	stepping = RunService.Heartbeat:Connect(step)
end

function Beds.stop()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	for _, bed in beds do
		bed.sound:Destroy()
	end
	table.clear(beds)
end

return Beds
