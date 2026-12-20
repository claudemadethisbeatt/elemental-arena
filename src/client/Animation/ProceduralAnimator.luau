--!strict
--[[
	Procedural anime Motor6D / CFrame keyframe animator.
	Plays directly in Roblox Studio with ZERO uploaded AnimationIds required,
	while keeping empty "" AnimationId slots in AssetManifest intact for future overrides.

	Supports both R15 (Waist/Root/Neck/LeftShoulder/RightShoulder/LeftHip/RightHip)
	and R6 (RootJoint/Neck/Left Shoulder/Right Shoulder/Left Hip/Right Hip) Motor6Ds.
	Captures each joint's rest C0 on bindCharacter() and restores exact rest C0 on
	completion, cancellation, death, or unbind() so poses never drift or stick.
]]

local RunService = game:GetService("RunService")

type JointKey = string

type Pose = { [JointKey]: CFrame }

type Keyframe = {
	time: number,
	pose: Pose,
}

type ClipDef = {
	duration: number,
	looped: boolean,
	keyframes: { Keyframe },
}

local function rot(rx: number, ry: number, rz: number): CFrame
	return CFrame.Angles(math.rad(rx), math.rad(ry), math.rad(rz))
end

local function off(x: number, y: number, z: number, rx: number, ry: number, rz: number): CFrame
	return CFrame.new(x, y, z) * rot(rx, ry, rz)
end

local REST: Pose = {}

