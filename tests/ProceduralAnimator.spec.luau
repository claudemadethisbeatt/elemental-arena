--!strict
--[[
	Focused regression tests for src/client/Animation/ProceduralAnimator.luau.
	Loads the real source under a minimal mock of RunService.PreSimulation, CFrame, Motor6D,
	and DescendantAdded to verify late-replicated joint binding, Transform playback,
	clean restoration, and one-shot 0-joint diagnostic warning.
]]

local AnimatorLoader = require("./AnimatorLoader")
local Classes = require("../src/shared/Config/Classes")
local TestKit = require("./TestKit")

type Conn = {
	fn: (...any) -> (),
	disconnected: boolean,
}

local function makeSignal()
	local conns: { Conn } = {}
	return {
		Connect = function(_self: any, fn: (...any) -> ())
			local c: Conn = { fn = fn, disconnected = false }
			table.insert(conns, c)
			return {
				Disconnect = function()
					c.disconnected = true
				end,
			}
		end,
		Fire = function(_self: any, ...: any)
			for _, c in conns do
				if not c.disconnected then
					c.fn(...)
				end
			end
		end,
	}
end

local IDENTITY = { tag = "CF", x = 0, y = 0, z = 0, rx = 0, ry = 0, rz = 0 }

local function makeCF(x: number, y: number, z: number, rx: number, ry: number, rz: number)
	return { tag = "CF", x = x, y = y, z = z, rx = rx, ry = ry, rz = rz }
end

local attachCFMethods: (cf: any) -> any
local cfMeta = {
	__mul = function(a: any, b: any)
		return attachCFMethods(
			makeCF(a.x + b.x, a.y + b.y, a.z + b.z, a.rx + b.rx, a.ry + b.ry, a.rz + b.rz)
		)
	end,
}
setmetatable(IDENTITY, cfMeta)

attachCFMethods = function(cf: any)
	setmetatable(cf, cfMeta)
	function cf:Lerp(goal: any, alpha: number)
		return attachCFMethods(
			makeCF(
				cf.x + (goal.x - cf.x) * alpha,
				cf.y + (goal.y - cf.y) * alpha,
				cf.z + (goal.z - cf.z) * alpha,
				cf.rx + (goal.rx - cf.rx) * alpha,
				cf.ry + (goal.ry - cf.ry) * alpha,
				cf.rz + (goal.rz - cf.rz) * alpha
			)
		)
	end
	return cf
end
attachCFMethods(IDENTITY)

local function createHarness()
	local stepped = makeSignal()
	local warns: { string } = {}
	local prints: { string } = {}
	local delayed: { { fn: () -> (), at: number, cancelled: boolean } } = {}
	local now = 0

	local mockTask = {
		delay = function(dt: number, fn: () -> ())
			local entry = { fn = fn, at = now + dt, cancelled = false }
			table.insert(delayed, entry)
			return entry
		end,
		cancel = function(handle: any)
			if type(handle) == "table" then
				handle.cancelled = true
			end
		end,
	}

	local mockCFrame = {
		identity = IDENTITY,
		new = function(x: number, y: number, z: number)
			return attachCFMethods(makeCF(x, y, z, 0, 0, 0))
		end,
		Angles = function(rx: number, ry: number, rz: number)
			return attachCFMethods(makeCF(0, 0, 0, rx, ry, rz))
		end,
	}

	local mockRunService = {
		PreSimulation = stepped,
	}

	local mockGame = {
		GetService = function(_self: any, name: string)
			if name == "RunService" then
				return mockRunService
			end
			error("Unexpected service: " .. name)
		end,
	}

	local env = {
		assert = assert,
		coroutine = {
			running = function()
				return nil
			end,
			status = function()
				return "suspended"
			end,
		},
		error = error,
		math = math,
		next = next,
		pairs = pairs,
		pcall = pcall,
		print = function(msg: string)
			table.insert(prints, msg)
		end,
		string = string,
		table = table,
		tostring = tostring,
		type = type,
		warn = function(msg: string)
			table.insert(warns, msg)
		end,
		game = mockGame,
		task = mockTask,
		CFrame = mockCFrame,
		Enum = {
			HumanoidStateType = { Freefall = "Freefall", Jumping = "Jumping", Landed = "Landed" },
		},
	}

	return {
		animator = AnimatorLoader.load(env),
		warns = warns,
		prints = prints,
		step = function(dt: number)
			now += dt
			stepped:Fire(dt)
			for _, d in delayed do
				if not d.cancelled and d.at <= now then
					d.cancelled = true
					d.fn()
				end
			end
		end,
	}
end

local function makeMotor(name: string)
	return {
		Name = name,
		Parent = true,
		C0 = attachCFMethods(makeCF(0, 0, 0, 0, 0, 0)),
		Transform = IDENTITY,
		IsA = function(_self: any, cls: string)
			return cls == "Motor6D"
		end,
	}
end

local function makeRig(name: string, initialMotors: { any })
	local descAdded = makeSignal()
	local died = makeSignal()
	local hum = { Died = died }
	return {
		Name = name,
		Parent = true,
		DescendantAdded = descAdded,
		GetDescendants = function()
			return initialMotors
		end,
		FindFirstChildOfClass = function(_self: any, cls: string)
			if cls == "Humanoid" then
				return hum
			end
			return nil
		end,
	}
end

