--!strict
local Status = require("../src/shared/Status")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["a status is active until its end moment, not at it"] = function()
	local s = Status.new()
	Status.apply(s, "Burning", 10, 3)
	TestKit.truthy(Status.isActive(s, "Burning", 10), "at the start")
	TestKit.truthy(Status.isActive(s, "Burning", 12.999), "just before the end")
	TestKit.falsy(Status.isActive(s, "Burning", 13), "at the end")
	TestKit.falsy(Status.isActive(s, "Burning", 14), "after the end")
end

suite["applying again refreshes and never stacks"] = function()
	local s = Status.new()
	Status.apply(s, "Burning", 0, 3)
	Status.apply(s, "Burning", 2, 3)
	TestKit.equal(Status.nextEndAt(s), 5, "restarted for the full duration")
	TestKit.truthy(Status.isActive(s, "Burning", 4.9), "active on the new end")
	-- A refresh with less time left is still a full restart, as the rules say.
	Status.apply(s, "Burning", 4, 1)
	TestKit.equal(Status.nextEndAt(s), 5, "a shorter status ends at its own moment")
end

suite["endsAt says when it ends, nil when there is none"] = function()
	local s = Status.new()
	TestKit.equal(Status.endsAt(s, "Burning"), nil, "never applied")
	Status.apply(s, "Burning", 10, 3)
	TestKit.equal(Status.endsAt(s, "Burning"), 13, "applied")
	Status.consume(s, "Burning", 11)
	TestKit.equal(Status.endsAt(s, "Burning"), nil, "used up")
end

suite["kinds are independent"] = function()
	local s = Status.new()
	Status.apply(s, "Burning", 0, 3)
	Status.apply(s, "Soaked", 0, 4)
	TestKit.truthy(Status.isActive(s, "Burning", 1), "Burning")
	TestKit.truthy(Status.isActive(s, "Soaked", 1), "Soaked")
	TestKit.falsy(Status.isActive(s, "Frozen", 1), "never applied")
end

suite["consume removes an active status and says so"] = function()
	local s = Status.new()
	Status.apply(s, "Soaked", 0, 4)
	TestKit.truthy(Status.consume(s, "Soaked", 1), "was active")
	TestKit.falsy(Status.isActive(s, "Soaked", 1), "gone")
	TestKit.falsy(Status.consume(s, "Soaked", 1), "nothing left to consume")
end

suite["consume of an expired status reports false and cleans it"] = function()
	local s = Status.new()
	Status.apply(s, "Soaked", 0, 4)
	TestKit.falsy(Status.consume(s, "Soaked", 4), "ended at 4")
	TestKit.equal(Status.nextEndAt(s), nil, "removed")
end

suite["nextEndAt is the soonest end, nil when nothing runs"] = function()
	local s = Status.new()
	TestKit.equal(Status.nextEndAt(s), nil, "empty")
	Status.apply(s, "Soaked", 0, 4)
	Status.apply(s, "Burning", 0, 3)
	TestKit.equal(Status.nextEndAt(s), 3, "the shorter one")
end

suite["expire drops what ended and keeps the rest"] = function()
	local s = Status.new()
	Status.apply(s, "Burning", 0, 3)
	Status.apply(s, "Soaked", 0, 4)
	Status.expire(s, 3)
	TestKit.equal(Status.nextEndAt(s), 4, "Burning is gone at its end")
	Status.expire(s, 100)
	TestKit.equal(Status.nextEndAt(s), nil, "everything ended")
end

suite["clear removes everything"] = function()
	local s = Status.new()
	Status.apply(s, "Burning", 0, 3)
	Status.clear(s)
	TestKit.equal(Status.nextEndAt(s), nil, "empty")
end

suite["a bad duration is a programmer error"] = function()
	local s = Status.new()
	TestKit.falsy((pcall(Status.apply, s, "Burning", 0, 0)), "zero")
	TestKit.falsy((pcall(Status.apply, s, "Burning", 0, -1)), "negative")
	TestKit.falsy((pcall(Status.apply, s, "Burning", 0, math.huge)), "infinite")
	TestKit.falsy((pcall(Status.apply, s, "Burning", 0, 0 / 0)), "NaN")
	TestKit.equal(Status.nextEndAt(s), nil, "nothing was applied")
end

return suite