local CLIPS: { [string]: ClipDef } = {
	-- 4-stage melee combo
	MeleeHit1 = {
		duration = 0.28,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			{
				time = 0.07,
				pose = {
					Waist = rot(0, -18, 0),
					LeftArm = rot(-55, -25, 0),
					RightArm = rot(15, 20, -10),
				},
			},
			{
				time = 0.13,
				pose = {
					Root = off(0, 0, -0.35, 0, 22, 0),
					Waist = rot(8, 28, 0),
					Neck = rot(-4, -18, 0),
					LeftArm = off(0, 0, -0.3, -95, 8, 0),
					RightArm = rot(32, -25, -18),
				},
			},
			{ time = 0.28, pose = REST },
		},
	},
	MeleeHit2 = {
		duration = 0.30,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			{
				time = 0.08,
				pose = {
					Waist = rot(0, 24, 0),
					RightArm = rot(-48, 30, 0),
					LeftArm = rot(25, -22, 12),
				},
			},
			{
				time = 0.15,
				pose = {
					Root = off(0, 0, -0.45, 0, -28, 0),
					Waist = rot(10, -34, 0),
					Neck = rot(-5, 22, 0),
					RightArm = off(0, 0, -0.35, -98, -12, 0),
					LeftArm = rot(36, 22, 16),
				},
			},
			{ time = 0.30, pose = REST },
		},
	},
	MeleeHit3 = {
		duration = 0.38,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			{
				time = 0.10,
				pose = {
					Root = off(0, -0.25, 0, 0, -38, 0),
					Waist = rot(-12, -32, 0),
					RightArm = rot(-30, 0, 35),
					LeftArm = rot(20, 0, -30),
					RightLeg = rot(18, 0, 0),
				},
			},
			{
				time = 0.20,
				pose = {
					Root = off(0, 0.35, -0.45, 10, 42, 0),
					Waist = rot(-18, 45, 8),
					Neck = rot(14, -22, 0),
					RightArm = rot(-145, 10, 12),
					LeftArm = rot(45, 0, -38),
					RightLeg = rot(-55, 0, 10),
				},
			},
			{ time = 0.38, pose = REST },
		},
	},
	MeleeHit4 = {
		duration = 0.48,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			{
				time = 0.12,
				pose = {
					Root = off(0, -0.45, 0.3, -12, -45, 0),
					Waist = rot(-18, -35, 0),
					RightArm = rot(45, 0, 42),
					LeftArm = rot(35, 0, -28),
					LeftLeg = rot(-25, 0, 0),
					RightLeg = rot(25, 0, 0),
				},
			},
			{
				time = 0.22,
				pose = {
					Root = off(0, 0.1, -0.85, 22, 32, 0),
					Waist = rot(24, 38, 0),
					Neck = rot(-16, -24, 0),
					RightArm = off(0, 0, -0.45, -108, -14, 0),
					LeftArm = rot(-88, 18, 0),
					LeftLeg = rot(32, 0, 0),
					RightLeg = rot(-28, 0, 0),
				},
			},
			{
				time = 0.32,
				pose = {
					Root = off(0, 0.05, -0.65, -8, 16, 0),
					Waist = rot(-10, 16, 0),
					RightArm = rot(-82, -10, 0),
					LeftArm = rot(-68, 14, 0),
				},
			},
			{ time = 0.48, pose = REST },
		},
	},

	-- Low forward anime dash lean
	DirectionalDash = {
		duration = 0.24,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			{
				time = 0.06,
				pose = {
					Root = off(0, -0.35, -0.4, 28, 0, 0),
					Waist = rot(20, 0, 0),
					Neck = rot(-28, 0, 0),
					LeftArm = rot(52, 0, -18),
					RightArm = rot(52, 0, 18),
					LeftLeg = rot(-38, 0, 0),
					RightLeg = rot(42, 0, 0),
				},
			},
			{
				time = 0.18,
				pose = {
					Root = off(0, -0.25, -0.25, 22, 0, 0),
					Waist = rot(14, 0, 0),
					Neck = rot(-20, 0, 0),
					LeftArm = rot(40, 0, -14),
					RightArm = rot(40, 0, 14),
				},
			},
			{ time = 0.24, pose = REST },
		},
	},

	-- Braced cross-guard Block loop
	Block = {
		duration = 0.80,
		looped = true,
		keyframes = {
			{
				time = 0.00,
				pose = {
					Root = off(0, -0.22, 0, 8, 0, 0),
					Waist = rot(10, -10, 0),
					Neck = rot(-8, 8, 0),
					LeftArm = off(0.15, 0.1, -0.25, -92, 42, 18),
					RightArm = off(-0.15, 0.1, -0.25, -96, -42, -18),
					LeftLeg = rot(-16, 0, 0),
					RightLeg = rot(14, 0, 0),
				},
			},
			{
				time = 0.40,
				pose = {
					Root = off(0, -0.28, 0, 9, 0, 0),
					Waist = rot(12, -10, 0),
					Neck = rot(-10, 8, 0),
					LeftArm = off(0.15, 0.08, -0.25, -94, 42, 18),
					RightArm = off(-0.15, 0.08, -0.25, -98, -42, -18),
					LeftLeg = rot(-18, 0, 0),
					RightLeg = rot(16, 0, 0),
				},
			},
			{
				time = 0.80,
				pose = {
					Root = off(0, -0.22, 0, 8, 0, 0),
					Waist = rot(10, -10, 0),
					Neck = rot(-8, 8, 0),
					LeftArm = off(0.15, 0.1, -0.25, -92, 42, 18),
					RightArm = off(-0.15, 0.1, -0.25, -96, -42, -18),
					LeftLeg = rot(-16, 0, 0),
					RightLeg = rot(14, 0, 0),
				},
			},
		},
	},

	-- Subtle procedural jump takeoff & tuck
	Jump = {
		duration = 0.34,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			{
				time = 0.07,
				pose = {
					Root = off(0, -0.35, 0, 12, 0, 0),
					LeftLeg = rot(-26, 0, 0),
					RightLeg = rot(-26, 0, 0),
					LeftArm = rot(28, 0, -12),
					RightArm = rot(28, 0, 12),
				},
			},
			{
				time = 0.18,
				pose = {
					Root = off(0, 0.2, 0, -6, 0, 0),
					LeftLeg = rot(-42, 0, 0),
					RightLeg = rot(18, 0, 0),
					LeftArm = rot(-38, 0, -22),
					RightArm = rot(-38, 0, 22),
				},
			},
			{ time = 0.34, pose = REST },
		},
	},

	-- Ability 1 (Ignition Fist): raise fist HIGH -> explosive punch forward -> torso KNOCKED BACK on recoil
	Fire1EmberBurst = {
		duration = 0.62,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			-- Wind-up: raise right fist sky-high
			{
				time = 0.18,
				pose = {
					Root = off(0, -0.15, 0.2, -10, -22, 0),
					Waist = rot(-16, -24, 0),
					Neck = rot(14, 18, 0),
					RightArm = off(0, 0.2, 0, -162, 0, 18),
					LeftArm = rot(28, 0, -24),
					LeftLeg = rot(-18, 0, 0),
					RightLeg = rot(18, 0, 0),
				},
			},
			-- Explosive punch shoot forward
			{
				time = 0.30,
				pose = {
					Root = off(0, 0.0, -0.75, 18, 28, 0),
					Waist = rot(20, 32, 0),
					Neck = rot(-14, -22, 0),
					RightArm = off(0, 0, -0.5, -96, -8, 0),
					LeftArm = rot(42, 0, -22),
					LeftLeg = rot(26, 0, 0),
					RightLeg = rot(-24, 0, 0),
				},
			},
			-- Recoil: visibly knock torso slightly backward from blast
			{
				time = 0.44,
				pose = {
					Root = off(0, 0.05, 0.52, -18, 12, 0),
					Waist = rot(-22, 10, 0),
					Neck = rot(12, -8, 0),
					RightArm = rot(-80, -12, 24),
					LeftArm = rot(-24, 0, -34),
				},
			},
			{ time = 0.62, pose = REST },
		},
	},

	-- Ability 2 (Crimson Rush): driving heavy STOMPING wind-up / stride motion launching forward
	Fire2BrawlerRush = {
		duration = 0.56,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			-- Heavy raised knee stomp wind-up
			{
				time = 0.14,
				pose = {
					Root = off(0, 0.22, 0.18, -8, -18, 0),
					Waist = rot(8, -16, 0),
					RightLeg = off(0, 0.3, -0.25, -68, 0, 0),
					LeftLeg = rot(14, 0, 0),
					LeftArm = rot(-45, 0, -28),
					RightArm = rot(45, 0, 28),
				},
			},
			-- Stomp slam down
			{
				time = 0.24,
				pose = {
					Root = off(0, -0.45, -0.2, 20, 0, 0),
					Waist = rot(22, 10, 0),
					RightLeg = rot(12, 0, 0),
					LeftLeg = rot(-24, 0, 0),
					LeftArm = rot(52, 0, -22),
					RightArm = rot(52, 0, 22),
				},
			},
			-- Driving anime shoulder-rush stride forward
			{
				time = 0.38,
				pose = {
					Root = off(0, -0.25, -0.82, 32, 24, 0),
					Waist = rot(26, 28, 0),
					Neck = rot(-28, -20, 0),
					RightArm = rot(-68, 0, 28),
					LeftArm = rot(64, 0, -28),
					RightLeg = rot(48, 0, 0),
					LeftLeg = rot(-52, 0, 0),
				},
			},
			{ time = 0.56, pose = REST },
		},
	},

	-- Ability 3 (Infernal Roar): Goku-style full-body power-up roar (head back, arms flung wide, torso arched)
	Fire3FlameUpper = {
		duration = 0.72,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			-- Deep coil inward
			{
				time = 0.16,
				pose = {
					Root = off(0, -0.52, 0, 18, 0, 0),
					Waist = rot(24, 0, 0),
					Neck = rot(20, 0, 0),
					LeftArm = off(0.15, 0, -0.2, -72, 32, 20),
					RightArm = off(-0.15, 0, -0.2, -72, -32, -20),
					LeftLeg = rot(-28, 0, 0),
					RightLeg = rot(-28, 0, 0),
				},
			},
			-- Explosive roar peak: arch back, head skyward, arms thrown wide open
			{
				time = 0.32,
				pose = {
					Root = off(0, 0.18, 0, -14, 0, 0),
					Waist = rot(-26, 0, 0),
					Neck = rot(-42, 0, 0),
					LeftArm = rot(18, 0, -112),
					RightArm = rot(18, 0, 112),
					LeftLeg = rot(18, 0, -12),
					RightLeg = rot(18, 0, 12),
				},
			},
			-- Tremor hold
			{
				time = 0.52,
				pose = {
					Root = off(0, 0.24, 0, -16, 0, 0),
					Waist = rot(-28, 0, 0),
					Neck = rot(-46, 0, 0),
					LeftArm = rot(12, 0, -124),
					RightArm = rot(12, 0, 124),
					LeftLeg = rot(22, 0, -14),
					RightLeg = rot(22, 0, 14),
				},
			},
			{ time = 0.72, pose = REST },
		},
	},

	-- Awakening [G]: dramatic crouch -> skyward hover tremor -> transformation burst
	Awakening = {
		duration = 1.05,
		looped = false,
		keyframes = {
			{ time = 0.00, pose = REST },
			{
				time = 0.22,
				pose = {
					Root = off(0, -0.68, 0, 24, 0, 0),
					Waist = rot(28, 0, 0),
					Neck = rot(22, 0, 0),
					LeftArm = off(0.18, 0, -0.25, -80, 38, 16),
					RightArm = off(-0.18, 0, -0.25, -80, -38, -16),
					LeftLeg = rot(-36, 0, 0),
					RightLeg = rot(-36, 0, 0),
				},
			},
			{
				time = 0.48,
				pose = {
					Root = off(0, 0.55, 0, -12, 0, 0),
					Waist = rot(-22, 0, 0),
					Neck = rot(-38, 0, 0),
					LeftArm = rot(-148, 0, -48),
					RightArm = rot(-148, 0, 48),
					LeftLeg = rot(22, 0, -10),
					RightLeg = rot(10, 0, 10),
				},
			},
			{
				time = 0.78,
				pose = {
					Root = off(0, 0.62, 0, -16, 0, 0),
					Waist = rot(-28, 0, 0),
					Neck = rot(-44, 0, 0),
					LeftArm = rot(-132, 0, -82),
					RightArm = rot(-132, 0, 82),
					LeftLeg = rot(26, 0, -12),
					RightLeg = rot(16, 0, 12),
				},
			},
			{ time = 1.05, pose = REST },
		},
	},
}

