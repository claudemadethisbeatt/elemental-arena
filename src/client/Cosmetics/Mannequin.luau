--!strict
--[[
	A figure in a window: the canonical body, alive in a class's own idle and in any look, turning slowly by itself or by
	hand. Nothing simulates inside a ViewportFrame, so the joints are worked out here, from the same poses the fighter
	itself takes. The light stands behind the eye and turns with it, so the side one sees is the side that is lit. As a
	silhouette it is one dark shape with the class's light behind it.

	A figure never stays empty or half there. The body it is made from comes from the server and may not have arrived, or
	only in part, when a window opens: then it is asked for again until it is whole. What the window asks for is one
	wish, with a number that only goes up; the figure is brought to the newest wish once a frame, so however fast somebody
	moves through classes and looks, the last one is what stands there and nothing of the others is left. A look that
	cannot be put on gives way to the class's plain one, and that to the bare body.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local ClipFamilies = require("../Animation/ClipFamilies")
local ClipLibrary = require("../Animation/ClipLibrary")
local ConserveMotion = require("../Settings/ConserveMotion")
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local Dresser = require("./Dresser")
local HudKit = require("../Hud/HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("../Hud/Palette")
local PoseBuilder = require("../Animation/PoseBuilder")
local RigRules = require(ReplicatedStorage.Shared.RigRules)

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
	-- is there a whole body in the window, and in which class and look does it stand?
	showing: () -> (boolean, string, string?),
	step: (dt: number) -> (),
	destroy: () -> (),
}

type Rig = { model: Model, joints: { Joint }, whole: boolean }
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
local LIMBS = {
	"HumanoidRootPart",
	"Head",
	"UpperTorso",
	"LowerTorso",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}
local Mannequin = {}

local RETRY_MS = 200
local MOST_TRIES = 50 -- ten seconds in all
local WHOLE_TRIES = 15 -- after three, what there is of a body has to do, until the whole of it comes
local STILL_AT = 0.6 -- the moment of its idle a figure holds under reduced motion
local TURN = 0.45 -- radians a second
local REST = 1.4 -- seconds it stays as it was left before it turns by itself again
local HOME_REST = 4
Mannequin.HOME = 0.5 -- three quarters from the front

-- Has everything of this body arrived?
local function isWhole(model: Model): boolean
	for _, name in LIMBS do
		if model:FindFirstChild(name) == nil then
			return false
		end
	end
	local present: { [string]: boolean } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Motor6D") or item:IsA("AnimationConstraint") then
			present[item.Name] = true
		end
	end
	return #RigRules.missing(present) == 0
end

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

-- A body for the window, still and unseen where it should be. nil: there is none to copy yet.
local function newRig(world: Instance): Rig?
	local model = body()
	if model == nil or model:FindFirstChild("HumanoidRootPart") == nil then
		return nil
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.LocalTransparencyModifier = 0 -- a copy of one's own fighter may have been hidden from its own eyes
			if part.Name == "HumanoidRootPart" then
				part.Transparency = 1
			end
		end
	end
	model.Parent = world
	return { model = model, joints = jointsOf(model), whole = isWhole(model) }
end

-- The pose of this class (or of a fall) at a moment.
local function poseAt(classId: string, clip: string?, now: number): PoseBuilder.Pose
	local flying = if clip then ClipLibrary.CLIPS[clip] else nil
	if flying then
		local span = math.max(1e-3, flying.duration - flying.loopStart)
		return PoseBuilder.samplePose(flying, flying.loopStart + now % span)
	end
	return ClipLibrary.computeCombatIdlePose(
		now,
		0,
		ClipFamilies.getStancePatch(classId),
		classId,
		1
	)
end

function Mannequin.build(parent: GuiObject, classId: string, lookId: string?): Mannequin
	local frame = Instance.new("ViewportFrame")
	frame.Name = "Figure"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(150, 140, 140)
	frame.Parent = parent
	local world = Instance.new("WorldModel")
	world.Parent = frame
	local camera = Instance.new("Camera")
	camera.FieldOfView = 34
	camera.Parent = frame
	frame.CurrentCamera = camera

	-- what the window asks for, and the number of the wish
	local class, shown, clip = classId, lookId, nil :: string?
	local wish = 1
	-- what stands there, and for which wish it was dressed
	local rig: Rig? = nil
	local dress: Dresser.Dress? = nil
	local granted = 0
	local tries, retryAt = 0, -math.huge
	local gone = false

	local dark = false
	local angle = Mannequin.HOME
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
	-- what is new comes in out of the light rather than all at once
	local function arrive()
		frame.ImageTransparency = 0.55
		HudKit.tween(frame, 0.22, { ImageTransparency = 0 })
	end
	local function undress()
		if dress then
			dress.clear()
			dress = nil
		end
	end
	local function unmount()
		undress()
		if rig then
			rig.model:Destroy()
			rig = nil
		end
	end
	local function stand()
		if rig then
			local now = if ConserveMotion.isOn() then STILL_AT else os.clock()
			solve(rig.model, rig.joints, poseAt(class, clip, now))
			if dress then
				dress.follow()
				dress.spin(os.clock())
				if not ConserveMotion.isOn() then
					dress.live(now, if clip then "fierce" else "calm", if clip then 26 else 0)
				end
			end
		end
	end
	-- The look that was asked for; if it cannot be put on, the class's plain one; if that cannot, none.
	local function redress()
		undress()
		if rig == nil then
			return
		end
		for _, id in { shown or "", Cosmetics.default("look", class) } do
			local ok, made = pcall(Dresser.dress, rig.model, id, true)
			if ok and made then
				dress = made
				return
			end
		end
	end
	-- Bring the figure to the newest wish.
	local function settle()
		local now = os.clock()
		if (rig == nil or not rig.whole) and tries < MOST_TRIES and now >= retryAt then
			tries += 1
			retryAt = now + Ms.seconds(RETRY_MS)
			local better = newRig(world)
			if better and (better.whole or rig == nil and tries >= WHOLE_TRIES) then
				unmount()
				rig = better
				granted = 0
			elseif better then
				better.model:Destroy()
			end
		end
		if rig and granted ~= wish then
			granted = wish
			redress()
		end
		stand()
	end
	light()
	look()
	settle()
	return {
		frame = frame,
		wear = function(id)
			if id ~= shown then
				shown = id
				wish += 1
				arrive()
			end
		end,
		stance = function(id)
			if id ~= class then
				class = id
				wish += 1
				light()
			end
		end,
		pose = function(id)
			if id ~= clip then
				clip = id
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
		showing = function()
			return rig ~= nil and granted == wish, class, shown
		end,
		silhouette = function(on)
			dark = on
			light()
		end,
		step = function(dt)
			if gone then
				return
			end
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
			settle()
		end,
		destroy = function()
			gone = true
			unmount()
			frame:Destroy()
		end,
	}
end

return Mannequin
