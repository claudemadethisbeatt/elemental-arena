--!strict
-- Server entry point: the only Script on the server. Everything else is a ModuleScript it requires.
-- Start order matters: Network first, so remotes exist before any gameplay module registers handlers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Actions = require(script.Actions)
local Combat = require(script.Combat)
local Network = require(script.Network)

local LightAttack = require(ReplicatedStorage.Shared.Config.LightAttack)

Network.start()
Combat.start()

Actions.register("LightAttack", function(player)
	return Combat.startAction(player, LightAttack)
end)
Actions.start()

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S2): proves the server booted without errors.
workspace:SetAttribute("ServerReady", true)
print("[Server] ready")
