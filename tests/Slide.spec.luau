--!strict
-- The slide: its curve and its states on their own, then in the running game: who may, how fast the server drives it, what
-- it may be left for, and that neither its pose nor its trail outlives it.
local CombatState = require("../src/shared/CombatState")
local DashConfig = require("../src/shared/Config/Dash")
local DashRules = require("../src/shared/Dash")
local Engine = require("./support/Engine")
local Fighter = require("../src/shared/Fighter")
local MovementConfig = require("../src/shared/Config/Movement")
local Play = require("./support/Play")
local SlideConfig = require("../src/shared/Config/Slide")
local SlideRules = require("../src/shared/SlideRules")
local StaminaConfig = require("../src/shared/Config/Stamina")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local LONG = SlideConfig.durationSeconds

suite["the curve: up to its peak within the ramp, down ever after, never past a dash, and out at a walk"] = function()
	SlideRules.check(
		SlideConfig,
		MovementConfig.walk,
		MovementConfig.sprint,
		DashRules.maxSpeed(DashConfig)
	)
	local before, covered, step = 0, 0, 0.001
	for i = 0, math.floor(LONG / step) do
		local t = i * step
		local speed = SlideRules.speed(SlideConfig, t)
		TestKit.truthy(speed <= SlideConfig.peakSpeed, "never past the peak")
		if t > 0 and t < SlideConfig.rampSeconds then
			TestKit.truthy(speed > before, "it gathers speed at " .. t)
		elseif t > SlideConfig.rampSeconds + step and t < LONG then
			TestKit.truthy(speed <= before, "the floor only takes speed at " .. t)
		end
		before = speed
		covered += speed * step
	end
	TestKit.truthy(math.abs(covered - SlideRules.distance(SlideConfig)) < 0.2, "as far as it says")
	local half = SlideRules.speed(SlideConfig, LONG / 2)
	TestKit.truthy(
		half < (SlideConfig.peakSpeed + SlideConfig.endSpeed) / 2,
		"the most is lost at first"
	)
	TestKit.equal(SlideRules.speed(SlideConfig, LONG), 0, "over is over")
	TestKit.equal(SlideRules.speed(SlideConfig, -1), 0)
	TestKit.equal(SlideRules.speed(SlideConfig, 0 / 0), 0)
end

suite["it is no way to travel: slide after slide is no faster than running"] = function()
	local round = SlideConfig.cooldownSeconds
	local gone = SlideRules.distance(SlideConfig) + (round - LONG) * MovementConfig.sprint
	TestKit.truthy(gone / round <= MovementConfig.sprint * 1.06, "studs a second: " .. gone / round)
end

suite["it bends toward the direction held, only so sharply, and not at all with nothing held"] = function()
	local x, z = SlideRules.turn(SlideConfig, 1, 0, 0, 1, 0.1)
	local angle = math.deg(math.atan2(z, x))
	TestKit.truthy(math.abs(angle - SlideConfig.turnDegreesPerSecond * 0.1) < 1e-6, "" .. angle)
	TestKit.truthy(math.abs(x * x + z * z - 1) < 1e-9, "still a direction")
	x, z = SlideRules.turn(SlideConfig, 1, 0, 0, -1, 0.1)
	TestKit.truthy(z < 0, "either way")
	x, z = SlideRules.turn(SlideConfig, 1, 0, 1, 0.01, 1)
	TestKit.truthy(math.abs(z - 0.01) < 1e-3, "and no farther than asked")
	for _, held in { { 0, 0 }, { 0 / 0, 1 }, { math.huge, 0 } } do
		x, z = SlideRules.turn(SlideConfig, 1, 0, held[1], held[2], 0.1)
		TestKit.truthy(x == 1 and z == 0, "nothing to turn to")
	end
end

suite["numbers that would make it another dash, or no slide at all, are refused"] = function()
	local bad: { [string]: any } = {
		peakSpeed = 90,
		endSpeed = 40,
		durationSeconds = 0.01,
		cooldownSeconds = 0.5,
		friction = 0.5,
		hopSpeedMost = 80,
		turnDegreesPerSecond = 0 / 0,
	}
	for name, value in bad do
		local config: any = table.clone(SlideConfig)
		config[name] = value
		TestKit.falsy(
			pcall(SlideRules.check, config, MovementConfig.walk, MovementConfig.sprint, 77),
			name
		)
	end
end

suite["the states: from Idle only, and out of it into anything that is not held on the spot"] = function()
	local leads = {
		Idle = true,
		Attacking = true,
		Blocking = true,
		Dashing = true,
		Casting = true,
		Stunned = true,
		Dead = true,
	}
	for to in CombatState.TRANSITIONS :: any do
		TestKit.equal(CombatState.canTransition("Sliding", to), leads[to] == true, "to " .. to)
		TestKit.equal(CombatState.canTransition(to, "Sliding"), to == "Idle", "from " .. to)
	end
	local fighter = Fighter.new(100)
	local spec = SlideRules.spec(SlideConfig)
	TestKit.truthy(Fighter.start(fighter, spec, 10))
	Fighter.update(fighter, 10 + LONG - 0.01)
	TestKit.equal(fighter.state, "Sliding")
	Fighter.update(fighter, 10 + LONG)
	TestKit.equal(fighter.state, "Idle", "no recovery after it")
	local _, why = Fighter.canStart(fighter, spec, 10 + SlideConfig.cooldownSeconds - 0.01)
	TestKit.equal(why, "cooldown")
	TestKit.truthy(Fighter.canStart(fighter, spec, 10 + SlideConfig.cooldownSeconds))
