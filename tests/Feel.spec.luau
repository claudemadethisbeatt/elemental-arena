--!strict
--[[
	Pace, stamina, parry, guard break and the movement check: the pure rules, then the real Server/Combat in the mock
	engine. What a body does in Roblox physics is on the Studio list (S26).
]]
local Block = require("../src/shared/Block")
local BlockConfig = require("../src/shared/Config/Block")
local Dash = require("../src/shared/Config/Dash")
local Engine = require("./support/Engine")
local MotionRules = require("../src/shared/MotionRules")
local Movement = require("../src/shared/Config/Movement")
local Stamina = require("../src/shared/Stamina")
local StaminaConfig = require("../src/shared/Config/Stamina")
local Stride = require("../src/shared/Stride")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local C = StaminaConfig

local function near(actual: number, expected: number, message: string)
	TestKit.truthy(
		math.abs(actual - expected) < 1e-6,
		string.format("%s: expected %g, got %g", message, expected, actual)
	)
end

suite["the shipped numbers are valid, and a sprint is worth taking"] = function()
	Stamina.check(C)
	Stride.check(Movement)
	Block.check(BlockConfig)
	TestKit.truthy(Movement.walk > 16, "faster than Roblox's own walk")
	TestKit.truthy(C.max / C.sprintPerSecond >= 10, "a sprint lasts long enough to cross a biome")
end

suite["stamina: spending pauses it, waiting brings it back, and it never leaves its range"] = function()
	local s = Stamina.new(C, 10)
	Stamina.dash(s, C, 10)
	near(Stamina.get(s, C, 10), C.max - C.dashCost, "one dash")
	near(Stamina.get(s, C, 10 + C.regenDelayMs / 1000), C.max - C.dashCost, "still pausing")
	near(
		Stamina.get(s, C, 10 + C.regenDelayMs / 1000 + 0.1),
		C.max - C.dashCost + C.regenPerSecond * 0.1,
		"coming back"
	)
	near(Stamina.get(s, C, 100), C.max, "full, and no more")
	near(Stamina.get(s, C, 50), C.max, "an earlier now changes nothing")
end

suite["a burst of dashes costs more each time; rest makes them cheap again"] = function()
	local s = Stamina.new(C, 0)
	local now, dashes, last = 0, 0, 0
	while Stamina.canDash(s, C, now) and dashes < 20 do
		local cost = Stamina.dashCost(s, C, now)
		TestKit.truthy(cost > last, "each costs more than the one before")
		last = cost
		Stamina.dash(s, C, now)
		dashes += 1
		now += Dash.cooldownSeconds
	end
	TestKit.truthy(dashes >= 3 and dashes <= 5, "from full: " .. dashes .. " in a row")
	TestKit.truthy(now > 3 * Dash.cooldownSeconds, "stamina ends the chain, not the cooldown")
	near(Stamina.dashCost(s, C, now + C.fatigueMs / 1000 + 1), C.dashCost, "after a rest")
end

suite["draining is a function of time alone, however often it is asked"] = function()
	local often, once = Stamina.new(C, 0), Stamina.new(C, 0)
	Stamina.setSprinting(often, C, true, 0)
	Stamina.setSprinting(once, C, true, 0)
	for i = 1, 200 do
		Stamina.get(often, C, i * 0.02)
	end
	near(Stamina.get(often, C, 4), Stamina.get(once, C, 4), "the same after 4 s")
	near(Stamina.get(once, C, 4), C.max - 4 * C.sprintPerSecond, "and what it should be")
end

suite["running dry ends the sprint at its own moment and pauses longer"] = function()
	local s = Stamina.new(C, 0)
	Stamina.setSprinting(s, C, true, 0)
	local dryAt = Stamina.nextEventAt(s, C) :: number
	near(dryAt, C.max / C.sprintPerSecond, "when it runs dry")
	Stamina.update(s, C, dryAt + 0.3) -- a late frame
	TestKit.falsy(s.sprinting, "the sprint is over")
	near(s.regenAt, dryAt + C.exhaustedMs / 1000, "the pause counts from the moment it ran out")
	TestKit.falsy(Stamina.setSprinting(s, C, true, dryAt + 0.4), "no sprint on nothing")
end

