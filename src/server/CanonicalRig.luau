--!strict
--[[
	Builds the one body every fighter and training dummy has: Roblox's plain R15 rig from a description that names no
	asset, or a designer's own model from ServerStorage.CanonicalRig when it has all thirteen joints
	(Shared/RigRules). No accessory, no layered clothing, no avatar scale.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local RigRules = require(ReplicatedStorage.Shared.RigRules)

local CanonicalRig = {}

-- The names of the joints a body has, Motor6D or AnimationConstraint alike.
function CanonicalRig.joints(model: Instance): { [string]: boolean }
	local present: { [string]: boolean } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Motor6D") or item:IsA("AnimationConstraint") then
			present[item.Name] = true
		end
	end
	return present
end

function CanonicalRig.description(): HumanoidDescription
	local made = Instance.new("HumanoidDescription")
	-- the plain proportions the clips are authored for
	made.HeightScale, made.WidthScale, made.DepthScale, made.HeadScale = 1, 1, 1, 1
	made.BodyTypeScale, made.ProportionScale = 0, 0
	local colors = RigRules.BODY_COLORS
	made.HeadColor = Color3.fromHex(colors.head)
	made.TorsoColor = Color3.fromHex(colors.torso)
	made.LeftArmColor = Color3.fromHex(colors.arms)
	made.RightArmColor = Color3.fromHex(colors.arms)
	made.LeftLegColor = Color3.fromHex(colors.legs)
	made.RightLegColor = Color3.fromHex(colors.legs)
	return made
end

local function designed(): Model?
	local found = ServerStorage:FindFirstChild(RigRules.TEMPLATE_NAME)
	if not (found and found:IsA("Model")) then
		return nil
	end
	local missing = RigRules.missing(CanonicalRig.joints(found))
	if #missing > 0 or not found:FindFirstChildOfClass("Humanoid") then
		warn(
			"[Rig] ServerStorage."
				.. RigRules.TEMPLATE_NAME
				.. " is not used: it lacks "
				.. (if #missing > 0 then table.concat(missing, ", ") else "a Humanoid")
		)
		return nil
	end
	return found:Clone()
end

-- A new, unparented body. Yields while the engine builds it, and errors if the engine cannot.
function CanonicalRig.build(name: string): (Model, Humanoid)
	local model = designed()
		or Players:CreateHumanoidModelFromDescription(
			CanonicalRig.description(),
			Enum.HumanoidRigType.R15
		)
	model.Name = name
	model:SetAttribute(RigRules.MARK, true)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	assert(humanoid, "a humanoid model has a Humanoid")
	humanoid.BreakJointsOnDeath = false -- a defeated body falls (Server/Ragdoll), it does not come apart
	assert(model:FindFirstChild("HumanoidRootPart"), "a humanoid model has a HumanoidRootPart")
	return model, humanoid
end

return CanonicalRig
