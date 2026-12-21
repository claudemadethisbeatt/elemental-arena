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

suite["noteCooldown: the total is what was left when ReadyAt first showed"] = function()
	local note = ControlLook.noteCooldown({}, 108, 100)
	TestKit.equal(note.readyAt, 108)
	TestKit.equal(note.total, 8)
	local later = ControlLook.noteCooldown(note, 108, 103)
	TestKit.equal(later.total, 8, "the same ReadyAt keeps its total as time passes")
	TestKit.equal(later, note, "and keeps the very same note")
	local again = ControlLook.noteCooldown(later, 120, 110)
	TestKit.equal(again.total, 10, "a new ReadyAt starts a new total")
	TestKit.equal(again.readyAt, 120)
end

suite["noteCooldown: absent or malformed ReadyAt forgets the note, so a new life starts from ready"] = function()
	local note = ControlLook.noteCooldown({}, 108, 100)
	for _, bad in { NAN, math.huge, -math.huge, "108", true, {} } do
		local forgotten = ControlLook.noteCooldown(note, bad, 101)
		TestKit.equal(forgotten.readyAt, nil, "ReadyAt " .. tostring(bad))
		TestKit.equal(forgotten.total, nil)
	end
	TestKit.equal(ControlLook.noteCooldown(note, nil, 101).readyAt, nil, "absent")
	-- The same ReadyAt on a new character (a respawn replays the old value) is noted afresh once it was forgotten.
	local after = ControlLook.noteCooldown(ControlLook.noteCooldown(note, nil, 101), 108, 102)
	TestKit.equal(after.total, 6)
end

suite["noteCooldown: a bad clock keeps the old note instead of inventing a total"] = function()
	local note = ControlLook.noteCooldown({}, 108, 100)
	TestKit.equal(ControlLook.noteCooldown(note, 120, NAN), note, "NaN now")
	TestKit.equal(
		ControlLook.noteCooldown({}, 120, math.huge).total,
		nil,
		"infinite now, no note yet"
	)
end

suite["the wipe: a fresh ReadyAt starts full and drains to ready, never from a default"] = function()
	local note = ControlLook.noteCooldown({}, 108, 100)
	TestKit.equal(HudFeed.cooldown(108, 100, note.total).fraction, 1, "just started")
	TestKit.equal(HudFeed.cooldown(108, 104, note.total).fraction, 0.5, "halfway")
	TestKit.truthy(HudFeed.cooldown(108, 108, note.total).ready, "done")
	local quiet = ControlLook.noteCooldown({}, nil, 100)
	TestKit.truthy(HudFeed.cooldown(nil, 100, quiet.total).ready, "absent is ready")
	-- A ReadyAt already in the past when first seen leaves no wipe.
	local past = ControlLook.noteCooldown({}, 90, 100)
	TestKit.truthy(HudFeed.cooldown(90, 100, past.total).ready, "past is ready")
end

return suite
