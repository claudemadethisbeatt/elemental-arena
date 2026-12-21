--!strict
-- Server entry point: the only Script on the server. Everything else is a ModuleScript it requires.
-- Start order matters: Network first, so remotes exist before any gameplay module registers handlers.

local Actions = require(script.Actions)
local Combat = require(script.Combat)
local Network = require(script.Network)

Network.start()
Combat.start()

Actions.register("LightAttack", Combat.lightAttack)
Actions.register("Dash", Combat.dash)
Actions.register("BlockStart", Combat.blockStart)
Actions.register("BlockEnd", Combat.blockEnd)
Actions.register("Ability", Combat.ability)
Actions.register("Awaken", Combat.awaken)
Actions.register("ChargeStart", Combat.chargeStart)
Actions.register("ChargeEnd", Combat.chargeEnd)
Actions.start()

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S2): proves the server booted without errors.
workspace:SetAttribute("ServerReady", true)
print("[Server] ready")
