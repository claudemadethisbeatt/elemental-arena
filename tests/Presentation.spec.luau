--!strict
local Presentation = require("../src/shared/Presentation")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["every builder makes an event that checks out, frozen"] = function()
	local events = {
		Presentation.cast(7, "EmberBurst"),
		Presentation.interrupted(7, "EmberBurst"),
		Presentation.swing(7, 4),
		Presentation.dash(7, 0, -1),
		Presentation.launch(7, "EmberBurst", 1, 2, 3, 0, -1, 40),
		Presentation.hit(8, 7, "EmberBurst", 12, false),
		Presentation.hit(8, nil, nil, 6, true),
		Presentation.reaction("Steam", 8, 7, 1, 2, 3),
		Presentation.cloudStart(1, 7, 1, 2, 3, 5),
		Presentation.cloudRefresh(1, 5),
		Presentation.cloudEnd(1),
		Presentation.awakened(7),
	}
	for _, event in events do
		TestKit.truthy(Presentation.check(event), event.kind .. " fails its own check")
		TestKit.truthy(table.isfrozen(event), event.kind .. " is not frozen")
	end
end

suite["a builder refuses a broken value"] = function()
	TestKit.falsy((pcall(Presentation.hit, 8, 7, nil, 0 / 0, false)), "NaN amount")
	TestKit.falsy((pcall(Presentation.cast, 7, "")), "empty ability")
	TestKit.falsy((pcall(Presentation.launch, 7, "A", 1, 2, 3, 0, -1, math.huge)), "infinite range")
	TestKit.falsy((pcall(Presentation.swing, 7, 0 / 0)), "NaN stage")
	TestKit.falsy((pcall(Presentation.dash, 7, math.huge, 0)), "infinite direction")
	TestKit.falsy((pcall(Presentation.interrupted, 7, "")), "empty ability")
end

suite["swing, dash and interrupted events have exactly their fields"] = function()
	TestKit.truthy(Presentation.check({ kind = "Swing", who = 1, stage = 2 }), "swing")
	TestKit.truthy(Presentation.check({ kind = "Dash", who = 1, dx = 0.6, dz = -0.8 }), "dash")
	TestKit.truthy(
		Presentation.check({ kind = "Interrupted", who = 1, ability = "A" }),
		"interrupted"
	)
	TestKit.falsy(Presentation.check({ kind = "Swing", who = 1 }), "swing without a stage")
	TestKit.falsy(Presentation.check({ kind = "Swing", who = 1, stage = "2" }), "stage is a number")
	TestKit.falsy(
		Presentation.check({ kind = "Swing", who = 1, stage = 2, dx = 1 }),
		"swing with a dash field"
	)
	TestKit.falsy(Presentation.check({ kind = "Dash", who = 1, dx = 1 }), "dash without dz")
	TestKit.falsy(Presentation.check({ kind = "Dash", who = 1, dx = 1, dz = 0 / 0 }), "NaN dz")
	TestKit.falsy(
		Presentation.check({ kind = "Dash", who = 1, dx = 1, dz = 0, stage = 1 }),
		"dash with a stage"
	)
	TestKit.falsy(
		Presentation.check({ kind = "Interrupted", who = 1 }),
		"interrupted without an ability"
	)
	TestKit.falsy(
		Presentation.check({ kind = "Interrupted", who = 1, ability = "A", by = 2 }),
		"interrupted with a by"
	)
end

suite["check refuses what is not an event"] = function()
	local good = { kind = "CloudEnd", id = 1 }
	TestKit.truthy(Presentation.check(good), "baseline")
	TestKit.falsy(Presentation.check(nil), "nil")
	TestKit.falsy(Presentation.check("CloudEnd"), "string")
	TestKit.falsy(Presentation.check({}), "no kind")
	TestKit.falsy(Presentation.check({ kind = "Nope", id = 1 }), "unknown kind")
	TestKit.falsy(Presentation.check({ kind = "CloudEnd" }), "missing id")
	TestKit.falsy(Presentation.check({ kind = "CloudEnd", id = 1, extra = 1 }), "unknown key")
	TestKit.falsy(Presentation.check({ kind = "CloudEnd", id = "1" }), "wrong type")
	TestKit.falsy(Presentation.check({ kind = "CloudEnd", id = 0 / 0 }), "NaN")
	TestKit.falsy(Presentation.check({ kind = "CloudEnd", id = 1, [1] = 2 }), "array key")
	TestKit.falsy(
		Presentation.check({ kind = "Hit", who = 1, amount = 5, blocked = 1 }),
		"blocked must be a boolean"
	)
	TestKit.falsy(
		Presentation.check({ kind = "Hit", who = 1, amount = 5, blocked = false, by = math.huge }),
		"infinite by"
	)
	TestKit.falsy(
		Presentation.check({ kind = "Cast", who = 1, ability = 5 }),
		"ability must be a string"
	)
	TestKit.falsy(
		Presentation.check({ kind = "Cast", who = 1, ability = "A", x = 1 }),
		"a field of another kind"
	)
end

suite["attribute names"] = function()
	TestKit.equal(Presentation.readyAttribute(2), "CombatAbility2ReadyAt", "ready")
	TestKit.equal(Presentation.statusAttribute("Burning"), "CombatStatusBurningUntil", "status")
	TestKit.equal(Presentation.styleAttribute(), "CombatStyle", "style")
	TestKit.equal(Presentation.dashReadyAttribute(), "CombatDashReadyAt", "dash")
	TestKit.equal(Presentation.blockReadyAttribute(), "CombatBlockReadyAt", "block")
end

suite["after rounds to the millisecond"] = function()
	TestKit.equal(Presentation.after(100.0004, 6), 106, "down")
	TestKit.equal(Presentation.after(100.0006, 6), 106.001, "up")
end

suite["a status keeps its time while its end does not change, and clears with nil"] = function()
	local cache: Presentation.Cache = {}
	local first = Presentation.statusUntil(cache, "Burning", 13, 10, 500)
	TestKit.equal(first, 503, "end 3 s from now")
	TestKit.equal(
		Presentation.statusUntil(cache, "Burning", 13, 11, 777),
		503,
		"same end: same value"
	)
	TestKit.equal(
		Presentation.statusUntil(cache, "Burning", 14, 11, 502),
		505,
		"refreshed: new value"
	)
	TestKit.equal(Presentation.statusUntil(cache, "Soaked", 12, 11, 502), 503, "kinds are separate")
	TestKit.equal(Presentation.statusUntil(cache, "Burning", nil, 12, 503), nil, "cleared")
	TestKit.equal(
		Presentation.statusUntil(cache, "Burning", 14, 12, 504),
		506,
		"starts again from the new reading"
	)
end

return suite
