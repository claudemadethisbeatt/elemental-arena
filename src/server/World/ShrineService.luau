--!strict
--[[
	Discovery shrines. A player finds each one once, by walking up to it; the find is saved (ProfileService), gives a
	little progression XP and opens the shrine for fast travel. The stone itself wakes, for everybody, the first time
	anyone in this server reaches it.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileService = require(script.Parent.Parent.ProfileService)
local Shrines = require(ReplicatedStorage.Shared.Config.Shrines)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Stone = { shrine: Shrines.Shrine, frame: CFrame, model: Model, awake: boolean }

local ShrineService = {}

local stones: { Stone } = {}
local byId: { [string]: Stone } = {}

local STEP_ASIDE = 7 -- studs in front of the altar where a traveller arrives

local function wake(stone: Stone)
	stone.awake = true
	local glow = stone.model:GetAttribute("Glow")
	local crystal = stone.model:FindFirstChild("Crystal")
	if crystal and crystal:IsA("BasePart") then
		crystal.Material = Enum.Material.Neon
		if typeof(glow) == "Color3" then
			crystal.Color = glow
		end
		local light = crystal:FindFirstChildOfClass("PointLight")
		if light then
			light:SetAttribute("Off", false)
			light.Enabled = true
		end
	end
	stone.model:SetAttribute("Awake", true)
end

function ShrineService.visit(player: Player, body: Vector3)
	for _, stone in stones do
		if (stone.frame.Position + Vector3.new(0, 3, 0) - body).Magnitude < Shrines.RADIUS then
			local shrine = stone.shrine
			if not ProfileService.hasShrine(player, shrine.id) then
				local xp = if shrine.hidden then Shrines.HIDDEN_XP else Shrines.XP
				ProfileService.discoverShrine(player, shrine.id, shrine.title, xp)
			end
			if not stone.awake then
				wake(stone)
			end
			return
		end
	end
end

-- Where somebody arriving at a shrine stands, facing away from it; nil for an id that is not in the world.
function ShrineService.arrival(id: string): CFrame?
	local stone = byId[id]
	if not stone then
		return nil
	end
	local front = stone.frame * CFrame.new(0, 0, -STEP_ASIDE)
	return CFrame.lookAt(front.Position, front.Position + stone.frame.LookVector)
end

-- The nearest shrine that is no secret, for somebody who has to be put back into the world.
function ShrineService.nearest(at: Vector3): CFrame?
	local best: Stone? = nil
	local bestDistance = math.huge
	for _, stone in stones do
		local offset = stone.frame.Position - at
		local distance = offset.X * offset.X + offset.Z * offset.Z
		if not stone.shrine.hidden and distance < bestDistance then
			best, bestDistance = stone, distance
		end
	end
	return if best then ShrineService.arrival(best.shrine.id) else nil
end

function ShrineService.start(world: Instance)
	local ids: { string } = {}
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.beacon) do
		local id = model:GetAttribute("BeaconId")
		local place = model:GetAttribute("Place")
		local shrine = if type(id) == "string" then Shrines.BY_ID[id] else nil
		if
			model:IsA("Model")
			and model:IsDescendantOf(world)
			and shrine
			and typeof(place) == "CFrame"
		then
			local stone = { shrine = shrine, frame = place, model = model, awake = false }
			table.insert(stones, stone)
			byId[shrine.id] = stone
			table.insert(ids, shrine.id)
		end
	end
	ProfileService.registerShrines(ids)
end

return ShrineService
