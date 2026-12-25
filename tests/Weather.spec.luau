--!strict
-- The weather's arithmetic and its bounds, the tornado's path and pull, and who may call one.
local Biomes = require("../src/shared/World/Biomes")
local Contract = require("../src/shared/Net/Contract")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local SmallWorld = require("./support/SmallWorld")
local TestKit = require("./TestKit")
local TornadoRules = require("../src/shared/World/TornadoRules")
local WeatherCycle = require("../src/shared/World/WeatherCycle")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local KINDS = { "Golden", "Ember", "Drizzle", "Fog", "Squall", "Storm" }

local function light(rgb: { number }): number
	return (rgb[1] + rgb[2] + rgb[3]) / 3
end

suite["every biome under every weather keeps the lighting guide's bounds and stays readable"] = function()
	local limits, floor = Biomes.LIMITS, WeatherCycle.FLOOR
	for name, entry in Biomes.LIST do
		for _, kind in KINDS do
			local mood = WeatherCycle.apply(entry.mood, kind)
			local where = name .. " in " .. kind
			TestKit.truthy(mood.bloom <= limits.bloomMost, where .. " bloom")
			TestKit.truthy(mood.bloomThreshold >= limits.bloomThresholdLeast, where .. " threshold")
			TestKit.truthy(
				mood.clock >= limits.clockLeast and mood.clock <= limits.clockMost,
				where
			)
			TestKit.truthy(mood.exposure <= limits.exposureMost, where .. " exposure")
			TestKit.truthy(mood.density <= limits.densityMost, where .. " density")
			if mood.cavernSound < 0.5 then
				TestKit.truthy(mood.brightness >= floor.brightness, where .. " " .. mood.brightness)
				TestKit.truthy(
					light(mood.outdoor) >= floor.outdoor,
					where .. " is too dark outdoors"
				)
				TestKit.truthy(light(mood.ambient) >= floor.ambient, where .. " has black shadows")
			end
		end
	end
end

suite["rain is snow where it is cold, nothing in a cave, and no weather changes a mood it was given"] = function()
	local frost = Biomes.get("Frost").mood
	local was = frost.snow
	local out = WeatherCycle.apply(frost, "Drizzle")
	TestKit.equal(out.drizzle, 0)
	TestKit.truthy(out.snow >= was and out.snow <= 1, "at least as much snow as ever")
	local thin = table.clone(frost)
	thin.snow = 0.4
	TestKit.truthy(WeatherCycle.apply(thin, "Drizzle").snow > 0.4, "rain adds to it")
	TestKit.equal(frost.snow, was)
	local cave = Biomes.get("Cavern").mood
	TestKit.truthy(
		WeatherCycle.apply(cave, "Drizzle").drizzle < 0.05,
		"dry under a mountain, not " .. WeatherCycle.apply(cave, "Drizzle").drizzle
	)
	TestKit.equal(WeatherCycle.apply(frost, "Nonsense"), frost)
	TestKit.falsy(WeatherCycle.isKind("Nonsense"))
	TestKit.falsy(WeatherCycle.isKind(nil))
end

suite["the cycle never repeats itself, never storms by itself, and reaches everything"] = function()
	for _, kind in KINDS do
		local seen = {}
		for i = 0, 99 do
			local nextKind = WeatherCycle.after(kind, i / 100)
			TestKit.truthy(nextKind ~= kind and nextKind ~= "Storm", kind .. " -> " .. nextKind)
			seen[nextKind] = true
		end
		TestKit.truthy(WeatherCycle.isKind(WeatherCycle.after(kind, 0 / 0)))
		for _, other in WeatherCycle.ORDER do
			TestKit.truthy(other == kind or seen[other], kind .. " never leads to " .. other)
		end
	end
end

suite["a tornado's path is one line for everybody, begins where it was called, and stays on the map"] = function()
	for seed = 1, 40 do
		local path = { x = 300, z = -280, seed = seed * 777, startedAt = 50 }
		local x, z = TornadoRules.at(path, 50)
		TestKit.truthy(math.abs(x) <= 300.01 and math.abs(z) <= 280.01)
		local lastX, lastZ = x, z
		for step = 1, 900 do
			local nx, nz = TornadoRules.at(path, 50 + step / 10)
			TestKit.truthy(math.sqrt(nx * nx + nz * nz) <= TornadoRules.BOUND + 0.01)
			local moved = math.sqrt((nx - lastX) ^ 2 + (nz - lastZ) ^ 2)
			TestKit.truthy(moved < 4, "no leap: " .. moved)
			lastX, lastZ = nx, nz
		end
	end
