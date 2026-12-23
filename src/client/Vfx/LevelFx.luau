--!strict
--[[
	A level gained, in the world: a ring and a column of the fighter's own light where they stand, for everybody near. It
	follows the published level, so it is the same moment on every screen, and it is larger at 50, 100, 250 and 500. A
	fighter who appears already at a level has not gained it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxParts = require("./FxParts")
local FxTint = require("./FxTint")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local SfxController = require("../Audio/SfxController")

local LevelFx = {}

local MILESTONES = { 50, 100, 250, 500 }
local known: { [Player]: { level: number, classId: unknown } } = {}
local connections: { [Player]: RBXScriptConnection } = {}
local shared: { RBXScriptConnection } = {}

local function burst(player: Player, milestone: boolean)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local tint = FxTint.forPlayer(player)
	local feet = root.Position - Vector3.new(0, 2.8, 0)
	local size = if milestone then 1.8 else 1
	FxParts.pillar(feet, 26 * size, 3 * size, tint.glow, 620 * size, 0.45)
	FxParts.pillar(feet, 26 * size, 1.1 * size, tint.core, 480 * size, 0.15)
	for i = 1, if milestone then 4 else 2 do
		FxParts.ring(
			feet + Vector3.new(0, i * 0.15, 0),
			(4 + i * 3) * size,
			tint.glow,
			460 + i * 60,
			0.4,
			i * 90
		)
	end
	if player ~= Players.LocalPlayer then
		SfxController.play("LevelUp", root) -- our own is the toast's
	end
end

local function watch(player: Player)
	known[player] = { level = PlayerLevel.get(player), classId = player:GetAttribute("ClassId") }
	connections[player] = player
		:GetAttributeChangedSignal(PlayerLevel.PRIMARY_ATTRIBUTE)
		:Connect(function()
			local before = known[player]
			local now =
				{ level = PlayerLevel.get(player), classId = player:GetAttribute("ClassId") }
			known[player] = now
			-- another class is another level, not a gain
			if
				before
				and before.classId == now.classId
				and now.level > before.level
				and before.level >= 1
			then
				local milestone = false
				for _, level in MILESTONES do
					milestone = milestone or (before.level < level and now.level >= level)
				end
				burst(player, milestone)
			end
		end)
end

function LevelFx.start()
	if #shared > 0 then
		return
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	table.insert(shared, Players.PlayerAdded:Connect(watch))
	table.insert(
		shared,
		Players.PlayerRemoving:Connect(function(player)
			known[player] = nil
			local connection = connections[player]
			if connection then
				connection:Disconnect()
				connections[player] = nil
			end
		end)
	)
end

return LevelFx
