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
	-- The departing owner is gone from the shared action too: the other's release ends it.
	TestKit.truthy(HeldActions.release(state, "Charge", "other"), "the other lets go last")
	TestKit.falsy(HeldActions.isHeld(state, "Charge"), "Charge is not stuck")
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

suite["a key and a button holding one action release it only when both let go"] = function()
	local state = HeldActions.new()
	local key = {} -- stands for an InputObject
	local button = {}
	-- The key's press is reported by the caller whatever this says; the button's is swallowed.
	HeldActions.press(state, "Block", key)
	TestKit.falsy(HeldActions.press(state, "Block", button), "the button joins a block already up")
	TestKit.falsy(HeldActions.release(state, "Block", key), "the key lets go first: still held")
	TestKit.truthy(HeldActions.isHeld(state, "Block"), "the button holds it")
	TestKit.truthy(HeldActions.release(state, "Block", button), "the button lets go last")
	-- And the other way round.
	HeldActions.press(state, "Block", button)
	HeldActions.press(state, "Block", key)
	TestKit.falsy(HeldActions.release(state, "Block", button), "the button first")
	TestKit.truthy(HeldActions.release(state, "Block", key), "the key last")
	-- Losing focus with both held releases the action once.
	HeldActions.press(state, "Block", key)
	HeldActions.press(state, "Block", button)
	TestKit.equal(#HeldActions.releaseAll(state), 1, "one release for two holders")
end

suite["a button object can be an owner"] = function()
	local state = HeldActions.new()
	local button = {}
	TestKit.truthy(HeldActions.press(state, "Dash", button), "press")
	TestKit.truthy(HeldActions.release(state, "Dash", button), "release")
end

return suite
