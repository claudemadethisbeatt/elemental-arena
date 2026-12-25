--!strict
--[[
	The four Awakened ways of moving, from the key to the ground: each begins when the cutscene lets go, does what
	Config/UltModes says, reaches others only through the server's own hits, and gives everything back when it ends.
]]
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local Presentation = require("../src/shared/Presentation")
local TestKit = require("./TestKit")
local UltModeRules = require("../src/shared/UltModeRules")
local UltModes = require("../src/shared/Config/UltModes")
local UltRules = require("../src/shared/UltRules")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FIELD = Vector3.new(200, 3, 100)

-- A game with the local player Awakened in `class`, the cutscene over, and a second fighter `gap` away along -z.
local function awake(class: string, gap: number?): (any, any, any)
	local g = Play.watched({ raw = true, studio = true })
	Play.start(g)
	local engine, a = g.engine, g.player
	local b = if gap then Play.join(engine, "B", FIELD + Vector3.new(0, 0, -gap)) else nil
	Play.go(engine, a, FIELD)
	a:SetAttribute("ClassId", class)
	engine
		.server("Combat")
		.useStyle(require("../src/shared/Config/Classes")[class].style or "InfernoBrawler", a)
	engine.advance(1)
	engine.server("Combat").debugRefill(a)
	engine.advance(0.1)
	Play.tap(engine, "G")
	engine.advance(1)
	TestKit.truthy(a.Character:GetAttribute("CombatAwakeningUntil"), class .. " is Awakened")
	TestKit.equal(a.Character:GetAttribute("UltMode"), nil, "but not before the cutscene is over")
	engine.advance(UltRules.CUTSCENE_SECONDS)
	TestKit.equal(
		a.Character:GetAttribute("UltMode"),
		UltModes.modes[class].id,
		class .. " moves his own way"
	)
	engine.advance(0.4)
	TestKit.equal(engine.client("Vfx/UltModeFx").count(), 1, "and it shows")
	local plate = Play.find(a.screen, "AwakenName")
	TestKit.equal(
		plate and plate.Text,
		UltModes.modes[class].special,
		"on the Awakening's own plate"
	)
	return engine, a, b
end

local seq = 100
local function ask(engine: any, player: any, action: string, dx: number?, dz: number?)
	seq += 1
	engine.request(player, "ActionRequest", { action = action, seq = seq, dx = dx, dz = dz })
end

local function moves(engine: any): { [string]: number }
	local seen: { [string]: number } = {}
	for _, item in engine.sent do
		if item.remote == "CombatHappened" and item.payload.kind == "UltMove" then
			TestKit.truthy(Presentation.check(item.payload), "well formed")
			seen[item.payload.move] = (seen[item.payload.move] or 0) + 1
		end
	end
	return seen
end

suite["the rules of flight: eased, never past its speed, held under the ceiling, and it cannot climb from nothing"] = function()
	local C = UltModes.flight
	local controls = { x = 5, z = 0, rise = true, sink = false, boost = false }
	local v = { x = 0, y = 0, z = 0 }
	local first = UltModeRules.fly(v, controls, 10, 1 / 30)
	TestKit.truthy(first.x > 0 and first.x < C.speed / 4, "eased: " .. first.x)
	for _ = 1, 60 do
		v = UltModeRules.fly(v, controls, 10, 1 / 30)
	end
	TestKit.truthy(math.abs(v.x - C.speed) < 1e-6, "at its speed, whatever the stick says")
	TestKit.truthy(math.abs(v.y - C.rise) < 1e-6, "rising")
	-- at the ceiling it holds, above it it comes down
	local height, y = 5, 0
	local at = { x = 0, y = 0, z = 0 }
	for _ = 1, 600 do
		at = UltModeRules.fly(at, controls, height, 1 / 30)
		height += at.y / 30
		y = math.max(y, height)
	end
	TestKit.truthy(y <= C.ceiling + 2, "highest " .. y)
	local over = UltModeRules.fly(
		{ x = 0, y = 0, z = 0 },
		{ x = 0, z = 0, rise = true, sink = false, boost = false },
		nil,
		1
	)
	TestKit.equal(over.y, 0, "over the void")
	for _, bad in { 0 / 0, math.huge } do
		local odd = UltModeRules.fly(
			{ x = 0, y = 0, z = 0 },
			{ x = bad, z = 0, rise = false, sink = false, boost = false },
			10,
			1 / 30
		)
		TestKit.truthy(odd.x == odd.x and math.abs(odd.x) <= C.speed, "a broken stick")
	end
