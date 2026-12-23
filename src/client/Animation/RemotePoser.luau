--!strict
--[[
	Poses OTHER players' rigs so everyone sees the same moment: a victim's feet planted against an ult
	shockwave, a faller's dive, a superhero landing. The local character still uses ProceduralAnimator;
	this only blends a clip's pose over a remote rig while it is playing, then lets go.

	Each frame, after the Animator has written the rig, every active joint is set to
	current:Lerp(clipPose, weight). Because it blends over whatever the remote rig is doing, no rest pose
	has to be captured, and the blend in/out is smooth. The clip data and sampler are the same ones the
	local animator uses (ClipFamilies / PoseBuilder.samplePose).

	Cleanup: a pose ends at its time, when the character is removed, or on stop()/clearAll().
]]

local RunService = game:GetService("RunService")

local ClipFamilies = require("./ClipFamilies")
local PoseBuilder = require("./PoseBuilder")

type JointKey = PoseBuilder.JointKey
type ClipDef = PoseBuilder.ClipDef

type Entry = {
	joints: { [JointKey]: any },
	clip: ClipDef,
	clipStart: number,
	leaving: boolean, -- let go of: only blending out
	startedAt: number,
	endsAt: number,
	chain: string?,
	ancestry: RBXScriptConnection,
}

local JOINT_NAMES: { [JointKey]: string } = {
	Root = "Root",
	Waist = "Waist",
	Neck = "Neck",
	LeftArm = "LeftShoulder",
	RightArm = "RightShoulder",
	LeftElbow = "LeftElbow",
	RightElbow = "RightElbow",
	LeftLeg = "LeftHip",
	RightLeg = "RightHip",
	LeftKnee = "LeftKnee",
	RightKnee = "RightKnee",
	LeftAnkle = "LeftAnkle",
	RightAnkle = "RightAnkle",
}

local BLEND_IN = 0.12
local BLEND_OUT = 0.25
local MAX_SECONDS = 12

local RemotePoser = {}

-- True while Animation/RemoteAnimator poses these bodies and calls `step` itself, after its own work.
RemotePoser.driven = false

local active: { [Model]: Entry } = {}
local stepConn: RBXScriptConnection? = nil

local function captureJoints(character: Model): { [JointKey]: any }
	local joints: { [JointKey]: any } = {}
	for _, inst in character:GetDescendants() do
		if inst:IsA("Motor6D") or inst:IsA("AnimationConstraint") then
			for key, name in JOINT_NAMES do
				if joints[key] == nil and inst.Name == name then
					joints[key] = inst
				end
			end
		end
	end
	return joints
end

RemotePoser.jointsOf = captureJoints

local function release(character: Model)
	local entry = active[character]
	if entry then
		entry.ancestry:Disconnect()
		active[character] = nil
	end
	if next(active) == nil and stepConn then
		stepConn:Disconnect()
		stepConn = nil
	end
end

local function smooth(x: number): number
	local c = math.clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

local function step()
	local now = os.clock()
	for character, entry in active do
		if
			now >= entry.endsAt
			or not character.Parent
			or character:GetAttribute("RagdollSeq") ~= nil
		then
			release(character)
		else
			local clip = entry.clip
			local t = now - entry.clipStart
			if t >= clip.duration then
				if clip.looped then
					local span = math.max(1e-3, clip.duration - clip.loopStart)
					t = clip.loopStart + (t - clip.loopStart) % span
				elseif entry.chain and ClipFamilies.CLIPS[entry.chain] then
					entry.clip = ClipFamilies.CLIPS[entry.chain]
					entry.clipStart = now
					entry.chain = ClipFamilies.CHAINS[entry.chain]
					t = 0
				else
					t = clip.duration -- hold the last pose until the time is up
				end
			end
			local weight = math.min(
				smooth((now - entry.startedAt) / BLEND_IN),
				smooth((entry.endsAt - now) / BLEND_OUT)
			)
			local pose = PoseBuilder.samplePose(entry.clip, t)
			for key, joint in entry.joints do
				if joint.Parent then
					joint.Transform = joint.Transform:Lerp(pose[key] or CFrame.identity, weight)
				end
			end
		end
	end
end

function RemotePoser.step()
	if next(active) ~= nil then
		step()
	end
end

-- Pose `character` with the named clip for `seconds` (looped clips hold for the whole time).
function RemotePoser.play(character: Model, clipName: string, seconds: number): boolean
	local clip = ClipFamilies.CLIPS[clipName]
	if not clip or not character.Parent then
		return false
	end
	release(character)
	local joints = captureJoints(character)
	if next(joints) == nil then
		return false
	end
	local now = os.clock()
	active[character] = {
		joints = joints,
		clip = clip,
		clipStart = now,
		startedAt = now,
		endsAt = now + math.clamp(seconds, 0.1, MAX_SECONDS),
		chain = ClipFamilies.CHAINS[clipName],
		leaving = false,
		ancestry = character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				release(character)
			end
		end),
	}
	if not stepConn and not RemotePoser.driven then
		stepConn = RunService.PreSimulation:Connect(step)
	end
	return true
end

function RemotePoser.isPlaying(character: Model): boolean
	local entry = active[character]
	return entry ~= nil and not entry.leaving
end

-- Let go of a body, blending out of the pose it holds.
function RemotePoser.stop(character: Model)
	local entry = active[character]
	if entry then
		entry.endsAt = math.min(entry.endsAt, os.clock() + BLEND_OUT)
		entry.leaving = true
	end
end

function RemotePoser.clearAll()
	for character in active do
		release(character)
	end
end

return RemotePoser
