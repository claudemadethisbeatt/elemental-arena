--!strict
-- The landing strike: which falls count, when a press is the landing's, whom it reaches, and that a fighter who goes over
-- the edge of a duel strikes nothing on the way down or at the bottom.
local Engine = require("./support/Engine")
local LandingConfig = require("../src/shared/Config/Landing")
local LandingRules = require("../src/shared/LandingRules")
local Play = require("./support/Play")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local GRAVITY, JUMP = 196.2, 7.2
local STEP = 1 / 60
local WINDOW = LandingConfig.windowMs / 1000

-- A body thrown up at `up` from `from` studs above where it lands, looked at sixty times a second. Returns the watch, and
-- whether it came down hard.
local function flight(
	from: number,
	up: number,
	second: number?,
	barred: ((t: number) -> boolean)?,
	every: number?, -- only each so many looks reach the watch, as over a network
	phase: number?
): (LandingRules.Watch, boolean, number)
	local watch = LandingRules.new(if every then LandingConfig.staleSpeed else nil)
	local y, vy, now = from, up, 0
	local looks = phase or 0
	local function look(grounded: boolean): boolean
		looks += 1
		if every and not grounded and looks % every ~= 0 then
			return false
		end
		return LandingRules.observe(watch, LandingConfig, {
			y = y,
			vy = vy,
			grounded = grounded,
			barred = if barred then barred(now) else false,
		}, now)
	end
	look(true)
	while true do
		now += STEP
		vy -= GRAVITY * STEP
		if second and now >= second then
			vy, second = up * 1.05, nil
		end
		y += vy * STEP
		if y <= 0 and vy < 0 then
			y = 0
			return watch, look(true), now
		end
		look(false)
	end
end

local JUMP_SPEED = math.sqrt(2 * GRAVITY * JUMP)

suite["hops, steps and an ordinary jump never count; two jumps, a ledge and a long drop do"] = function()
	LandingRules.check(LandingConfig, GRAVITY, JUMP)
	for _, case in
		{
			{ 0, JUMP_SPEED, "a jump on the flat" },
			{ 0, JUMP_SPEED * 0.6, "a hop" },
			{ 1.5, 0, "off a step" },
			{ 2.5, JUMP_SPEED, "a jump down a step" },
			{ 8, 0, "off a wall" },
		}
	do
		local watch, hard = flight(case[1] :: number, case[2] :: number)
		TestKit.falsy(hard, case[3] :: string)
		TestKit.falsy(LandingRules.isOpen(watch, LandingConfig, 100), case[3] :: string)
	end
	local _, twice = flight(0, JUMP_SPEED, 0.24)
	TestKit.truthy(twice, "a second jump near the top of the first")
	local _, ledge = flight(14, 0)
	TestKit.truthy(ledge, "off a high ledge")
	local _, high = flight(120, 0)
	TestKit.truthy(high, "out of the sky")
	TestKit.falsy(LandingRules.isHard(LandingConfig, 200, 3), "speed alone, without the height")
	TestKit.falsy(LandingRules.isHard(LandingConfig, 20, 60), "height alone, carried down gently")
end

suite["seen late and seldom, as the server sees it, two jumps still count and one still does not"] = function()
	for phase = 0, 2 do
		local _, twice = flight(0, JUMP_SPEED, 0.2, nil, 3, phase)
		TestKit.truthy(twice, "two jumps, looked at twenty times a second")
		local _, once = flight(1.5, JUMP_SPEED, nil, nil, 3, phase)
		TestKit.falsy(once, "one, down a step")
	end
	-- lateness is allowed for, gentleness is not: let down from high up at a third of the speed
	local watch = LandingRules.new(LandingConfig.staleSpeed)
	for y = 40, 2, -2 do
		LandingRules.observe(
			watch,
			LandingConfig,
			{ y = y, vy = -24, grounded = false, barred = false },
			0
		)
	end
	TestKit.falsy(
		LandingRules.observe(
			watch,
			LandingConfig,
			{ y = 0, vy = -24, grounded = true, barred = false },
			0
		)
	)
end

