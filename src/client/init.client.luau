--!strict
-- Client entry point: the only LocalScript. Waits for the server's remotes, then wires input to requests:
-- physical input (Input) -> semantic action (Shared/InputMap) -> numbered request (Requests).
-- Combat feedback (Feedback/) draws what the server publishes; the health and state HUD is Hud/ (Developer 2).
-- The camera and the ability slots are added in Phase 1 (docs/DEVELOPMENT_ROADMAP.md).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FeedbackController = require(script.Feedback.FeedbackController)
local HudController = require(script.Hud.HudController)
local Input = require(script.Input)
local Requests = require(script.Requests)

local shared = ReplicatedStorage:WaitForChild("Shared")
local Contract = require(shared:WaitForChild("Net"):WaitForChild("Contract"))
local InputConfig = require(shared:WaitForChild("Config"):WaitForChild("Input"))
local InputMap = require(shared:WaitForChild("InputMap"))

local remotes = ReplicatedStorage:WaitForChild("Remotes", 30)
if not remotes then
	warn("[Client] ReplicatedStorage.Remotes did not appear within 30 s; did the server start?")
	return
end

-- Replication of the folder's children is not atomic, so wait for each remote, not just the folder.
for name in Contract.remotes do
	local remote = remotes:WaitForChild(name, 10)
	if not (remote and remote:IsA("RemoteEvent")) then
		warn("[Client] missing remote: " .. name)
		return
	end
end

Requests.start(remotes:FindFirstChild("ActionRequest") :: RemoteEvent)
FeedbackController.start(remotes:FindFirstChild("CombatHappened") :: RemoteEvent)
HudController.start()
local map = InputMap.new(InputConfig)

-- The direction the player is moving in (camera-relative input already applied), for a dash. nil when
-- they are standing still: the server then dashes the way the character faces.
local function moveAim(): Vector3?
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.MoveDirection.Magnitude > 0.1 then
		return humanoid.MoveDirection.Unit
	end
	return nil
end

-- Where the camera looks, level with the ground, for an ability. nil when it looks straight up or down.
local function lookAim(): Vector3?
	local camera = workspace.CurrentCamera
	if camera then
		local look = camera.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude > 0.1 then
			return flat.Unit
		end
	end
	return nil
end

Input.start(map.resolve, function(action, phase)
	local request = map.requestFor(action, phase)
	if request then
		local aim = if request == "Dash"
			then moveAim()
			elseif request == "Ability" then lookAim()
			else nil
		Requests.send(request, aim, if request == "Ability" then map.slotFor(action) else nil)
	end
end)

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S3).
Players.LocalPlayer:SetAttribute("ClientReady", true)
print("[Client] ready")
