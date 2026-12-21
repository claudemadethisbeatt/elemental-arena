--!strict
local HeldActions = require("../src/shared/HeldActions")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["a first press starts the action and a repeated press from the same owner does not"] = function()
	local state = HeldActions.new()
	TestKit.truthy(HeldActions.press(state, "Block", "a"), "first")
	TestKit.falsy(HeldActions.press(state, "Block", "a"), "same owner again")
	TestKit.truthy(HeldActions.isHeld(state, "Block"), "held")
	-- The repeat did not add a second hold: one release ends it.
	TestKit.truthy(HeldActions.release(state, "Block", "a"), "one release ends it")
	TestKit.falsy(HeldActions.isHeld(state, "Block"), "no longer held")
end

suite["two owners: only the first press and the last release send"] = function()
	local state = HeldActions.new()
	TestKit.truthy(HeldActions.press(state, "Charge", "finger1"), "first finger")
	TestKit.falsy(HeldActions.press(state, "Charge", "finger2"), "second finger")
	TestKit.falsy(
		HeldActions.release(state, "Charge", "finger1"),
		"first lifts, second still holds"
	)
	TestKit.truthy(HeldActions.isHeld(state, "Charge"), "still held")
	TestKit.truthy(HeldActions.release(state, "Charge", "finger2"), "last lifts")
	TestKit.falsy(HeldActions.isHeld(state, "Charge"), "released")
end

suite["a release nobody pressed sends nothing, and a stranger cannot end another owner's hold"] = function()
	local state = HeldActions.new()
	TestKit.falsy(HeldActions.release(state, "Block", "a"), "never pressed")
	HeldActions.press(state, "Block", "a")
	TestKit.falsy(HeldActions.release(state, "Block", "b"), "b never held it")
	TestKit.truthy(HeldActions.isHeld(state, "Block"), "a still holds it")
	TestKit.falsy(HeldActions.release(state, "Dash", "a"), "a holds Block, not Dash")
end

suite["actions are independent"] = function()
	local state = HeldActions.new()
	TestKit.truthy(HeldActions.press(state, "Block", "a"), "Block")
	TestKit.truthy(HeldActions.press(state, "Charge", "a"), "Charge by the same owner")
	TestKit.truthy(HeldActions.release(state, "Block", "a"), "Block ends")
	TestKit.truthy(HeldActions.isHeld(state, "Charge"), "Charge unaffected")
end

suite["releasing an owner ends exactly what no one else holds"] = function()
	local state = HeldActions.new()
	HeldActions.press(state, "Block", "button")
	HeldActions.press(state, "Charge", "button")
	HeldActions.press(state, "Charge", "other")
	local ended = HeldActions.releaseOwner(state, "button")
	TestKit.equal(#ended, 1, "one action ended")
	TestKit.equal(ended[1], "Block", "Block ended, Charge is still held by the other")
	TestKit.truthy(HeldActions.isHeld(state, "Charge"), "Charge held")
	TestKit.equal(#HeldActions.releaseOwner(state, "button"), 0, "a second call ends nothing")
	TestKit.equal(#HeldActions.releaseOwner(state, "nobody"), 0, "an owner holding nothing")
end

suite["release all returns each held action once and clears the state"] = function()
	local state = HeldActions.new()
	HeldActions.press(state, "Charge", "a")
	HeldActions.press(state, "Charge", "b")
	HeldActions.press(state, "Block", "a")
	local ended = HeldActions.releaseAll(state)
	TestKit.equal(#ended, 2, "two actions")
	TestKit.equal(ended[1], "Block")
	TestKit.equal(ended[2], "Charge")
	TestKit.equal(#HeldActions.releaseAll(state), 0, "nothing left")
	TestKit.falsy(HeldActions.isHeld(state, "Block"), "Block")
	-- A late release from an owner that was let go sends nothing.
	TestKit.falsy(HeldActions.release(state, "Block", "a"), "late release")
	-- And a fresh press starts again.
	TestKit.truthy(HeldActions.press(state, "Block", "a"), "press after release all")
end

suite["a button object can be an owner"] = function()
	local state = HeldActions.new()
	local button = {}
	TestKit.truthy(HeldActions.press(state, "Dash", button), "press")
	TestKit.truthy(HeldActions.release(state, "Dash", button), "release")
end

return suite
