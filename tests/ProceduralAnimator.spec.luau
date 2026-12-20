--!strict
--[[
	Focused regression tests for src/client/Animation/ProceduralAnimator.luau.
	Loads the real source under a minimal mock of RunService.Stepped, CFrame, Motor6D,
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
		Stepped = stepped,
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
		pairs = pairs,
		pcall = pcall,
		table = table,
		tostring = tostring,
		type = type,
		warn = function(msg: string)
			table.insert(warns, msg)
		end,
		game = mockGame,
		task = mockTask,
		CFrame = mockCFrame,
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
		step = function(dt: number)
			now += dt
			stepped:Fire(now, dt)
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

suite["late-replicated Motor6Ds bind via DescendantAdded, animate on Stepped, and restore cleanly"] = function()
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
		"Motor6D.Transform must visibly move during Stepped"
	)

	-- Finish clip and confirm clean restore back to identity
	h.step(0.50)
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
	h.step(0.60)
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