type BoundJoint = {
	instance: Instance,
	isMotor: boolean,
	restC0: CFrame?,
	restTransform: CFrame,
}

local ProceduralAnimator = {}

local boundCharacter: Model? = nil
local joints: { [JointKey]: BoundJoint } = {}
local activeClipName: string? = nil
local activeClip: ClipDef? = nil
local elapsed = 0
local stepConn: RBXScriptConnection? = nil
local diedConn: RBXScriptConnection? = nil
local descendantConn: RBXScriptConnection? = nil
local warnThread: thread? = nil
local warnedForCharacter: Model? = nil

local JOINT_ALIASES: { { key: JointKey, names: { string } } } = {
	{ key = "Root", names = { "Root", "RootJoint" } },
	{ key = "Waist", names = { "Waist" } },
	{ key = "Neck", names = { "Neck" } },
	{ key = "LeftArm", names = { "LeftShoulder", "Left Shoulder" } },
	{ key = "RightArm", names = { "RightShoulder", "Right Shoulder" } },
	{ key = "LeftLeg", names = { "LeftHip", "Left Hip" } },
	{ key = "RightLeg", names = { "RightHip", "Right Hip" } },
}

local function applyTransform(entry: BoundJoint, cf: CFrame)
	if entry.isMotor then
		(entry.instance :: Motor6D).Transform = cf
	else
		(entry.instance :: AnimationConstraint).Transform = cf
	end
