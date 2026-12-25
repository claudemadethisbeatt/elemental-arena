--!strict
--[[
	The game in the background: what is only to be looked at moves about 25 times a second and loses no time by it, what is
	played goes on as ever, and no slow second of a window nobody looks at is held against a preset, by the guard or by the
	showcase's two watches, nor the first moments after coming back.
]]
local Play = require("./support/Play")
local QualityPresets = require("../src/shared/World/QualityPresets")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local SHOWCASE = QualityPresets.SHOWCASE

local function started(): (any, any, any)
	local g = Play.watched()
	Play.start(g)
	g.engine.advance(1)
	return g.engine, g.player, g.engine.client("World/Graphics")
end

local function frames(engine: any, fps: number, seconds: number)
	for _ = 1, fps * seconds do
		engine.renderStepped:Fire(1 / fps)
	end
end

suite["a paced step runs every frame while somebody looks, 25 times a second when nobody does, and owes nothing"] = function()
	local engine = started()
	local quality = engine.client("World/Quality")
	local calls, time_ = 0, 0
	local step = quality.paced(function(dt: number)
		calls += 1
		time_ += dt
	end)
	for _ = 1, 120 do
		step(1 / 60)
	end
	TestKit.equal(calls, 120, "every frame")
	quality.away = true
	for _, fps in { 144, 60, 30 } do
		calls, time_ = 0, 0
		for _ = 1, fps * 4 do
			step(1 / fps)
		end
		TestKit.truthy(math.abs(calls - 100) <= 2, fps .. " fps: " .. calls .. " in four seconds")
		TestKit.truthy(math.abs(time_ - 4) < 0.05, "and all the time was passed on: " .. time_)
	end
	calls = 0
	for _ = 1, 40 do
		step(1 / 10) -- the engine itself is slower than that: every frame there is
	end
	TestKit.equal(calls, 40)
	quality.away = false
	calls = 0
	for _ = 1, 60 do
		step(1 / 60)
	end
	TestKit.equal(calls, 60, "at full pace again at once")
end

suite["the window loses the focus: the scenery slows down, the clash and the other player's fighter do not"] = function()
	local engine = started()
	local counts: { [string]: number } = {}
	for _, name in { "GroundCover", "FoliageSway", "WaterLife", "WeatherFx", "MicroWeather" } do
		local module = engine.client("World/" .. name)
		local real = module.step
		counts[name] = 0
		module.step = function(...)
			counts[name] += 1
			return real(...)
		end
	end
	local clash = engine.client("Feedback/ClashFx")
	local realClash = clash.step
	local played = 0
	clash.step = function(...)
		played += 1
		return realClash(...)
	end
	engine.input.WindowFocusReleased:Fire()
	engine.advance(4)
	for name, count in counts do
		TestKit.truthy(count >= 96 and count <= 104, name .. ": " .. count .. " in four seconds")
	end
	TestKit.equal(played, 240, "what is played keeps every frame")
	engine.input.WindowFocused:Fire()
	for name in counts do
		counts[name] = 0
	end
	engine.advance(1)
	for name, count in counts do
		TestKit.equal(count, 60, name .. " at full pace again")
	end
end

suite["the guard lowers nothing for a window in the background, nor for the moments after"] = function()
	local engine, _, graphics = started()
	local quality = engine.client("World/Quality")
	graphics.setPreset("Ultra")
	graphics.setGuard(true)
	frames(engine, 20, 1) -- slow, but not for long enough
	engine.input.WindowFocusReleased:Fire()
	frames(engine, 5, 120)
	TestKit.equal(graphics.status().active, "Ultra", "two minutes in the background")
	TestKit.equal(quality.relief, 0, "and nothing was thinned")
	TestKit.equal(graphics.status().fps, 5, "the number shown is the true one")
	engine.input.WindowFocused:Fire()
	frames(engine, 10, 3)
	TestKit.equal(quality.relief, 0, "nor for the first moments after")
	frames(engine, 60, 10)
	TestKit.equal(graphics.status().active, "Ultra", "coming back is slow, and is no reason")
	frames(engine, 12, 60)
	TestKit.truthy(graphics.status().active ~= "Ultra", "slow before one's eyes: it still helps")
end

suite["the showcase survives alt-tab: no offer, no way back by itself; and both watches work again after"] = function()
	local engine, _, graphics = started()
	local heard = {}
	graphics.onTrouble(function(kind)
		table.insert(heard, kind)
	end)
	-- in the middle of its first fifteen seconds
	graphics.setPreset(SHOWCASE)
	frames(engine, 30, 5)
	engine.input.WindowFocusReleased:Fire()
	frames(engine, 1, 90)
	engine.input.WindowFocused:Fire()
	frames(engine, 1, 3)
	frames(engine, 30, 12)
	TestKit.equal(#heard, 0, "it was looked at long enough, and was fine")
	-- and later on, with five bad seconds before the switch
	frames(engine, 10, 5)
	engine.input.WindowFocusReleased:Fire()
	frames(engine, 3, 60)
	engine.input.WindowFocused:Fire()
	frames(engine, 10, 3)
	frames(engine, 10, 4)
	TestKit.equal(#heard, 0, "bad seconds count in a row, and the row was broken")
	TestKit.equal(graphics.status().active, SHOWCASE)
	frames(engine, 10, 4)
	TestKit.equal(heard[1], "stall", "six in a row in front of one's eyes")
end

return suite
