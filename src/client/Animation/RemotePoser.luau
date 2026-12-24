--!strict
--[[
	Poses OTHER players' rigs so everyone sees the same moment: a victim's feet planted against an ult
	shockwave, a faller's dive, a superhero landing. The local character still uses ProceduralAnimator;
	this only blends a clip's pose over a remote rig while it is playing, then lets go.

	Each frame, after the Animator has written the rig, every active joint is set to
	under:Lerp(clipPose, weight), where `under` is what the rig itself does: what somebody else wrote into the
	joint since the last frame, or, on a body nobody else poses (a training dummy, a fighter far away), what was
	there before the first pose. That is also what a body is given back, so none is left standing in a pose. The
	clip data and sampler are the same ones the local animator uses (ClipFamilies / PoseBuilder.samplePose).

	Cleanup: a pose ends at its time, when the character is removed, or on stop()/clearAll().
]]

local RunService = game:GetService("RunService")

local ClipFamilies = require("./ClipFamilies")
local PoseBuilder = require("./PoseBuilder")

type JointKey = PoseBuilder.JointKey
type ClipDef = PoseBuilder.ClipDef
type Pose = PoseBuilder.Pose

type Entry = {
	joints: { [JointKey]: any },
	under: Pose, -- the body's own pose, below this one
	wrote: Pose, -- what this module wrote last: anything else in a joint is somebody else's
	from: Pose?, -- the pose that was on the body when this one took over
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

local function same(a: CFrame, b: CFrame): boolean
	return (a.Position - b.Position).Magnitude < 1e-3
		and (a.LookVector - b.LookVector).Magnitude < 1e-3
		and (a.UpVector - b.UpVector).Magnitude < 1e-3
end

-- `replaced`: another pose takes over in this moment, so the joints stay as they are.
local function release(character: Model, replaced: boolean?)
	local entry = active[character]
	if entry then
		entry.ancestry:Disconnect()
		active[character] = nil
		if not replaced and character:GetAttribute("RagdollSeq") == nil then
			for key, joint in entry.joints do
				local last = entry.wrote[key] :: CFrame?
				if joint.Parent and last and same(joint.Transform, last) then
					joint.Transform = entry.under[key]
				end
			end
		end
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
			local arrived = smooth((now - entry.startedAt) / BLEND_IN)
			local staying = smooth((entry.endsAt - now) / BLEND_OUT)
			local pose = PoseBuilder.samplePose(entry.clip, t)
			local from = entry.from
			for key, joint in entry.joints do
				if joint.Parent then
					local last = entry.wrote[key] :: CFrame?
					if last == nil or not same(joint.Transform, last) then
						entry.under[key] = joint.Transform
					end
					local under = entry.under[key]
					local start = if from then from[key] or under else under
					local shown = start:Lerp(pose[key] or CFrame.identity, arrived)
					shown = under:Lerp(shown, staying)
					joint.Transform = shown
					entry.wrote[key] = shown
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
	local before = active[character]
	release(character, true)
	local joints = if before then before.joints else captureJoints(character)
	if next(joints) == nil then
		return false
	end
	local now = os.clock()
	active[character] = {
		joints = joints,
		under = if before then before.under else {},
		wrote = if before then before.wrote else {},
		from = if before then table.clone(before.wrote) else nil,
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

-- The clip a body is in the middle of, nil when it has been let go of.
function RemotePoser.current(character: Model): ClipDef?
	local entry = active[character]
	return if entry and not entry.leaving then entry.clip else nil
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
