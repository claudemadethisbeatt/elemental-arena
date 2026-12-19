--!strict
-- Server entry point: the only Script on the server. Everything else is a ModuleScript it requires.
-- Start order matters: Network first, so remotes exist before any gameplay module registers handlers.

local Network = require(script.Network)

Network.start()

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S2): proves the server booted without errors.
workspace:SetAttribute("ServerReady", true)
print("[Server] ready")
