--!strict
--[[
	Watches the local fighter come down, with the rules the server uses (Shared/LandingRules), so that a press right after a
	hard landing is asked for as the landing's strike and everything else stays an ordinary one. It decides nothing: the
	server saw the same fall and has the last word.

	The moment the strike is open a small ring opens at the feet, on this screen only.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local DuelRules = require(ReplicatedStorage.Shared.DuelRules)
local DuelState = require("./Duel/DuelState")
local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local FxParts = require("./Vfx/FxParts")
local FxTint = require("./Vfx/FxTint")
local LandingConfig = require(ReplicatedStorage.Shared.Config.Landing)
local LandingRules = require(ReplicatedStorage.Shared.LandingRules)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local SlotModel = require("./Hud/SlotModel")
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)

local LandingWatch = {}

local CALM = 8 -- studs a second up or down: standing or walking needs no look at the ground
local CUE_RADIUS = 3.2

local running: RBXScriptConnection? = nil
local body: Model? = nil
local watch = LandingRules.new()
local teleportedAt: unknown = nil

-- Is this fighter going over the edge of the duel they are in?
function LandingWatch.isOffFloor(at: Vector3): boolean
	local duel = DuelState.mine()
	return duel ~= nil
		and DuelRules.isOffFloor(at.X - duel.x, at.Y - duel.y, at.Z - duel.z, duel.radius)
end

local function isBarred(character: Model, root: BasePart): boolean
	local moved = character:GetAttribute("TeleportedAt")
	if moved ~= teleportedAt then
		teleportedAt = moved
		return true
	end
	return root.Anchored
		or character:GetAttribute("SpawnDropState") == "Diving"
		or character:GetAttribute(UltModeRules.ALOFT) == true
		or LandingWatch.isOffFloor(root.Position)
end

local function isReady(character: Model): boolean
	return SlotModel.canAsk(
		character:GetAttribute(Presentation.landingReadyAttribute()),
		workspace:GetServerTimeNow(),
		true
	)
end

local function step()
	local character = Players.LocalPlayer.Character
	if character ~= body then
		body = character
		watch = LandingRules.new()
		teleportedAt = if character then character:GetAttribute("TeleportedAt") else nil
	end
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not (character and root and root:IsA("BasePart")) then
		return
	end
	local barred = isBarred(character, root)
	if
		watch.peak == nil
		and not watch.barred
		and not barred
		and math.abs(root.AssemblyLinearVelocity.Y) < CALM
	then
		return
	end
	local seen = FighterSensor.sense(character)
	if seen == nil then
		watch = LandingRules.new()
		return
	end
	local hard = LandingRules.observe(watch, LandingConfig, {
		y = seen.y,
		vy = seen.vy,
		grounded = seen.grounded,
		barred = barred,
	}, os.clock())
	if hard and isReady(character) then
		FxParts.ring(
			root.Position - Vector3.new(0, 2.8, 0),
			CUE_RADIUS,
			FxTint.forCharacter(character).core,
			LandingConfig.windowMs,
			0.35
		)
	end
end

-- Is a strike pressed now the landing's?
function LandingWatch.isOpen(): boolean
	local character = body
	return character ~= nil
		and character == Players.LocalPlayer.Character
		and LandingRules.isOpen(watch, LandingConfig, os.clock())
		and isReady(character)
end

function LandingWatch.use()
	LandingRules.use(watch)
end

function LandingWatch.start()
	if running == nil then
		running = RunService.Heartbeat:Connect(step)
	end
end

function LandingWatch.stop()
	if running then
		running:Disconnect()
		running = nil
	end
	body = nil
	watch = LandingRules.new()
end

return LandingWatch