suite["a client draws exactly what the server holds, draining, pausing and coming back"] = function()
	local s = Stamina.new(C, 0)
	Stamina.dash(s, C, 0)
	local function shown(now: number): number
		return Stamina.predict(C, s.value, s.at, Stamina.rate(s, C), s.regenAt, now)
	end
	local at = table.clone(s)
	for i = 0, 40 do
		near(shown(i * 0.1), Stamina.get(at, C, i * 0.1), "at " .. i * 0.1)
	end
	Stamina.setSprinting(s, C, true, 0)
	at = table.clone(s)
	for i = 0, 40 do
		near(shown(i * 0.1), Stamina.get(at, C, i * 0.1), "sprinting at " .. i * 0.1)
	end
end

suite["pace: the ramp takes its time, lands exactly, and only an idle fighter sprints"] = function()
	local pace, seconds = Movement.walk, 0
	while pace ~= Movement.sprint and seconds < 5 do
		pace = Stride.step(Movement, pace, Movement.sprint, 0.01)
		seconds += 0.01
	end
	TestKit.truthy(math.abs(seconds * 1000 - Movement.rampMs) <= 11, "walk to sprint")
	TestKit.equal(Stride.target(Movement, "Idle", true), Movement.sprint)
	TestKit.equal(Stride.target(Movement, "Attacking", true), Movement.walk)
	TestKit.equal(Stride.target(Movement, "Blocking", true), Movement.guard)
end

suite["the parry window: at the press, to its end, and not a moment more"] = function()
	local window = BlockConfig.parryWindowMs / 1000
	TestKit.truthy(Block.isParry(BlockConfig, 5, 5), "at once")
	TestKit.truthy(Block.isParry(BlockConfig, 5, 5 + window), "at the end")
	TestKit.falsy(Block.isParry(BlockConfig, 5, 5 + window + 0.002), "after it")
	TestKit.falsy(Block.isParry(BlockConfig, 5, 4.9), "before the guard was up")
end

-- The movement check ----------------------------------------------------------------------------------

-- Run a body for `seconds` at `speed`, looked at every checkMs with `jitter` of late packets.
local function run(
	watch: any,
	from: number,
	speed: number,
	pace: number,
	seconds: number,
	late: number
)
	local worst = "ok"
	local step = Movement.checkMs / 1000
	local x, start = watch.x, watch.x
	for i = 1, math.floor(seconds / step) do
		local now = from + i * step
		-- a late packet: the body stands where it was, then jumps forward
		local seen = if late > 0 and i % late ~= 0 then x else start + speed * i * step
		x = seen
		local verdict = MotionRules.check(watch, Movement, seen, 3, 0, pace, now)
		if verdict == "correct" then
			return "correct"
		elseif verdict == "over" then
			worst = "over"
		end
	end
	return worst
end

suite["honest movement is never corrected, even in late lumps"] = function()
	for _, pace in { Movement.walk, Movement.sprint } do
		for _, late in { 0, 2, 3, 4 } do
			local watch = MotionRules.new(Movement, 0, 3, 0, 0)
			TestKit.truthy(
				run(watch, 0, pace, pace, 60, late) ~= "correct",
				pace .. " studs/s, a packet every " .. late .. " checks"
			)
		end
	end
	-- a dash every 0.45 s for as long as stamina allows, on top of a sprint
	local watch = MotionRules.new(Movement, 0, 3, 0, 0)
	local x, now = 0, 0
	for _ = 1, 5 do
		MotionRules.grant(watch, Dash.durationSeconds + 0.5, now)
		for _ = 1, 2 do
			now += 0.25
			x += Dash.distanceStuds / 2 + Movement.sprint * 0.25
			TestKit.equal(
				MotionRules.check(watch, Movement, x, 3, 0, Movement.sprint, now),
				"ok",
				"dashing"
			)
		end
	end
end

suite["a speeding body is put back where it was last honest, soon"] = function()
	local watch = MotionRules.new(Movement, 0, 3, 0, 0)
	TestKit.equal(run(watch, 0, 90, Movement.sprint, 3, 0), "correct", "three times a sprint")
	TestKit.truthy(watch.safeX < 60, "not far along: " .. watch.safeX)
	-- one blink is forgiven as lag only while it is small
	watch = MotionRules.new(Movement, 0, 3, 0, 0)
	TestKit.equal(MotionRules.check(watch, Movement, 300, 3, 0, 20, 0.25), "over", "a blink away")
	TestKit.equal(MotionRules.check(watch, Movement, 300, 3, 0, 20, 0.5), "over", "still there")
	TestKit.equal(MotionRules.check(watch, Movement, 300, 3, 0, 20, 0.75), "correct", "put back")
	MotionRules.rebase(watch, Movement, 0, 3, 0, 0.75)
	TestKit.equal(MotionRules.check(watch, Movement, 2, 3, 0, 20, 1), "ok", "and free again")
	TestKit.equal(
		MotionRules.check(watch, Movement, 0 / 0, 3, 0, 20, 2),
		"ok",
		"a NaN is no travel"
	)
