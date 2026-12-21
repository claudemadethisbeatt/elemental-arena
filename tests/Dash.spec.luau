--!strict
-- Tests for src/shared/Dash: the dash's rules, its Fighter action, direction, plan and overshoot.

local Dash = require("../src/shared/Dash")
local DashData = require("../src/shared/Config/Dash")
local Fighter = require("../src/shared/Fighter")
local LightCombo = require("../src/shared/LightCombo")
local LightComboData = require("../src/shared/Config/LightCombo")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local C = DashData
local SPEC = Dash.spec(C)

local function near(actual: number?, expected: number, message: string)
	TestKit.truthy(
		actual ~= nil and math.abs(actual - expected) < 1e-9,
		message .. ": expected " .. expected .. ", got " .. tostring(actual)
	)
end

-- Configuration ---------------------------------------------------------------------------------

suite["the shipped configuration is valid and frozen"] = function()
	Dash.check(C)
	TestKit.truthy(table.isfrozen(C), "config")
end

suite["invalid configurations are rejected"] = function()
	local function rejects(field: string, value: number)
		local copy: any = table.clone(C)
		copy[field] = value
		TestKit.falsy((pcall(Dash.check, copy)), field .. " = " .. value)
	end
	for field in C :: any do
		rejects(field, 0 / 0)
		rejects(field, math.huge)
	end
	rejects("distanceStuds", 0)
	rejects("durationSeconds", 0)
	rejects("exitSeconds", -0.1)
	rejects("exitSeconds", C.durationSeconds + 0.01)
	rejects("recoverySeconds", -1)
	rejects("cooldownSeconds", -1)
	rejects("minDistanceStuds", 0)
	rejects("minDistanceStuds", C.distanceStuds + 1)
	rejects("wallSkinStuds", -1)
	rejects("bodyWidthStuds", 0)
	rejects("bodyHeightStuds", 0)
	rejects("forceRampSeconds", 0)
	rejects("overshootToleranceStuds", -1)
end

suite["limits the engine cannot execute and numbers that do not add up are rejected"] = function()
	local function rejects(label: string, changes: { [string]: number })
		local copy: any = table.clone(C)
		for field, value in changes do
			copy[field] = value
		end
		TestKit.falsy((pcall(Dash.check, copy)), label)
	end
	local function accepts(label: string, changes: { [string]: number })
		local copy: any = table.clone(C)
		for field, value in changes do
			copy[field] = value
		end
		TestKit.truthy((pcall(Dash.check, copy)), label)
	end
	-- Blockcast takes a shape of at most 512 studs a side and a cast of at most 1024.
	rejects("a box wider than 512", { bodyWidthStuds = 513 })
	rejects("a box taller than 512", { bodyHeightStuds = 513 })
	accepts(
		"a box exactly 512",
		{ bodyWidthStuds = 512, bodyHeightStuds = 512, distanceStuds = 14 }
	)
	local _, reach = Dash.sweep(C)
	near(
		reach,
		C.bodyWidthStuds + C.distanceStuds + C.wallSkinStuds,
		"the sweep reaches back and ahead"
	)
	rejects("a sweep longer than 1024", { distanceStuds = 1022, minDistanceStuds = 1.5 })
	accepts("a sweep just under 1024", { distanceStuds = 1021, minDistanceStuds = 1.5 })
	-- A duration so short that the speed is infinite.
	rejects("a duration of 1e-320", { durationSeconds = 1e-320, exitSeconds = 0 })
	rejects("a ramp so short that the force is infinite", { forceRampSeconds = 1e-320 })
	-- Finite as a Luau number, but past what a Vector3 holds once multiplied by a character's mass.
	rejects("a ramp so short that the force overflows a Vector3", { forceRampSeconds = 1e-40 })
	-- Both ends of the exit are legal and give finite speeds.
	for _, exit in { 0, C.durationSeconds } do
		local copy: any = table.clone(C)
		copy.exitSeconds = exit
		Dash.check(copy)
		local plan = Dash.plan(copy, math.huge) :: Dash.Plan
		TestKit.truthy(plan.speed > 0 and plan.speed < math.huge, "speed with exit " .. exit)
		near(
			plan.speed,
			C.distanceStuds / (C.durationSeconds - exit / 2),
			"speed formula with exit " .. exit
		)
	end
