--!strict
--[[
	Procedural anime combat animator runtime (R15). Plays in Studio with ZERO uploaded AnimationIds while
	the empty "" slots in AssetManifest stay intact for future overrides.

	Content lives in PoseBuilder (maths), ClipLibrary (core clips) and ClipFamilies (generated variants).
	This module owns binding, the single PreSimulation step, blending and the public API.

	Lifecycle (why our pose wins every frame)
	  - The default `Animate` LocalScript is disabled on bind and any of its playing tracks are stopped
	    (re-enabled on unbind/death), so nothing keeps writing Motor6D/AnimationConstraint Transforms.
	  - We write on RunService.PreSimulation, which runs after the Animator has evaluated the frame and
	    before physics consumes the joints.
	  - Rest Transform is captured as identity when default animation was live at bind time and restored
	    exactly on stop/unbind/Died.
]]

local RunService = game:GetService("RunService")

local ClassIdle = require("./ClassIdle")
local ClipFamilies = require("./ClipFamilies")
local ClipLibrary = require("./ClipLibrary")
local FootstepModel = require("../Audio/FootstepModel")
local PoseBuilder = require("./PoseBuilder")
local Secondary = require("./Secondary")
local Tempo = require("./Tempo")
local UltStances = require("./UltStances")

type JointKey = PoseBuilder.JointKey
type Pose = PoseBuilder.Pose
type ClipDef = PoseBuilder.ClipDef
export type ClipPhases = PoseBuilder.ClipPhases

local applyEase = PoseBuilder.applyEase
local FALL = ClipLibrary.FALL
local computeCombatIdlePose = ClipLibrary.computeCombatIdlePose
local computeRunPose = ClipLibrary.computeRunPose