local suite: TestKit.Suite = {}

local R15_JOINTS = {
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"RightShoulder",
	"LeftElbow",
	"RightElbow",
	"LeftHip",
	"RightHip",
	"LeftKnee",
	"RightKnee",
	"LeftAnkle",
	"RightAnkle",
}

-- Full R15 rig with a HumanoidRootPart (enables CombatIdle / RunBlend) and an UpperTorso (rig detection)
local function makeFullRig(name: string)
	local motors: { [string]: any } = {}
	local list = {}
	for _, jointName in R15_JOINTS do
		local m = makeMotor(jointName)
		motors[jointName] = m
		table.insert(list, m)
	end
	local root = {
		Name = "HumanoidRootPart",
		Parent = true,
		AssemblyLinearVelocity = { X = 0, Y = 0, Z = 0 },
		CFrame = {
			LookVector = { X = 0, Y = 0, Z = -1 },
			VectorToObjectSpace = function(_self: any, v: any)
				return v
			end,
		},
		IsA = function(_self: any, cls: string)
			return cls == "BasePart"
		end,
	}
	local children: { [string]: any } =
		{ HumanoidRootPart = root, UpperTorso = { Name = "UpperTorso" } }
	local died = makeSignal()
	local stateChanged = makeSignal()
	local hum = { Died = died, StateChanged = stateChanged }
	local rig = {
		Name = name,
		Parent = true,
		DescendantAdded = makeSignal(),
		GetDescendants = function()
			return list
		end,
		FindFirstChild = function(_self: any, childName: string)
			return children[childName]
		end,
		FindFirstChildOfClass = function(_self: any, cls: string)
			if cls == "Humanoid" then
				return hum
			end
			return nil
		end,
	}
	return rig, motors, root, died, stateChanged
end

local function stepFor(h: any, seconds: number)
	local frames = math.floor(seconds * 240 + 0.5)
	for _ = 1, frames do
		h.step(1 / 240)
	end
end

local DEG = math.pi / 180

suite["player-facing clip aliases resolve to the rebuilt clips"] = function()
	local h = createHarness()
	for _, alias in { "Dash", "IgnitionFist", "CrimsonRush", "InfernalRoar" } do
		TestKit.truthy(h.animator.hasClip(alias), "missing alias " .. alias)
	end
	TestKit.falsy(h.animator.hasClip("NotAClip"), "unknown clips stay unknown")
end

suite["strike clips use anime hit-stop timing (coil, 2-3 frame snap, held impact, settle)"] = function()
	local h = createHarness()
	for _, clipName in
		{
			"MeleeHit1",
			"MeleeHit2",
			"MeleeHit3",
			"MeleeHit4",
			"DirectionalDash",
			"Fire1EmberBurst",
			"Fire2BrawlerRush",
			"Fire3FlameUpper",
			"DashBack",
			"DashLeft",
			"DashRight",
		}
	do
		local phases = h.animator.getClipPhases(clipName)
		local duration = h.animator.getClipDuration(clipName)
		TestKit.truthy(phases ~= nil and duration ~= nil, clipName .. " has a phase breakdown")
		local total = phases.anticipation
			+ phases.snap
			+ phases.hold
			+ phases.follow
			+ phases.settle
		TestKit.truthy(math.abs(total - 1) < 1e-6, clipName .. " phases sum to the clip")
		TestKit.truthy(
			phases.anticipation >= 0.2 and phases.anticipation <= 0.25,
			clipName .. " anticipation is 20-25%"
		)
		TestKit.truthy(
			phases.snap * duration <= 3 / 60 + 1e-6,
			clipName .. " strike snap lasts at most 3 frames @ 60 Hz"
		)
		TestKit.truthy(
			phases.hold >= 0.15 and phases.hold <= 0.2,
			clipName .. " holds impact 15-20%"
		)
		TestKit.truthy(phases.settle >= 0.3, clipName .. " keeps >= 30% for follow-through settle")
	end
	local finisher = h.animator.getClipDuration("MeleeHit4")
	TestKit.truthy(
		finisher > h.animator.getClipDuration("MeleeHit3"),
		"finisher has the longest recovery of the combo"
	)
end

suite["dashClipFor picks the directional dash from character-space movement"] = function()
	local h = createHarness()
	local a = h.animator
	TestKit.equal(a.dashClipFor(0, 0), "DirectionalDash", "standing still dashes forward")
	TestKit.equal(a.dashClipFor(0.1, -1), "DirectionalDash", "forward")
	TestKit.equal(a.dashClipFor(0, 1), "DashBack", "backward")
	TestKit.equal(a.dashClipFor(1, 0.2), "DashRight", "right")
	TestKit.equal(a.dashClipFor(-1, -0.3), "DashLeft", "left")
	for _, clip in { "DashBack", "DashLeft", "DashRight", "Land", "EnergyCharge" } do
		TestKit.truthy(h.animator.hasClip(clip), "missing clip " .. clip)
	end
end

