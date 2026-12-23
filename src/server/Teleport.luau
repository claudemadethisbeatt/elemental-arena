--!strict
--[[
	The one way the server moves a fighter from one place to another at once: fast travel and the rescue of somebody who
	fell out of the world. It ends any dash, asks the engine to stream the destination first, stops all motion, and tells
	the movement check that this jump was its own (the attribute TeleportedAt, server time).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Movement = require(script.Parent.Movement)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local Teleport = {}

Teleport.ATTRIBUTE = "TeleportedAt"

-- The spot to stand on near `at`: straight down onto whatever is solid there, or `at` itself.
function Teleport.standing(at: Vector3, character: Model?): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	params.FilterDescendantsInstances = if character then { character } else {}
	local hit = workspace:Raycast(at + Vector3.new(0, 8, 0), Vector3.new(0, -40, 0), params)
	return if hit then hit.Position else at
end

-- Yields for as long as the destination takes to stream, at most Timings.warpHoldMs. False if the body went away.
function Teleport.to(player: Player, frame: CFrame): boolean
	local character = player.Character
	if workspace.StreamingEnabled then
		pcall(function()
			player:RequestStreamAroundAsync(frame.Position, Ms.seconds(Timings.warpHoldMs))
		end)
	end
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		not (character and root and root:IsA("BasePart"))
		or player.Character ~= character
		or not character:IsDescendantOf(workspace)
	then
		return false
	end
	Movement.stop(character, false)
	character:SetAttribute(Teleport.ATTRIBUTE, workspace:GetServerTimeNow())
	character:PivotTo(frame)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	return true
end

return Teleport
