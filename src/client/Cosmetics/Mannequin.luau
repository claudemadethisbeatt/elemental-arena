--!strict
--[[
	A figure in a window: the canonical body in a class's stance and in any look, turning slowly by itself or by hand.
	Nothing simulates inside a ViewportFrame, so the joints are worked out here, from the same poses the fighter itself
	takes. The light stands behind the eye and turns with it, so the side one sees is the side that is lit. As a silhouette
	it is one dark shape with the class's light behind it.
]]

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

local ClipFamilies = require("../Animation/ClipFamilies")
local ClipLibrary = require("../Animation/ClipLibrary")
local ConserveMotion = require("../Settings/ConserveMotion")
local Dresser = require("./Dresser")
local HudKit = require("../Hud/HudKit")
local Palette = require("../Hud/Palette")
local PoseBuilder = require("../Animation/PoseBuilder")

export type Mannequin = {
	frame: ViewportFrame,
	wear: (lookId: string) -> (),
	stance: (classId: string) -> (),
	silhouette: (on: boolean) -> (),
	-- in the middle of this clip instead of on guard (a fall); nil for the stance again
	pose: (clip: string?) -> (),
	glow: (color: Color3?) -> (), -- another light than the class's own
	turn: (radians: number) -> (), -- by hand
	hold: (on: boolean) -> (), -- a hand is on it: it does not turn by itself
	home: () -> (), -- back to the angle it is met at
	angle: () -> number,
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
local Mannequin = {}

local TURN = 0.45 -- radians a second
local REST = 1.4 -- seconds it stays as it was left before it turns by itself again
local HOME_REST = 4
Mannequin.HOME = 0.5 -- three quarters from the front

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
	local angle = Mannequin.HOME
	local class = classId
	local clip: string? = nil
	local tinted: Color3? = nil
	local held, homing = false, false
	local rest, speed = 0, TURN

	local function light()
		local accent = Palette.accent(class)
		frame.LightColor = tinted or accent.core
		frame.ImageColor3 = if dark
			then accent.deep:Lerp(Color3.new(), 0.72)
			else Color3.new(1, 1, 1)
	end
	local function look()
		-- a body lying in the air is longer than one that stands
		local far = if clip then 13.5 else 10.5
		camera.CFrame = CFrame.lookAt(
			Vector3.new(math.sin(angle) * far, 1.4, -math.cos(angle) * far),
			Vector3.new(0, -0.2, 0)
		)
		-- over the left shoulder of whoever looks
		frame.LightDirection = camera.CFrame:VectorToWorldSpace(Vector3.new(0.5, -0.8, -1))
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
	-- what is new comes in out of the light rather than all at once
	local function arrive()
		frame.ImageTransparency = 0.55
		HudKit.tween(frame, 0.22, { ImageTransparency = 0 })
	end
	local function stand(id: string)
		class = id
		local flying = if clip then ClipLibrary.CLIPS[clip] else nil
		local pose = if flying
			then flying.keyframes[math.ceil(#flying.keyframes / 2)].pose
			else ClipLibrary.computeCombatIdlePose(0.6, 0, ClipFamilies.getStancePatch(id), id)
		solve(model, joints, pose)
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
				arrive()
			end
		end,
		stance = function(id)
			if id ~= class then
				stand(id)
			end
		end,
		pose = function(id)
			if id ~= clip then
				clip = id
				stand(class)
				look()
				arrive()
			end
		end,
		glow = function(color)
			tinted = color
			light()
		end,
		turn = function(radians)
			homing = false
			angle += radians
			look()
		end,
		hold = function(on)
			held = on
			homing = false
			rest = REST
		end,
		home = function()
			homing = true
			rest = HOME_REST
			-- the short way round
			angle = (angle - Mannequin.HOME + math.pi) % (math.pi * 2) - math.pi + Mannequin.HOME
		end,
		angle = function()
			return angle
		end,
		silhouette = function(on)
			dark = on
			light()
		end,
		step = function(dt)
			if homing then
				angle += (Mannequin.HOME - angle) * (1 - math.exp(-dt * 16))
				homing = math.abs(angle - Mannequin.HOME) > 0.002
				speed = 0
			elseif held or rest > 0 or ConserveMotion.isOn() then
				rest = if held then rest else math.max(0, rest - dt)
				speed = 0
			else
				speed += (TURN - speed) * (1 - math.exp(-dt * 3))
			end
			angle += dt * speed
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