end

--------------------------------------------------------------------------------
-- In the running game
--------------------------------------------------------------------------------

type Scene = {
	engine: any,
	me: any,
	root: any,
	combat: any,
	animator: any,
	fx: any,
}

local function scene(class: string?): Scene
	local g = Play.boot()
	Play.start(g)
	g.engine.advance(2)
	if class then
		g.player:SetAttribute("ClassId", class)
		g.engine.advance(0.1)
	end
	return {
		engine = g.engine,
		me = g.player,
		root = g.player.root,
		combat = g.engine.server("Combat"),
		animator = g.engine.client("Animation/ProceduralAnimator"),
		fx = g.engine.client("Vfx/SlideFx"),
	}
end

local function state(s: Scene): string
	return s.me.Character:GetAttribute("CombatState")
end

local function asked(s: Scene, action: string): number
	local n = 0
	for _, request in s.engine.requests do
		if request.payload and request.payload.action == action then
			n += 1
		end
	end
	return n
end

local function speedOf(s: Scene): number?
	local push = s.root:FindFirstChild("SlideVelocity")
	return if push then (push.VectorVelocity * Vector3.new(1, 0, 1)).Magnitude else nil
end

local function nothingLeft(s: Scene, why: string)
	TestKit.falsy(s.animator.isPlaying("Slide"), why .. ": its pose")
	TestKit.falsy(s.animator.isPlaying("VoltHerald.Slide"), why .. ": its pose")
	TestKit.falsy(s.fx.isOn(s.me.Character), why .. ": its trail")
	TestKit.equal(speedOf(s), nil, why .. ": its push")
	TestKit.equal(s.root:FindFirstChild("SlideAttachment"), nil, why)
end

suite["a press slides, as fast as the server says and no faster, and it runs out by itself with nothing left over"] = function()
	local s = scene()
	local before = s.me.Character:GetAttribute("CombatStamina")
	Play.tap(s.engine, "C")
	TestKit.equal(state(s), "Sliding")
	TestKit.truthy(s.animator.isPlaying("Slide") and s.fx.isOn(s.me.Character))
	TestKit.truthy(
		s.me.Character:GetAttribute("CombatStamina") <= before - StaminaConfig.slideCost + 1
	)
	local first, most = s.engine.now(), 0
	while state(s) == "Sliding" do
		s.engine.advance(1 / 60)
		most = math.max(most, speedOf(s) or 0)
		TestKit.truthy(s.engine.now() - first < 1, "it has to end")
	end
	TestKit.truthy(most > 35 and most <= SlideConfig.peakSpeed, "at its fastest: " .. most)
	s.engine.advance(0.1)
	nothingLeft(s, "run out")
end

suite["the server decides: one at a time, on its cooldown, from the ground, for stamina, on two free feet"] = function()
	local s = scene()
	local function slide(): boolean
		return s.combat.slide(s.me, { action = "Slide", seq = 0, dx = 1, dz = 0 })
	end
	TestKit.truthy(slide())
	TestKit.falsy(slide(), "in the middle of one")
	s.engine.advance(LONG + 0.05)
	TestKit.equal(state(s), "Idle")
	TestKit.falsy(slide(), "still cooling down")
	s.engine.advance(0.6)
	TestKit.truthy(slide())
	s.engine.advance(4)
	-- in the air
	s.me.place(s.root.Position + Vector3.new(0, 30, 0))
	TestKit.falsy(slide(), "there is no floor up there")
	s.me.place(Play.FAR)
	s.engine.advance(0.5)
	-- sheltered
	s.me.Character:SetAttribute("Invulnerable", true)
	TestKit.falsy(slide(), "who cannot be hurt does not act")
	s.me.Character:SetAttribute("Invulnerable", nil)
	s.combat.setPace(s.me, 40)
	TestKit.falsy(slide(), "riding an Awakening")
	s.combat.setPace(s.me, nil)
	-- worn out: four dashes in a row leave next to nothing
	s.engine.advance(4)
	while s.combat.dash(s.me, { action = "Dash", seq = 0, dx = 1, dz = 0 }) do
		s.engine.advance(0.57)
	end
	TestKit.equal(state(s), "Idle")
	TestKit.truthy(s.me.Character:GetAttribute("CombatStamina") < StaminaConfig.slideCost, "tired")
	TestKit.falsy(slide(), "nothing left to pay with")
	s.engine.advance(2)
	TestKit.truthy(slide(), "rested")
end