end

suite["its pull is nothing far away, grows inward, and the core throws toward the middle of the map"] = function()
	TestKit.equal(TornadoRules.effect(500, 3, 0, 0, 0, 0).kind, "none")
	TestKit.equal(TornadoRules.effect(20, 640, 0, 0, 0, 0).kind, "none", "an arena is above it")
	local last = 0
	for far = 85, 12, -5 do
		local effect = TornadoRules.effect(far, 3, 0, 0, 0, 0)
		TestKit.equal(effect.kind, "pull")
		TestKit.truthy(effect.vx <= 0, "inward")
		local speed = math.sqrt(effect.vx ^ 2 + effect.vz ^ 2)
		TestKit.truthy(speed > last and speed <= TornadoRules.PULL_MOST + 0.01)
		last = speed
	end
	for i = 0, 15 do
		local angle = i / 16 * math.pi * 2
		local x, z = math.cos(angle) * 320, math.sin(angle) * 320
		local effect = TornadoRules.effect(x, 3, z, x + 1, 0, z)
		TestKit.equal(effect.kind, "throw")
		TestKit.truthy(effect.vx * x + effect.vz * z < 0, "home, not over the edge")
	end
end

suite["the request carries two known words and nothing else"] = function()
	local check = Contract.remotes.AdminRequest.validate :: (unknown) -> boolean
	TestKit.truthy(check({ command = "tornado", option = "start" }))
	for _, bad in
		{
			"tornado",
			{},
			{ command = "tornado" },
			{ command = "kick", option = "start" },
			{ command = "tornado", option = "start", userId = 1 },
			{ command = "tornado", option = 7 },
		} :: { any }
	do
		TestKit.falsy(check(bad))
	end
end

suite["shipped as it is, nobody may call it: placeholders are nobody"] = function()
	local config = Engine.new().server("AdminConfig")
	for _, id in { 0, -1, 1, 2, 123456 } do
		TestKit.falsy(config.isOperator(id))
	end
	TestKit.falsy(config.isOperator(0 / 0))
end

-- The one on the list here is somebody else, never the first player.
local function booted(): (any, any, any)
	local engine = SmallWorld.engine({ raw = true, studio = false })
	engine.replace("src/server/AdminConfig", {
		isOperator = function(id: number)
			return id == 2
		end,
	})
	local player = engine.join("A", SmallWorld.FAR)
	local boss = engine.join("B", Vector3.new(30, 3, 8))
	engine.startServer()
	engine.advance(0.5)
	engine.wire(player)
	engine.startClient()
	engine.advance(0.5)
	local g = { engine = engine, player = player }
	Play.start(g)
	engine.advance(8)
	return engine, player, boss
end

suite["everybody else is refused by the server, whatever their client says of itself"] = function()
	local engine, player, boss = booted()
	player:SetAttribute("Operator", true) -- what a cheat would do
	engine.request(player, "AdminRequest", { command = "tornado", option = "start" })
	engine.advance(0.5)
	TestKit.equal(engine.workspace:GetAttribute("TornadoPath"), nil)
	TestKit.falsy(engine.server("World/TornadoService").isUp())
	TestKit.equal(boss:GetAttribute("Operator"), true)
	engine.request(boss, "AdminRequest", { command = "tornado", option = "start" })
	engine.advance(0.2)
	TestKit.truthy(engine.server("World/TornadoService").isUp())
	engine.request(player, "AdminRequest", { command = "tornado", option = "stop" })
	engine.advance(1.2)
	TestKit.truthy(engine.server("World/TornadoService").isUp(), "nor may they stop it")
	engine.request(boss, "AdminRequest", { command = "tornado", option = "stop" })
	engine.advance(0.2)
	TestKit.falsy(engine.server("World/TornadoService").isUp())
	TestKit.equal(engine.workspace:GetAttribute("Weather"), "Golden", "and the sky comes back")
end