end

-- The Fighter action -----------------------------------------------------------------------------

suite["a dash is Dashing for its duration, then Recovering, then Idle"] = function()
	local f = Fighter.new(100)
	TestKit.truthy(Fighter.start(f, SPEC, 10), "starts from Idle")
	TestKit.equal(f.state, "Dashing")
	Fighter.update(f, 10 + C.durationSeconds - 0.01)
	TestKit.equal(f.state, "Dashing")
	Fighter.update(f, 10 + C.durationSeconds)
	TestKit.equal(f.state, "Recovering")
	Fighter.update(f, 10 + C.durationSeconds + C.recoverySeconds)
	TestKit.equal(f.state, "Idle")
end

suite["the cooldown runs from the start of the dash"] = function()
	local f = Fighter.new(100)
	Fighter.start(f, SPEC, 0)
	-- Idle again at duration + recovery, a little before the cooldown is over.
	local idleAt = C.durationSeconds + C.recoverySeconds
	TestKit.truthy(idleAt < C.cooldownSeconds, "the cooldown outlasts the dash")
	local ok, reason = Fighter.canStart(f, SPEC, idleAt + 0.01)
	TestKit.falsy(ok, "too soon")
	TestKit.equal(reason, "cooldown")
	ok, reason = Fighter.canStart(f, SPEC, C.cooldownSeconds - 0.001)
	TestKit.falsy(ok, "just before the cooldown ends")
	TestKit.equal(reason, "cooldown")
	TestKit.truthy(Fighter.start(f, SPEC, C.cooldownSeconds), "exactly at the cooldown's end")
end

suite["a dash is refused unless the fighter is Idle"] = function()
	local function refusedWhen(label: string, prepare: (f: Fighter.Fighter) -> (), reason: string)
		local f = Fighter.new(100)
		prepare(f)
		local ok, why = Fighter.canStart(f, SPEC, 0.05)
		TestKit.falsy(ok, label)
		TestKit.equal(why, reason, label)
	end
	refusedWhen("attacking", function(f)
		Fighter.start(f, { state = "Attacking", activeSeconds = 1, recoverySeconds = 1 }, 0)
	end, "state")
	refusedWhen("recovering from an attack", function(f)
		Fighter.start(f, { state = "Attacking", activeSeconds = 0.01, recoverySeconds = 1 }, 0)
	end, "state")
	refusedWhen("stunned", function(f)
		Fighter.stun(f, 1, 0)
	end, "state")
	refusedWhen("dead", function(f)
		Fighter.kill(f)
	end, "dead")
	refusedWhen("already dashing", function(f)
		Fighter.start(f, { state = "Dashing", activeSeconds = 1, recoverySeconds = 1 }, 0)
	end, "state")
end

suite["no light attack starts during a dash, but one may follow it as it recovers"] = function()
	local f = Fighter.new(100)
	local memory = LightCombo.new()
	Fighter.start(f, SPEC, 0)
	local outcome, why = LightCombo.request(f, memory, LightComboData, 0.1)
	TestKit.equal(outcome, "refused", "during the dash")
	TestKit.equal(why, "state")
	Fighter.update(f, C.durationSeconds + 0.01)
	TestKit.equal(f.state, "Recovering")
	-- The transition table lets Recovering go on to Attacking. A dash leaves no combo to continue.
	outcome, why = LightCombo.request(f, memory, LightComboData, C.durationSeconds + 0.02)
	TestKit.equal(outcome, "started", "a dash into an attack")
	TestKit.equal(why, nil)
	TestKit.equal(memory.stage, 1, "stage 1")
end

suite["a stun ends a dash at once"] = function()
	local f = Fighter.new(100)
	Fighter.start(f, SPEC, 0)
	TestKit.truthy(Fighter.stun(f, 0.5, 0.1), "a dash can be stunned")
	TestKit.equal(f.state, "Stunned")
end