suite["a body that went farther than it was sent is put back; one the server moved itself is not"] = function()
	local s = scene()
	local from = s.root.Position
	TestKit.truthy(s.combat.slide(s.me, { action = "Slide", seq = 0, dx = 1, dz = 0 }))
	s.engine.advance(0.2)
	s.me.place(from + Vector3.new(90, 0, 0))
	s.engine.advance(LONG)
	TestKit.truthy((s.root.Position - from).Magnitude < 1, "back where it began")
	s.engine.advance(2)
	TestKit.truthy(s.combat.slide(s.me, { action = "Slide", seq = 0, dx = 1, dz = 0 }))
	s.engine.advance(0.1)
	s.me.Character:SetAttribute("TeleportedAt", s.engine.now())
	s.me.place(from + Vector3.new(0, 0, 60))
	s.engine.advance(LONG)
	TestKit.truthy((s.root.Position - from).Magnitude > 50, "a shrine took it there")
end

suite["out of a slide: a strike, a guard, a jump and a dash each start at once, and none leaves the slide behind"] = function()
	for _, class in { "InfernoBrawler", "VoltHerald" } do
		local s = scene(class)
		local function go()
			s.engine.advance(3)
			Play.tap(s.engine, "C")
			TestKit.equal(state(s), "Sliding", class)
			s.engine.advance(0.1)
		end
		go()
		Play.tap(s.engine, "MouseButton1", "MouseButton1")
		TestKit.equal(state(s), "Attacking", "a strike")
		TestKit.truthy((speedOf(s) or 0) > 0, "carried forward")
		s.engine.advance(SlideConfig.strikeCarrySeconds + 0.1)
		nothingLeft(s, "after a strike")

		go()
		local guard = Play.press(s.engine, "F")
		s.engine.advance(0.05)
		TestKit.equal(state(s), "Blocking", "a guard")
		s.engine.advance(SlideConfig.guardCarrySeconds + 0.3)
		nothingLeft(s, "behind a guard")
		TestKit.truthy(s.animator.isPlaying("Block") or s.animator.isPlaying(class .. ".Block"))
		Play.release(s.engine, guard)

		go()
		s.root.AssemblyLinearVelocity = Vector3.new(30, 50, 0)
		s.engine.advance(0.05)
		TestKit.equal(state(s), "Idle", "a jump")
		local carried = speedOf(s) or 0
		TestKit.truthy(carried > 0 and carried <= SlideConfig.hopSpeedMost, "a hop: " .. carried)
		s.root.AssemblyLinearVelocity = Vector3.zero
		s.engine.advance(SlideConfig.hopCarrySeconds + 0.2)
		nothingLeft(s, "after a jump")

		go()
		Play.tap(s.engine, "Q")
		TestKit.equal(state(s), "Dashing", "a dash")
		TestKit.equal(speedOf(s), nil, "one thing at a time drives a body")
		s.engine.advance(0.8)
		nothingLeft(s, "after a dash")
	end
end

suite["stunned, defeated or gone in the middle of one: it stops there, all of it"] = function()
	local s = scene()
	Play.tap(s.engine, "C")
	TestKit.truthy(s.combat.stun(s.me, 0.5))
	s.engine.advance(0.1)
	TestKit.equal(state(s), "Stunned")
	nothingLeft(s, "stunned")
	s.engine.advance(3)
	Play.tap(s.engine, "C")
	TestKit.equal(state(s), "Sliding")
	s.combat.damage(s.me, 1000)
	s.engine.advance(0.1)
	nothingLeft(s, "defeated")
end

suite["pressed in the last moment of a stun it goes out when the stun ends, and later than that it is forgotten"] = function()
	local s = scene()
	s.combat.stun(s.me, 0.3)
	s.engine.advance(0.22)
	Play.tap(s.engine, "C")
	TestKit.equal(asked(s, "Slide"), 0, "not while stunned")
	s.engine.advance(0.08)
	TestKit.equal(asked(s, "Slide"), 1, "the moment it is over")
	TestKit.equal(state(s), "Sliding")
	s.engine.advance(4)
	s.combat.stun(s.me, 0.6)
	s.engine.advance(0.1)
	Play.tap(s.engine, "C")
	s.engine.advance(1)
	TestKit.equal(asked(s, "Slide"), 1, "too early is too early")
	-- and the slide takes nothing from what waits: a strike pressed late in a stun still comes out
	s.combat.stun(s.me, 0.3)
	s.engine.advance(0.22)
	local before = asked(s, "LightAttack")
	Play.tap(s.engine, "MouseButton1", "MouseButton1")
	s.engine.advance(0.1)
	TestKit.equal(asked(s, "LightAttack"), before + 1)
end

suite["refused, or never answered, it lies down for a moment only"] = function()
	local s = scene()
	s.engine.wired = nil
	Play.tap(s.engine, "C")
	TestKit.truthy(s.animator.isPlaying("Slide"), "at once")
	s.engine.advance(0.45)
	nothingLeft(s, "no answer")
end

return suite
