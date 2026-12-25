--!strict
--[[
	Holding R and pressing Q, through the real key, request, server and screen: a charge can always be seen to do something,
	gives energy and Awakening meter, and gets out of the way of whatever the player does next; a dash goes where the ground
	lets it.
]]
local Awakening = require("../src/shared/Config/Awakening")
local Dash = require("../src/shared/Dash")
local DashData = require("../src/shared/Config/Dash")
local Energy = require("../src/shared/Energy")
local EnergyData = require("../src/shared/Config/Energy")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FIELD = Vector3.new(200, 3, 100)

local function ready(): (any, any)
	local g = Play.boot()
	Play.start(g)
	Play.go(g.engine, g.player, FIELD)
	g.engine.advance(1)
	return g.engine, g.player
end

local function read(player: any, name: string): any
	return player.Character:GetAttribute(name)
end

suite["R held with a full bar still charges: the meter fills, everyone is told, and letting go ends it"] = function()
	local engine, player = ready()
	TestKit.equal(read(player, "CombatEnergy"), EnergyData.max, "a new life is full")
	TestKit.equal(read(player, "CombatAwakeningMeter"), 0, "and its meter empty")
	local key = Play.press(engine, "R")
	engine.advance(0.1)
	TestKit.equal(read(player, "CombatState"), "Charging", "the server charges")
	TestKit.equal(engine.client("Vfx/ChargeFx").count(), 1, "and it shows")
	TestKit.truthy(
		engine.client("Animation/ProceduralAnimator").isPlaying("EnergyCharge")
			or engine
				.client("Animation/ProceduralAnimator")
				.isPlaying("InfernoBrawler_EnergyCharge"),
		"in the class's gathering stance"
	)
	TestKit.equal(player.humanoid.WalkSpeed, 0, "planted")
	engine.advance(3)
	local shown = engine.client("CombatActions").meter(player.Character)
	TestKit.truthy(shown > 8, "the screen fills as it goes: " .. shown)
	Play.release(engine, key)
	engine.advance(0.5)
	TestKit.equal(read(player, "CombatState"), "Idle", "over")
	local meter = read(player, "CombatAwakeningMeter")
	local expected = (3.1 - EnergyData.chargeStartupSeconds) * EnergyData.chargeMeterPerSecond
	TestKit.truthy(math.abs(meter - expected) <= 1.5, meter .. " against " .. expected)
	TestKit.truthy(player.humanoid.WalkSpeed > 0, "free to walk")
	TestKit.equal(engine.client("Vfx/ChargeFx").count(), 0, "and nothing is left of it")
end

suite["a dash, a strike, a guard and an ability each cut a charge at once, and keep what it gave"] = function()
	local engine, player = ready()
	for _, try in
		{
			{ key = "Q", state = "Dashing" },
			{ key = "", kind = "MouseButton1", state = "Attacking" },
			{ key = "F", state = "Blocking" },
		} :: { any }
	do
		engine.advance(2)
		local before = read(player, "CombatAwakeningMeter")
		local held = Play.press(engine, "R")
		engine.advance(1.5)
		TestKit.equal(read(player, "CombatState"), "Charging", "before " .. try.state)
		local input = Play.press(engine, try.key, try.kind)
		engine.advance(0.05)
		TestKit.equal(read(player, "CombatState"), try.state, "straight into it")
		TestKit.truthy(read(player, "CombatAwakeningMeter") > before + 2, "and the meter counts")
		Play.release(engine, input)
		Play.release(engine, held)
		engine.advance(1)
		TestKit.equal(read(player, "CombatState"), "Idle", "nothing sticks after " .. try.state)
	end
end

suite["a guard that is not ready yet still ends a charge: nobody is left standing in one"] = function()
	local engine, player = ready()
	Play.tap(engine, "F") -- its cooldown runs from here
	engine.advance(0.1)
	local held = Play.press(engine, "R")
	engine.advance(0.1)
	TestKit.equal(read(player, "CombatState"), "Charging")
	local guard = Play.press(engine, "F")
	engine.advance(0.1)
	TestKit.truthy(read(player, "CombatState") ~= "Charging", "over at once")
	Play.release(engine, guard)
	Play.release(engine, held)
	engine.advance(1)
	TestKit.equal(read(player, "CombatState"), "Idle")
	TestKit.truthy(player.humanoid.WalkSpeed > 0, "and free")
end

suite["a blow knocks a fighter out of a charge, and one still holding R takes it up again"] = function()
	local engine, player = ready()
	local held = Play.press(engine, "R")
	engine.advance(1)
	engine
		.server("Combat")
		.areaHit({ UserId = 77 }, player.UserId, FIELD + Vector3.new(3, 0, 0), 5, 0.3)
	engine.advance(0.05)
	TestKit.equal(read(player, "CombatState"), "Stunned")
	engine.advance(0.8)
	TestKit.equal(read(player, "CombatState"), "Charging", "again, by itself")
	Play.release(engine, held)
	engine.advance(0.5)
	TestKit.equal(read(player, "CombatState"), "Idle")