suite["the window: from touchdown to its end, once, and never before"] = function()
	local watch, _, at = flight(30, 0)
	TestKit.falsy(
		LandingRules.isOpen(watch, LandingConfig, at - 0.01),
		"not before the feet are down"
	)
	TestKit.truthy(LandingRules.isOpen(watch, LandingConfig, at))
	TestKit.truthy(LandingRules.isOpen(watch, LandingConfig, at + WINDOW - 0.001))
	TestKit.falsy(LandingRules.isOpen(watch, LandingConfig, at + WINDOW + 0.001), "too late")
	TestKit.truthy(
		LandingRules.isOpen(watch, LandingConfig, at + WINDOW + 0.1, LandingConfig.latencyMs),
		"the server allows for the way there"
	)
	LandingRules.use(watch)
	TestKit.falsy(LandingRules.isOpen(watch, LandingConfig, at), "one landing, one strike")
end

suite["a barred fall counts for nothing, from whatever moment it was barred, and the next one is free again"] = function()
	local function whole()
		return true
	end
	local function late(t: number)
		return t > 0.2 and t < 0.3
	end
	for name, barred in { whole = whole, late = late } do
		local watch, hard, at = flight(60, 0, nil, barred)
		TestKit.falsy(hard, name)
		TestKit.falsy(LandingRules.isOpen(watch, LandingConfig, at), name)
		-- on the ground and no longer barred: a clean start
		LandingRules.observe(
			watch,
			LandingConfig,
			{ y = 0, vy = 0, grounded = true, barred = false },
			at
		)
		TestKit.falsy(watch.barred, name)
	end
	local watch, _, at = flight(60, 0)
	LandingRules.observe(
		watch,
		LandingConfig,
		{ y = 0, vy = 0, grounded = true, barred = true },
		at
	)
	TestKit.falsy(LandingRules.isOpen(watch, LandingConfig, at), "barred after it landed as well")
end

suite["its reach is a flat disc: out to the radius, not over a jumping head, not for a broken position"] = function()
	local from = { x = 0, y = 3, z = 0 }
	local r = LandingConfig.radius
	TestKit.equal(LandingRules.reach(LandingConfig, from, { x = r, y = 3, z = 0 }), r)
	TestKit.equal(LandingRules.reach(LandingConfig, from, { x = r + 0.1, y = 3, z = 0 }), nil)
	TestKit.equal(LandingRules.reach(LandingConfig, from, { x = 2, y = 9, z = 0 }), nil, "over it")
	TestKit.equal(LandingRules.reach(LandingConfig, from, { x = 0 / 0, y = 3, z = 0 }), nil)
end

suite["numbers that would let an ordinary jump strike, or make the timing no timing, are refused"] = function()
	for name, value in
		{
			minFallSpeed = 54,
			minDropStuds = 7,
			windowMs = 900,
			cooldownMs = 400,
			maxTargets = 1.5,
			damage = 0 / 0,
		} :: { [string]: any }
	do
		local config: any = table.clone(LandingConfig)
		config[name] = value
		TestKit.falsy(pcall(LandingRules.check, config, GRAVITY, JUMP), name)
	end
end

--------------------------------------------------------------------------------
-- In the running game
--------------------------------------------------------------------------------

local function boot(): (any, any)
	local g = Play.watched()
	Play.start(g)
	g.engine.advance(3)
	return g.engine, g.player
end

-- Bring a body down to `floor` from `drop` studs above it, as fast as gravity would.
local function drop(engine: any, player: any, at: any, studs: number)
	local height, speed = studs, 0
	while true do
		speed += GRAVITY * STEP
		height -= speed * STEP
		if height <= 0 then
			break
		end
		player.place(at + Vector3.new(0, height, 0), Vector3.new(0, -speed, 0))
		engine.advance(STEP)
	end
	player.place(at)
	engine.advance(STEP * 1.5)
end

local function count(engine: any, action: string): number
	local n = 0
	for _, request in engine.requests do
		if request.payload and request.payload.action == action then
			n += 1
		end
	end
	return n
end

local function click(engine: any)
	Play.tap(engine, "MouseButton1", "MouseButton1")
end

local function health(player: any): number
	return player.Character:GetAttribute("CombatHealth")
end

