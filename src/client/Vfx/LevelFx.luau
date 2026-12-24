--!strict
--[[
	A level gained, in the world: a ring and a column of the fighter's own light where they stand, for everybody near. It
	follows the published level, so it is the same moment on every screen, and it is larger at a milestone
	(Shared/PlayerLevel). A fighter who appears already at a level has not gained it, and neither has one who becomes another
	class: the level that comes with it is that class's own.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxParts = require("./FxParts")
local FxTint = require("./FxTint")
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local SfxController = require("../Audio/SfxController")

local LevelFx = {}

-- For so long after a change of class a new level is that class's and not a gain: the two arrive one after the other.
local SETTLE_SECONDS = 0.5

local connections: { [Player]: { RBXScriptConnection } } = {}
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
	local level = PlayerLevel.get(player)
	local classId: unknown, changedAt = player:GetAttribute("ClassId"), -math.huge
	-- whichever of the two is heard first
	local function noteClass()
		local now = player:GetAttribute("ClassId")
		if now ~= classId then
			classId, changedAt = now, os.clock()
		end
	end
	connections[player] = {
		player:GetAttributeChangedSignal("ClassId"):Connect(noteClass),
		player:GetAttributeChangedSignal(PlayerLevel.PRIMARY_ATTRIBUTE):Connect(function()
			noteClass()
			local before, now = level, PlayerLevel.get(player)
			level = now
			if now > before and os.clock() - changedAt > SETTLE_SECONDS then
				local milestone = false
				for _, at in PlayerLevel.MILESTONES do
					milestone = milestone or (before < at and now >= at)
				end
				burst(player, milestone)
			end
		end),
	}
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
			local own = connections[player]
			connections[player] = nil
			if own then
				for _, connection in own do
					connection:Disconnect()
				end
			end
		end)
	)
end

return LevelFx