-- Direction --------------------------------------------------------------------------------------

local FACING = { x = 0, y = 0, z = -1 }

suite["the client's aim is normalized on the ground plane"] = function()
	local x, z = Dash.direction(3, 4, FACING)
	near(x, 0.6, "x")
	near(z, 0.8, "z")
	x, z = Dash.direction(-0.5, -0.5, FACING)
	near(math.sqrt((x :: number) ^ 2 + (z :: number) ^ 2), 1, "length")
	x, z = Dash.direction(0.2, 0, FACING)
	near(x, 1, "a small but real aim keeps its direction")
end

suite["no usable aim means the way the character faces"] = function()
	for label, aim in
		{
			none = { nil, nil },
			half = { 1, nil },
			half2 = { nil, 1 },
			rest = { 0, 0 },
			tiny = { 0.05, 0.05 },
			nan = { 0 / 0, 0 },
			infinite = { math.huge, 0 },
			overflow = { 1e200, 1e200 },
		}
	do
		local x, z = Dash.direction(aim[1], aim[2], { x = 1, y = 0.5, z = 0 })
		near(x, 1, label .. " x")
		near(z, 0, label .. " z")
	end
end

suite["the facing's height is ignored and a vertical facing points nowhere"] = function()
	local x, z = Dash.direction(nil, nil, { x = 0, y = 0.99, z = -0.14 })
	near(x, 0, "x")
	near(z, -1, "z")
	x, z = Dash.direction(nil, nil, { x = 0, y = 1, z = 0 })
	TestKit.equal(x, nil, "straight up")
	TestKit.equal(z, nil, "straight up")
	x, z = Dash.direction(nil, nil, { x = 0 / 0, y = 0, z = 1 })
	TestKit.equal(x, nil, "NaN facing")
	-- A usable aim does not need a usable facing.
	x, z = Dash.direction(0, -1, { x = 0, y = 1, z = 0 })
	near(z, -1, "aim alone")
end

-- Plan -------------------------------------------------------------------------------------------

suite["no dash is planned faster than maxSpeed, which is the free dash's speed"] = function()
	local free = Dash.plan(C, math.huge) :: Dash.Plan
	near(Dash.maxSpeed(C), free.speed, "maxSpeed is the free dash's speed")
	-- Every shorter dash is slower, so a force bounded by its own speed would be weaker than the full
	-- dash's; Movement bounds them all by maxSpeed.
	for _, clear in { 2, 3.8, 6, 8.8, 12, 100 } do
		local plan = Dash.plan(C, clear)
		if plan then
			TestKit.truthy(plan.speed <= Dash.maxSpeed(C) + 1e-9, "speed at clear " .. clear)
		end
	end
end

suite["the force bound is the full dash's, for any mass, whatever the dash's own speed"] = function()
	local short = Dash.plan(C, 4) :: Dash.Plan
	TestKit.truthy(short.speed < Dash.maxSpeed(C), "a short dash is slower")
	near(Dash.maxForce(C, 2), 2 * Dash.maxSpeed(C) / C.forceRampSeconds, "mass 2")
	near(Dash.maxForce(C, 4), 2 * Dash.maxForce(C, 2), "proportional to mass")
	TestKit.truthy(
		Dash.maxForce(C, 3) > 3 * short.speed / C.forceRampSeconds,
		"stronger than the short dash's own speed would allow"
	)
end

suite["a free dash goes the full distance at the speed that covers it in time"] = function()
	local plan = Dash.plan(C, math.huge)
	TestKit.truthy(plan ~= nil, "plan")
	local p = plan :: Dash.Plan
	TestKit.equal(p.distance, C.distanceStuds)
	-- Full speed for duration - exit, then a linear fall to zero over exit (half the distance).
	local travelled = p.speed * (C.durationSeconds - C.exitSeconds) + p.speed * C.exitSeconds / 2
	near(travelled, C.distanceStuds, "distance covered")
end

