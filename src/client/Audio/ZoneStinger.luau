--!strict
--[[
	Plays a land's own two seconds (Audio/ZoneScore) as one walks into it. A border is not a line one crosses once: the
	stinger waits until one has stayed a moment, never follows another closely, and a land just left does not greet again
	for a good while. Wind and music step back for as long as it lasts, so that the two do not lie on one another. Silent in a duel and in a fight, and it does not outlast its land: walking out, falling, a blow or a
	duel fades what is left of it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AwakeningScore = require("./AwakeningScore")
local BiomeController = require("../World/BiomeController")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local Mixer = require("./Mixer")
local Ms = require(ReplicatedStorage.Shared.Ms)
local SfxConfig = require("./SfxConfig")
local SfxController = require("./SfxController")

export type Memory = {
	at: string?,
	since: number,
	told: boolean,
	lastAt: number,
	heard: { [string]: number },
}

local ZoneStinger = {}

ZoneStinger.STAY = 0.7 -- seconds in a land before it speaks
ZoneStinger.GAP = 6 -- between any two
ZoneStinger.AGAIN = 75 -- before the same land speaks again

ZoneStinger.CUES = table.freeze({
	Shrine = "ZoneWarm",
	Valley = "ZoneWarm",
	Vale = "ZoneWarm",
	Dunes = "ZoneWarm",
	Cascades = "ZoneWater",
	Mere = "ZoneWater",
	Caldera = "ZoneEmber",
	Colosseum = "ZoneEmber",
	Frost = "ZoneFrost",
	Hollow = "ZoneDeep",
	Cavern = "ZoneDeep",
	Fen = "ZoneDeep",
	Skybreak = "ZoneHigh",
	Moor = "ZoneHigh",
	Vista = "ZoneHigh",
	Flats = "ZoneGlass",
}) :: { [string]: string }

function ZoneStinger.new(start: string): Memory
	return { at = start, since = -math.huge, told = true, lastAt = -math.huge, heard = {} }
end

-- One look: the cue to play now, or nil. Pure.
function ZoneStinger.look(memory: Memory, name: string, now: number): string?
	if name ~= memory.at then
		memory.at, memory.since, memory.told = name, now, false
		return nil
	end
	if memory.told or now - memory.since < ZoneStinger.STAY then
		return nil
	end
	memory.told = true -- it had its chance, whether or not it is heard
	local cue = ZoneStinger.CUES[name]
	if
		cue == nil
		or now - memory.lastAt < ZoneStinger.GAP
		or now - (memory.heard[name] or -math.huge) < ZoneStinger.AGAIN
	then
		return nil
	end
	memory.lastAt = now
	memory.heard[name] = now
	return cue
end

local CHANNEL = "land"
local LEAVE_MS = 400

local memory: Memory? = nil
local greeting: string? = nil -- the land that speaks now

local function hush()
	if greeting then
		greeting = nil
		SfxController.stopChannel(CHANNEL, nil, Ms.seconds(LEAVE_MS))
	end
end

-- The world is gone, and with it what one remembers of it.
function ZoneStinger.stop()
	hush()
	memory = nil
end

function ZoneStinger.step()
	local mine = memory or ZoneStinger.new(BiomeController.name)
	memory = mine
	local cue = ZoneStinger.look(mine, BiomeController.name, os.clock())
	local character = Players.LocalPlayer.Character
	local calm = character ~= nil
		and character:GetAttribute("InDuel") ~= true
		and character:GetAttribute("CombatState") ~= "Dead"
		and CombatLock.isPeaceful(character, workspace:GetServerTimeNow())
	if not calm or greeting ~= BiomeController.name then
		hush()
	end
	if cue and calm and SfxController.play(cue, nil, { channel = CHANNEL }) then
		greeting = BiomeController.name
		Mixer.brace(AwakeningScore.length(SfxConfig.SCORES[cue]))
	end
end

return ZoneStinger