end

suite["a special goes for the nearest in front, never for one behind or out of reach"] = function()
	local from = { x = 0, y = 0, z = 0 }
	local foes = {
		{ id = "behind", x = 0, y = 0, z = 6 },
		{ id = "far", x = 0, y = 0, z = -30 },
		{ id = "near", x = 3, y = 0, z = -14 },
		{ id = "gone", x = 0, y = 0, z = -900 },
	}
	local found = UltModeRules.pick(from, 0, -1, 60, 0.5, foes)
	TestKit.equal(found and found.id, "near")
	TestKit.equal(UltModeRules.pick(from, 1, 0, 60, 0.9, foes), nil, "nobody that way")
	TestKit.equal(UltModeRules.diveShare(0), 1)
	TestKit.equal(UltModeRules.diveShare(UltModes.dive.radius), 0.5)
	TestKit.equal(UltModeRules.diveShare(UltModes.dive.radius + 0.1), 0)
end

suite["Inferno flies, boosts, dives on whoever is in front of him, and lands with the Awakening"] = function()
	local engine, a, b = awake("InfernoBrawler", 20)
	local motor = a.root:FindFirstChild("UltMotor")
	TestKit.truthy(motor, "off the ground by himself")
	TestKit.equal(a.Character:GetAttribute("UltAloft"), true)
	engine.advance(0.2)
	TestKit.truthy(motor.VectorVelocity.Y > 5, "rising: " .. motor.VectorVelocity.Y)
	TestKit.truthy(motor.MaxForce > 0 and motor.MaxForce < math.huge, "bounded")
	a.place(FIELD + Vector3.new(0, 20, 0))
	a.humanoid.MoveDirection = Vector3.new(1, 0, 0)
	engine.advance(0.5)
	local cruising = motor.VectorVelocity.X
	TestKit.truthy(cruising > 30, "goes where he is steered: " .. cruising)
	Play.tap(engine, "Q")
	engine.advance(0.3)
	TestKit.truthy(motor.VectorVelocity.X > cruising + 20, "boosted: " .. motor.VectorVelocity.X)
	a.humanoid.MoveDirection = Vector3.new(0, 0, 0)
	engine.advance(1)
	-- the jump key is the way up, and lets go again
	local key = Play.press(engine, "Space")
	engine.advance(0.4)
	TestKit.truthy(motor.VectorVelocity.Y > 20, "held up: " .. motor.VectorVelocity.Y)
	Play.release(engine, key)
	engine.advance(0.6)
	TestKit.truthy(math.abs(motor.VectorVelocity.Y) < 1, "and hangs: " .. motor.VectorVelocity.Y)
	-- down onto the other one
	local before = b.Character:GetAttribute("CombatHealth")
	a.place(FIELD + Vector3.new(0, 20, 0))
	engine.sent = {}
	ask(engine, a, "Special", 0, -1)
	engine.advance(0.2)
	TestKit.equal(moves(engine).Mark, 1, "marked first")
	TestKit.equal(b.Character:GetAttribute("CombatHealth"), before, "a warning, not yet a blow")
	engine.advance(0.4)
	a.place(b.root.Position + Vector3.new(0, 3, 0))
	engine.advance(0.3)
	TestKit.equal(moves(engine).Slam, 1, "and then the slam")
	local taken = before - b.Character:GetAttribute("CombatHealth")
	TestKit.truthy(taken > 10 and taken < 30, "it hurts, once: " .. taken)
	ask(engine, a, "Special", 0, -1)
	engine.advance(0.7)
	TestKit.equal(moves(engine).Mark, 1, "not again before its time")
	engine.advance(12)
	TestKit.equal(a.Character:GetAttribute("UltMode"), nil, "over with the Awakening")
	TestKit.falsy(a.root:FindFirstChild("UltMotor"), "nothing holds him up")
	TestKit.equal(a.humanoid.WalkSpeed, 20, "and he walks as before")
end

