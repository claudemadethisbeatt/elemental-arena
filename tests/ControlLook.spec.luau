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

local function state(pressed: boolean, lit: boolean, cooling: boolean, unavailable: boolean)
	return { pressed = pressed, lit = lit, cooling = cooling, unavailable = unavailable }
end

local IDLE = state(false, false, false, false)

suite["paint: the main button is the style gradient with an ink icon, the others wine with a ring"] = function()
	local main = ControlLook.paint("LightAttack", IDLE)
	TestKit.equal(main.fill, "Gradient", "main fill")
	TestKit.equal(main.ring, "None", "main ring")
	TestKit.equal(main.icon, "Ink", "main icon")
	for _, action in { "Block", "Dash", "Charge" } do
		local look = ControlLook.paint(action, IDLE)
		TestKit.equal(look.fill, "Surface", action .. " fill")
		TestKit.equal(look.ring, "Base", action .. " ring")
		TestKit.equal(look.icon, "Text", action .. " icon")
		TestKit.falsy(look.wide or look.pulse, action .. " is quiet at rest")
		TestKit.equal(look.fade + look.iconFade, 0, action .. " is not faded")
	end
end

suite["paint: a press brightens the fill and inks the icon"] = function()
	TestKit.equal(ControlLook.paint("LightAttack", state(true, false, false, false)).fill, "Bright")
	local block = ControlLook.paint("Block", state(true, false, false, false))
	TestKit.equal(block.fill, "Accent", "fill")
	TestKit.equal(block.icon, "Ink", "icon")
end

suite["paint: the state's own button gets a wide hot ring, Charge the energy ring and a pulse"] = function()
	local block = ControlLook.paint("Block", state(false, true, false, false))
	TestKit.equal(block.ring, "Hot", "block ring")
	TestKit.truthy(block.wide, "wide, not only a color")
	TestKit.falsy(block.pulse, "only charging pulses")
	for _, pressed in { false, true } do
		local charge = ControlLook.paint("Charge", state(pressed, true, false, false))
		TestKit.equal(charge.ring, "Energy", "charge ring, pressed " .. tostring(pressed))
		TestKit.equal(charge.icon, "Energy", "charge icon, pressed " .. tostring(pressed))
		TestKit.equal(charge.fill, "Surface", "the energy icon keeps its wine disc")
		TestKit.truthy(charge.pulse and charge.wide, "pulses, pressed " .. tostring(pressed))
	end
end

suite["paint: unavailable dims the disc and makes the icon fainter still"] = function()
	for _, action in { "LightAttack", "Block", "Dash", "Charge" } do
		local look = ControlLook.paint(action, state(false, false, false, true))
		TestKit.truthy(look.fade > 0, action .. " dimmed")
		TestKit.truthy(look.iconFade > look.fade, action .. " icon fainter than the disc")
	end
	local held = ControlLook.paint("Block", state(true, false, false, true))
	TestKit.equal(held.fade + held.iconFade, 0, "a press answers even when unavailable")
end

suite["paint: cooling fades the icon under the seconds and keeps the disc"] = function()
	local dash = ControlLook.paint("Dash", state(false, false, true, false))
	TestKit.equal(dash.iconFade, ControlLook.COOLING_ICON_FADE, "icon")
	TestKit.equal(dash.fade, 0, "disc")
	TestKit.equal(dash.fill, "Surface", "fill")
end

return suite
