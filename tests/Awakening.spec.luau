--!strict
local Awakening = require("../src/shared/Awakening")
local Config = require("../src/shared/Config/Awakening")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function full(): Awakening.State
	local state = Awakening.new()
	state.meter = Config.meterMax
	return state
end

suite["the shipped numbers pass check, and a broken one is refused"] = function()
	Awakening.check(Config)
	local bad: any = table.clone(Config)
	bad.defeatCap = Config.meterMax + 1
	TestKit.falsy((pcall(Awakening.check, bad)), "a cap above the meter")
	bad = table.clone(Config)
	bad.damageMultiplier = 0.9
	TestKit.falsy((pcall(Awakening.check, bad)), "a bonus that is a penalty")
	bad = table.clone(Config)
	bad.windowSeconds = 0 / 0
	TestKit.falsy((pcall(Awakening.check, bad)), "NaN")
end

suite["gain adds what it is given, never past the top, never negative or broken"] = function()
	local state = Awakening.new()
	TestKit.equal(Awakening.gain(state, 3, 0, Config), 3)
	TestKit.equal(Awakening.gain(state, -5, 1, Config), 0, "negative")
	TestKit.equal(Awakening.gain(state, 0 / 0, 1, Config), 0, "NaN")
	TestKit.equal(Awakening.gain(state, math.huge, 1, Config), 0, "infinite")
	TestKit.equal(state.meter, 3)
	state.meter = Config.meterMax - 1
	state.gains = {}
	TestKit.equal(Awakening.gain(state, 20, 100, Config), 1, "only what fits")
	TestKit.equal(state.meter, Config.meterMax)
end

suite["no more than the cap in one window, and the window rolls"] = function()
	local state = Awakening.new()
	TestKit.equal(Awakening.gain(state, 30, 0, Config), 30)
	TestKit.equal(Awakening.gain(state, 30, 5, Config), Config.windowCap - 30, "only the room left")
	TestKit.equal(Awakening.gain(state, 10, 9.9, Config), 0, "window still full")
	TestKit.equal(
		Awakening.gain(state, 10, Config.windowSeconds + 0.1, Config),
		10,
		"the first gain has left the window, the second has not"
			.. " (30 at 0 s is gone, 5 at 5 s stays: room is cap - 5)"
	)
	TestKit.equal(state.meter, Config.windowCap + 10)
end

suite["a gain stamped a little earlier than the last one still sees it (late frames)"] = function()
	local state = Awakening.new()
	TestKit.equal(Awakening.gain(state, 20, 0, Config), 20)
	TestKit.equal(Awakening.gain(state, 15, 10.01, Config), 15, "the first has left the window")
	-- 9.99 arrives after 10.01: the 15 at 10.01 counts, and the 20 at 0 s is still within 10 s of 9.99
	TestKit.equal(Awakening.gain(state, 10, 9.99, Config), 0, "35 in the window already")
end

suite["nothing is gained while Awakened"] = function()
	local state = full()
	TestKit.truthy(Awakening.activate(state, 0, Config), "activates")
	TestKit.equal(Awakening.gain(state, 10, 1, Config), 0)
	TestKit.equal(state.meter, 0)
	TestKit.equal(
		Awakening.gain(state, 10, Config.durationSeconds + 0.1, Config),
		10,
		"after it ends"
	)
end

suite["activation needs a full meter and spends it; the state ends exactly on time"] = function()
	local state = Awakening.new()
	state.meter = Config.meterMax - 0.5
	TestKit.falsy(Awakening.canActivate(state, 0, Config), "not full")
	TestKit.falsy(Awakening.activate(state, 0, Config), "refused")
	TestKit.equal(state.meter, Config.meterMax - 0.5, "nothing spent")
	state.meter = Config.meterMax
	TestKit.truthy(Awakening.activate(state, 10, Config), "started")
	TestKit.equal(state.meter, 0, "spent")
	TestKit.truthy(Awakening.isActive(state, 10 + Config.durationSeconds - 0.001), "still on")
	TestKit.falsy(Awakening.isActive(state, 10 + Config.durationSeconds), "off at the end moment")
	state.meter = Config.meterMax
	TestKit.falsy(Awakening.activate(state, 11, Config), "not again while Awakened")
	TestKit.truthy(
		Awakening.activate(state, 10 + Config.durationSeconds, Config),
		"again once over"
	)
end

suite["defeat ends the state and caps the meter, however often it is reported"] = function()
	local state = full()
	Awakening.onDefeat(state, Config)
	Awakening.onDefeat(state, Config)
	TestKit.equal(state.meter, Config.defeatCap)
	local active = full()
	Awakening.activate(active, 0, Config)
	active.meter = 20
	Awakening.onDefeat(active, Config)
	TestKit.falsy(Awakening.isActive(active, 1), "ended")
	TestKit.equal(active.meter, 20, "a small meter is kept whole")
end

suite["the bonuses apply only while Awakened"] = function()
	local state = full()
	TestKit.equal(Awakening.damageScale(state, 0, Config), 1)
	TestKit.equal(Awakening.burnScale(state, 0, Config), 1)
	Awakening.activate(state, 0, Config)
	TestKit.equal(Awakening.damageScale(state, 1, Config), Config.damageMultiplier)
	TestKit.equal(Awakening.burnScale(state, 1, Config), Config.burnMultiplier)
	TestKit.equal(Awakening.damageScale(state, Config.durationSeconds, Config), 1, "over")
end

suite["the meter is published in whole steps, never more than there is"] = function()
	local state = Awakening.new()
	state.meter = 39.9
	TestKit.equal(Awakening.publicMeter(state, Config), 39)
	state.meter = 40
	TestKit.equal(Awakening.publicMeter(state, Config), 40)
	state.meter = 0
	TestKit.equal(Awakening.publicMeter(state, Config), 0)
end

suite["charging fills the meter with no cap but the top, and does nothing while Awakened"] = function()
	local state = Awakening.new()
	TestKit.equal(Awakening.focus(state, 60, 0, Config), 60, "more than a window of blows gives")
	TestKit.equal(Awakening.gain(state, 10, 0, Config), 10, "and blows still count after it")
	TestKit.equal(Awakening.focus(state, 60, 1, Config), 30, "to the top and no further")
	TestKit.truthy(Awakening.canActivate(state, 1, Config), "ready")
	Awakening.activate(state, 1, Config)
	TestKit.equal(Awakening.focus(state, 60, 2, Config), 0, "Awakened")
	for _, bad in { 0 / 0, math.huge, -1 } do
		TestKit.equal(Awakening.focus(Awakening.new(), bad, 0, Config), 0, tostring(bad))
	end
end

return suite
