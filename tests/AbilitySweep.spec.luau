--!strict
local AbilitySweep = require("../src/shared/AbilitySweep")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local ORIGIN: AbilitySweep.Vec = { x = 0, y = 0, z = 0 }
local FORWARD: AbilitySweep.Vec = { x = 0, y = 0, z = -1 }
local BODY: AbilitySweep.Body = { widthStuds = 6, bodyRadiusStuds = 1.5, heightStuds = 5 }
local WHOLE: AbilitySweep.Slice = { fromStuds = 0, toStuds = 30, afterSeconds = 0.5 }

local function at(
	id: number,
	x: number,
	z: number,
	y: number?,
	alive: boolean?
): AbilitySweep.Target
	return { id = id, position = { x = x, y = y or 0, z = z }, alive = alive ~= false }
end

local function ids(list: { number }): string
	return table.concat(list, ",")
end

local function pick(
	shape: "Projectile" | "Wave",
	targets: { AbilitySweep.Target },
	hit: { [number]: boolean }?
): { number }
	return AbilitySweep.pick(shape, ORIGIN, FORWARD, WHOLE, BODY, targets, hit or {}, 0)
end

suite["a Strike is one check of its whole reach, at once; nothing to reach gives nothing"] = function()
	local strike = AbilitySweep.strike(6)
	TestKit.equal(#strike, 1, "one check")
	TestKit.equal(strike[1].fromStuds, 0, "from the caster")
	TestKit.equal(strike[1].toStuds, 6, "to the reach")
	TestKit.equal(strike[1].afterSeconds, 0, "at once")
	TestKit.equal(#AbilitySweep.strike(0), 0, "a wall right ahead")
	TestKit.equal(#AbilitySweep.strike(0 / 0), 0, "NaN")
	TestKit.equal(#AbilitySweep.strike(math.huge), 0, "infinite")
	-- Like a Wave, a Strike reaches everyone in it, nearest first.
	local reached = AbilitySweep.pick(
		"Strike",
		ORIGIN,
		FORWARD,
		strike[1],
		BODY,
		{ at(2, 0, -5), at(1, 1, -2), at(3, 0, -8) },
		{},
		0
	)
	TestKit.equal(ids(reached), "1,2", "both in reach, the one past it not")
	local function strikePick(targets: { any }, hit: { [number]: boolean }?): string
		return ids(
			AbilitySweep.pick("Strike", ORIGIN, FORWARD, strike[1], BODY, targets, hit or {}, 0)
		)
	end
	TestKit.equal(strikePick({ at(1, 0, 3) }), "", "behind the caster")
	TestKit.equal(strikePick({ at(1, 0, -6) }), "1", "exactly at the reach")
	TestKit.equal(strikePick({ at(1, 0, -6.1) }), "", "just past the reach")
	TestKit.equal(
		strikePick({ at(1, 0, -2), at(2, 0, -3) }, { [1] = true }),
		"2",
		"one already hit is skipped"
	)
end

suite["plan cuts the range into equal slices, each checked when its far end arrives"] = function()
	local plan = AbilitySweep.plan(40, 80, 2)
	TestKit.equal(#plan, 2, "two slices")
	TestKit.equal(plan[1].fromStuds, 0, "first from")
	TestKit.equal(plan[1].toStuds, 20, "first to")
	TestKit.equal(plan[1].afterSeconds, 0.25, "first moment")
	TestKit.equal(plan[2].fromStuds, 20, "second from")
	TestKit.equal(plan[2].toStuds, 40, "second to")
	TestKit.equal(plan[2].afterSeconds, 0.5, "second moment")
end

suite["a wall that shortens the range shortens the plan, and nothing to travel is no plan"] = function()
	local plan = AbilitySweep.plan(10, 80, 2)
	TestKit.equal(plan[2].toStuds, 10, "ends at the wall")
	TestKit.equal(plan[2].afterSeconds, 0.125, "and arrives sooner")
	TestKit.equal(#AbilitySweep.plan(0, 80, 2), 0, "zero range")
	TestKit.equal(#AbilitySweep.plan(-1, 80, 2), 0, "negative range")
	TestKit.equal(#AbilitySweep.plan(10, 0, 2), 0, "zero speed")
	TestKit.equal(#AbilitySweep.plan(0 / 0, 80, 2), 0, "NaN range")
	TestKit.equal(#AbilitySweep.plan(math.huge, 80, 2), 0, "infinite range")
	TestKit.equal(#AbilitySweep.plan(10, 80, 0), 0, "no slices")
end

suite["a target in the lane is reached, one outside it is not"] = function()
	TestKit.equal(ids(pick("Wave", { at(1, 0, -10) })), "1", "dead ahead")
	TestKit.equal(ids(pick("Wave", { at(1, 4.5, -10) })), "1", "at the edge: 3 + 1.5")
	TestKit.equal(ids(pick("Wave", { at(1, 4.6, -10) })), "", "just outside")
	TestKit.equal(ids(pick("Wave", { at(1, -4.5, -10) })), "1", "the other side")
	TestKit.equal(ids(pick("Wave", { at(1, 0, 5) })), "", "behind the launch point")
	TestKit.equal(ids(pick("Wave", { at(1, 0, -30.1) })), "", "past the end")
end

suite["height limits the lane"] = function()
	TestKit.equal(ids(pick("Wave", { at(1, 0, -10, 5) })), "1", "5 up")
	TestKit.equal(ids(pick("Wave", { at(1, 0, -10, 5.1) })), "", "just too high")
	TestKit.equal(ids(pick("Wave", { at(1, 0, -10, -5.1) })), "", "just too low")
end

suite["a slice reaches only its own part of the path"] = function()
	local plan = AbilitySweep.plan(30, 60, 2)
	local targets = { at(1, 0, -5), at(2, 0, -25) }
	TestKit.equal(
		ids(AbilitySweep.pick("Wave", ORIGIN, FORWARD, plan[1], BODY, targets, {}, 0)),
		"1",
		"first slice"
	)
	TestKit.equal(
		ids(AbilitySweep.pick("Wave", ORIGIN, FORWARD, plan[2], BODY, targets, {}, 0)),
		"2",
		"second slice"
	)
end

suite["the boundary between slices belongs to the slice that ends there, and to the next one too"] = function()
	local plan = AbilitySweep.plan(30, 60, 2)
	local on = { at(1, 0, -15) }
	TestKit.equal(
		ids(AbilitySweep.pick("Wave", ORIGIN, FORWARD, plan[1], BODY, on, {}, 0)),
		"1",
		"first"
	)
	TestKit.equal(
		ids(AbilitySweep.pick("Wave", ORIGIN, FORWARD, plan[2], BODY, on, { [1] = true }, 0)),
		"",
		"not twice"
	)
end

suite["a Wave reaches everyone once, nearest first, and skips those already hit"] = function()
	local targets = { at(3, 0, -20), at(1, 0, -5), at(2, 2, -10) }
	TestKit.equal(ids(pick("Wave", targets)), "1,2,3", "all, in order along the path")
	TestKit.equal(ids(pick("Wave", targets, { [2] = true })), "1,3", "one already hit")
end

suite["a Projectile reaches only the nearest"] = function()
	local targets = { at(3, 0, -20), at(1, 0, -5), at(2, 2, -10) }
	TestKit.equal(ids(pick("Projectile", targets)), "1", "the nearest")
	TestKit.equal(ids(pick("Projectile", { at(3, 0, -20), at(2, 2, -10) })), "2", "the next one")
end

suite["equal distance goes to the lower id, whatever the order"] = function()
	TestKit.equal(ids(pick("Projectile", { at(9, 2, -10), at(4, -2, -10) })), "4", "order A")
	TestKit.equal(ids(pick("Projectile", { at(4, -2, -10), at(9, 2, -10) })), "4", "order B")
end

suite["the launcher and the dead are never reached"] = function()
	TestKit.equal(ids(pick("Wave", { at(0, 0, -5) })), "", "the launcher")
	TestKit.equal(ids(pick("Wave", { at(1, 0, -5, 0, false) })), "", "the dead")
	TestKit.equal(
		ids(pick("Wave", { at(1, 0, -5, 0, false), at(2, 0, -8) })),
		"2",
		"the next living one"
	)
end

suite["a broken position is never reached"] = function()
	TestKit.equal(ids(pick("Wave", { at(1, 0 / 0, -5) })), "", "NaN x")
	TestKit.equal(ids(pick("Wave", { at(1, 0, 0 / 0) })), "", "NaN z")
	TestKit.equal(ids(pick("Wave", { at(1, 0, -5, 0 / 0) })), "", "NaN y")
	TestKit.equal(ids(pick("Wave", { at(1, math.huge, -5) })), "", "infinite x")
end

suite["a direction that is not along z works the same"] = function()
	local east: AbilitySweep.Vec = { x = 1, y = 0, z = 0 }
	local found = AbilitySweep.pick(
		"Wave",
		ORIGIN,
		east,
		WHOLE,
		BODY,
		{ at(1, 10, 3), at(2, 10, 6) },
		{},
		0
	)
	TestKit.equal(ids(found), "1", "3 off the line is in, 6 is out")
end

return suite