end

local function restoreAll()
	for _, entry in joints do
		if entry.instance.Parent then
			applyTransform(entry, entry.restTransform)
			if entry.isMotor and entry.restC0 ~= nil then
				(entry.instance :: Motor6D).C0 = entry.restC0
			end
		end
	end
end

local function countJoints(): number
	local n = 0
	for _ in joints do
		n += 1
	end
	return n
end

local function tryRegisterJoint(inst: Instance)
	local isMotor = inst:IsA("Motor6D")
	local isAnimConstraint = not isMotor and inst:IsA("AnimationConstraint")
	if not isMotor and not isAnimConstraint then
		return
	end
	for _, def in JOINT_ALIASES do
		if joints[def.key] == nil then
			for _, candidate in def.names do
				if inst.Name == candidate then
					if isMotor then
						local motor = inst :: Motor6D
						joints[def.key] = {
							instance = inst,
							isMotor = true,
							restC0 = motor.C0,
							restTransform = motor.Transform,
						}
					else
						local constraint = inst :: AnimationConstraint
						joints[def.key] = {
							instance = inst,
							isMotor = false,
							restC0 = nil,
							restTransform = constraint.Transform,
						}
					end
					return
				end
			end
		end
	end
end

local function captureAllJoints(character: Model)
	for _, desc in character:GetDescendants() do
		tryRegisterJoint(desc)
	end
end

local function cancelWarnThread()
	if warnThread then
		if coroutine.running() ~= warnThread and coroutine.status(warnThread) == "suspended" then
			pcall(task.cancel, warnThread)
		end
		warnThread = nil
	end
end

local function stopLoop()
	if stepConn then
		stepConn:Disconnect()
		stepConn = nil
	end
	activeClipName = nil
	activeClip = nil
	elapsed = 0
end

