--!strict
-- The slide: its curve and its states on their own, then in the running game: who may, how fast the server drives it, what
-- it may be left for, and that neither its pose nor its trail outlives it.
local CombatState = require("../src/shared/CombatState")
local DashConfig = require("../src/shared/Config/Dash")
local DashRules = require("../src/shared/Dash")
local Engine = require("./support/Engine")
local Fighter = require("../src/shared/Fighter")
local MotionRules = require("../src/shared/MotionRules")
local MovementConfig = require("../src/shared/Config/Movement")
local Play = require("./support/Play")
local SlideConfig = require("../src/shared/Config/Slide")
local SlideRules = require("../src/shared/SlideRules")
local StaminaConfig = require("../src/shared/Config/Stamina")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local LONG = SlideConfig.durationSeconds

type Motion = SlideRules.Motion
-- A whole slide in steps of `dt`: its speeds and how far it went, each speed for as long as it stood.
local function run(motion: Motion, grade: number, dt: number): ({ number }, number)
	local speeds, covered = {}, 0
	local speed = SlideRules.speed(SlideConfig, motion)
	while speed > 0 do
		table.insert(speeds, speed)
		covered += speed * dt
		SlideRules.advance(SlideConfig, motion, grade, dt)
		speed = SlideRules.speed(SlideConfig, motion)
	end
	return speeds, covered
end

local function entered(speed: number, carried: number?): Motion
	return SlideRules.new(SlideConfig, speed, carried or speed)
end