end

-- The real server --------------------------------------------------------------------------------------

local function arena(): (any, any, any, any)
	local engine = Engine.new()
	engine.Players.CharacterAutoLoads = false
	engine.server("Network").start()
	local combat = engine.server("Combat")
	combat.start()
	local a = engine.join("A", Vector3.new(0, 3, 0))
	local b = engine.join("B", Vector3.new(0, 3, -4))
	a.place(Vector3.new(0, 3, 0), nil, Vector3.new(0, 0, -1))
	b.place(Vector3.new(0, 3, -4), nil, Vector3.new(0, 0, 1))
	engine.advance(0.2)
	engine.take("CombatHappened")
	return engine, combat, a, b
end

local function hits(engine: any): { any }
	local out = {}
	for _, event in engine.take("CombatHappened") do
		if event.kind == "Hit" then
			table.insert(out, event)
		end
	end
	return out
end

suite["the server walks a fighter up to a sprint and back, and to a guard's pace"] = function()
	local engine, combat, a = arena()
	near(a.humanoid.WalkSpeed, Movement.walk, "a new life walks")
	combat.sprintStart(a)
	engine.advance(0.08)
	local between = a.humanoid.WalkSpeed
	TestKit.truthy(between > Movement.walk and between < Movement.sprint, "on its way: " .. between)
	engine.advance(0.4)
	near(a.humanoid.WalkSpeed, Movement.sprint, "sprinting")
	TestKit.truthy(a.Character:GetAttribute("CombatStaminaRate") < 0, "and paying for it")
	combat.blockStart(a)
	engine.advance(0.5)
	near(a.humanoid.WalkSpeed, Movement.guard, "a guard walks slowly")
	combat.blockEnd(a)
	engine.advance(0.5)
	near(a.humanoid.WalkSpeed, Movement.sprint, "sprint is still held")
	combat.sprintEnd(a)
	engine.advance(0.5)
	near(a.humanoid.WalkSpeed, Movement.walk, "let go")
end

suite["a sprint ends when stamina does, and asks to be pressed again"] = function()
	local engine, combat, a = arena()
	combat.sprintStart(a)
	engine.advance(C.max / C.sprintPerSecond + 0.5)
	near(a.humanoid.WalkSpeed, Movement.walk, "walking again")
	engine.advance(6)
	near(a.humanoid.WalkSpeed, Movement.walk, "and no sprint by itself")
	TestKit.truthy(combat.sprintStart(a), "a new press works")
end

suite["pace survives a charge and a hold: what comes back is the pace it should have"] = function()
	local engine, combat, a = arena()
	combat.sprintStart(a)
	engine.advance(0.5)
	local invulnerable = engine.server("Invulnerable")
	invulnerable.holdStill(a.humanoid, 1)
	combat.sprintEnd(a)
	engine.advance(0.5)
	near(a.humanoid.WalkSpeed, 0, "held still")
	engine.advance(1)
	near(a.humanoid.WalkSpeed, Movement.walk, "the walk it now wants, not the sprint it had")
end

suite["dashes chain until stamina is gone, at the shipped cooldown"] = function()
	local engine, combat, a = arena()
	local dashes = 0
	for _ = 1, 8 do
		if combat.dash(a, { action = "Dash", seq = 0, dx = 1, dz = 0 }) then
			dashes += 1
		end
		engine.advance(Dash.cooldownSeconds + 0.02)
	end
	TestKit.truthy(dashes >= 3 and dashes <= 6, dashes .. " of 8")
	engine.advance(6)
	TestKit.truthy(combat.dash(a, { action = "Dash", seq = 0, dx = 1, dz = 0 }), "rested")
end