suite["a wall shortens the dash, keeping its duration"] = function()
	local free = Dash.plan(C, math.huge) :: Dash.Plan
	local plan = Dash.plan(C, 10) :: Dash.Plan
	near(plan.distance, 10 - C.wallSkinStuds, "stops short of the wall")
	TestKit.truthy(plan.speed < free.speed, "slower, same time")
	local travelled = plan.speed * (C.durationSeconds - C.exitSeconds)
		+ plan.speed * C.exitSeconds / 2
	near(travelled, plan.distance, "distance covered")
	-- A wall farther than the dash is no wall.
	near((Dash.plan(C, 100) :: Dash.Plan).distance, C.distanceStuds, "far wall")
	near(
		(Dash.plan(C, C.distanceStuds + C.wallSkinStuds) :: Dash.Plan).distance,
		C.distanceStuds,
		"wall exactly at the end"
	)
end

suite["a wall too close refuses the dash"] = function()
	local least = C.minDistanceStuds + C.wallSkinStuds
	TestKit.truthy(Dash.plan(C, least) ~= nil, "exactly the minimum goes")
	TestKit.equal(Dash.plan(C, least - 0.001), nil, "just under it does not")
	TestKit.equal(Dash.plan(C, 0), nil, "a wall at the feet")
	TestKit.equal(Dash.plan(C, -3), nil, "negative")
	TestKit.equal(Dash.plan(C, 0 / 0), nil, "NaN")
	TestKit.equal(Dash.plan(C, -math.huge), nil, "negative infinity")
end

-- Overshoot ----------------------------------------------------------------------------------------

local START = { x = 10, y = 3, z = -5 }
-- The dash goes along +x in these tests (and along other axes where a test says so).

suite["a dash that ends where it should needs no correction"] = function()
	local plan = Dash.plan(C, math.huge) :: Dash.Plan
	local function fine(label: string, finish: Dash.Vec)
		TestKit.equal(Dash.overshoot(START, finish, 1, 0, plan, C), nil, label)
	end
	fine("exact", { x = START.x + plan.distance, y = 3, z = START.z })
	fine(
		"at the tolerance ahead",
		{ x = START.x + plan.distance + C.overshootToleranceStuds, y = 3, z = START.z }
	)
	fine("did not move", START)
	fine("height is not the dash's business", { x = START.x + 1, y = -20, z = START.z })
	fine(
		"at the tolerance to the side",
		{ x = START.x + 5, y = 3, z = START.z + C.overshootToleranceStuds }
	)
	fine(
		"pushed back to the tolerance",
		{ x = START.x - C.overshootToleranceStuds, y = 3, z = START.z }
	)
end

suite["a dash that went too far is put back on its line at the allowed distance"] = function()
	local plan = Dash.plan(C, math.huge) :: Dash.Plan
	local fixed = Dash.overshoot(START, { x = START.x + 50, y = 7, z = START.z }, 1, 0, plan, C)
	TestKit.truthy(fixed ~= nil, "corrected")
	local back = fixed :: Dash.Vec
	near(back.x, START.x + plan.distance, "stops at the planned distance")
	near(back.z, START.z, "on the line")
	TestKit.equal(back.y, 7, "height kept")
	-- Along another axis, and just past the tolerance.
	local other = Dash.overshoot(
		START,
		{ x = START.x, y = 3, z = START.z - plan.distance - C.overshootToleranceStuds - 0.01 },
		0,
		-1,
		plan,
		C
	)
	TestKit.truthy(other ~= nil, "just past the tolerance")
	near((other :: Dash.Vec).z, START.z - plan.distance, "along -z")
end