suite["the curve: it goes on at the speed brought in, gathers within the ramp, is worn down ever after, and ends at a walk"] = function()
	SlideRules.check(
		SlideConfig,
		MovementConfig.walk,
		MovementConfig.sprint,
		MovementConfig.flightSpeed,
		DashRules.maxSpeed(DashConfig)
	)
	local dt = 0.001
	local farthest = 0
	for _, brought in { 0, 20, 29, 50, 76 } do
		local motion = entered(brought)
		local level = SlideRules.distance(SlideConfig, motion)
		local speeds, covered = run(motion, 0, dt)
		TestKit.equal(speeds[1], math.max(brought, SlideConfig.startSpeed), "no snap at the start")
		TestKit.truthy(math.abs(#speeds * dt - LONG) < 0.003, "as long as ever")
		for i = 2, #speeds do
			local gained = speeds[i] - speeds[i - 1]
			TestKit.truthy(speeds[i] <= SlideConfig.mostSpeed, "never past the most")
			TestKit.truthy(math.abs(gained) < 0.4, "smooth at " .. i)
			if i * dt < SlideConfig.rampSeconds then
				TestKit.truthy(gained >= 0, "it gathers speed at " .. i)
			elseif i * dt > SlideConfig.rampSeconds + 2 * dt then
				TestKit.truthy(gained <= 0, "the floor only takes speed at " .. i)
			end
		end
		TestKit.truthy(math.abs(speeds[#speeds] - SlideConfig.endSpeed) < 0.2, "out at a walk")
		TestKit.truthy(math.abs(covered - level) < 0.2, "as far as it says")
		TestKit.truthy(level > farthest + 0.5, "the more one brings, the farther one goes")
		farthest = level
		local half = speeds[#speeds // 2]
		TestKit.truthy(half < (motion.peak + SlideConfig.endSpeed) / 2, "most is lost at first")
	end
	local over = entered(29)
	for _, at in { LONG, -1, 0 / 0 } do
		over.at = at
		TestKit.equal(SlideRules.speed(SlideConfig, over), 0, "over is over")
	end
end

suite["what counts as brought in: the part that goes along the slide, and no more of it than the server knows of"] = function()
	local function brought(vx: number, vz: number, trusted: number): number
		return SlideRules.incoming(SlideConfig, 1, 0, vx, vz, trusted)
	end
	TestKit.equal(brought(29, 0, 40), 29)
	TestKit.equal(brought(29, 0, 20), 20, "no faster than it may go")
	TestKit.equal(brought(500, 0, 95), SlideConfig.mostSpeed, "nor than a slide may")
	TestKit.equal(brought(0, 29, 40), 0, "nothing of what goes across")
	TestKit.equal(brought(-29, 0, 40), 0, "nor of what goes the other way")
	TestKit.truthy(math.abs(brought(20, 20, 40) - 20) < 1e-9, "half of a corner")
	for _, bad in { 0 / 0, math.huge, -math.huge } do
		TestKit.equal(brought(bad, 0, 40), 0)
		TestKit.equal(brought(20, 0, 0 / 0), 0)
	end
	-- a dash that is already braking is entered at what it has left, and lives on what it had
	local braked = entered(30, 76)
	TestKit.equal(SlideRules.speed(SlideConfig, braked), 30)
	SlideRules.advance(SlideConfig, braked, 0, SlideConfig.rampSeconds)
	TestKit.equal(SlideRules.speed(SlideConfig, braked), SlideConfig.mostSpeed)
end

suite["downhill it runs on, uphill it dies, within bounds, and the same at any frame rate"] = function()
	local _, level = run(entered(29), 0, 1 / 60)
	local down, farDown = run(entered(29), -0.36, 1 / 60)
	local up, farUp = run(entered(29), 0.36, 1 / 60)
	TestKit.truthy(
		farDown > level + 3 and farUp < level - 3,
		farUp .. " " .. level .. " " .. farDown
	)
	TestKit.truthy(down[#down] > SlideConfig.endSpeed + 8, "still fast at the foot of it")
	TestKit.truthy(up[#up] < SlideConfig.endSpeed - 5)
	for i = 2, #down do
		TestKit.truthy(math.abs(down[i] - down[i - 1]) < 6, "no jerk")
	end
	for _, grade in { -50, 50, 0 / 0, math.huge } do
		for _, speed in run(entered(76), grade, 1 / 60) do
			TestKit.truthy(speed >= SlideConfig.leastSpeed and speed <= SlideConfig.mostSpeed)
		end
	end
	-- a dip and level ground again, in steps of any length
	local function after(dt: number): number
		local motion = entered(29)
		for i = 1, math.round(0.6 / dt) do
			SlideRules.advance(SlideConfig, motion, if i * dt <= 0.3 + 1e-9 then -0.5 else 0, dt)
		end
		return SlideRules.speed(SlideConfig, motion)
	end
	local fine = after(1 / 240)
	TestKit.truthy(math.abs(after(0.1) - fine) < 1e-6 and math.abs(after(1 / 30) - fine) < 1e-6)
	-- a step of no time changes nothing
	local still = entered(29)
	for _, seconds in { 0, -1, 0 / 0 } do
		SlideRules.advance(SlideConfig, still, 0, seconds)
	end
	TestKit.equal(still.at, 0)
end

suite["a jump is told from a slope: by how much faster one rises than the ground does"] = function()
	local jumped = SlideRules.hasJumped
	TestKit.truthy(jumped(SlideConfig, 50, 0), "from level ground")
	TestKit.falsy(jumped(SlideConfig, 10, 0), "a bump")
	TestKit.falsy(jumped(SlideConfig, 18, 18), "50 studs a second up a hill")
	TestKit.truthy(jumped(SlideConfig, 50, 18), "a jump on that hill")
	TestKit.truthy(jumped(SlideConfig, 50, 80), "and on any other")
	TestKit.truthy(jumped(SlideConfig, 16, -40), "downhill a rise is a rise")
end

suite["it is no way to travel: slide after slide is no faster than running"] = function()
	local round = SlideConfig.cooldownSeconds
	local gone = SlideRules.distance(SlideConfig, entered(MovementConfig.sprint))
		+ (round - LONG) * MovementConfig.sprint
	TestKit.truthy(gone / round <= MovementConfig.sprint * 1.06, "studs a second: " .. gone / round)
end

suite["the watch on moving bodies passes every slide, however fast it was entered and whatever the ground does"] = function()
	for _, brought in { 0, 29, 76 } do
		for _, grade in { 0, -1.2, 1.2 } do
			-- a running fighter who has nothing saved up, looked at every quarter of a second, late by up to 90 ms
			local watch = MotionRules.new(MovementConfig, 0, 0, 0, 0)
			watch.budget = 0
			MotionRules.grant(watch, LONG + SlideConfig.hopCarrySeconds + 0.5, 0)
			local motion, x, seen = entered(brought), 0, { 0 }
			for frame = 1, 150 do
				local speed = SlideRules.speed(SlideConfig, motion)
				x += (if speed > 0 then speed else MovementConfig.sprint) / 60
				SlideRules.advance(SlideConfig, motion, grade, 1 / 60)
				table.insert(seen, x)
				if frame % 15 == 0 then
					local late = seen[math.max(1, #seen - frame % 6)]
					TestKit.equal(
						MotionRules.check(
							watch,
							MovementConfig,
							late,
							0,
							0,
							MovementConfig.sprint,
							frame / 60
						),
						"ok",
						string.format("in at %d, grade %.1f, frame %d", brought, grade, frame)
					)
				end
			end
		end
	end
	TestKit.truthy(
		SlideRules.isOver(SlideConfig, 30 + SlideConfig.overshootToleranceStuds + 0.1, 30)
	)
	TestKit.falsy(SlideRules.isOver(SlideConfig, 30 + SlideConfig.overshootToleranceStuds, 30))
	TestKit.truthy(SlideRules.isOver(SlideConfig, 0 / 0, 30))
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
		pushSpeed = 90,
		mostSpeed = 90,
		carryShare = 1.5,
		leastSpeed = 20,
		hopRiseMost = 5,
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
			pcall(SlideRules.check, config, MovementConfig.walk, MovementConfig.sprint, 95, 77),
			name
		)
	end
	TestKit.truthy(
		pcall(SlideRules.check, SlideConfig, MovementConfig.walk, MovementConfig.sprint, 95, 77)
	)
	TestKit.falsy(
		pcall(SlideRules.check, SlideConfig, MovementConfig.walk, MovementConfig.sprint, 60, 77),
		"a watch that would stop it"
	)
end

suite["the states: from Idle or out of a dash, and out of it into anything that is not held on the spot"] = function()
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
		TestKit.equal(
			CombatState.canTransition(to, "Sliding"),
			to == "Idle" or to == "Dashing",
			"from " .. to
		)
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
	hill: { grade: number, from: number, to: number },
	me: any,
	root: any,
	combat: any,
	animator: any,
	fx: any,
}

local function scene(class: string?): Scene
	-- level ground, until a test says how steeply it rises along x and between where and where
	local hill = { grade = 0, from = -1e4, to = 1e4 }
	local g = Play.boot({
		raw = true,
		studio = false,
		ground = function(x: number, _: number): number
			return hill.grade
				* (math.clamp(x, hill.from, hill.to) - math.clamp(0, hill.from, hill.to))
		end,
	})
	Play.start(g)
	g.engine.advance(2)
	if class then
		g.player:SetAttribute("ClassId", class)
		g.engine.advance(0.1)
	end
	return {
		engine = g.engine,
		hill = hill,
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
	TestKit.truthy(most > 35 and most <= SlideConfig.pushSpeed, "at its fastest: " .. most)
	s.engine.advance(0.1)
	nothingLeft(s, "run out")
end

-- Lets `seconds` pass for a body that does what drives it says, `eager` times over, and else stands or runs on at `pace`
-- along x. Returns every speed it was driven at.
local function live(s: Scene, seconds: number, pace: number?, eager: number?): { number }
	local speeds = {}
	local first = s.root.Position.X
	local base = s.root.Position.Y - s.hill.grade * (math.clamp(first, s.hill.from, s.hill.to))
	s.engine.advance(seconds, function(dt)
		local push = s.root:FindFirstChild("SlideVelocity") or s.root:FindFirstChild("DashVelocity")
		local v = if push then push.VectorVelocity else Vector3.new(pace or 0, 0, 0)
		if push then
			table.insert(speeds, (v * Vector3.new(1, 0, 1)).Magnitude)
		end
		local at = s.root.Position + v * Vector3.new(1, 0, 1) * dt * (eager or 1)
		local on = at.X > s.hill.from and at.X < s.hill.to
		s.me.place(
			Vector3.new(at.X, base + s.hill.grade * math.clamp(at.X, s.hill.from, s.hill.to), at.Z),
			Vector3.new(
				v.X,
				if on then s.hill.grade * v.X else s.root.AssemblyLinearVelocity.Y,
				v.Z
			)
		)
		if not on then
			-- off the slope a body goes on rising as gravity lets it
			local left = math.max(0, s.root.AssemblyLinearVelocity.Y - 196.2 * dt)
			s.root.AssemblyLinearVelocity = Vector3.new(v.X, left, v.Z)
		end
	end)
	return speeds
end

local function slideAlongX(s: Scene): boolean
	return s.combat.slide(s.me, { action = "Slide", seq = 0, dx = 1, dz = 0 })
end

suite["out of a run, and landing at a run, it goes on at that speed; what a client only claims is not believed"] = function()
	local s = scene()
	local function slideAt(claimed: any): number
		s.engine.advance(3)
		s.me.humanoid.WalkSpeed = MovementConfig.sprint
		s.root.AssemblyLinearVelocity = claimed
		TestKit.truthy(slideAlongX(s))
		local first = speedOf(s) :: number
		live(s, LONG + 0.1)
		s.root.AssemblyLinearVelocity = Vector3.zero
		return first
	end
	TestKit.equal(slideAt(Vector3.zero), SlideConfig.startSpeed, "from a stand")
	TestKit.equal(slideAt(Vector3.new(29, 0, 0)), 29, "a sprint")
	TestKit.equal(slideAt(Vector3.new(29, -40, 0)), 29, "a landing: the fall counts for nothing")
	TestKit.equal(slideAt(Vector3.new(0, 0, 29)), SlideConfig.startSpeed, "a sprint to the side")
	local most = MovementConfig.sprint * (1 + MovementConfig.toleranceShare)
	TestKit.truthy(slideAt(Vector3.new(900, 0, 0)) <= most + 1e-3, "no faster than it may run")
	TestKit.equal(slideAt(Vector3.new(0 / 0, 0, 0)), SlideConfig.startSpeed)
end

suite["out of a dash, with its speed and at once, by the key as by the server, and the dash is over with it"] = function()
	local whole = DashRules.maxSpeed(DashConfig)
	for _, after in { 0.1, 0.26 } do
		local s = scene()
		s.me.humanoid.MoveDirection = Vector3.new(1, 0, 0)
		Play.tap(s.engine, "Q")
		TestKit.equal(state(s), "Dashing")
		live(s, after)
		TestKit.equal(state(s), "Dashing", "still")
		Play.tap(s.engine, "C")
		TestKit.equal(state(s), "Sliding", "after " .. after)
		TestKit.equal(asked(s, "Slide"), 1)
		TestKit.equal(s.root:FindFirstChild("DashVelocity"), nil, "one push at a time")
		TestKit.truthy(s.animator.isPlaying("Slide") and s.fx.isOn(s.me.Character))
		local first = speedOf(s) :: number
		if after < 0.2 then
			TestKit.truthy(first > SlideConfig.mostSpeed - 6, "it goes on: " .. first)
		else
			-- three frames into the ramp already: that is how long the press takes
			TestKit.truthy(first < whole * 0.8, "out of the brake, without a snap: " .. first)
		end
		local speeds = live(s, LONG - 0.05)
		TestKit.truthy(math.max(table.unpack(speeds)) > 60, "and lives on the dash")
		TestKit.truthy(speeds[#speeds] < 24, "and is worn down like any other")
		s.engine.advance(0.2)
		TestKit.equal(state(s), "Idle")
		nothingLeft(s, "run out")
	end
	-- a dash the other way brings nothing
	local s = scene()
	TestKit.truthy(s.combat.dash(s.me, { action = "Dash", seq = 0, dx = -1, dz = 0 }))
	s.engine.advance(0.1)
	TestKit.truthy(slideAlongX(s))
	TestKit.equal(speedOf(s), SlideConfig.startSpeed)
end

suite["the ground counts: faster down a hill than on the level, slower up it, and neither the climb nor its top is a jump"] = function()
	local gone = {}
	for name, hill in
		{
			level = { 0, -1e4, 1e4 },
			down = { -0.4, -1e4, 1e4 },
			up = { 0.4, -1e4, 1e4 },
			top = { 0.6, -1e4, 4 },
		}
	do
		local s = scene()
		s.hill.grade, s.hill.from, s.hill.to = hill[1], hill[2], hill[3]
		s.me.humanoid.WalkSpeed = MovementConfig.sprint
		s.root.AssemblyLinearVelocity = Vector3.new(29, 0, 0)
		local from = s.root.Position
		TestKit.truthy(slideAlongX(s))
		local speeds = live(s, LONG - 0.05)
		TestKit.equal(state(s), "Sliding", name .. ": it is no jump")
		TestKit.truthy(#speeds > 38, name)
		gone[name] = s.root.Position.X - from.X
		s.engine.advance(0.3)
		TestKit.truthy(s.root.Position.X - from.X > gone[name] - 0.1, name .. ": and not put back")
		nothingLeft(s, name)
	end
	TestKit.truthy(gone.down > gone.level + 3 and gone.up < gone.level - 3)
	TestKit.truthy(gone.top > gone.up, "the hill ends")
	-- and a jump on the way up is one
	local s = scene()
	s.hill.grade = 0.4
	TestKit.truthy(slideAlongX(s))
	live(s, 0.2)
	s.root.AssemblyLinearVelocity = Vector3.new(40, 53, 0)
	s.engine.advance(1 / 60)
	TestKit.equal(state(s), "Idle", "a jump")
end

suite["driver and judge agree: whoever goes where they are sent is never put back, whoever goes farther is"] = function()
	local guard: any
	for _, case in { { 1, false }, { 1.6, true } } do
		local s = scene()
		guard = s.engine.server("MotionGuard")
		local before = guard.corrections()
		s.me.humanoid.MoveDirection = Vector3.new(1, 0, 0)
		s.hill.grade = -0.3
		TestKit.truthy(s.combat.dash(s.me, { action = "Dash", seq = 0, dx = 1, dz = 0 }))
		live(s, 0.2)
		local from = s.root.Position.X
		TestKit.truthy(slideAlongX(s))
		live(s, LONG - 0.03, 0, case[1])
		local far = s.root.Position.X - from
		TestKit.truthy(far > 25, "it went " .. far)
		live(s, 0.1)
		TestKit.equal(s.root.Position.X < from + 5, case[2], "put back after " .. far)
		live(s, 1.5)
		TestKit.equal(guard.corrections(), before, "and the other watch has nothing to say")
	end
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
