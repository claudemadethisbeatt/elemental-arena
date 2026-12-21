--!strict
-- Client entry point: the only LocalScript. Phase 0 only proves the client sees the server's remotes.
-- Input, camera, HUD and presentation controllers are added in Phase 1 (docs/DEVELOPMENT_ROADMAP.md).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Contract =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Net"):WaitForChild("Contract"))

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

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S3).
Players.LocalPlayer:SetAttribute("ClientReady", true)
print("[Client] ready")

require(script.Menu.StartMenuController).start()

-- Studio-only chat commands and hotkeys (no-op on live servers; see Dev/StudioDebug.luau)
require(script.Dev.StudioDebug).start()
