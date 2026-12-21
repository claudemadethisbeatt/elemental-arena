--!strict
local HoldRules = require("../src/shared/HoldRules")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["a second hold keeps the first one's saved values and the later end"] = function()
	local first = HoldRules.begin(nil, 16, 7.2, 50, 10)
	local second = HoldRules.begin(first, 0, 0, 0, 12)
	TestKit.equal(second.walk, 16)
	TestKit.equal(second.height, 7.2)
	TestKit.equal(second.power, 50)
	TestKit.equal(second.endsAt, 12)
	TestKit.equal(HoldRules.begin(second, 0, 0, 0, 11).endsAt, 12, "an earlier end changes nothing")
end

suite["a slow that starts during a hold and ends after it gives the full speed back"] = function()
	local hold = HoldRules.begin(nil, 16, 7.2, 50, 10)
	local base: number?
	hold.walk, base = HoldRules.slow(hold.walk, nil, true, 0.25)
	TestKit.equal(hold.walk, 12, "the saved speed is slowed, not the planted 0")
	local restored = hold.walk
	TestKit.equal(HoldRules.slow(restored, base, false, 0.25), 16)
end

suite["a slow that ends during a hold gives the full speed back to the hold"] = function()
	local slowed, base = HoldRules.slow(16, nil, true, 0.25)
	local hold = HoldRules.begin(nil, slowed, 7.2, 50, 10)
	hold.walk, base = HoldRules.slow(hold.walk, base, false, 0.25)
	TestKit.equal(hold.walk, 16)
	TestKit.equal(base, nil)
end

suite["a slow is applied once, however often it is checked"] = function()
	local walk, base = HoldRules.slow(16, nil, true, 0.25)
	walk, base = HoldRules.slow(walk, base, true, 0.25)
	TestKit.equal(walk, 12)
	TestKit.equal(base, 16)
end

return suite
