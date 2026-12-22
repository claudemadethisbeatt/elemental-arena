--!strict
--[[
	A figure in a window: the canonical body in a class's stance and in any look, turning slowly. Nothing simulates inside a
	ViewportFrame, so the joints are worked out here, from the same poses the fighter itself takes. As a silhouette it is
	one dark shape with the class's light behind it.
]]

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

local ClipFamilies = require("../Animation/ClipFamilies")
local ClipLibrary = require("../Animation/ClipLibrary")
local Dresser = require("./Dresser")
local Palette = require("../Hud/Palette")
local PoseBuilder = require("../Animation/PoseBuilder")

export type Mannequin = {
	frame: ViewportFrame,
	wear: (lookId: string) -> (),
	stance: (classId: string) -> (),
	silhouette: (on: boolean) -> (),
	step: (dt: number) -> (),
	destroy: () -> (),
}

type Joint = { key: string, from: BasePart, to: BasePart, c0: CFrame, c1: CFrame }

local KEYS: { [string]: string } = {
	Root = "Root",
	Waist = "Waist",
	Neck = "Neck",
	LeftShoulder = "LeftArm",
	RightShoulder = "RightArm",
	LeftElbow = "LeftElbow",
	RightElbow = "RightElbow",
	LeftHip = "LeftLeg",
	RightHip = "RightLeg",
	LeftKnee = "LeftKnee",
	RightKnee = "RightKnee",
	LeftAnkle = "LeftAnkle",
	RightAnkle = "RightAnkle",
	LeftWrist = "",
	RightWrist = "",
}
local TURN = 0.45 -- radians a second

local Mannequin = {}

local function body(): Model?
	local template = StarterPlayer:FindFirstChild("StarterCharacter")
		or Players.LocalPlayer.Character
	if not (template and template:IsA("Model")) then
		return nil
	end
	local before = template.Archivable
	template.Archivable = true
	local copy = template:Clone()
	template.Archivable = before
	for _, item in copy:GetDescendants() do
		if
			item:IsA("LuaSourceContainer")
			or item:IsA("Sound")
			or item:IsA("ParticleEmitter")
			or item.Name == "Look"
		then
			item:Destroy()
		end
	end
	return copy
end

local function jointsOf(model: Model): { Joint }
	local found: { Joint } = {}
	for _, item in model:GetDescendants() do
		local key = KEYS[item.Name]
		if key == nil then
			continue
		end
		if item:IsA("Motor6D") and item.Part0 and item.Part1 then
			table.insert(
				found,
				{ key = key, from = item.Part0, to = item.Part1, c0 = item.C0, c1 = item.C1 }
			)
		elseif item:IsA("AnimationConstraint") and item.Attachment0 and item.Attachment1 then
			local a, b = item.Attachment0, item.Attachment1
			table.insert(found, {
				key = key,
				from = a.Parent :: BasePart,
				to = b.Parent :: BasePart,
				c0 = a.CFrame,
				c1 = b.CFrame,
			})
		end
	end
	return found
end

-- Put every limb where the pose has it, outward from the root.
local function solve(model: Model, joints: { Joint }, pose: PoseBuilder.Pose)
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	root.CFrame = CFrame.new(0, 0, 0)
	local placed: { [Instance]: boolean } = { [root] = true }
	for _ = 1, #joints do
		local moved = false
		for _, joint in joints do
			if placed[joint.from] and not placed[joint.to] then
				local turn = pose[joint.key] or CFrame.identity
				joint.to.CFrame = joint.from.CFrame * joint.c0 * turn * joint.c1:Inverse()
				placed[joint.to] = true
				moved = true
			end
		end
		if not moved then
			break
		end
	end
end

function Mannequin.build(parent: GuiObject, classId: string, lookId: string?): Mannequin?
	local model = body()
	if not model then
		return nil
	end
	local frame = Instance.new("ViewportFrame")
	frame.Name = "Figure"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 140, 140)
	frame.LightDirection = Vector3.new(-0.6, -1, -0.8)
	frame.Parent = parent
	local world = Instance.new("WorldModel")
	world.Parent = frame
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			if part.Name == "HumanoidRootPart" then
				part.Transparency = 1
			end
		end
	end
	model.Parent = world
	local joints = jointsOf(model)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 34
	camera.Parent = frame
	frame.CurrentCamera = camera

	local dress: Dresser.Dress? = nil
	local shown: string? = nil
	local dark = false
	local angle = 0.5
	local class = classId

	local function light()
		local accent = Palette.accent(class)
		frame.LightColor = accent.core
		frame.ImageColor3 = if dark
			then accent.deep:Lerp(Color3.new(), 0.72)
			else Color3.new(1, 1, 1)
	end
	local function look()
		camera.CFrame = CFrame.lookAt(
			Vector3.new(math.sin(angle) * 10.5, 1.4, -math.cos(angle) * 10.5),
			Vector3.new(0, -0.2, 0)
		)
	end
	local function redress()
		if dress then
			dress.clear()
			dress = nil
		end
		if shown then
			dress = Dresser.dress(model, shown, true)
		end
	end
	local function stand(id: string)
		class = id
		solve(
			model,
			joints,
			ClipLibrary.computeCombatIdlePose(0.6, 0, ClipFamilies.getStancePatch(id))
		)
		light()
		redress()
	end
	shown = lookId
	stand(classId)
	look()
	return {
		frame = frame,
		wear = function(id)
			if id ~= shown then
				shown = id
				redress()
			end
		end,
		stance = stand,
		silhouette = function(on)
			dark = on
			light()
		end,
		step = function(dt)
			angle += dt * TURN
			look()
			if dress then
				dress.spin(os.clock())
			end
		end,
		destroy = function()
			if dress then
				dress.clear()
				dress = nil
			end
			frame:Destroy()
		end,
	}
end

return Mannequin