local BLEND_IN_SECONDS = 0.07
local CLEARANCE_RATE = 3 -- full range per 0.33 s
local BLEND_OUT_SECONDS = 0.18
local RUN_IN_SECONDS = 0.16
local RUN_OUT_SECONDS = 0.17
local EMPOWER_BLEND_SECONDS = 0.3
local DIAGNOSTIC_DELAY_SECONDS = 2.0
-- A looping pose goes on for as long as the server says this is what the fighter is doing. Every other loop is a fall.
local HELD_BY: { [string]: string } = table.freeze({
	Block = "Blocking",
	EnergyCharge = "Charging",
	Slide = "Sliding",
	Stagger = "Stunned",
})
-- A pose is up before the server has answered, so it may wait this long for its reason, and no longer.
local UNHELD_SECONDS = 0.6
-- In the air, yet not moving at all for this long (a jump's top lasts a hundredth of it): the body stands on something.
local STILL_IN_AIR_SECONDS = 0.4

--------------------------------------------------------------------------------
-- Runtime
--------------------------------------------------------------------------------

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
local activeRequest: string? = nil -- the name it was asked for by: what stops it, whatever that name means by then
local combatState: string? = nil -- what the server says the fighter is doing (setCombatState)
local diving = false
local unheld = 0 -- seconds a looping pose has gone on with nothing to hold it
local stillInAir = 0
local elapsed = 0
local idleTime = 0
local runPhase = 0
local runWeight = 0
local atEase = false -- nobody is fighting this fighter (setAtEase)
local idleStyle: string? = nil -- the way it settles, if not its class's own (setIdle)
local stillFor = 0
local calm = 0
local sway = Secondary.new()
local mode: string? = nil -- the Awakened way of moving the body rides now (Animation/UltStances)
local modeShown: string? = nil
local modeWeight = 0
local struck = true -- the clip playing has already thrown its weight
local blendElapsed = 0
local blendDuration = BLEND_IN_SECONDS
local blending = false
local blendFromPose: Pose = {}
local currentPose: Pose = {}
local boundRoot: BasePart? = nil
local halted = false
local empowered = false
local clearanceTarget = 0
local clearanceShown = 0
local currentTier: ClipFamilies.Tier = "High"
local currentStyle = "Classic"
local currentClass = "InfernoBrawler"
local stancePatch: PoseBuilder.Spec? = nil
local gait = ClipFamilies.getGait("InfernoBrawler")
local walk = ClipFamilies.getWalk("InfernoBrawler")
local haste = 0 -- how much of a run the pace is (ClipFamilies.haste), followed smoothly
local HASTE_RATE = 8
local empoweredWeight = 0
local airborne = false
local airWeight = 0
local stateConn: RBXScriptConnection? = nil
local identityRest = false
local stepConn: RBXScriptConnection? = nil
local diedConn: RBXScriptConnection? = nil
local descendantConn: RBXScriptConnection? = nil
local animatorPlayedConn: RBXScriptConnection? = nil
local warnThread: thread? = nil
local reportedCharacter: Model? = nil
local animateScript: LocalScript? = nil
local animateWasEnabled = false
local stoppedDefaultTracks = 0

local JOINT_ALIASES: { { key: JointKey, name: string } } = {
	{ key = "Root", name = "Root" },
	{ key = "Waist", name = "Waist" },
	{ key = "Neck", name = "Neck" },
	{ key = "LeftArm", name = "LeftShoulder" },
	{ key = "RightArm", name = "RightShoulder" },
	{ key = "LeftElbow", name = "LeftElbow" },
	{ key = "RightElbow", name = "RightElbow" },
	{ key = "LeftLeg", name = "LeftHip" },
	{ key = "RightLeg", name = "RightHip" },
	{ key = "LeftKnee", name = "LeftKnee" },
	{ key = "RightKnee", name = "RightKnee" },
	{ key = "LeftAnkle", name = "LeftAnkle" },
	{ key = "RightAnkle", name = "RightAnkle" },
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
		if joints[def.key] == nil and inst.Name == def.name then
			if isMotor then
				local motor = inst :: Motor6D
				joints[def.key] = {
					instance = inst,
					isMotor = true,
					restC0 = motor.C0,
					restTransform = if identityRest then CFrame.identity else motor.Transform,
				}
			else
				local constraint = inst :: AnimationConstraint
				joints[def.key] = {
					instance = inst,
					isMotor = false,
					restC0 = nil,
					restTransform = if identityRest then CFrame.identity else constraint.Transform,
				}
			end
			return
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

--------------------------------------------------------------------------------
-- Default animation suppression (the "Animate vs procedural" overwrite war)
--------------------------------------------------------------------------------

local function isDefaultTrack(track: AnimationTrack): boolean
	local script = animateScript
	local animation: Instance? = track.Animation
	return script ~= nil and animation ~= nil and animation:IsDescendantOf(script)
end

local function stopDefaultTrack(track: AnimationTrack)
	if isDefaultTrack(track) then
		stoppedDefaultTracks += 1
		pcall(function()
			track:Stop(0)
		end)
	end
end

-- Returns true when default animation was live (so live Transforms are not a valid rest pose)
local function suppressDefaultAnimation(character: Model): boolean
	if character.FindFirstChild == nil then
		return false
	end
	local animate = character:FindFirstChild("Animate")
	if animateScript == nil and animate ~= nil and animate:IsA("LocalScript") then
		animateScript = animate
		animateWasEnabled = animate.Enabled
		animate.Enabled = false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.FindFirstChildOfClass == nil then
		return animateScript ~= nil
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator ~= nil then
		for _, track in animator:GetPlayingAnimationTracks() do
			stopDefaultTrack(track)
		end
		-- Anything the Animate script (or a respawn race) starts later is stopped on the spot
		if animatorPlayedConn == nil then
			animatorPlayedConn = animator.AnimationPlayed:Connect(stopDefaultTrack)
		end
	end
	return animateScript ~= nil or stoppedDefaultTracks > 0
end

local function restoreDefaultAnimation()
	if animatorPlayedConn then
		animatorPlayedConn:Disconnect()
		animatorPlayedConn = nil
	end
	local script = animateScript
	if script ~= nil and script.Parent ~= nil then
		script.Enabled = animateWasEnabled
	end
	animateScript = nil
	stoppedDefaultTracks = 0
end

--------------------------------------------------------------------------------
-- Pose sampling and blending
--------------------------------------------------------------------------------

local samplePose = PoseBuilder.samplePose

local function withAir(base: Pose, alpha: number): Pose
	if alpha < 0.005 then
		return base
	end
	local out: Pose = {}
	for key in joints do
		out[key] = (base[key] or CFrame.identity):Lerp(FALL[key] or CFrame.identity, alpha)
	end
	return out
end

local MODE_SPEED = 46 -- studs/s at which a stance is fully laid into
local MODE_BLEND = 0.28

local function withMode(base: Pose, dt: number): Pose
	modeWeight = math.clamp(modeWeight + (if mode then dt else -dt) / MODE_BLEND, 0, 1)
	if mode then
		modeShown = mode
	end
	local root = boundRoot
	if modeWeight <= 0 or modeShown == nil or root == nil then
		return base
	end
	local along = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity) / MODE_SPEED
	local ride = UltStances.pose(
		modeShown,
		idleTime,
		math.clamp(-along.Z, -1, 1),
		math.clamp(along.X, -1, 1),
		math.clamp(along.Y, -1, 1),
		math.clamp(-sway.yaw.at / 6, -1, 1)
	)
	if ride == nil then
		return base
	end
	local alpha = modeWeight * modeWeight * (3 - 2 * modeWeight)
	local out: Pose = {}
	for key in joints do
		out[key] = (base[key] or CFrame.identity):Lerp(ride[key] or CFrame.identity, alpha)
	end
	return out
end

local function getBaseLocomotionPose(dt: number): Pose
	idleTime += dt
	empoweredWeight =
		math.clamp(empoweredWeight + (if empowered then dt else -dt) / EMPOWER_BLEND_SECONDS, 0, 1)
	airWeight = math.clamp(airWeight + (if airborne then dt / 0.12 else -dt / 0.1), 0, 1)
	local targetRun = 0
	local root = boundRoot
	if root and root.Parent then
		local vel = root.AssemblyLinearVelocity
		local horizSpeed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
		-- held in place in mid-air, or the word of the landing never came: no reason to go on falling
		local resting = airborne and horizSpeed < 1 and math.abs(vel.Y) < 1
		stillInAir = if resting then stillInAir + dt else 0
		if stillInAir > STILL_IN_AIR_SECONDS then
			airborne = false
		end
		local pace = ClipFamilies.haste(horizSpeed)
		haste += math.clamp(pace - haste, -HASTE_RATE * dt, HASTE_RATE * dt)
		if horizSpeed > 1.5 then
			targetRun = math.clamp((horizSpeed - 1.5) / 14, 0, 1)
			runPhase += dt * FootstepModel.turning(horizSpeed)
		end
	end
	-- Rate-limited so stopping always settles in ~0.17 s, then smoothstepped for the visible curve
	if targetRun > runWeight then
		runWeight = math.min(targetRun, runWeight + dt / RUN_IN_SECONDS)
	else
		runWeight = math.max(targetRun, runWeight - dt / RUN_OUT_SECONDS)
	end

	local left = atEase and targetRun == 0 and not airborne and not empowered
	stillFor = if left then stillFor + dt else 0
	calm = math.clamp(
		calm
			+ (
				if stillFor > ClassIdle.SETTLE_SECONDS
					then dt / ClassIdle.EASE_SECONDS
					else -dt / ClassIdle.LEAVE_SECONDS
			),
		0,
		1
	)
	local idlePose =
		computeCombatIdlePose(idleTime, empoweredWeight, stancePatch, currentClass, calm, idleStyle)
	local airAlpha = airWeight * airWeight * (3 - 2 * airWeight)
	if runWeight < 0.005 then
		return withMode(withAir(idlePose, airAlpha), dt)
	end
	local weight = runWeight * runWeight * (3 - 2 * runWeight)
	local runPose = computeRunPose(runPhase, 0.55 + 0.45 * runWeight, gait, walk, haste)
	local out: Pose = {}
	for key in joints do
		local pa = idlePose[key] or CFrame.identity
		local pb = runPose[key] or CFrame.identity
		out[key] = pa:Lerp(pb, weight)
	end
	return withMode(withAir(out, airAlpha), dt)
end

-- Snapshot the live pose so the next state crossfades from exactly what is on screen (no pops)
local function beginBlend(duration: number)
	table.clear(blendFromPose)
	for key, cf in currentPose do
		blendFromPose[key] = cf
	end
	blending = next(blendFromPose) ~= nil
	blendElapsed = 0
	blendDuration = math.max(0.02, duration)
end

-- The body's own weight, over whatever is playing (Animation/Secondary).
local function settleWeight(dt: number): { [JointKey]: CFrame }?
	local root = boundRoot
	if root == nil or root.Parent == nil then
		return nil
	end
	local along = root.CFrame:VectorToObjectSpace(root.AssemblyLinearVelocity)
	local look = root.CFrame.LookVector
	Secondary.step(sway, currentClass, along.X, along.Z, math.atan2(-look.X, -look.Z), dt)
	return Secondary.offsets(sway)
end

local function clearClip()
	activeClipName = nil
	activeClip = nil
	activeRequest = nil
	elapsed = 0
	unheld = 0
end

-- Has a looping pose lost what it was for? Whoever raised it takes it down; this is for when that did not happen, so that
-- no fighter is ever left in a pose until they press something.
local function hasOverstayed(clip: ClipDef, frameSeconds: number): boolean
	if not clip.looped or combatState == nil then
		return false
	end
	local state = if activeRequest then HELD_BY[activeRequest] else nil
	local held = if state then combatState == state else diving or airborne
	unheld = if held then 0 else unheld + frameSeconds
	return unheld > UNHELD_SECONDS
end

-- Hitstop: the whole pose holds still until then. The body itself keeps moving; nothing about it is written.
local frozenUntil = 0

local function update(frameSeconds: number)
	local character = boundCharacter
	if halted or character == nil or not character.Parent then
		return
	end
	local dt = if os.clock() < frozenUntil then 0 else frameSeconds * Tempo.scale()

	local pose: Pose
	local clip = activeClip
	if clip ~= nil and hasOverstayed(clip, frameSeconds) then
		ProceduralAnimator.stopClip(nil)
		clip = nil
	end
	if clip ~= nil then
		elapsed += dt
		stillFor, calm = 0, 0
		local phases = clip.phases
		if not struck and phases and elapsed >= phases.anticipation + phases.snap then
			struck = true -- the blow is out: the shoulders go on after it
			Secondary.kick(sway, -70, if math.random() < 0.5 then 45 else -45, 0)
		end
		if elapsed >= clip.duration and clip.looped then
			local span = math.max(1e-3, clip.duration - clip.loopStart)
			elapsed = clip.loopStart + (elapsed - clip.loopStart) % span
		end
		if elapsed >= clip.duration then
			local finished = activeClipName
			clearClip()
			local chained = if finished then ClipFamilies.CHAINS[finished] else nil
			local chainedClip = if chained then ClipFamilies.CLIPS[chained] else nil
			if chainedClip ~= nil and boundRoot ~= nil then
				activeClipName = chained
				activeClip = chainedClip
				beginBlend(BLEND_IN_SECONDS)
				pose = samplePose(chainedClip, 0)
			else
				if boundRoot == nil then
					table.clear(currentPose)
					restoreAll()
					return
				end
				-- bleed straight into CombatIdle / RunBlend
				beginBlend(BLEND_OUT_SECONDS)
				pose = getBaseLocomotionPose(dt)
			end
		else
			pose = samplePose(clip, elapsed)
		end
	elseif boundRoot ~= nil then
		pose = getBaseLocomotionPose(dt)
	else
		return
	end

	local blendAlpha = 1
	if blending then
		blendElapsed += dt
		blendAlpha = applyEase(blendElapsed / blendDuration, "settle")
		if blendElapsed >= blendDuration then
			blending = false
		end
	end
	-- ease toward the accessory clearance so changing it never pops the arms
	local clearanceStep = dt * CLEARANCE_RATE
	clearanceShown += math.clamp(clearanceTarget - clearanceShown, -clearanceStep, clearanceStep)
	local clearance = if clearanceShown > 0.001
		then PoseBuilder.clearanceOffsets(clearanceShown)
		else nil
	local weight = settleWeight(dt)
	for key, entry in joints do
		if entry.instance.Parent then
			local target = pose[key] or CFrame.identity
			local extra = if clearance then clearance[key] else nil
			if extra then
				target = target * extra
			end
			local carried = if weight then weight[key] else nil
			if carried then
				target = target * carried
			end
			local final = if blending
				then (blendFromPose[key] or CFrame.identity):Lerp(target, blendAlpha)
				else target
			currentPose[key] = final
			applyTransform(entry, entry.restTransform * final)
		end
	end
end

--------------------------------------------------------------------------------
-- Public API
--------------------------------------------------------------------------------

local function detectRigType(character: Model): string
	if character.FindFirstChild ~= nil then
		if character:FindFirstChild("UpperTorso") ~= nil then
			return "R15"
		elseif character:FindFirstChild("Torso") ~= nil then
			return "R6"
		end
	end
	if joints.Waist ~= nil or joints.LeftElbow ~= nil then
		return "R15"
	end
	return "unknown"
end

local function reportBinding(character: Model)
	if boundCharacter ~= character or character.Parent == nil or reportedCharacter == character then
		return
	end
	reportedCharacter = character
	local rigType = detectRigType(character)
	local total = countJoints()
	if total == 0 then
		warn(
			"[ProceduralAnimator] 0 Motor6D/AnimationConstraint joints bound on "
				.. character.Name
				.. " (rig="
				.. rigType
				.. "; poses are authored for R15 joint names"
				.. (if rigType == "R6" then ", R6 is not supported" else "")
				.. ")"
		)
		return
	end
	local bound: { string } = {}
	local missing: { string } = {}
	for _, def in JOINT_ALIASES do
		local entry = joints[def.key]
		if entry ~= nil then
			table.insert(bound, entry.instance.Name .. (if entry.isMotor then "" else "*"))
		else
			table.insert(missing, def.name)
		end
	end
	print(
		string.format(
			"[ProceduralAnimator] rig=%s bound=%d/%d [%s] missing=[%s] defaultAnim=%s driver=PreSimulation",
			rigType,
			total,
			#JOINT_ALIASES,
			table.concat(bound, ","),
			if #missing > 0 then table.concat(missing, ",") else "none",
			if animateScript ~= nil or stoppedDefaultTracks > 0
				then string.format("suppressed(stoppedTracks=%d)", stoppedDefaultTracks)
				else "none-found"
		)
	)
end

-- The body was let fall by the server: hold still from this moment, without standing it up again first. The next
-- bindCharacter starts afresh.
function ProceduralAnimator.collapse()
	halted = true
	clearClip()
	blending = false
end

function ProceduralAnimator.unbind()
	cancelWarnThread()
	if stepConn then
		stepConn:Disconnect()
		stepConn = nil
	end
	if descendantConn then
		descendantConn:Disconnect()
		descendantConn = nil
	end
	if diedConn then
		diedConn:Disconnect()
		diedConn = nil
	end
	if stateConn then
		stateConn:Disconnect()
		stateConn = nil
	end
	airborne = false
	airWeight = 0
	stillInAir = 0
	combatState, diving = nil, false
	empoweredWeight = 0
	clearClip()
	table.clear(currentPose)
	table.clear(blendFromPose)
	blending = false
	runWeight = 0
	stillFor, calm = 0, 0
	sway = Secondary.new()
	mode, modeShown, modeWeight = nil, nil, 0
	boundRoot = nil
	restoreAll()
	table.clear(joints)
	restoreDefaultAnimation()
	identityRest = false
	halted = false
	boundCharacter = nil
end

local function watchHumanoid(humanoid: Humanoid)
	local stateSignal: RBXScriptSignal? = humanoid.StateChanged
	if stateSignal ~= nil then
		-- Airborne pose while falling; a short absorbing squat on landing unless a move is playing
		stateConn = stateSignal:Connect(
			function(_old: Enum.HumanoidStateType, new: Enum.HumanoidStateType)
				airborne = new == Enum.HumanoidStateType.Freefall
					or new == Enum.HumanoidStateType.Jumping
				if new == Enum.HumanoidStateType.Landed then
					Secondary.kick(sway, -90, 0, 0)
				end
				if
					new == Enum.HumanoidStateType.Landed
					and mode == nil
					and (activeClip == nil or activeClipName == "Jump")
				then
					ProceduralAnimator.play("Land")
				end
			end
		)
	end
	diedConn = humanoid.Died:Connect(function()
		ProceduralAnimator.collapse()
	end)
end

function ProceduralAnimator.bindCharacter(character: Model)
	ProceduralAnimator.unbind()
	boundCharacter = character
	-- clearance belongs to a character: a previous rig's value must not leak onto this one
	clearanceTarget, clearanceShown = 0, 0

	-- Stop the default Animate script / tracks BEFORE reading rest transforms
	identityRest = suppressDefaultAnimation(character)

	-- Capture R15 Motor6D / AnimationConstraint joints (RigidConstraint ignored) and keep listening
	-- for late-replicated joints.
	captureAllJoints(character)
	if character.FindFirstChild ~= nil then
		local r = character:FindFirstChild("HumanoidRootPart")
		boundRoot = if r and r:IsA("BasePart") then r else nil
	end
	descendantConn = character.DescendantAdded:Connect(function(inst)
		if boundCharacter == character then
			tryRegisterJoint(inst)
			if boundRoot == nil and inst.Name == "HumanoidRootPart" and inst:IsA("BasePart") then
				boundRoot = inst
			end
			-- a body can arrive in pieces: the Humanoid, its Animator and Roblox's own script after CharacterAdded
			if diedConn == nil and inst:IsA("Humanoid") then
				watchHumanoid(inst)
			end
			if inst.Name == "Animate" or inst:IsA("Animator") then
				identityRest = suppressDefaultAnimation(character) or identityRest
			end
		end
	end)

	-- Written after the Animator has evaluated this frame, before physics consumes the joints
	stepConn = RunService.PreSimulation:Connect(update)

	-- ONE startup diagnostic after late-replicating joints have had time to arrive
	warnThread = task.delay(DIAGNOSTIC_DELAY_SECONDS, function()
		warnThread = nil
		reportBinding(character)
	end)

	local hum = character:FindFirstChildOfClass("Humanoid")
	if hum then
		watchHumanoid(hum)
	end
end

-- How far the legs have turned (Audio/FootstepModel.plant says which foot is down).
function ProceduralAnimator.stride(): number
	return runPhase
end

function ProceduralAnimator.getBoundJointCount(): number
	return countJoints()
end

local function context(): ClipFamilies.Context
	return { tier = currentTier, style = currentStyle, class = currentClass }
end

function ProceduralAnimator.hasClip(clipName: string): boolean
	return ClipFamilies.hasClip(clipName)
end

function ProceduralAnimator.getClipNames(): { string }
	return ClipFamilies.getClipNames()
end

-- Registry size by family, for tests and the dev playtest panel
function ProceduralAnimator.getLibraryStats(): (number, { [string]: number })
	return #ClipFamilies.getClipNames(), ClipFamilies.countByFamily()
end

-- Awakening / empowered stance for CombatIdle (presentation only; the caller reads the server
-- attribute and passes it in). Persists across respawns until turned off.
function ProceduralAnimator.setEmpowered(on: boolean)
	empowered = on
end

-- The Awakened way of moving the body rides (Shared/Config/UltModes), or nil on its own feet.
function ProceduralAnimator.setMode(id: string?)
	mode = if id and UltStances.HAS[id] then id else nil
end

-- What the server says the fighter is doing (its CombatState), and whether it dives in from the sky: a pose that loops goes
-- on only as long as one of them holds it. nil: nobody has said, and nothing is taken down.
function ProceduralAnimator.setCombatState(state: string?, inDive: boolean)
	combatState, diving = state, inDive
end

-- Nobody is fighting this fighter: standing still, it may settle into its own idle (Animation/ClassIdle).
function ProceduralAnimator.setAtEase(on: boolean)
	atEase = on
end

-- The way it settles: an id of Config/Expression IDLES. Changing it while settled goes there in a blend.
function ProceduralAnimator.setIdle(id: string?)
	local style = if ClassIdle.hasStyle(id) then id else nil
	if style ~= idleStyle then
		idleStyle = style
		if calm > 0 and activeClip == nil and boundRoot ~= nil then
			beginBlend(ClassIdle.EASE_SECONDS)
		end
	end
end

-- How far it has settled, 0 to 1.
function ProceduralAnimator.getCalm(): number
	return calm
end

-- The body takes a jolt: degrees a second of pitch, yaw and roll (Animation/Secondary).
function ProceduralAnimator.jolt(pitch: number, yaw: number, roll: number)
	Secondary.kick(sway, pitch, yaw, roll)
end

-- Accessory/bounds clearance 0..1 for characters whose head accessories clip the guard hands.
-- Clamped here and again in PoseBuilder, shoulder-only, so it cannot invert a joint.
function ProceduralAnimator.setClearance(amount: number)
	clearanceTarget = if type(amount) == "number" and amount == amount
		then math.clamp(amount, 0, 1)
		else 0
end

function ProceduralAnimator.getClearance(): number
	return clearanceTarget
end

-- Health-based strike silhouettes: crisp (High) -> hunched and heavy (Mid) -> ragged all-in (Low).
-- Presentation only; the caller passes the humanoid's health fraction.
function ProceduralAnimator.setHealthFraction(fraction: number)
	currentTier = ClipFamilies.tierForHealth(fraction, currentTier)
end

function ProceduralAnimator.getTier(): string
	return currentTier
end

-- Equip a combo style (callers decide whether the player has unlocked it).
function ProceduralAnimator.setStyle(style: string): boolean
	if not ClipFamilies.hasStyle(style) then
		return false
	end
	currentStyle = style
	return true
end

function ProceduralAnimator.getStyle(): string
	return currentStyle
end

-- Select the class: swaps the idle/locomotion personality and what Dodge/Finisher/Signature resolve to.
function ProceduralAnimator.setClass(class: string): boolean
	if not ClipFamilies.hasClass(class) then
		return false
	end
	currentClass = class
	stancePatch = ClipFamilies.getStancePatch(class)
	gait, walk = ClipFamilies.getGait(class), ClipFamilies.getWalk(class)
	return true
end

function ProceduralAnimator.getClass(): string
	return currentClass
end

-- Picks the dash clip from the move direction in character space (x = right, z = back).
function ProceduralAnimator.dashClipFor(localX: number, localZ: number): string
	return ClipFamilies.dashClipFor(localX, localZ)
end

function ProceduralAnimator.getClipPhases(clipName: string): ClipPhases?
	local clip = ClipFamilies.resolve(clipName, context())
	return if clip then clip.phases else nil
end

function ProceduralAnimator.getClipDuration(clipName: string): number?
	local clip = ClipFamilies.resolve(clipName, context())
	return if clip then clip.duration else nil
end

local SHOCK_CLIPS: { [string]: string } = {
	Slide = "ShockSlide",
	Brace = "ShockBrace",
	Resist = "ShockResist",
	WalkThrough = "ShockWalkThrough",
}

-- `kind`: Slide / Brace / Resist / WalkThrough. Feedback/GuardFx plays them for a parry and a guard break.
function ProceduralAnimator.playShock(kind: string): boolean
	local clipName = SHOCK_CLIPS[kind]
	return clipName ~= nil and ProceduralAnimator.play(clipName)
end

-- The clip playing now, by the name it was asked for; nil when the body is its own.
function ProceduralAnimator.requested(): string?
	return activeRequest
end

-- Is a clip whose name starts with `name` the one playing right now (e.g. "Block" while guarding)?
function ProceduralAnimator.isPlaying(name: string): boolean
	local playing = activeClipName
	return playing ~= nil and string.sub(playing, 1, #name) == name
end

function ProceduralAnimator.stopShock()
	for _, clipName in
		{ "ShockBrace", "ShockResist", "ShockWalkThrough", "ShockSlide", "ShockStagger" }
	do
		ProceduralAnimator.stopClip(clipName)
	end
end

-- Freeze the pose for a moment on a heavy connect. Bounded, so a wrong number cannot hang a fighter.
function ProceduralAnimator.hitStop(seconds: number)
	if seconds > 0 and seconds < math.huge then
		frozenUntil = math.max(frozenUntil, os.clock() + math.min(seconds, 0.2))
	end
end

function ProceduralAnimator.play(clipName: string): boolean
	local clip, resolved = ClipFamilies.resolve(clipName, context())
	if not clip or not boundCharacter or halted then
		return false
	end
	-- Refresh joint capture in case parts replicated right before the first action.
	if countJoints() == 0 then
		captureAllJoints(boundCharacter)
	end
	-- Avoid resetting an already looping clip
	if clip.looped and activeClip == clip then
		return true
	end

	-- Snapshot the live pose so consecutive moves (Idle -> M1 -> M1 -> Dash -> Run) crossfade
	-- from exactly what is on screen instead of snapping through rest.
	beginBlend(BLEND_IN_SECONDS)
	activeClipName = resolved
	activeClip = clip
	activeRequest = clipName
	elapsed = 0
	unheld = 0
	struck = false
	return true
end

function ProceduralAnimator.stopClip(clipName: string?)
	-- by the name it was asked for: the class may have changed since, and with it the clip this name stands for now
	local requested = if clipName then ClipFamilies.resolve(clipName, context()) else nil
	if
		clipName == nil
		or clipName == activeRequest
		or (requested ~= nil and requested == activeClip)
	then
		if activeClip == nil then
			return
		end
		clearClip()
		if boundRoot ~= nil then
			beginBlend(BLEND_OUT_SECONDS)
		else
			table.clear(currentPose)
			restoreAll()
		end
	end
end

function ProceduralAnimator.stop()
	ProceduralAnimator.unbind()
end

return ProceduralAnimator
