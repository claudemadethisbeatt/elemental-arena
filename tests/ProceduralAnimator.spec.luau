--!strict
--[[
	Focused regression tests for src/client/Animation/ProceduralAnimator.luau.
	Loads the real source under a minimal mock of RunService.PreSimulation, CFrame, Motor6D,
	and DescendantAdded to verify late-replicated joint binding, Transform playback,
	clean restoration, and one-shot 0-joint diagnostic warning.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")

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

	local source = fs.readFile("src/client/Animation/ProceduralAnimator.luau")
	local bytecode = luau.compile(source)
	local chunk = luau.load(bytecode, {
		debugName = "ProceduralAnimator.luau",
		environment = env,
	})

	return {
		animator = chunk(),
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

suite["Died and unbind restore the exact rest transform"] = function()
	local h = createHarness()
	local rig, motors, _, died = makeFullRig("Brawler")
	h.animator.bindCharacter(rig)
	h.animator.play("MeleeHit4")
	stepFor(h, 0.25)
	TestKit.truthy(motors.Waist.Transform ~= IDENTITY, "clip is posing the rig")
	died:Fire()
	for _, jointName in R15_JOINTS do
		TestKit.equal(motors[jointName].Transform, IDENTITY, jointName .. " restored on Died")
	end
	stepFor(h, 0.5)
	TestKit.equal(motors.Waist.Transform, IDENTITY, "nothing writes after death")
	TestKit.falsy(h.animator.play("MeleeHit1"), "no clips on a dead rig")
	h.animator.unbind()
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

	local rig = makeRig("Mswaney92", { rootC, waistC, shoulderC, accessoryC })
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

return suite
