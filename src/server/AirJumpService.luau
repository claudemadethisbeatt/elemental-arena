--!strict
--[[
	The double jump, decided here. A client asks (ActionRequest "AirJump", with the direction it holds); the server looks
	at the body itself: in the air, not yet leapt since it last stood, and in no combat state that forbids it. The push is
	a LinearVelocity constraint, like the dash's: it replicates and the owner's physics obeys it. It lives for
	AirJumpRules.PUSH_MS and is destroyed.

	The attribute AirJumpSeq counts the leaps, so every client can draw one the moment it happens.
	-- shortcut: the leap starts one round trip after the press; the client covers it with sound and effects at once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AirJumpRules = require(ReplicatedStorage.Shared.World.AirJumpRules)
local Contract = require(ReplicatedStorage.Shared.Net.Contract)
local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local Invulnerable = require(script.Parent.Invulnerable)
local MotionGuard = require(script.Parent.MotionGuard)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)

local AirJumpService = {}

local MAX_FORCE_PER_MASS = 3000

-- Bodies that have used their leap and not landed since.
local spent: { [BasePart]: boolean } = {}

local function watchForLanding(character: Model, root: BasePart)
	task.spawn(function()
		repeat
			task.wait(Ms.seconds(Timings.worldStepMs))
			local seen = if root:IsDescendantOf(workspace)
				then FighterSensor.sense(character)
				else nil
		until seen == nil
			or (seen.grounded and seen.vy < 5)
			-- a wind current gives the leap back
			or root:FindFirstChild("ValleyUpdraft") ~= nil
		spent[root] = nil
	end)
end

local function push(root: BasePart, velocity: Vector3)
	local attachment = Instance.new("Attachment")
	attachment.Name = "AirJumpAttachment"
	attachment.Parent = root
	local force = Instance.new("LinearVelocity")
	force.Name = "AirJump"
	force.Attachment0 = attachment
	force.RelativeTo = Enum.ActuatorRelativeTo.World
	force.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	force.VectorVelocity = velocity
	force.MaxForce = root.AssemblyMass * MAX_FORCE_PER_MASS
	force.Parent = root
	task.delay(Ms.seconds(AirJumpRules.PUSH_MS), function()
		force:Destroy()
		attachment:Destroy()
	end)
end

-- The AirJump action. Returns whether the fighter leapt.
function AirJumpService.request(player: Player, payload: Contract.ActionPayload): boolean
	local character = player.Character
	if not character then
		return false
	end
	local humanoid, root = FighterSensor.parts(character)
	local seen = FighterSensor.sense(character)
	if not (humanoid and root and seen) or root.Anchored or humanoid.Sit then
		return false
	end
	if
		seen.grounded
		or Invulnerable.isOn(character) -- sheltered: a spectator, somebody mid-change
		or character:GetAttribute(UltModeRules.ALOFT) == true -- he is flying: up is held, not leapt
		or spent[root]
		or seen.dropState == "Diving"
		or (seen.combatState ~= nil and AirJumpRules.BLOCKED[seen.combatState])
	then
		return false
	end
	local jump = AirJumpRules.jumpSpeed(
		humanoid.UseJumpPower,
		humanoid.JumpPower,
		humanoid.JumpHeight,
		workspace.Gravity
	)
	if jump < AirJumpRules.LEAST_JUMP_SPEED then
		return false
	end
	local x, y, z = AirJumpRules.velocity(
		seen.vx,
		seen.vy,
		seen.vz,
		payload.dx or 0,
		payload.dz or 0,
		humanoid.WalkSpeed,
		jump
	)
	spent[root] = true
	MotionGuard.grant(character, Ms.seconds(AirJumpRules.CARRY_MS))
	push(root, Vector3.new(x, y, z))
	character:SetAttribute(
		"AirJumpSeq",
		((character:GetAttribute("AirJumpSeq") :: number?) or 0) + 1
	)
	watchForLanding(character, root)
	return true
end

return AirJumpService
