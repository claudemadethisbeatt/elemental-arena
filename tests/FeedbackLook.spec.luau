--!strict
local FeedbackLook = require("../src/shared/FeedbackLook")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["a bigger hit flashes longer and throws more sparks, within limits"] = function()
	local small = FeedbackLook.hit(1, false)
	local medium = FeedbackLook.hit(9, false)
	local huge = FeedbackLook.hit(1000, false)
	TestKit.truthy(medium.flashSeconds > small.flashSeconds, "flash grows with the hit")
	TestKit.truthy(medium.sparks > small.sparks, "sparks grow with the hit")
	TestKit.equal(huge.sparks, 30, "sparks are capped")
	TestKit.equal(huge.flashSeconds, 0.25, "flash is capped")
	TestKit.equal(FeedbackLook.hit(0, false).sparks, 4, "a zero hit still shows something")
end

suite["a blocked hit is smaller than the same hit unblocked"] = function()
	local open = FeedbackLook.hit(12, false)
	local blocked = FeedbackLook.hit(12, true)
	TestKit.truthy(blocked.flashSeconds < open.flashSeconds, "shorter flash")
	TestKit.truthy(blocked.sparks < open.sparks, "fewer sparks")
	TestKit.truthy(FeedbackLook.hit(0, true).sparks >= 3, "never fewer than three sparks")
end

suite["travel time is range over speed, and never negative"] = function()
	TestKit.equal(FeedbackLook.travelSeconds(40, 80), 0.5, "40 studs at 80 per second")
	TestKit.equal(FeedbackLook.travelSeconds(-5, 80), 0, "a negative range takes no time")
	TestKit.falsy((pcall(FeedbackLook.travelSeconds, 10, 0)), "zero speed is a programmer error")
end

suite["a status is on only while its end is in the future"] = function()
	TestKit.truthy(FeedbackLook.statusOn(105, 100), "ends later")
	TestKit.falsy(FeedbackLook.statusOn(100, 100), "ends now")
	TestKit.falsy(FeedbackLook.statusOn(95, 100), "ended")
	TestKit.falsy(FeedbackLook.statusOn(nil, 100), "never set")
	TestKit.falsy(FeedbackLook.statusOn("105", 100), "not a number")
end

return suite