suite["down hard and a press: everybody near is struck, the same as by anybody, and who is far, above or guarding is not"] = function()
	local engine, me = boot()
	local home = Play.FAR
	local near = Play.join(engine, "Near", home + Vector3.new(6, 0, 0))
	local far = Play.join(engine, "Far", home + Vector3.new(LandingConfig.radius + 6, 0, 0))
	local above = Play.join(engine, "Above", home + Vector3.new(-5, 0, 0))
	engine.advance(3)
	me:SetAttribute("PlayerLevel", 500)
	drop(engine, me, home, 30)
	above.place(home + Vector3.new(-5, 7, 0))
	click(engine)
	engine.advance(0.1)
	TestKit.equal(count(engine, "LandingStrike"), 1)
	TestKit.equal(count(engine, "LightAttack"), 0, "that press was the landing's")
	TestKit.equal(health(near), 100 - LandingConfig.damage, "whatever the level")
	TestKit.equal(near.Character:GetAttribute("CombatState"), "Stunned")
	TestKit.equal(health(far), 100)
	TestKit.equal(health(above), 100, "jumped over it")
	-- and once more, too soon: only a swing
	above.place(home + Vector3.new(-30, 0, 0))
	engine.advance(1)
	drop(engine, me, home, 30)
	click(engine)
	engine.advance(0.05)
	TestKit.equal(count(engine, "LandingStrike"), 1, "it is on its cooldown")
	TestKit.equal(count(engine, "LightAttack"), 1, "so the press is a swing")
end

suite["a guard stops it like any blow, and nothing else is asked of the one who guards"] = function()
	local engine, me = boot()
	local other = Play.join(engine, "Other", Play.FAR + Vector3.new(6, 0, 0))
	engine.advance(3)
	other.root.CFrame = Engine.roblox.CFrame.lookAt(other.root.Position, Play.FAR)
	TestKit.truthy(engine.server("Combat").blockStart(other))
	engine.advance(1)
	drop(engine, me, Play.FAR, 30)
	click(engine)
	engine.advance(0.1)
	TestKit.truthy(health(other) > 100 - LandingConfig.damage, "most of it stopped")
	TestKit.equal(other.Character:GetAttribute("CombatState"), "Blocking", "still standing there")
end

suite["an ordinary jump and a click, or a hard landing and a late one: a swing, and no shockwave"] = function()
	local engine, me = boot()
	drop(engine, me, Play.FAR, 7)
	click(engine)
	engine.advance(1)
	drop(engine, me, Play.FAR, 30)
	engine.advance(WINDOW + 0.1)
	click(engine)
	engine.advance(0.1)
	TestKit.equal(count(engine, "LandingStrike"), 0)
	TestKit.equal(count(engine, "LightAttack"), 2)
end

suite["the server sees for itself: a lie about a landing is a light attack, a press heard early waits for the ground"] = function()
	local engine, me = boot()
	local victim = Play.join(engine, "Victim", Play.FAR + Vector3.new(0, 0, 9))
	engine.advance(3)
	local service = engine.server("LandingStrikeService")
	TestKit.truthy(service.request(me), "it is a press all the same")
	TestKit.equal(me.Character:GetAttribute("CombatState"), "Attacking")
	engine.advance(0.1)
	TestKit.equal(me.Character:GetAttribute("CombatLandingReadyAt"), nil, "but no landing's")
	TestKit.equal(health(victim), 100)
	engine.advance(2)
	-- heard while still falling
	for i = 1, 22 do
		me.place(Play.FAR + Vector3.new(0, 30 - i * 1.2, 0), Vector3.new(0, -72, 0))
		engine.advance(STEP)
	end
	TestKit.truthy(service.request(me))
	TestKit.equal(health(victim), 100, "not in the air")
	me.place(Play.FAR)
	engine.advance(STEP * 2)
	TestKit.equal(health(victim), 100 - LandingConfig.damage, "at the ground")
	engine.advance(6)
	-- and one that waits for a landing that was not hard after all is a swing
	me.place(Play.FAR + Vector3.new(0, 5, 0), Vector3.new(0, -20, 0))
	engine.advance(STEP * 2)
	TestKit.truthy(service.request(me))
	me.place(Play.FAR)
	engine.advance(STEP * 2)
	TestKit.equal(me.Character:GetAttribute("CombatState"), "Attacking")
	TestKit.equal(health(victim), 100 - LandingConfig.damage)
end

suite["stunned or sheltered, no landing helps; put down by a shrine, no fall has happened"] = function()
	local engine, me = boot()
	local service, combat = engine.server("LandingStrikeService"), engine.server("Combat")
	drop(engine, me, Play.FAR, 30)
	combat.stun(me, 0.4)
	TestKit.falsy(service.request(me), "stunned")
	engine.advance(3)
	me.place(Play.FAR + Vector3.new(0, 40, 0), Vector3.new(0, -70, 0))
	engine.advance(0.1)
	me.Character:SetAttribute("TeleportedAt", engine.now())
	me.place(Play.FAR)
	engine.advance(STEP * 2)
	service.request(me)
	TestKit.equal(me.Character:GetAttribute("CombatLandingReadyAt"), nil, "set down, not fallen")
end

return suite