suite["ending off the line or behind the start is put back on the line"] = function()
	local plan = Dash.plan(C, math.huge) :: Dash.Plan
	-- Sideways: the whole dash length sideways is nowhere the dash could have gone.
	local sideways =
		Dash.overshoot(START, { x = START.x, y = 3, z = START.z + plan.distance }, 1, 0, plan, C)
	TestKit.truthy(sideways ~= nil, "sideways")
	near((sideways :: Dash.Vec).x, START.x, "back at the start along the line")
	near((sideways :: Dash.Vec).z, START.z, "and on it")
	-- Slightly off the line but far along it: kept on the line at its own distance, never along the
	-- displacement (which here would point into something else).
	local skewed = Dash.overshoot(
		START,
		{ x = START.x + 10, y = 3, z = START.z + C.overshootToleranceStuds + 3 },
		1,
		0,
		plan,
		C
	)
	TestKit.truthy(skewed ~= nil, "too far to the side")
	near((skewed :: Dash.Vec).x, START.x + 10, "same distance along")
	near((skewed :: Dash.Vec).z, START.z, "back on the line")
	-- Behind the start by more than the tolerance.
	local behind = Dash.overshoot(
		START,
		{ x = START.x - C.overshootToleranceStuds - 1, y = 3, z = START.z },
		1,
		0,
		plan,
		C
	)
	TestKit.truthy(behind ~= nil, "behind")
	near((behind :: Dash.Vec).x, START.x, "put at the start, not behind it")
end

suite["a diagonal dash is judged on its own line"] = function()
	local plan = Dash.plan(C, math.huge) :: Dash.Plan
	local x, z = 0.6, 0.8
	local along = plan.distance
	TestKit.equal(
		Dash.overshoot(
			START,
			{ x = START.x + x * along, y = 3, z = START.z + z * along },
			x,
			z,
			plan,
			C
		),
		nil,
		"exactly on the line"
	)
	-- 5 studs off the line, to the right of it (-z, x is the right-hand normal), past the tolerance of 4.
	local fixed = Dash.overshoot(
		START,
		{ x = START.x + x * 8 - z * 5, y = 3, z = START.z + z * 8 + x * 5 },
		x,
		z,
		plan,
		C
	)
	TestKit.truthy(fixed ~= nil, "off the line")
	near((fixed :: Dash.Vec).x, START.x + x * 8, "back on the line, x")
	near((fixed :: Dash.Vec).z, START.z + z * 8, "back on the line, z")
end

suite["a shortened dash is held to its own shorter distance"] = function()
	local plan = Dash.plan(C, 6) :: Dash.Plan -- a wall 6 studs away
	TestKit.truthy(
		Dash.overshoot(
			START,
			{ x = START.x + 6 + C.overshootToleranceStuds + 1, y = 3, z = START.z },
			1,
			0,
			plan,
			C
		) ~= nil,
		"past a wall the dash stopped short of"
	)
end

suite["a broken finish position puts the character back at the start"] = function()
	local plan = Dash.plan(C, math.huge) :: Dash.Plan
	for label, finish in
		{
			nan = { x = 0 / 0, y = 0, z = 0 },
			infinite = { x = 0, y = 0, z = math.huge },
			nanHeight = { x = 11, y = 0 / 0, z = -5 },
		}
	do
		local fixed = Dash.overshoot(START, finish, 1, 0, plan, C)
		TestKit.truthy(fixed ~= nil, label)
		local back = fixed :: Dash.Vec
		TestKit.equal(back.x, START.x, label .. " x")
		TestKit.equal(back.z, START.z, label .. " z")
	end
end

suite["the dash's cooldown is its own: the combo's final cooldown does not hold it"] = function()
	-- The last combo stage has a cooldown after its recovery (finalCooldownSeconds). A dash started inside
	-- it must work: the two use different keys. If they shared one, this fails.
	local f = Fighter.new(100)
	local memory = LightCombo.new()
	local t = 0
	for stage = 1, #LightComboData.stages do
		TestKit.equal(
			LightCombo.request(f, memory, LightComboData, t),
			"started",
			"stage " .. stage
		)
		t = memory.swingEndsAt
	end
	-- t is now the end of the final swing; its recovery follows, then the final cooldown.
	local final = LightComboData.stages[#LightComboData.stages]
	local idleAt = t + final.recoverySeconds
	local inside = idleAt + LightComboData.finalCooldownSeconds / 2
	local outcome, why = LightCombo.request(f, memory, LightComboData, inside)
	TestKit.equal(outcome, "refused", "a light attack is held by its cooldown")
	TestKit.equal(why, "cooldown")
	TestKit.truthy(Fighter.start(f, SPEC, inside), "but a dash is not")
end

return suite