suite["it pulls, throws, spares a duel, leaves no force behind, and ends by itself"] = function()
	local engine, player, boss = booted()
	local tornado = engine.server("World/TornadoService")
	Play.go(engine, player, Vector3.new(40, 3, 8))
	engine.advance(1)
	tornado.call(Vector3.new(0, 3, 8), false)
	engine.advance(0.3)
	TestKit.equal(engine.workspace:GetAttribute("Weather"), "Storm")
	local drag = player.root:FindFirstChild("ValleyDrag")
	TestKit.truthy(drag, "it has hold of them")
	TestKit.truthy(drag.PlaneVelocity.X < 0, "toward it")
	TestKit.truthy(engine.client("World/TornadoFx").isUp(), "and is drawn")
	player:SetAttribute("InDuel", true)
	engine.advance(0.2)
	TestKit.falsy(player.root:FindFirstChild("ValleyDrag"), "a duel is left alone")
	player:SetAttribute("InDuel", nil)
	tornado.call(player.root.Position, false)
	engine.advance(0.1)
	TestKit.truthy(player.root:FindFirstChild("ValleyGlide"), "thrown from the core")
	engine.advance(95)
	TestKit.falsy(tornado.isUp())
	TestKit.falsy(engine.client("World/TornadoFx").isUp())
	for _, one in { player, boss } do
		for _, name in { "ValleyDrag", "ValleyGlide", "ValleyLaunch" } do
			TestKit.falsy(one.root:FindFirstChild(name), name .. " is left on somebody")
		end
	end
end

suite["the rain is seen: the ground darkens step by step and dries again, and the light follows"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine = g.engine
	local biome, wet = engine.client("World/BiomeController"), engine.client("World/Wetness")
	local before = biome.current.brightness
	engine.workspace:SetAttribute("Weather", "Drizzle")
	engine.advance(30)
	TestKit.truthy(biome.current.brightness < before)
	TestKit.truthy(wet.level() > 0.9, "soaked: " .. wet.level())
	engine.workspace:SetAttribute("Weather", "Golden")
	engine.advance(45)
	TestKit.equal(wet.level(), 0)
	engine.workspace:SetAttribute("Weather", "Nonsense")
	engine.advance(1)
	TestKit.equal(biome.weather(), "Golden")
end

suite["the ground answers each element, inside one budget"] = function()
	local g = Play.watched()
	Play.start(g)
	local synergy = g.engine.client("World/Synergy")
	synergy.touch("InfernoBrawler", Vector3.new(0, 0, 0), "Stone", 1)
	TestKit.equal(synergy.count(), 0, "stone does not char")
	synergy.touch("InfernoBrawler", Vector3.new(0, 0, 0), "Grass", 1)
	TestKit.equal(synergy.count(), 2)
	synergy.touch("RimeWarden", Vector3.new(0, 0, 0), "Water", 1)
	TestKit.equal(synergy.count(), 4)
	for i = 1, 300 do
		synergy.print(Vector3.new(i, 0, 0), Vector3.new(1, 0, 0), "Grass")
	end
	TestKit.truthy(synergy.count() <= 64)
	g.engine.advance(14)
	TestKit.equal(synergy.count(), 0, "all of it fades")
end

suite["a dodge is perfect only when somebody near was swinging; swirls are rare and the same for all"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, me = g.engine, g.player
	local foe = engine.join("B", Vector3.new(4, 3, 8))
	engine.advance(8)
	foe.place(me.root.Position + Vector3.new(4, 0, 0))
	local flourish = engine.client("Feedback/FlourishFx")
	local function characterOf(id: number): any
		return if id == me.UserId then me.Character else foe.Character
	end
	engine.played = {}
	flourish.onEvent({ kind = "Dash", who = me.UserId, dx = 1, dz = 0 }, characterOf)
	TestKit.falsy(table.find(engine.played, "PerfectDodge"), "nobody swung")
	flourish.onEvent({ kind = "Swing", who = foe.UserId, stage = 1 }, characterOf)
	flourish.onEvent({ kind = "Dash", who = me.UserId, dx = 1, dz = 0 }, characterOf)
	TestKit.truthy(table.find(engine.played, "PerfectDodge"))
	engine.played = {}
	engine.advance(1)
	flourish.onEvent({ kind = "Dash", who = me.UserId, dx = 1, dz = 0 }, characterOf)
	TestKit.falsy(table.find(engine.played, "PerfectDodge"), "that swing is long over")
	local many = 0
	for who = 1, 100 do
		TestKit.falsy(flourish.swirls(who, 4))
		many += if flourish.swirls(who, 6) then 1 else 0
	end
	TestKit.truthy(many > 5 and many < 25, many .. " in a hundred")
end

return suite