suite["Volt zips to a fighter in front of him, and the arcs jump from there"] = function()
	local engine, a, b = awake("VoltHerald", 30)
	TestKit.truthy(a.humanoid.WalkSpeed > 30, "quick on his feet")
	local before = b.Character:GetAttribute("CombatHealth")
	engine.sent = {}
	ask(engine, a, "Special", 0, -1)
	engine.advance(0.04)
	local motor = a.root:FindFirstChild("UltMotor")
	TestKit.truthy(motor and motor.VectorVelocity.Z < -200, "straight at him")
	a.place(b.root.Position + Vector3.new(0, 0, 4))
	engine.advance(0.3)
	TestKit.falsy(a.root:FindFirstChild("UltMotor"), "and let go there")
	local seen = moves(engine)
	TestKit.equal(seen.Zip, 1)
	TestKit.equal(seen.Arc, 1)
	TestKit.truthy(b.Character:GetAttribute("CombatHealth") < before, "the arc bites")
end

suite["Rime leaves a trail that slows whoever crosses it, and breaks it open"] = function()
	local engine, a, b = awake("RimeWarden", 60)
	for i = 0, 8 do
		a.place(FIELD + Vector3.new(i * 5, 0, 0))
		engine.advance(0.1)
	end
	local walk = b.humanoid.WalkSpeed
	b.place(FIELD + Vector3.new(20, 0, 1))
	engine.advance(0.2)
	TestKit.truthy(b.humanoid.WalkSpeed < walk * 0.7, "slowed: " .. b.humanoid.WalkSpeed)
	TestKit.truthy(b.Character:GetAttribute("ChilledUntil"), "and it can be seen")
	local before = b.Character:GetAttribute("CombatHealth")
	engine.sent = {}
	ask(engine, a, "Special", 0, -1)
	engine.advance(0.1)
	TestKit.truthy((moves(engine).Shatter or 0) >= 2, "it breaks along its length")
	TestKit.truthy(b.Character:GetAttribute("CombatHealth") < before, "under his feet too")
	engine.advance(2)
	TestKit.truthy(math.abs(b.humanoid.WalkSpeed - walk) < 0.01, "and he thaws")
end

suite["Dawn rides off the ground, pushes back at every chime, and turns a shot round"] = function()
	local engine, a, b = awake("DawnTemplar", 40)
	local lifted = a.humanoid.HipHeight
	b.place(FIELD + Vector3.new(0, 0, -7))
	local pushes, was = 0, false
	for _ = 1, 100 do
		engine.advance(0.05)
		local now = b.root:FindFirstChild("DashVelocity") ~= nil
		pushes += if now and not was then 1 else 0
		was = now
	end
	TestKit.truthy(pushes == 2 or pushes == 3, "pushed at each chime: " .. pushes)
	TestKit.equal(b.Character:GetAttribute("CombatHealth"), 100, "but not hurt")
	local combat = engine.server("Combat")
	-- something in the air
	engine.advance(1)
	b.place(FIELD + Vector3.new(0, 0, -30), nil, Vector3.new(0, 0, 1))
	combat.useStyle("rime_warden", b)
	engine.advance(0.5)
	engine.sent = {}
	engine.request(b, "ActionRequest", { action = "Ability", seq = 900, slot = 2, dx = 0, dz = 1 })
	engine.advance(0.35)
	local turned = 0
	for _ = 1, 30 do
		engine.advance(0.02)
		turned += combat.deflect(a.UserId, a.root.Position, 25)
	end
	TestKit.equal(turned, 1, "turned once, and then it is his")
	local owner = 0
	for _, item in engine.sent do
		if item.remote == "CombatHappened" and item.payload.kind == "Launch" then
			owner = item.payload.who
		end
	end
	TestKit.equal(owner, a.UserId)
	-- the key that lit it is the special now
	engine.sent = {}
	Play.tap(engine, "G")
	engine.advance(0.2)
	TestKit.equal(moves(engine).Vesper, 1, "on the same key")
	engine.advance(12)
	TestKit.truthy(a.humanoid.HipHeight < lifted, "back on his feet")
end

suite["nobody has a special without an Awakening, and a defeat ends one at once"] = function()
	local engine, a = awake("DawnTemplar")
	local b = Play.join(engine, "B", FIELD + Vector3.new(0, 0, -30))
	engine.sent = {}
	ask(engine, b, "Special", 0, -1)
	ask(engine, b, "RiseStart")
	engine.advance(0.2)
	TestKit.equal(next(moves(engine)), nil, "not for one who is not Awakened")
	engine.server("Combat").areaHit(b, a.UserId, FIELD, 500, 0)
	engine.advance(0.2)
	TestKit.equal(engine.server("UltModes").of(a), nil, "down is down")
end

return suite
