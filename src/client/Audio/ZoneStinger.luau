--!strict
--[[
	Plays a land's own two seconds (Audio/ZoneScore) as one walks into it. A border is not a line one crosses once: the
	stinger waits until one has stayed a moment, never follows another closely, and a land just left does not greet again
	for a good while. Silent in a duel and in a fight.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BiomeController = require("../World/BiomeController")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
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

local memory: Memory? = nil

function ZoneStinger.step()
	local mine = memory or ZoneStinger.new(BiomeController.name)
	memory = mine
	local cue = ZoneStinger.look(mine, BiomeController.name, os.clock())
	local character = Players.LocalPlayer.Character
	if
		cue
		and character
		and character:GetAttribute("InDuel") ~= true
		and CombatLock.isPeaceful(character, workspace:GetServerTimeNow())
	then
		SfxController.play(cue)
	end
end

return ZoneStinger
