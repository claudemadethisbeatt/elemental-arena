--!strict
--[[
	How fast a player's charge gathers where they stand: faster in a land their class is at home in (Config/Homelands). The
	class is the one they play now and the land is the one under their feet now, by the same map the client's light and
	music go by, so nothing is remembered and nothing can go stale.

	In a duel every ground is the same to everybody.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EnergyConfig = require(ReplicatedStorage.Shared.Config.Energy)
local Homelands = require(ReplicatedStorage.Shared.Config.Homelands)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local HomeGround = {}

local origin: Vector3? = nil -- the valley's middle; nil while there is no valley

function HomeGround.factor(player: Player, place: Vector3): number
	if origin == nil or player:GetAttribute("InDuel") == true then
		return 1
	end
	local at = place - origin
	local biome = WorldShape.biome(at.X, at.Y, at.Z)
	local home = Homelands.feeling(player:GetAttribute("ClassId"), biome) == "Home"
	return if home then EnergyConfig.homeChargeFactor else 1
end

function HomeGround.start(world: Instance)
	local at = world:GetAttribute("Origin")
	origin = if typeof(at) == "Vector3" then at else Vector3.zero
end

return HomeGround
