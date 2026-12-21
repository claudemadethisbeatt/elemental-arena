--!strict
local CombatState = require("../src/shared/CombatState")
local ControlLook = require("../src/shared/ControlLook")
local EnergyConfig = require("../src/shared/Config/Energy")
local HudFeed = require("../src/shared/HudFeed")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local NAN = 0 / 0

suite["lit: each held or timed action lights its own button and no other"] = function()
	local lights = {
		LightAttack = "Attacking",
		Block = "Blocking",
		Dash = "Dashing",
		Charge = "Charging",
	}
	for action, lighting in lights do
		for state in CombatState.TRANSITIONS do
			TestKit.equal(
				ControlLook.lit(action, state),
				state == lighting,
				action .. " while " .. state
			)
		end
	end
end

suite["lit: an unknown action, an unknown or missing state, or a non-string lights nothing"] = function()
	TestKit.falsy(ControlLook.lit("Jump", "Attacking"), "unknown action")
	TestKit.falsy(ControlLook.lit("Awaken", "Casting"), "an action with no button")
	TestKit.falsy(ControlLook.lit("Block", "Floating"), "unknown state")
	TestKit.falsy(ControlLook.lit("Block", ""), "empty state")
	TestKit.falsy(ControlLook.lit("Block", nil), "no state yet")
	TestKit.falsy(ControlLook.lit("", nil), "no action, no state: nil must not equal nil")
	for _, bad in { NAN, 1, true, {} } do
		TestKit.falsy(ControlLook.lit("Block", bad), "state " .. tostring(bad))
	end
end

suite["dimmed: only a Charge button, only on full energy"] = function()
	TestKit.truthy(ControlLook.dimmed("Charge", 1), "full")
	TestKit.truthy(ControlLook.dimmed("Charge", 1.5), "above full")
	TestKit.falsy(ControlLook.dimmed("Charge", 0.99), "almost full still charges")
	TestKit.falsy(ControlLook.dimmed("Charge", 0), "empty")
	for _, action in { "LightAttack", "Block", "Dash" } do
		TestKit.falsy(ControlLook.dimmed(action, 1), action .. " is never dimmed by energy")
	end
end

suite["dimmed: a missing or malformed fraction is not dimmed"] = function()
	for _, bad in { NAN, math.huge, -math.huge, "1", true, {} } do
		TestKit.falsy(ControlLook.dimmed("Charge", bad), "fraction " .. tostring(bad))
	end
	TestKit.falsy(ControlLook.dimmed("Charge", nil), "nil")
end

suite["dimmed: the energy the HUD shows reaches 1 exactly at the maximum"] = function()
	-- HudFeed.energy is what the widget passes in: full energy must read as fraction 1, not 0.9999.
	local full = HudFeed.energy(EnergyConfig.max, 0, nil, 0)
	TestKit.truthy(ControlLook.dimmed("Charge", full.fraction), "full energy dims Charge")
	TestKit.falsy(
		ControlLook.dimmed("Charge", HudFeed.energy(nil, nil, nil, 0).fraction),
		"unpublished"
	)
end

suite["unavailable: dead dims every button, full energy dims only Charge"] = function()
	for _, action in { "LightAttack", "Block", "Dash", "Charge" } do
		TestKit.truthy(ControlLook.unavailable(action, "Dead", 0), action .. " while dead")
		TestKit.falsy(ControlLook.unavailable(action, "Idle", 0), action .. " while idle")
		TestKit.equal(
			ControlLook.unavailable(action, "Idle", 1),
			action == "Charge",
			action .. " at full energy"
		)
	end
end

suite["unavailable: a missing or malformed state is available"] = function()
	for _, bad in { NAN, 1, true, {}, "dead", "" } do
		TestKit.falsy(ControlLook.unavailable("Block", bad, 0), "state " .. tostring(bad))
	end
	TestKit.falsy(ControlLook.unavailable("Block", nil, nil), "nothing published")
end

suite["tenths: rounded up, never 0 while time is left, 0 when ready or malformed"] = function()
	TestKit.equal(ControlLook.tenths(1.3), 13, "float noise does not add a tenth")
	TestKit.equal(ControlLook.tenths(1.21), 13, "rounded up")
	TestKit.equal(ControlLook.tenths(0.01), 1, "the last moment still shows")
	TestKit.equal(ControlLook.tenths(1e-12), 1, "any time left shows")
	TestKit.equal(ControlLook.tenths(0), 0, "ready")
	TestKit.equal(ControlLook.tenths(-2), 0, "past")
	for _, bad in { NAN, math.huge, -math.huge, "1", true, {} } do
		TestKit.equal(ControlLook.tenths(bad), 0, "remaining " .. tostring(bad))
	end
	TestKit.equal(ControlLook.tenths(nil), 0, "nil")
end

suite["secondsText: one decimal while cooling, nothing when ready"] = function()
	TestKit.equal(ControlLook.secondsText(13), "1.3")
	TestKit.equal(ControlLook.secondsText(1), "0.1")
	TestKit.equal(ControlLook.secondsText(40), "4.0")
	TestKit.equal(ControlLook.secondsText(0), "")
	TestKit.equal(ControlLook.secondsText(-1), "")
end

suite["the number follows the published cooldown down to ready"] = function()
	-- HudFeed.secondsLeft is what the widget passes in.
	TestKit.equal(ControlLook.secondsText(ControlLook.tenths(HudFeed.secondsLeft(108, 100))), "8.0")
	TestKit.equal(
		ControlLook.secondsText(ControlLook.tenths(HudFeed.secondsLeft(108, 107.95))),
		"0.1"
	)
	TestKit.equal(ControlLook.secondsText(ControlLook.tenths(HudFeed.secondsLeft(108, 108))), "")
	TestKit.equal(ControlLook.secondsText(ControlLook.tenths(HudFeed.secondsLeft(nil, 100))), "")
end

return suite
