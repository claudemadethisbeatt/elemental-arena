--!strict
--[[
	XP chests. The server alone decides that a player reached one: it compares the body's own position with the chest's,
	never anything a client says. A claim is saved for good before the XP is given, so no chest pays twice, in this server
	or another. XP moves the progression level and nothing in combat.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileService = require(script.Parent.Parent.ProfileService)
local Treasures = require(ReplicatedStorage.Shared.Config.Treasures)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Chest = { treasure: Treasures.Treasure, at: Vector3 }

local TreasureService = {}

local chests: { Chest } = {}

function TreasureService.visit(player: Player, body: Vector3)
	for _, chest in chests do
		if
			(chest.at - body).Magnitude < Treasures.RADIUS
			and not ProfileService.hasTreasure(player, chest.treasure.id)
		then
			local treasure = chest.treasure
			ProfileService.claimTreasure(player, treasure.id, treasure.title, treasure.xp)
			return
		end
	end
end

function TreasureService.start(world: Instance)
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.treasure) do
		local id = model:GetAttribute("TreasureId")
		local treasure = if type(id) == "string" then Treasures.BY_ID[id] else nil
		if model:IsA("Model") and model:IsDescendantOf(world) and treasure then
			table.insert(chests, {
				treasure = treasure,
				at = (model:GetBoundingBox()).Position + Vector3.new(0, 1.5, 0),
			})
		end
	end
end

return TreasureService