end

suite["an empty meter fills in one long hold, which then ends by itself; and more is refused, aloud"] = function()
	local engine, player = ready()
	local held = Play.press(engine, "R")
	engine.advance(Awakening.meterMax / EnergyData.chargeMeterPerSecond + 1.5)
	TestKit.equal(read(player, "CombatAwakeningMeter"), Awakening.meterMax, "full")
	TestKit.equal(read(player, "CombatState"), "Idle", "and it let go by itself")
	Play.release(engine, held)
	local denied = 0
	engine.client("CombatActions").onDenied(function(action: string)
		denied += if action == "Charge" then 1 else 0
	end)
	Play.tap(engine, "R")
	engine.advance(0.3)
	TestKit.equal(denied, 1, "said so")
	TestKit.equal(read(player, "CombatState"), "Idle")
end

suite["what the screen predicts of the meter is what the server gives"] = function()
	local energy = Energy.new(EnergyData, 0)
	TestKit.falsy(Energy.startCharging(energy, EnergyData, 0), "full, and nothing else to fill")
	TestKit.truthy(Energy.startCharging(energy, EnergyData, 0, true), "but the meter")
	TestKit.falsy(Energy.startCharging(energy, EnergyData, 1, true), "once")
	local gainAt = EnergyData.chargeStartupSeconds
	for _, at in { 0.1, 0.35, 2, 7.5 } do
		local copy = table.clone(energy)
		Energy.stopCharging(copy, EnergyData, at)
		local reading = { value = 100, at = 0, gainAt = gainAt, factor = 1, gathered = 0 }
		local shown = Energy.predictMeter(EnergyData, 0, 100, reading, at)
		TestKit.truthy(math.abs(shown - Energy.meterEarned(copy, EnergyData)) < 1e-9, "at " .. at)
	end
	local long = { value = 100, at = 0, gainAt = 0, factor = 1, gathered = 0 }
	TestKit.equal(Energy.predictMeter(EnergyData, 90, 100, long, 1e6), 100, "never past the top")
	TestKit.equal(Energy.predictMeter(EnergyData, 0 / 0, 100, long, 1), 0)
end

local plan = Dash.plan(DashData, math.huge) :: Dash.Plan
local function footing(ground: (number) -> number?): Dash.Plan
	return Dash.footing(DashData, plan, ground)
end

suite["a dash carries well past the old fourteen studs, and stops as fast as it starts"] = function()
	TestKit.truthy(plan.distance >= 20, "studs: " .. plan.distance)
	TestKit.truthy(DashData.exitSeconds <= 0.08 and DashData.durationSeconds <= 0.35)
	local level = footing(function()
		return 0
	end)
	TestKit.equal(level.distance, plan.distance)
	TestKit.equal(level.grade, 0)
end

suite["a dash that would end just past an edge stops on it; a leap and a jump are left alone"] = function()
	local near = footing(function(d)
		return if d <= plan.distance - 4 then 0 else -40
	end)
	TestKit.truthy(near.distance <= plan.distance - 4, "on the edge")
	TestKit.truthy(
		near.distance >= plan.distance - 4 - DashData.groundStepStuds,
		"not far short of it"
	)
	TestKit.truthy(near.speed <= plan.speed, "no faster for it")
	local leap = footing(function(d)
		return if d <= 6 then 0 else nil
	end)
	TestKit.equal(leap.distance, plan.distance, "a leap goes all the way")
	TestKit.equal(leap.grade, nil, "and falls freely")
	TestKit.equal(
		footing(function()
			return nil
		end),
		plan,
		"in the air nothing changes"
	)
end

suite["a dash follows a slope both ways, and steps are not edges"] = function()
	local up = footing(function(d)
		return d * 0.5
	end)
	TestKit.truthy(math.abs((up.grade :: number) - 0.5) < 1e-6, "up")
	local down = footing(function(d)
		return -d * 0.5
	end)
	TestKit.truthy(math.abs((down.grade :: number) + 0.5) < 1e-6, "down")
	local stairs = footing(function(d)
		return -math.floor(d / 3) * 1.5
	end)
	TestKit.equal(stairs.distance, plan.distance, "down a flight of steps")
end

suite["Q moves the body with one bounded constraint, which is gone when the dash is"] = function()
	local engine, player = ready()
	Play.tap(engine, "Q")
	engine.advance(0.05)
	local push = player.root:FindFirstChild("DashVelocity")
	TestKit.truthy(push, "driven")
	TestKit.truthy(push.VectorVelocity.Magnitude > 60, "fast: " .. push.VectorVelocity.Magnitude)
	TestKit.truthy(push.MaxAxesForce.X < math.huge and push.MaxAxesForce.Y < math.huge, "bounded")
	engine.advance(DashData.durationSeconds + 0.2)
	TestKit.falsy(player.root:FindFirstChild("DashVelocity"), "and let go")
end

return suite
