--!strict
-- Client entry point: the only LocalScript. Waits for the server's remotes, then wires input to requests:
-- physical input (Input) -> semantic action (Shared/InputMap) -> numbered request (Requests).
-- Camera, HUD and presentation controllers are added in Phase 1 (docs/DEVELOPMENT_ROADMAP.md).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
local map = InputMap.new(InputConfig)
Input.start(map.resolve, function(action, phase)
	local request = map.requestFor(action, phase)
	if request then
		Requests.send(request)
	end
end)

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S3).
Players.LocalPlayer:SetAttribute("ClientReady", true)
print("[Client] ready")
