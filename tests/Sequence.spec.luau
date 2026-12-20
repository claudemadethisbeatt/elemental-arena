--!strict
local Sequence = require("../src/shared/Net/Sequence")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local RESYNC = 30

suite["the first request is accepted whatever its number"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 0, 0), "seq 0")
	local other = Sequence.new(RESYNC)
	TestKit.truthy(other.accept("a", 1000000, 0), "a large first seq")
end

suite["increasing numbers are accepted, gaps included"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 1, 0), "1")
	TestKit.truthy(gate.accept("a", 2, 0.1), "2")
	-- Rate-limited requests never reach the gate, so the client's counter has gaps.
	TestKit.truthy(gate.accept("a", 40, 0.2), "a jump forward")
	TestKit.truthy(gate.accept("a", 41, 0.3), "and on")
end

suite["a duplicate is rejected"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 5, 0), "first")
	TestKit.falsy(gate.accept("a", 5, 0.1), "same seq again")
	TestKit.falsy(gate.accept("a", 5, 0.2), "and again")
end

suite["a stale (lower) request is rejected, and does not move the baseline"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 10, 0), "10")
	TestKit.falsy(gate.accept("a", 9, 0.1), "9 is stale")
	TestKit.falsy(gate.accept("a", 0, 0.2), "0 is stale")
	TestKit.truthy(gate.accept("a", 11, 0.3), "the baseline is still 10")
end

suite["a request that arrives late, out of order, is rejected"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 1, 0), "1")
	TestKit.truthy(gate.accept("a", 3, 0.1), "3 arrives first")
	TestKit.falsy(gate.accept("a", 2, 0.2), "2 is late")
end

suite["players are isolated from each other"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 50, 0), "a")
	TestKit.truthy(gate.accept("b", 1, 0), "b starts from its own baseline")
	TestKit.falsy(gate.accept("a", 49, 0.1), "a is still stale")
	TestKit.truthy(gate.accept("b", 2, 0.1), "b is not affected by a")
end

suite["a counter far ahead locks the player out only for the resync time"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 1000000, 0), "a bad jump is accepted once")
	-- The client's real counter is back at 1: every request is stale.
	TestKit.falsy(gate.accept("a", 1, 1), "stale after the jump")
	TestKit.falsy(gate.accept("a", 2, 15), "still stale")
	TestKit.falsy(gate.accept("a", 3, 29.9), "still stale just before the resync")
	-- 30 s after the last accepted request the baseline restarts.
	TestKit.truthy(gate.accept("a", 4, 30), "accepted at exactly the resync time")
	TestKit.truthy(gate.accept("a", 5, 30.1), "and normal counting resumes")
	TestKit.falsy(gate.accept("a", 5, 30.2), "duplicates are rejected again")
end

suite["rejected requests do not extend the lockout"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 100, 0), "baseline 100 at t=0")
	for t = 1, 29 do
		TestKit.falsy(gate.accept("a", 1, t), "stale at " .. t)
	end
	TestKit.truthy(gate.accept("a", 1, 30), "the stale spam did not push the resync back")
end

suite["an accepted request restarts the idle time"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 5, 0), "5")
	TestKit.truthy(gate.accept("a", 6, 25), "6 at t=25")
	TestKit.falsy(
		gate.accept("a", 1, 40),
		"15 s after the last accepted request is not yet a resync"
	)
	TestKit.truthy(gate.accept("a", 1, 55), "30 s after it is")
end

suite["forget starts the player over"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 100, 0), "100")
	TestKit.falsy(gate.accept("a", 100, 0.1), "duplicate")
	gate.forget("a")
	TestKit.truthy(gate.accept("a", 1, 0.2), "a returning player starts fresh")
	gate.forget("never seen") -- forgetting a stranger is harmless
end

suite["a clock that goes backwards never opens a resync"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.truthy(gate.accept("a", 10, 100), "10 at t=100")
	TestKit.falsy(gate.accept("a", 5, 0), "an earlier clock reading")
	-- An accepted request stamped earlier than the latest time seen must not pull the clock back.
	TestKit.truthy(gate.accept("a", 11, 0), "11 is accepted even with an earlier clock reading")
	TestKit.falsy(gate.accept("a", 5, 129.9), "just before the resync, counted from t=100")
	TestKit.truthy(gate.accept("a", 5, 130), "the resync counts from the latest time seen")
end

suite["bad arguments are programmer errors"] = function()
	local gate = Sequence.new(RESYNC)
	TestKit.falsy((pcall(gate.accept, "a", -1, 0)), "negative seq")
	TestKit.falsy((pcall(gate.accept, "a", 0 / 0, 0)), "NaN seq")
	TestKit.falsy((pcall(gate.accept, "a", math.huge, 0)), "infinite seq")
	TestKit.falsy((pcall(gate.accept, "a", 1, 0 / 0)), "NaN time")
	TestKit.falsy((pcall(Sequence.new, 0)), "zero resync")
	TestKit.falsy((pcall(Sequence.new, -5)), "negative resync")
	TestKit.falsy((pcall(Sequence.new, math.huge)), "infinite resync")
end

return suite
