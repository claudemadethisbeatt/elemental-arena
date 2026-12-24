--!strict
--[[
	The one way the server moves a fighter from one place to another at once: fast travel and the rescue of somebody who
	fell out of the world. It ends any dash, asks the engine to stream the destination first, stops all motion, and tells
	the movement check that this jump was its own (the attribute TeleportedAt, server time).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Footing = require(ReplicatedStorage.Shared.World.Footing)
local Movement = require(script.Parent.Movement)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local Teleport = {}

Teleport.ATTRIBUTE = "TeleportedAt"

local BODY = Vector3.new(2, 4.2, 2) -- the room a body takes, from a step's height to over its head
local EYES = 3.5
local SHALLOW = 0.3 -- water this deep is only a wet floor

-- How high the root of this body stands over the ground, by its own measure.
function Teleport.feet(character: Model): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid and root and root:IsA("BasePart") then
		return humanoid.HipHeight + root.Size.Y / 2
	end
	return 3
end

-- What the world is like round here for this body (Shared/World/Footing).
local function probe(character: Model): Footing.Probe
	local people: { Instance } = { character } -- nobody is ground, though they take up room
	for _, player in Players:GetPlayers() do
		if player.Character and player.Character ~= character then
			table.insert(people, player.Character)
		end
	end
	local solid = RaycastParams.new()
	solid.FilterType = Enum.RaycastFilterType.Exclude
	solid.RespectCanCollide = true
	solid.IgnoreWater = true
	solid.FilterDescendantsInstances = people
	local wet = RaycastParams.new()
	wet.FilterType = Enum.RaycastFilterType.Exclude
	wet.RespectCanCollide = true
	wet.IgnoreWater = false
	wet.FilterDescendantsInstances = people
	local room = OverlapParams.new()
	room.FilterType = Enum.RaycastFilterType.Exclude
	room.RespectCanCollide = true
	room.FilterDescendantsInstances = { character }
	return {
		ground = function(x, y, z)
			local from, down = Vector3.new(x, y + 4, z), Vector3.new(0, -10, 0)
			local hit = workspace:Raycast(from, down, solid)
			local first = workspace:Raycast(from, down, wet)
			if hit == nil or first and first.Position.Y - hit.Position.Y > SHALLOW then
				return nil
			end
			return hit.Position.Y
		end,
		free = function(x, ground, z)
			local middle = CFrame.new(x, ground + 1 + BODY.Y / 2, z)
			return #workspace:GetPartBoundsInBox(middle, BODY, room) == 0
		end,
		open = function(x, ground, z, dx, dz, far)
			local way = Vector3.new(dx, 0, dz) * far
			local hit = workspace:Raycast(Vector3.new(x, ground + EYES, z), way, solid)
			return if hit then hit.Distance else far
		end,
	}
end

-- `frame`, with this body's feet on the ground below it; as it is where there is none within reach.
function Teleport.grounded(frame: CFrame, character: Model): CFrame
	local at = frame.Position
	local ground = probe(character).ground(at.X, at.Y, at.Z)
	return if ground
		then frame.Rotation + Vector3.new(at.X, ground + Teleport.feet(character), at.Z)
		else frame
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

-- Put a player down at a place meant for arriving (`frame` is on its floor): on what is really there, clear of walls, posts
-- and other people, and looking into the open (Shared/World/Footing). Yields and answers as Teleport.to does.
function Teleport.arrive(player: Player, frame: CFrame): boolean
	local character = player.Character
	if not character then
		return false
	end
	local at, look = frame.Position, frame.LookVector
	local spot = Footing.arrival({ x = at.X, y = at.Y, z = at.Z }, look.X, look.Z, probe(character))
	local feet = Vector3.new(0, Teleport.feet(character), 0)
	if spot == nil then
		return Teleport.to(player, frame + feet)
	end
	local stand = Vector3.new(spot.x, spot.y, spot.z) + feet
	return Teleport.to(player, CFrame.lookAt(stand, stand + Vector3.new(spot.dx, 0, spot.dz)))
end

return Teleport
