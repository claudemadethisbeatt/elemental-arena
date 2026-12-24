--!strict
--[[
	Lets a defeated body fall. The server swaps the joints for ball sockets, gives the body a shove and takes its physics
	away from the client that owned it, so the victim and everybody watching see one and the same fall. The thirteen joints
	stay on the body, only switched off (Shared/RigRules still finds them); the next life is a new body.

	Works for both kinds of rig Roblox builds: Motor6D joints and AnimationConstraint joints.
]]

local PhysicsService = game:GetService("PhysicsService")

local Ragdoll = {}

local GROUP = "Fallen"
Ragdoll.GROUP = GROUP
-- How far each joint may bend, degrees. The Root joint stays: it only ties the unseen root part to the hips.
local LIMITS: { [string]: number } = {
	Waist = 35,
	Neck = 45,
	LeftShoulder = 100,
	RightShoulder = 100,
	LeftElbow = 70,
	RightElbow = 70,
	LeftHip = 65,
	RightHip = 65,
	LeftKnee = 70,
	RightKnee = 70,
	LeftAnkle = 30,
	RightAnkle = 30,
}
-- The parts that meet the ground. Limbs of one body, and two fallen bodies, pass through each other.
local SOLID: { [string]: boolean } = {
	Head = true,
	UpperTorso = true,
	LowerTorso = true,
	LeftLowerArm = true,
	RightLowerArm = true,
	LeftLowerLeg = true,
	RightLowerLeg = true,
	LeftFoot = true,
	RightFoot = true,
}

local function attachment(part: BasePart, frame: CFrame): Attachment
	local made = Instance.new("Attachment")
	made.Name = "RagdollPoint"
	made.CFrame = frame
	made.Parent = part
	return made
end

local function socket(joint: Instance, a: Attachment, b: Attachment, limit: number)
	local made = Instance.new("BallSocketConstraint")
	made.Name = "Ragdoll" .. joint.Name
	made.Attachment0 = a
	made.Attachment1 = b
	made.LimitsEnabled = true
	made.UpperAngle = limit
	made.TwistLimitsEnabled = true
	made.TwistLowerAngle = -limit * 0.5
	made.TwistUpperAngle = limit * 0.5
	made.Parent = joint.Parent
end

-- Let `model` fall, pushed along `push` (studs a second). Safe on a body that already fell.
function Ragdoll.collapse(model: Model, push: Vector3)
	if model:GetAttribute("Ragdolled") == true then
		return
	end
	model:SetAttribute("Ragdolled", true)
	local root = model:FindFirstChild("HumanoidRootPart")
	for _, item in model:GetDescendants() do
		local limit = LIMITS[item.Name]
		if limit and item:IsA("Motor6D") then
			local a, b = item.Part0, item.Part1
			if a and b then
				socket(item, attachment(a, item.C0), attachment(b, item.C1), limit)
				item.Enabled = false
			end
		elseif limit and item:IsA("AnimationConstraint") then
			local a, b = item.Attachment0, item.Attachment1
			if a and b then
				socket(item, a, b, limit)
				item.Enabled = false
			end
		elseif item:IsA("BasePart") and SOLID[item.Name] then
			item.CollisionGroup = GROUP
			item.CanCollide = true
		end
	end
	if root and root:IsA("BasePart") and not root.Anchored then
		pcall(function()
			root:SetNetworkOwner(nil)
		end)
		root.AssemblyLinearVelocity = push
		root.AssemblyAngularVelocity = Vector3.new(push.Z, 0, -push.X) * 0.12
	end
end

function Ragdoll.start()
	PhysicsService:RegisterCollisionGroup(GROUP)
	PhysicsService:CollisionGroupSetCollidable(GROUP, GROUP, false)
end

return Ragdoll
