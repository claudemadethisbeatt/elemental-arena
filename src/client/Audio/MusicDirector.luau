--!strict
--[[
	Reads the fight and the place, and moves the music: the levels and tuning of the loops (Audio/Beds plays them) and the
	drum. Audio/MusicModel holds the taste. Until there are tracks, each layer is a low pad made of a sound the game
	already has; an uploaded loop takes its place by filling its slot, and nothing here changes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BiomeController = require("../World/BiomeController")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local CrowdFx = require("../World/CrowdFx")
local DuelState = require("../Duel/DuelState")
local Mixer = require("./Mixer")
local MusicModel = require("./MusicModel")
local SfxController = require("./SfxController")

local MusicDirector = {}

MusicDirector.layers = { explore = 1, combat = 0, sudden = 0 } :: MusicModel.Layers

local intensity = 0
local sinceBeat, beat = 0, 0
local tuning = 1
local low = false

function MusicDirector.intensity(): number
	return intensity
end

function MusicDirector.tuning(): number
	return tuning
end

local function facts(): MusicModel.Facts
	local character = Players.LocalPlayer.Character
	local now = workspace:GetServerTimeNow()
	local untilTime = character and character:GetAttribute(CombatLock.ATTRIBUTE)
	local health = character and character:GetAttribute("CombatHealth")
	local duel = DuelState.mine()
	local fighting = duel ~= nil and duel.phase == "Fight"
	return {
		heat = Mixer.heat(),
		inCombat = type(untilTime) == "number" and untilTime > now,
		inDuel = duel ~= nil,
		sudden = fighting and duel ~= nil and duel.suddenAt ~= nil and duel.suddenAt <= now,
		hype = if duel then CrowdFx.hype() else 0,
		lowHealth = type(health) == "number" and health > 0 and health < 30,
	}
end

function MusicDirector.step(dt: number)
	local seen = facts()
	if seen.lowHealth ~= low then
		low = seen.lowHealth
		if low then
			SfxController.play("LowHealthCue")
		else
			SfxController.stopCue("LowHealthCue") -- healed, or a new body
		end
	end
	intensity = MusicModel.step(intensity, MusicModel.wanted(seen), dt)
	MusicDirector.layers = MusicModel.layers(intensity, seen.sudden)
	local wanted = MusicModel.tuning(BiomeController.name)
	tuning += (wanted - tuning) * math.min(1, dt * 0.8)

	local gap, loud = MusicModel.beat(intensity, seen.sudden)
	if gap == nil then
		if beat > 0 then -- the fight is over, and the last stroke with it
			SfxController.stopCue("MusicDrum")
			SfxController.stopCue("MusicTick")
		end
		sinceBeat, beat = 0, 0
		return
	end
	sinceBeat += dt
	if sinceBeat < gap / 2 then
		return
	end
	sinceBeat = if sinceBeat > gap then 0 else sinceBeat - gap / 2 -- a stall does not become a drum roll
	local cue = MusicModel.struck(beat, intensity, seen.sudden)
	beat += 1
	if cue then
		SfxController.play(cue, nil, { volume = loud, pitch = tuning })
	end
end

return MusicDirector