suite["a guard: worn down by blows, it pauses regeneration and then breaks into a stun"] = function()
	local engine, combat, a, b = arena()
	combat.blockStart(b)
	engine.advance(0.4) -- past the parry window
	local full = b.Character:GetAttribute("CombatStamina")
	combat.lightAttack(a)
	engine.advance(0.3)
	local hit = hits(engine)[1]
	TestKit.truthy(hit and hit.blocked and hit.guard == nil, "blocked, held")
	TestKit.truthy(hit.amount > 0 and hit.amount < 3, "a quarter gets through")
	TestKit.truthy(b.Character:GetAttribute("CombatStamina") < full, "and it cost stamina")
	TestKit.truthy(b.Character:GetAttribute("CombatStaminaRate") < 0, "no regeneration while up")
	local broke = false
	for _ = 1, 40 do
		combat.lightAttack(a)
		if combat.getState(b) == "Idle" then
			combat.blockStart(b)
		end
		engine.advance(0.25)
		for _, event in hits(engine) do
			if event.guard == "Break" then
				broke = true
			end
		end
		if broke then
			break
		end
	end
	TestKit.truthy(broke, "it breaks in the end")
	TestKit.equal(
		b.Character:GetAttribute("CombatState"),
		"Stunned",
		"and leaves the defender open"
	)
end

suite["a parry: no damage, the attacker stunned, their combo over, stamina back"] = function()
	local engine, combat, a, b = arena()
	combat.dash(b, { action = "Dash", seq = 0, dx = 1, dz = 0 })
	engine.advance(0.5)
	b.place(Vector3.new(0, 3, -4), nil, Vector3.new(0, 0, 1))
	combat.lightAttack(a)
	combat.blockStart(b)
	local before = b.Character:GetAttribute("CombatStamina")
	engine.advance(0.2)
	local hit = hits(engine)[1]
	TestKit.truthy(hit and hit.guard == "Parry" and hit.blocked, "a parry")
	TestKit.equal(hit.amount, 0, "nothing got through")
	TestKit.equal(b.Character:GetAttribute("CombatHealth"), 100, "unhurt")
	TestKit.equal(a.Character:GetAttribute("CombatState"), "Stunned", "the attacker reels")
	TestKit.truthy(b.Character:GetAttribute("CombatStamina") > before, "stamina back")
	engine.advance(BlockConfig.parryStunMs / 1000 + 0.1)
	TestKit.equal(a.Character:GetAttribute("CombatState"), "Idle", "for its time only")
end

suite["a blow locks both fighters into combat for the set time, a miss locks nobody"] = function()
	local engine, combat, a, b = arena()
	b.place(Vector3.new(0, 3, -40))
	combat.lightAttack(a)
	engine.advance(0.6)
	TestKit.equal(a.Character:GetAttribute("InCombatUntil"), nil, "a miss")
	b.place(Vector3.new(0, 3, -4))
	combat.lightAttack(a)
	engine.advance(0.3)
	local timings = engine.shared("Config/Timings")
	for _, player in { a, b } do
		local untilTime = player.Character:GetAttribute("InCombatUntil")
		TestKit.truthy(
			untilTime and untilTime - engine.now() > timings.outOfCombatMs / 1000 - 0.5,
			player.Name .. " is in combat"
		)
	end
end

suite["the movement check: a dasher is left alone, a teleporter put back, the server's own moves accepted"] = function()
	local engine, combat, a, b = arena()
	b.place(Vector3.new(200, 3, 0))
	local guard = engine.server("MotionGuard")
	guard.start()
	engine.advance(1)
	-- four honest dashes
	local x = 0
	for _ = 1, 4 do
		if combat.dash(a, { action = "Dash", seq = 0, dx = 1, dz = 0 }) then
			for _ = 1, 5 do
				x += Dash.distanceStuds / 5
				a.place(Vector3.new(x, 3, 0))
				engine.advance(0.05)
			end
		end
		engine.advance(0.3)
	end
	TestKit.equal(guard.corrections(), 0, "honest dashes")
	engine.advance(2)
	a.Character:SetAttribute("TeleportedAt", engine.now())
	a.place(Vector3.new(500, 3, 0))
	engine.advance(1)
	TestKit.equal(guard.corrections(), 0, "the server's own teleport")
	a.place(Vector3.new(900, 3, 0))
	engine.advance(1.2)
	TestKit.equal(guard.corrections(), 1, "a blink of its own")
	TestKit.truthy(math.abs(a.root.Position.X - 500) < 1, "is undone")
end

return suite
