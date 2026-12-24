--!strict
-- Server entry point: the only Script on the server. Everything else is a ModuleScript it requires.
-- Start order matters: Network first, so remotes exist before any gameplay module registers handlers.
-- Combat is the one combat runtime and Actions the one ActionRequest handler. The systems behind a switch in
-- Shared/Config/Features start only when it is on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Features = require(ReplicatedStorage.Shared.Config.Features)

local Actions = require(script.Actions)
local AdminService = require(script.AdminService)
local AirJumpService = require(script.AirJumpService)
local ClashService = require(script.ClashService)
local ClassService = require(script.ClassService)
local Combat = require(script.Combat)
local DropBlastService = require(script.DropBlastService)
local DuelService = require(script.DuelService)
local HubService = require(script.HubService)
local KoService = require(script.KoService)
local LandingStrikeService = require(script.LandingStrikeService)
local MotionGuard = require(script.MotionGuard)
local Network = require(script.Network)
local ProfileService = require(script.ProfileService)
local RigLock = require(script.RigLock)
local RimService = require(script.RimService)
local ServerGateService = require(script.ServerGateService)
local SpawnDropService = require(script.SpawnDropService)
local StatsService = require(script.StatsService)
local StudioDebugService = require(script.StudioDebugService)
local UltModes = require(script.UltModes)
local World = require(script.World)

Network.start()
if Features.world then
	World.start()
end
-- nobody spawns before there is a body to spawn as and ground to stand on
RigLock.start(World.whenReady)
ClassService.start()
ProfileService.start()
Combat.start()
KoService.start()
StatsService.start()
ClashService.start()
UltModes.start()
DuelService.start()
HubService.start()
RimService.start()
AdminService.start()
World.onReady(DuelService.adopt)
World.onReady(HubService.adopt)
World.onReady(RimService.adopt)
World.onRingOut(DuelService.answersFor)
LandingStrikeService.barWhen(DuelService.isOffFloor)
LandingStrikeService.start()
MotionGuard.start()
if Features.serverGate then
	ServerGateService.start()
end
if Features.skyDrop then
	SpawnDropService.start()
	DropBlastService.start()
end
if Features.levels then
	StudioDebugService.start()
end

Actions.register("LightAttack", Combat.lightAttack)
Actions.register("LandingStrike", LandingStrikeService.request)
Actions.register("Dash", Combat.dash)
Actions.register("Slide", Combat.slide)
Actions.register("BlockStart", Combat.blockStart)
Actions.register("BlockEnd", Combat.blockEnd)
Actions.register("Ability", Combat.ability)
Actions.register("Awaken", Combat.awaken)
Actions.register("ChargeStart", Combat.chargeStart)
Actions.register("ChargeEnd", Combat.chargeEnd)
Actions.register("SprintStart", Combat.sprintStart)
Actions.register("SprintEnd", Combat.sprintEnd)
Actions.register("AirJump", AirJumpService.request)
Actions.register("Special", UltModes.special)
Actions.register("RiseStart", UltModes.riseStart)
Actions.register("RiseEnd", UltModes.riseEnd)
Actions.register("SinkStart", UltModes.sinkStart)
Actions.register("SinkEnd", UltModes.sinkEnd)
Actions.start()

-- Studio test hook (docs/STUDIO_TEST_PLAN.md S2): proves the server booted without errors.
workspace:SetAttribute("ServerReady", true)
print("[Server] ready")
