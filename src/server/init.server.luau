--!strict
-- Server entry point: the only Script on the server. Everything else is a ModuleScript it requires.
-- Start order matters: Network first, so remotes exist before any gameplay module registers handlers.

local Combat = require(script.Combat)
local DropBlastService = require(script.DropBlastService)
local DummyService = require(script.DummyService)
local MeleeService = require(script.MeleeService)
local Network = require(script.Network)
local ServerGateService = require(script.ServerGateService)
local SpawnDropService = require(script.SpawnDropService)
local UltService = require(script.UltService)

Network.start()
Combat.start()
ServerGateService.start()
UltService.start()
DummyService.start()
SpawnDropService.start()
DropBlastService.start()
MeleeService.start()

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S2): proves the server booted without errors.
workspace:SetAttribute("ServerReady", true)
print("[Server] ready")