suite["landing squats, falling lifts the guard, and strikes are never interrupted by Land"] = function()
	local h = createHarness()
	local rig, motors, _, _, stateChanged = makeFullRig("Jumper")
	h.animator.bindCharacter(rig)
	stepFor(h, 0.5)
	local standingY = motors.Root.Transform.y
	stateChanged:Fire("Running", "Freefall")
	stepFor(h, 0.3)
	TestKit.truthy(
		math.abs(motors.LeftShoulder.Transform.rz) > 30 * DEG,
		"airborne pose throws the arms out for balance"
	)
	stateChanged:Fire("Freefall", "Landed")
	stepFor(h, 0.07)
	TestKit.truthy(motors.Root.Transform.y < standingY - 0.12, "landing absorbs with a deep squat")

	h.animator.play("MeleeHit1")
	stepFor(h, 0.05)
	stateChanged:Fire("Freefall", "Landed")
	stepFor(h, 0.1)
	TestKit.truthy(
		motors.Waist.Transform.ry < -10 * DEG or motors.Waist.Transform.ry > 10 * DEG,
		"landing never overrides a strike in progress"
	)
end

suite["EnergyCharge loops and the empowered stance sits lower than normal CombatIdle"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Charger")
	h.animator.bindCharacter(rig)
	local function meanRootY(seconds: number): number
		local sum, n = 0, 0
		for _ = 1, math.floor(seconds * 120) do
			h.step(1 / 120)
			sum += motors.Root.Transform.y
			n += 1
		end
		return sum / n
	end
	stepFor(h, 0.5)
	local normal = meanRootY(2.0)
	h.animator.setEmpowered(true)
	stepFor(h, 0.5)
	local empowered = meanRootY(2.0)
	TestKit.truthy(empowered < normal - 0.05, "empowered stance is lower and wider")
	h.animator.setEmpowered(false)
	stepFor(h, 0.6)

	TestKit.truthy(h.animator.play("EnergyCharge"), "charge accepted")
	stepFor(h, 3.0)
	TestKit.truthy(motors.Root.Transform.y < -0.33, "charge is still looping after 3 s")
	h.animator.stopClip("EnergyCharge")
	stepFor(h, 0.6)
	TestKit.truthy(motors.Root.Transform.y > -0.33, "releasing the charge returns to CombatIdle")
end

suite["MeleeHit2 coils deep and whips the waist through to the opposite side"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Brawler")
	h.animator.bindCharacter(rig)
	stepFor(h, 0.5)
	local phases = h.animator.getClipPhases("MeleeHit2")
	local duration = h.animator.getClipDuration("MeleeHit2")
	TestKit.truthy(h.animator.play("MeleeHit2"), "play accepted")

	local coilAt = phases.anticipation * duration
	stepFor(h, coilAt - 0.002)
	local root, waist = motors.Root.Transform, motors.Waist.Transform
	TestKit.truthy(
		root.y <= -0.25 and root.y >= -0.46,
		"coil drops the pelvis 0.25-0.45 studs (got " .. tostring(root.y) .. ")"
	)
	TestKit.truthy(math.abs(waist.ry) >= 40 * DEG, "waist coils at least 40 degrees")
	TestKit.truthy(waist.rx <= -10 * DEG, "torso tilts forward on the coil")
	TestKit.truthy(
		motors.LeftKnee.Transform.rx < -20 * DEG and motors.RightKnee.Transform.rx < -10 * DEG,
		"both knees bent in a fighting stance, never wooden legs"
	)
	local coilYaw = waist.ry

	stepFor(h, phases.snap * duration + phases.hold * duration * 0.5)
	local impactWaist = motors.Waist.Transform
	TestKit.truthy(
		impactWaist.ry * coilYaw < 0 and math.abs(impactWaist.ry) >= 40 * DEG,
		"impact whips the waist >= 40 degrees the other way"
	)
	TestKit.truthy(impactWaist.rx <= -18 * DEG, "impact leans 18+ degrees forward")
	TestKit.truthy(motors.Root.Transform.z < -0.4, "impact lunges the body forward")
	TestKit.truthy(
		motors.RightElbow.Transform.rx < 10 * DEG,
		"striking elbow snaps to full extension"
	)
end

suite["transitions crossfade from the live pose instead of popping"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Brawler")
	h.animator.bindCharacter(rig)
	stepFor(h, 0.5)
	h.animator.play("MeleeHit2")
	stepFor(h, 0.2)
	local before = motors.Waist.Transform.ry
	TestKit.truthy(math.abs(before) > 30 * DEG, "mid-strike waist is well away from the stance")
	h.animator.play("MeleeHit1")
	h.step(1 / 60)
	local after = motors.Waist.Transform.ry
	TestKit.truthy(
		math.abs(after - before) < math.abs(before) * 0.5,
		"first frame of the next clip moves less than half way (no pop)"
	)
	-- Clip end bleeds into CombatIdle, never back to the rest pose
	stepFor(h, 1.0)
	TestKit.truthy(
		motors.LeftKnee.Transform.rx < -15 * DEG,
		"after the clip the fighter is back in a bent-knee stance"
	)
end

suite["the reeling of a stun is held by the stun alone, for as long as it lasts"] = function()
	local h = createHarness()
	h.animator.bindCharacter((makeFullRig("Reeling")))
	h.animator.setCombatState("Stunned", false)
	TestKit.truthy(h.animator.play("Stagger"))
	stepFor(h, 1.4)
	TestKit.truthy(h.animator.isPlaying("Stagger"), "still stunned, still reeling")
	h.animator.setCombatState("Idle", false)
	stepFor(h, 0.8)
	TestKit.falsy(h.animator.isPlaying("Stagger"), "and over by itself")
end

suite["CombatIdle blends into RunBlend with speed and back within 0.2 s"] = function()
	local h = createHarness()
	local rig, motors, root = makeFullRig("Runner")
	h.animator.bindCharacter(rig)
	stepFor(h, 0.6)
	local idleLean = motors.Root.Transform.rx + motors.Waist.Transform.rx
	TestKit.truthy(
		math.abs(motors.Root.Transform.ry) >= 18 * DEG,
		"idle stance turns the body sideways"
	)

	root.AssemblyLinearVelocity = { X = 0, Y = 0, Z = -16 }
	stepFor(h, 0.5)
	local walkLean = motors.Root.Transform.rx + motors.Waist.Transform.rx
	TestKit.truthy(walkLean > -18 * DEG, "an ordinary pace is a walk, nearly upright")
	root.AssemblyLinearVelocity = { X = 0, Y = 0, Z = -29 }
	stepFor(h, 0.5)
	local runLean = motors.Root.Transform.rx + motors.Waist.Transform.rx
	TestKit.truthy(runLean <= -20 * DEG, "sprint leans the body 20+ degrees forward")

	root.AssemblyLinearVelocity = { X = 0, Y = 0, Z = 0 }
	stepFor(h, 0.2)
	local settledLean = motors.Root.Transform.rx + motors.Waist.Transform.rx
	TestKit.truthy(
		math.abs(settledLean - idleLean) < 6 * DEG,
		"stopping returns to the CombatIdle lean within 0.2 s"
	)
end

suite["startup diagnostic is a single line naming rig type and bound joints"] = function()
	local h = createHarness()
	local rig = makeFullRig("Brawler")
	h.animator.bindCharacter(rig)
	stepFor(h, 2.2)
	stepFor(h, 1.0)
	TestKit.equal(#h.prints, 1, "exactly one diagnostic line, no per-frame spam")
	local line = h.prints[1]
	TestKit.truthy(string.find(line, "rig=R15", 1, true) ~= nil, "reports rig type")
	TestKit.truthy(string.find(line, "bound=13/13", 1, true) ~= nil, "reports bound count")
	TestKit.truthy(string.find(line, "LeftShoulder", 1, true) ~= nil, "lists bound joint names")
	TestKit.truthy(string.find(line, "missing=[none]", 1, true) ~= nil, "lists missing joints")
	TestKit.equal(#h.warns, 0, "no warnings on a healthy rig")
end

suite["Died holds the last pose for the fall, and unbind restores the exact rest transform"] = function()
	local h = createHarness()
	local rig, motors, _, died = makeFullRig("Brawler")
	h.animator.bindCharacter(rig)
	h.animator.play("MeleeHit4")
	stepFor(h, 0.25)
	TestKit.truthy(motors.Waist.Transform ~= IDENTITY, "clip is posing the rig")
	local last = motors.Waist.Transform
	died:Fire()
	TestKit.equal(motors.Waist.Transform, last, "a defeated body does not stand up again first")
	stepFor(h, 0.5)
	TestKit.equal(motors.Waist.Transform, last, "nothing writes after death")
	TestKit.falsy(h.animator.play("MeleeHit1"), "no clips on a dead rig")
	h.animator.unbind()
	for _, jointName in R15_JOINTS do
		TestKit.equal(motors[jointName].Transform, IDENTITY, jointName .. " restored on unbind")
	end
	TestKit.equal(h.animator.getBoundJointCount(), 0, "unbind clears joints")
end

suite["all 11 procedural anime clips are registered"] = function()
	local h = createHarness()
	for _, clipName in
		{
			"MeleeHit1",
			"MeleeHit2",
			"MeleeHit3",
			"MeleeHit4",
			"DirectionalDash",
			"Block",
			"Jump",
			"Fire1EmberBurst",
			"Fire2BrawlerRush",
			"Fire3FlameUpper",
			"Awakening",
		}
	do
		TestKit.truthy(h.animator.hasClip(clipName), "missing clip " .. clipName)
	end
end

suite["late-replicated Motor6Ds bind via DescendantAdded, animate on PreSimulation, and restore cleanly"] = function()
	local h = createHarness()
	local rig = makeRig("TestR15", {})
	h.animator.bindCharacter(rig)
	TestKit.equal(h.animator.getBoundJointCount(), 0, "no initial joints yet")

	-- Simulate late-replicated R15 joints arriving after CharacterAdded
	local rightShoulder = makeMotor("RightShoulder")
	local waist = makeMotor("Waist")
	rig.DescendantAdded:Fire(rightShoulder)
	rig.DescendantAdded:Fire(waist)
	TestKit.equal(h.animator.getBoundJointCount(), 2, "late joints captured automatically")

	-- Play Ignition Fist (Fire1EmberBurst) and step to the raise-fist windup
	TestKit.truthy(h.animator.play("Fire1EmberBurst"), "play accepted")
	h.step(0.18)
	TestKit.truthy(
		rightShoulder.Transform.rx ~= 0 or waist.Transform.rx ~= 0,
		"Motor6D.Transform must visibly move during PreSimulation"
	)

	-- Finish clip and confirm clean restore back to identity
	h.step(1.0)
	TestKit.equal(rightShoulder.Transform, IDENTITY, "RightShoulder restored to identity")
	TestKit.equal(waist.Transform, IDENTITY, "Waist restored to identity")
	TestKit.equal(#h.warns, 0, "no 0-joint warning when joints arrived in time")
end

local function makeConstraint(name: string, className: string, restTransform: any?)
	return {
		Name = name,
		Parent = true,
		Transform = restTransform or IDENTITY,
		IsA = function(_self: any, cls: string)
			return cls == className
		end,
	}
end

suite["AnimationConstraint rigs bind, ignore RigidConstraint, apply deltas, and restore rest Transform"] = function()
	local h = createHarness()
	local restPose = attachCFMethods(makeCF(0.1, 0.2, 0.3, 5, 0, 0))
	local rootC = makeConstraint("Root", "AnimationConstraint", IDENTITY)
	local waistC = makeConstraint("Waist", "AnimationConstraint", restPose)
	local shoulderC = makeConstraint("RightShoulder", "AnimationConstraint", IDENTITY)
	local accessoryC = makeConstraint("RigidAccessory", "RigidConstraint", IDENTITY)

	local rig = makeRig("Player", { rootC, waistC, shoulderC, accessoryC })
	h.animator.bindCharacter(rig)
	TestKit.equal(h.animator.getBoundJointCount(), 3, "only AnimationConstraint joints bound")

	TestKit.truthy(h.animator.play("Fire3FlameUpper"), "play Infernal Roar accepted")
	h.step(0.32)
	TestKit.truthy(
		waistC.Transform.x == restPose.x and waistC.Transform.rx ~= restPose.rx,
		"pose applied as delta on top of rest Transform"
	)
	TestKit.truthy(
		shoulderC.Transform.rz ~= 0,
		"RightShoulder AnimationConstraint animates during roar"
	)

	-- Finish clip: exact rest Transform restored
	h.step(1.0)
	TestKit.equal(waistC.Transform, restPose, "Waist restored to exact rest Transform")
	TestKit.equal(shoulderC.Transform, IDENTITY, "RightShoulder restored to identity")
	TestKit.equal(#h.warns, 0, "zero warnings on AnimationConstraint rig")
end

suite["zero-joint rig logs a single diagnostic warning after grace delay"] = function()
	local h = createHarness()
	local emptyRig = makeRig("BrokenRig", {})
	h.animator.bindCharacter(emptyRig)
	TestKit.equal(#h.warns, 0, "no immediate warning before grace window")
	h.step(2.1)
	TestKit.equal(#h.warns, 1, "one-shot diagnostic warning emitted")
	h.step(3.0)
	TestKit.equal(#h.warns, 1, "warning does not spam")
end

suite["library holds 50+ unique clips across every family, and names never collide"] = function()
	local h = createHarness()
	local total, families = h.animator.getLibraryStats()
	TestKit.truthy(total >= 50, "expected 50+ clips, got " .. tostring(total))
	for _, family in
		{ "Combo", "Movement", "Defense", "Reaction", "Shock", "Ult", "Ability", "Class" }
	do
		TestKit.truthy((families[family] or 0) >= 3, family .. " family is populated")
	end
	TestKit.truthy(families.Combo >= 48, "4 hits x 3 health tiers x 4 styles")
	TestKit.falsy(families.Untagged, "every clip is tagged with a family")
	local seen: { [string]: boolean } = {}
	for _, name in h.animator.getClipNames() do
		TestKit.falsy(seen[name], "duplicate " .. name)
		seen[name] = true
	end
end

suite["every combo style and class move referenced by shared config has clips"] = function()
	local h = createHarness()
	for _, style in { "Classic", "Tempest", "Ironclad", "Phantom" } do
		TestKit.truthy(h.animator.setStyle(style), "animator knows style " .. style)
	end
	h.animator.setStyle("Classic")
	for id in Classes do
		TestKit.truthy(h.animator.setClass(id), "animator knows class " .. id)
		for _, move in { "Dodge", "Finisher", "Signature" } do
			TestKit.truthy(h.animator.hasClip(move), move .. " resolves")
		end
	end
	TestKit.falsy(h.animator.setStyle("Nope"), "unknown style rejected")
	TestKit.falsy(h.animator.setClass("Nope"), "unknown class rejected")
	for _, name in
		{
			"TidalDuelistFinisher",
			"StoneWardenSignature",
			"TempestDancerDodge",
			"EclipseSovereignFinisher",
			"UltCastHeavy",
			"UltChargeLight",
			"ShockWalkThrough",
			"ShockBrace",
			"ShockSlide",
			"ShockResist",
			"SkyDive",
			"SuperheroLanding",
			"AwakeningSlam",
			"EmoteIgnite",
			"EmoteRoar",
			"MeleeHit3@Phantom.Low",
		}
	do
		TestKit.truthy(h.animator.hasClip(name), "missing " .. name)
	end
end

suite["health tiers pick distinct punch silhouettes with hysteresis"] = function()
	local h = createHarness()
	local a = h.animator
	a.setHealthFraction(1)
	TestKit.equal(a.getTier(), "High")
	a.setHealthFraction(0.5)
	TestKit.equal(a.getTier(), "Mid")
	a.setHealthFraction(0.2)
	TestKit.equal(a.getTier(), "Low")
	a.setHealthFraction(0.35)
	TestKit.equal(a.getTier(), "Low", "hysteresis: 35% does not bounce straight back to Mid")
	a.setHealthFraction(0.5)
	TestKit.equal(a.getTier(), "Mid")
	a.setHealthFraction(2)
	TestKit.equal(a.getTier(), "High", "out-of-range clamps")

	-- Impact pose differs by tier: low health lunges further and hunches over more
	local function impact(tier: number): any
		local harness = createHarness()
		local rig, motors = makeFullRig("Tier")
		harness.animator.bindCharacter(rig)
		harness.animator.setHealthFraction(tier)
		stepFor(harness, 0.5)
		harness.animator.play("MeleeHit2")
		local phases = harness.animator.getClipPhases("MeleeHit2")
		local duration = harness.animator.getClipDuration("MeleeHit2")
		stepFor(harness, (phases.anticipation + phases.snap + phases.hold * 0.4) * duration)
		return { z = motors.Root.Transform.z, lean = motors.Waist.Transform.rx, dur = duration }
	end
	local high, mid, low = impact(1), impact(0.5), impact(0.1)
	TestKit.truthy(mid.z < high.z and low.z < mid.z, "lunge grows as health drops")
	TestKit.truthy(
		low.lean < mid.lean and mid.lean < high.lean,
		"torso hunches more as health drops"
	)
	TestKit.truthy(low.dur > mid.dur and mid.dur > high.dur, "weaker fighters swing slower")
end

suite["styles compose with tiers and every variant keeps valid anime timing"] = function()
	local h = createHarness()
	local a = h.animator
	a.setStyle("Ironclad")
	a.setHealthFraction(0.1)
	TestKit.equal(a.getClipDuration("MeleeHit1"), a.getClipDuration("MeleeHit1@Ironclad.Low"))
	for _, style in { "Classic", "Tempest", "Ironclad", "Phantom" } do
		for _, tier in { "", ".Mid", ".Low" } do
			for hit = 1, 4 do
				local key = "MeleeHit"
					.. hit
					.. (if style ~= "Classic" then "@" .. style else "")
					.. tier
				local p = a.getClipPhases(key)
				TestKit.truthy(p ~= nil, key .. " exists")
				local d = a.getClipDuration(key)
				TestKit.truthy(p.snap * d <= 3 / 60 + 1e-6, key .. " snap <= 3 frames")
				TestKit.truthy(
					p.settle >= 0.29,
					key .. " keeps its settle (" .. tostring(p.settle) .. ")"
				)
				TestKit.truthy(
					math.abs(p.anticipation + p.snap + p.hold + p.follow + p.settle - 1) < 1e-6,
					key
				)
			end
		end
	end
end

suite["idle and holds are smooth: no limb vibration"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Calm")
	h.animator.bindCharacter(rig)
	h.animator.setEmpowered(true)
	stepFor(h, 1.0)
	local last: { [string]: any } = {}
	local worst = 0
	local flips: { [string]: number } = {}
	local lastSign: { [string]: number } = {}
	for _ = 1, 480 do
		h.step(1 / 240)
		for name, m in motors do
			local t = m.Transform
			local prev = last[name]
			if prev then
				local dx = (t.rx - prev.rx) * 240
				local speed = math.max(
					math.abs(dx),
					math.abs(t.ry - prev.ry) * 240,
					math.abs(t.rz - prev.rz) * 240
				)
				worst = math.max(worst, speed)
				if math.abs(dx) > 0.5 * DEG then
					local sign = if dx > 0 then 1 else -1
					if lastSign[name] ~= nil and lastSign[name] ~= sign then
						flips[name] = (flips[name] or 0) + 1
					end
					lastSign[name] = sign
				end
			end
			last[name] = { rx = t.rx, ry = t.ry, rz = t.rz }
		end
	end
	TestKit.truthy(
		worst < 45 * DEG,
		"idle joints stay under 45 deg/s (got " .. tostring(worst / DEG) .. ")"
	)
	-- 2 s of slow breathing and bounce reverses a handful of times; vibration would reverse dozens
	for name, count in flips do
		TestKit.truthy(
			count <= 16,
			name .. " reversed direction " .. tostring(count) .. " times in 2 s"
		)
	end

	h.animator.setEmpowered(false)
	h.animator.play("MeleeHit4")
	local phases = h.animator.getClipPhases("MeleeHit4")
	local duration = h.animator.getClipDuration("MeleeHit4")
	stepFor(h, (phases.anticipation + phases.snap) * duration + 0.03)
	table.clear(last)
	table.clear(lastSign)
	table.clear(flips)
	local holdWorst = 0
	for _ = 1, math.floor(phases.hold * duration * 240 * 0.8) do
		h.step(1 / 240)
		for name, m in motors do
			local t = m.Transform
			local prev = last[name]
			if prev then
				local dx = (t.rx - prev.rx) * 240
				holdWorst = math.max(
					holdWorst,
					math.abs(dx),
					math.abs(t.ry - prev.ry) * 240,
					math.abs(t.rz - prev.rz) * 240
				)
				if math.abs(dx) > 0.5 * DEG then
					local sign = if dx > 0 then 1 else -1
					if lastSign[name] ~= nil and lastSign[name] ~= sign then
						flips[name] = (flips[name] or 0) + 1
					end
					lastSign[name] = sign
				end
			end
			last[name] = { rx = t.rx, ry = t.ry, rz = t.rz }
		end
	end
	-- the hold decelerates smoothly into its pose: bounded speed and no back-and-forth
	TestKit.truthy(
		holdWorst < 200 * DEG,
		"held impact stays bounded (got " .. tostring(holdWorst / DEG) .. ")"
	)
	for name, count in flips do
		TestKit.truthy(
			count <= 2,
			name .. " reversed " .. tostring(count) .. " times during the hold"
		)
	end
end

suite["shock reactions play, loop until stopped, and slide chains into a stagger"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Shocked")
	h.animator.bindCharacter(rig)
	stepFor(h, 0.4)
	TestKit.falsy(h.animator.playShock("Nonsense"), "unknown reaction kind rejected")
	TestKit.truthy(h.animator.playShock("Brace"))
	stepFor(h, 2.5)
	TestKit.truthy(motors.Root.Transform.y < -0.4, "brace is still planted low after 2.5 s")
	TestKit.truthy(
		math.abs(motors.RightHip.Transform.rz) > 0.1 or math.abs(motors.LeftHip.Transform.rz) > 0.1,
		"feet planted wide"
	)
	h.animator.stopShock()
	stepFor(h, 0.5)
	TestKit.truthy(motors.Root.Transform.y > -0.33, "releasing returns to CombatIdle")

	TestKit.truthy(h.animator.playShock("Slide"))
	stepFor(h, 0.95 + 0.05)
	TestKit.truthy(motors.Waist.Transform.rx ~= 0, "stagger follows the slide")
	TestKit.truthy(h.animator.playShock("WalkThrough"))
	stepFor(h, 3.0)
	TestKit.truthy(motors.Waist.Transform.rx <= -0.3, "walk-through leans into the wave")
end

suite["brace and slide plant a wide low stance, lean into the blast, and guard the face"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Planted")
	h.animator.bindCharacter(rig)
	stepFor(h, 0.4)
	for _, kind in { "Brace", "Slide", "Resist" } do
		TestKit.truthy(h.animator.playShock(kind))
		stepFor(h, 0.45)
		TestKit.truthy(
			motors.Root.Transform.y < -0.55,
			kind .. ": hips dropped well below the idle stance"
		)
		TestKit.truthy(motors.Waist.Transform.rx <= -0.3, kind .. ": torso leaned into the wave")
		TestKit.truthy(
			math.abs(motors.LeftHip.Transform.rz) > 0.2
				and math.abs(motors.RightHip.Transform.rz) > 0.2,
			kind .. ": feet planted wide"
		)
		h.animator.stopShock()
		stepFor(h, 0.5)
	end
	-- Brace and Slide guard the face with both forearms raised; Resist is a distinct clip, not Brace
	TestKit.truthy(h.animator.playShock("Brace"))
	stepFor(h, 0.5)
	TestKit.truthy(
		motors.LeftElbow.Transform.rx ~= 0 and math.abs(motors.LeftElbow.Transform.rx) > 1.5,
		"forearms folded up in front of the face"
	)
end

suite["Crimson Rush and Infernal Roar are shaped for the Phase 2.6 kit"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Brawler")
	h.animator.bindCharacter(rig)
	stepFor(h, 0.4)
	-- Crimson Rush: a low aggressive preparation, then a side-on shoulder charge
	TestKit.truthy(h.animator.play("Fire2BrawlerRush"))
	stepFor(h, 0.2)
	TestKit.truthy(motors.Root.Transform.y < -0.5, "rush prep is a low stance")
	stepFor(h, 0.17)
	TestKit.truthy(
		math.abs(motors.Root.Transform.ry) > 0.5,
		"the impact turns the body side-on, shoulder first"
	)
	stepFor(h, 1.2)
	TestKit.truthy(motors.Root.Transform.y > -0.4, "the rush returns to CombatIdle")
	-- Infernal Roar: the chest swells, then a held forward-lunging scream
	TestKit.truthy(h.animator.play("Fire3FlameUpper"))
	stepFor(h, 0.25)
	TestKit.truthy(motors.Waist.Transform.rx > 0.2, "chest expands as the breath is drawn")
	stepFor(h, 0.2)
	TestKit.truthy(motors.Waist.Transform.rx < -0.2, "then the body lunges into the roar")
end

suite["the sky-drop dive is one foot down: lead leg braced, trail knee tucked, head looking down, arms balancing"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Dropper")
	h.animator.bindCharacter(rig)
	stepFor(h, 0.4)
	TestKit.truthy(h.animator.play("SkyDive"))
	stepFor(h, 0.6)
	-- lead (right) leg nearly straight and close to vertical, trail (left) thigh high with the knee folded
	TestKit.truthy(math.abs(motors.RightKnee.Transform.rx) < 20 * DEG, "lead knee almost straight")
	TestKit.truthy(math.abs(motors.RightHip.Transform.rx) < 30 * DEG, "lead leg hangs down")
	TestKit.truthy(motors.LeftKnee.Transform.rx < -100 * DEG, "trail knee folded high")
	TestKit.truthy(
		math.abs(motors.LeftHip.Transform.rx) > 60 * DEG,
		"trail thigh raised toward the torso"
	)
	-- slight backward lean with the head looking down at the landing spot
	TestKit.truthy(
		motors.Root.Transform.rx > 0.03 and motors.Root.Transform.rx < 0.4,
		"a slight lean back, not a head-first dive"
	)
	TestKit.truthy(motors.Neck.Transform.rx < -0.3, "the head looks down")
	-- counterweight: the lead-side arm trails back, the opposite arm reaches out and forward
	TestKit.truthy(motors.RightShoulder.Transform.rx < -0.5, "trailing arm swept back")
	TestKit.truthy(motors.LeftShoulder.Transform.rx > 0.5, "balancing arm forward")
	TestKit.truthy(motors.LeftShoulder.Transform.rz < -0.8, "balancing arm out to the side")

	h.animator.stopClip("SkyDive")
	TestKit.truthy(h.animator.play("SuperheroLanding"))
	stepFor(h, 0.4)
	TestKit.truthy(motors.Root.Transform.y < -0.5, "landing crouches low")
	TestKit.truthy(
		math.abs(motors.RightHip.Transform.rx) > 55 * DEG,
		"the lead foot plants out in front"
	)
	TestKit.truthy(motors.LeftKnee.Transform.rx < -60 * DEG, "the other knee drops behind")
	stepFor(h, 2.5)
	TestKit.truthy(motors.Root.Transform.y > -0.4, "the landing pose releases back to CombatIdle")
end

suite["guard hands sit well forward and outward, and rear hands stay open during MeleeHit1-3 holds"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Guard")
	h.animator.bindCharacter(rig)
	stepFor(h, 1.2)
	-- idle: a modest shoulder lift and a moderately flexed elbow keep fists ~2 studs from the head
	TestKit.truthy(
		motors.LeftShoulder.Transform.rx <= 52 * DEG,
		"left guard arm not hiked toward the face"
	)
	TestKit.truthy(
		motors.RightShoulder.Transform.rx <= 62 * DEG,
		"right guard arm not hiked toward the face"
	)
	TestKit.truthy(motors.LeftElbow.Transform.rx <= 96 * DEG, "left elbow not folded into the ear")
	TestKit.truthy(
		motors.RightElbow.Transform.rx <= 96 * DEG,
		"right elbow not folded into the ear"
	)
	TestKit.truthy(motors.LeftShoulder.Transform.rz < 0, "left hand out to its side (Z negative)")
	TestKit.truthy(motors.RightShoulder.Transform.rz > 0, "right hand out to its side (Z positive)")

	-- hits 1 and 3 guard with the right hand, hit 2 with the left; the guard elbow never folds to the face
	for hit = 1, 3 do
		local name = "MeleeHit" .. hit
		local rear = if hit == 2 then "LeftElbow" else "RightElbow"
		local phases = h.animator.getClipPhases(name)
		local duration = h.animator.getClipDuration(name)
		h.animator.stopClip(name)
		stepFor(h, 0.6)
		h.animator.play(name)
		local worst = 0
		for _ = 1, math.floor(duration * 120) do
			h.step(1 / 120)
			worst = math.max(worst, motors[rear].Transform.rx)
		end
		TestKit.truthy(
			worst <= 126 * DEG,
			name .. " guard elbow folds to " .. tostring(worst / DEG) .. " deg (limit 126)"
		)
		TestKit.truthy(phases ~= nil, name .. " has phases")
	end
end

suite["accessory clearance swings the shoulders further out, is clamped, and never touches elbows"] = function()
	local h = createHarness()
	local rig, motors = makeFullRig("Hat")
	h.animator.bindCharacter(rig)
	stepFor(h, 1.0)
	local baseL, baseR = motors.LeftShoulder.Transform, motors.RightShoulder.Transform
	local baseElbow = motors.LeftElbow.Transform.rx

	h.animator.setClearance(1)
	stepFor(h, 1.0)
	local outL, outR = motors.LeftShoulder.Transform, motors.RightShoulder.Transform
	TestKit.truthy(outL.rz < baseL.rz - 8 * DEG, "left arm swings out")
	TestKit.truthy(outR.rz > baseR.rz + 8 * DEG, "right arm swings out")
	TestKit.truthy(outL.rx < baseL.rx and outR.rx < baseR.rx, "arms lower slightly")
	TestKit.truthy(math.abs(outL.rz - baseL.rz) <= 12 * DEG, "outward offset is capped")
	TestKit.truthy(
		math.abs(motors.LeftElbow.Transform.rx - baseElbow) < 4 * DEG,
		"elbows are untouched"
	)

	h.animator.setClearance(50)
	TestKit.equal(h.animator.getClearance(), 1, "over-range clamps to 1")
	h.animator.setClearance(-3)
	TestKit.equal(h.animator.getClearance(), 0, "negative clamps to 0")
	h.animator.setClearance(0 / 0)
	TestKit.equal(h.animator.getClearance(), 0, "NaN is zero")

	h.animator.setClearance(1)
	h.step(1 / 60)
	h.step(1 / 60)
	TestKit.truthy(
		math.abs(motors.LeftShoulder.Transform.rz - outL.rz) < 2 * DEG,
		"changing clearance eases in instead of popping"
	)
	h.animator.bindCharacter((makeFullRig("Other")))
	TestKit.equal(
		h.animator.getClearance(),
		0,
		"a new character starts without the old one's clearance"
	)

	-- strikes keep the offset too, still bounded
	h.animator.setClearance(1)
	stepFor(h, 0.8)
	h.animator.play("MeleeHit1")
	stepFor(h, 0.2)
	TestKit.truthy(
		math.abs(motors.LeftShoulder.Transform.rz) < math.pi,
		"no inverted shoulder during a strike"
	)
end

return suite
