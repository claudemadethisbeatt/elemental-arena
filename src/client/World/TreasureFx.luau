--!strict
--[[
	Draws XP chests for this player alone: closed until the server says it was claimed (ProfileChanged), then the lid
	swings up in Timings.treasurePopMs and stays open. A chest claimed in an earlier session is simply open, with its
	gold gone. The chest itself decides nothing.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

type Chest = {
	id: string,
	hinge: CFrame,
	lid: { BasePart },
	rest: { CFrame },
	gold: BasePart?,
	open: boolean,
	age: number?, -- seconds into the swing; nil when still
}

local OPEN_ANGLE = math.rad(-112)

local TreasureFx = {}

local chests: { [Instance]: Chest } = {}
local claimed: { [string]: boolean } = {}

local function pose(chest: Chest, share: number)
	local turn = chest.hinge * CFrame.Angles(OPEN_ANGLE * share, 0, 0) * chest.hinge:Inverse()
	local frames = table.create(#chest.rest)
	for i, rest in chest.rest do
		frames[i] = turn * rest
	end
	workspace:BulkMoveTo(chest.lid, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function empty(chest: Chest)
	local gold = chest.gold
	if gold then
		gold.LocalTransparencyModifier = 1
		local light = gold:FindFirstChildOfClass("PointLight")
		if light then
			light:SetAttribute("Off", true)
			light.Enabled = false
		end
	end
end

local function add(model: Instance)
	local id = model:GetAttribute("TreasureId")
	local hinge = model:GetAttribute("Hinge")
	if not model:IsA("Model") or type(id) ~= "string" or typeof(hinge) ~= "CFrame" then
		return
	end
	local lid: { BasePart } = {}
	local rest: { CFrame } = {}
	for _, item in model:GetChildren() do
		if item:IsA("BasePart") and item.Name == "Lid" then
			table.insert(lid, item)
			table.insert(rest, item.CFrame)
		end
	end
	local gold = model:FindFirstChild("Gold")
	local chest: Chest = {
		id = id,
		hinge = hinge,
		lid = lid,
		rest = rest,
		gold = if gold and gold:IsA("BasePart") then gold else nil,
		open = false,
		age = nil,
	}
	chests[model] = chest
	if claimed[id] then
		chest.open = true
		pose(chest, 1)
		empty(chest)
	end
end

-- Everything the server says this player has claimed. `fresh` is the chest opened just now, if one was.
function TreasureFx.setClaimed(ids: { string }, fresh: string?)
	table.clear(claimed)
	for _, id in ids do
		claimed[id] = true
	end
	for _, chest in chests do
		local wanted = claimed[chest.id] == true
		if wanted and not chest.open then
			chest.open = true
			if chest.id == fresh then
				chest.age = 0
				local at = chest.hinge.Position
				FxPool.burst("Shimmer", at, 30, Color3.fromRGB(255, 214, 128))
				FxPool.burst("Embers", at, 14, Color3.fromRGB(255, 190, 96))
				SfxController.playAtPosition("WorldTreasure", at)
			else
				pose(chest, 1)
				empty(chest)
			end
		elseif not wanted and chest.open then
			-- a Studio test gave the chests back
			chest.open, chest.age = false, nil
			pose(chest, 0)
			if chest.gold then
				chest.gold.LocalTransparencyModifier = 0
			end
		end
	end
end

function TreasureFx.start()
	for _, model in CollectionService:GetTagged(WorldConfig.TAGS.treasure) do
		add(model)
	end
	CollectionService:GetInstanceAddedSignal(WorldConfig.TAGS.treasure):Connect(function(model)
		task.defer(add, model)
	end)
	CollectionService:GetInstanceRemovedSignal(WorldConfig.TAGS.treasure):Connect(function(model)
		chests[model] = nil
	end)
end

function TreasureFx.step(dt: number)
	for _, chest in chests do
		local age = chest.age
		if age then
			age += dt
			local t = math.min(1, age / Ms.seconds(Timings.treasurePopMs))
			-- swings past its stop and settles back
			local share = 1 - (1 - t) ^ 3 + math.sin(t * math.pi) * 0.14
			pose(chest, share)
			if t >= 1 then
				chest.age = nil
				empty(chest)
			else
				chest.age = age
			end
		end
	end
end

return TreasureFx
