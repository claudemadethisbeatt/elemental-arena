--!strict
--[[
	Watches how far bodies travel by themselves (Shared/MotionRules) and puts back one that keeps going where no honest
	body could. Whatever the server does to a body (a dash, a knock, a throw of the wind, a leap) says so with `grant`; a
	teleport starts the watch again (the attribute Teleport writes). A diving, anchored or defeated body is not judged.

	It corrects by moving the body, never by kicking a player.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MotionRules = require(ReplicatedStorage.Shared.MotionRules)
local MovementConfig = require(ReplicatedStorage.Shared.Config.Movement)
local Ms = require(ReplicatedStorage.Shared.Ms)

type Body = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	watch: MotionRules.Watch,
	pace: number, -- the fastest WalkSpeed since the last check
	teleportedAt: unknown,
}

local MotionGuard = {}

local bodies: { [Player]: Body } = {}
local early: { [Model]: number } = {} -- grants given before the first look at a body
local corrections = 0

-- The server moves this character itself for the next `seconds`.
function MotionGuard.grant(character: Model, seconds: number)
	local now = os.clock()
	for _, body in bodies do
		if body.character == character then
			MotionRules.grant(body.watch, seconds, now)
			return
		end
	end
	early[character] = math.max(early[character] or 0, now + seconds)
	task.delay(seconds, function()
		if (early[character] or 0) <= os.clock() then
			early[character] = nil
		end
	end)
end

-- The fastest this body may honestly be going: at its own `pace`, or as the server's last push may have left it.
function MotionGuard.fastest(character: Model, pace: number): number
	for _, body in bodies do
		if body.character == character then
			return MotionRules.fastest(body.watch, MovementConfig, pace, os.clock())
		end
	end
	return pace
end

-- How many times a body was put back since the server started, for the Studio self-test.
function MotionGuard.corrections(): number
	return corrections
end

local function adopt(player: Player, character: Model, now: number): Body?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) then
		return nil
	end
	local at = root.Position
	local body: Body = {
		character = character,
		humanoid = humanoid,
		root = root,
		watch = MotionRules.new(MovementConfig, at.X, at.Y, at.Z, now),
		pace = humanoid.WalkSpeed,
		teleportedAt = character:GetAttribute("TeleportedAt"),
	}
	local waiting = early[character]
	if waiting then
		MotionRules.grant(body.watch, waiting - now, now)
		early[character] = nil
	end
	bodies[player] = body
	return body
end

local function check(body: Body, now: number)
	local at = body.root.Position
	local teleportedAt = body.character:GetAttribute("TeleportedAt")
	if
		teleportedAt ~= body.teleportedAt
		or body.root.Anchored
		or body.humanoid.Health <= 0
		or body.humanoid.Sit
		or body.character:GetAttribute("SpawnDropState") == "Diving"
	then
		body.teleportedAt = teleportedAt
		MotionRules.rebase(body.watch, MovementConfig, at.X, at.Y, at.Z, now)
		return
	end
	local verdict = MotionRules.check(body.watch, MovementConfig, at.X, at.Y, at.Z, body.pace, now)
	body.pace = body.humanoid.WalkSpeed
	if verdict == "correct" then
		corrections += 1
		local safe = Vector3.new(body.watch.safeX, body.watch.safeY, body.watch.safeZ)
		body.character:PivotTo(body.root.CFrame.Rotation + safe)
		body.root.AssemblyLinearVelocity = Vector3.zero
		MotionRules.rebase(body.watch, MovementConfig, safe.X, safe.Y, safe.Z, now)
	end
end

-- A body that is going is no longer watched, whatever takes it away.
local function follow(player: Player)
	player.CharacterRemoving:Connect(function()
		bodies[player] = nil
	end)
end

function MotionGuard.start()
	Players.PlayerAdded:Connect(follow)
	for _, player in Players:GetPlayers() do
		follow(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		bodies[player] = nil
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		for _, body in bodies do
			body.pace = math.max(body.pace, body.humanoid.WalkSpeed)
		end
		waited += dt
		if waited < Ms.seconds(MovementConfig.checkMs) then
			return
		end
		waited = 0
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local body = bodies[player]
			if not character or not character:IsDescendantOf(workspace) then
				bodies[player] = nil
			elseif body == nil or body.character ~= character then
				bodies[player] = nil
				adopt(player, character, now)
			else
				check(body, now)
			end
		end
	end)
end

return MotionGuard