local function samplePose(clip: ClipDef, t: number): Pose
	local frames = clip.keyframes
	if #frames == 0 then
		return REST
	end
	if t <= frames[1].time then
		return frames[1].pose
	end
	if t >= frames[#frames].time then
		return frames[#frames].pose
	end

	local a = frames[1]
	local b = frames[#frames]
	for i = 1, #frames - 1 do
		if t >= frames[i].time and t <= frames[i + 1].time then
			a = frames[i]
			b = frames[i + 1]
			break
		end
	end

	local span = math.max(1e-4, b.time - a.time)
	local rawAlpha = math.clamp((t - a.time) / span, 0, 1)
	-- Smooth ease-out-in curve for snappy anime feel
	local alpha = rawAlpha * rawAlpha * (3 - 2 * rawAlpha)

	local out: Pose = {}
	for key in joints do
		local pa = a.pose[key] or CFrame.identity
		local pb = b.pose[key] or CFrame.identity
		out[key] = pa:Lerp(pb, alpha)
	end
	return out
end

function ProceduralAnimator.unbind()
	cancelWarnThread()
	stopLoop()
	restoreAll()
	table.clear(joints)
	if descendantConn then
		descendantConn:Disconnect()
		descendantConn = nil
	end
	if diedConn then
		diedConn:Disconnect()
		diedConn = nil
	end
	boundCharacter = nil
end

function ProceduralAnimator.bindCharacter(character: Model)
	ProceduralAnimator.unbind()
	boundCharacter = character

	-- Capture R15/R6 Motor6D and AnimationConstraint joints (RigidConstraint ignored)
	-- and keep listening for late-replicated joints.
	captureAllJoints(character)
	descendantConn = character.DescendantAdded:Connect(function(inst)
		if boundCharacter == character then
			tryRegisterJoint(inst)
		end
	end)

	-- One-shot diagnostic warning if a rig never exposes expected R15/R6 joints.
	warnThread = task.delay(2.0, function()
		warnThread = nil
		if
			boundCharacter == character
			and character.Parent ~= nil
			and countJoints() == 0
			and warnedForCharacter ~= character
		then
			warnedForCharacter = character
			warn(
				"[ProceduralAnimator] 0 Motor6D/AnimationConstraint joints bound on "
					.. character.Name
					.. " (check R15/R6 rig hierarchy)"
			)
		end
	end)

	local hum = character:FindFirstChildOfClass("Humanoid")
	if hum then
		diedConn = hum.Died:Connect(function()
			stopLoop()
			restoreAll()
		end)
	end
end

function ProceduralAnimator.getBoundJointCount(): number
	return countJoints()
end

function ProceduralAnimator.hasClip(clipName: string): boolean
	return CLIPS[clipName] ~= nil
end

function ProceduralAnimator.getClipNames(): { string }
	local out: { string } = {}
	for name in CLIPS do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

function ProceduralAnimator.play(clipName: string): boolean
	local clip = CLIPS[clipName]
	if not clip or not boundCharacter then
		return false
	end
	-- Refresh joint capture in case parts replicated right before the first action.
	if countJoints() == 0 then
		captureAllJoints(boundCharacter)
	end
	-- Avoid resetting an already looping clip
	if clip.looped and activeClipName == clipName and stepConn ~= nil then
		return true
	end

	stopLoop()
	activeClipName = clipName
	activeClip = clip
	elapsed = 0

	-- Drive Motor6D.Transform on RunService.Stepped (runs AFTER Roblox's Animator evaluates
	-- default idle/walk poses, so procedural anime keyframes override them cleanly every frame).
	stepConn = RunService.Stepped:Connect(function(_time: number, dt: number)
		local current = activeClip
		if not current or not boundCharacter or not boundCharacter.Parent then
			stopLoop()
			restoreAll()
			return
		end
		elapsed += dt
		if elapsed >= current.duration then
			if current.looped then
				elapsed %= current.duration
			else
				stopLoop()
				restoreAll()
				return
			end
		end
		local pose = samplePose(current, elapsed)
		for key, entry in joints do
			if entry.instance.Parent then
				local delta = pose[key] or CFrame.identity
				applyTransform(entry, entry.restTransform * delta)
			end
		end
	end)
	return true
end

function ProceduralAnimator.stopClip(clipName: string?)
	if clipName == nil or activeClipName == clipName then
		stopLoop()
		restoreAll()
	end
end

function ProceduralAnimator.stop()
	ProceduralAnimator.unbind()
end

return ProceduralAnimator
