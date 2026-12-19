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
	-- Idle again at duration + recovery = 0.4 s, but the cooldown lasts 1.2 s.
	local ok, reason = Fighter.canStart(f, SPEC, 0.5)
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

suite["a dash that ends where it should needs no correction"] = function()
	local plan = Dash.plan(C, math.huge) :: Dash.Plan
	local finish = { x = START.x + plan.distance, y = 3, z = START.z }
	TestKit.equal(Dash.overshoot(START, finish, plan, C), nil, "exact")
	finish = { x = START.x + plan.distance + C.overshootToleranceStuds, y = 3, z = START.z }
	TestKit.equal(Dash.overshoot(START, finish, plan, C), nil, "at the tolerance")
	TestKit.equal(Dash.overshoot(START, START, plan, C), nil, "did not move")
	finish = { x = START.x - 1, y = -20, z = START.z }
	TestKit.equal(Dash.overshoot(START, finish, plan, C), nil, "height is not the dash's business")
end

suite["a dash that went too far is pulled back along its path to the allowed distance"] = function()
	local plan = Dash.plan(C, math.huge) :: Dash.Plan
	local finish = { x = START.x + 30, y = 7, z = START.z - 40 } -- 50 studs away, 3-4-5
	local fixed = Dash.overshoot(START, finish, plan, C)
	TestKit.truthy(fixed ~= nil, "corrected")
	local back = fixed :: Dash.Vec
	local dx, dz = back.x - START.x, back.z - START.z
	near(math.sqrt(dx * dx + dz * dz), plan.distance, "distance from the start")
	near(dx / dz, -0.75, "same direction")
	TestKit.equal(back.y, 7, "height kept")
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
		local fixed = Dash.overshoot(START, finish, plan, C)
		TestKit.truthy(fixed ~= nil, label)
		local back = fixed :: Dash.Vec
		TestKit.equal(back.x, START.x, label .. " x")
		TestKit.equal(back.z, START.z, label .. " z")
	end
end

suite["the dash is independent of the light combo's numbers"] = function()
	-- Guards against a dash quietly borrowing the combo's cooldown key or timing.
	local f = Fighter.new(100)
	local memory = LightCombo.new()
	LightCombo.request(f, memory, LightComboData, 0)
	Fighter.update(f, 5)
	TestKit.truthy(Fighter.start(f, SPEC, 5), "a dash right after a swing, no shared cooldown")
end

return suite
