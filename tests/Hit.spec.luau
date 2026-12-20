--!strict
local Hit = require("../src/shared/Hit")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local ORIGIN: Hit.Vec = { x = 0, y = 0, z = 0 }
-- Facing -Z, as a Roblox character does.
local FRONT: Hit.Vec = { x = 0, y = 0, z = -1 }
local WEDGE: Hit.Volume = { range = 6, halfAngleDegrees = 60, heightStuds = 5 }

local function at(id: number, x: number, y: number, z: number, alive: boolean?): Hit.Target
	return { id = id, position = { x = x, y = y, z = z }, alive = alive ~= false }
end

local function select(targets: { Hit.Target }, maxTargets: number?, volume: Hit.Volume?): { number }
	return Hit.select(ORIGIN, FRONT, targets, volume or WEDGE, maxTargets or 10, 0)
end

local function same(actual: { number }, expected: { number }, message: string)
	TestKit.equal(table.concat(actual, ","), table.concat(expected, ","), message)
end

suite["a target in front and in range is hit"] = function()
	same(select({ at(1, 0, 0, -4) }), { 1 }, "in front")
end

suite["behind, beside and out of range are missed"] = function()
	same(select({ at(1, 0, 0, 4) }), {}, "behind")
	same(select({ at(1, 5, 0, 0) }), {}, "directly to the side (90 degrees)")
	same(select({ at(1, 0, 0, -7) }), {}, "in front but too far")
end

suite["the range edge is inclusive"] = function()
	same(select({ at(1, 0, 0, -6) }), { 1 }, "exactly at range")
	same(select({ at(1, 0, 0, -6.001) }), {}, "just beyond")
end

suite["the angle edge is inclusive"] = function()
	-- 60 degrees off the facing, at distance 4: x = 4 sin 60, z = -4 cos 60.
	local s, c = math.sin(math.rad(60)), math.cos(math.rad(60))
	same(select({ at(1, 4 * s, 0, -4 * c) }), { 1 }, "exactly on the edge")
	local s2, c2 = math.sin(math.rad(61)), math.cos(math.rad(61))
	same(select({ at(1, 4 * s2, 0, -4 * c2) }), {}, "one degree outside")
	local s3, c3 = math.sin(math.rad(59)), math.cos(math.rad(59))
	same(select({ at(1, -4 * s3, 0, -4 * c3) }), { 1 }, "the other side, one degree inside")
end

suite["a target exactly on the edge is hit at every angle and distance (floating-point safe)"] = function()
	for degrees = 5, 175, 5 do
		for _, distance in { 0.5, 1, 2.7, 3.7, 5.9, 6 } do
			local s, c = math.sin(math.rad(degrees)), math.cos(math.rad(degrees))
			local volume: Hit.Volume = { range = 6, halfAngleDegrees = degrees, heightStuds = 5 }
			-- Facing -Z; the target sits `degrees` off to the right.
			same(
				Hit.select(ORIGIN, FRONT, { at(1, distance * s, 0, -distance * c) }, volume, 5, 0),
				{ 1 },
				degrees .. " degrees at " .. distance
			)
		end
	end
end

suite["height is a separate tolerance"] = function()
	same(select({ at(1, 0, 5, -3) }), { 1 }, "exactly at the height tolerance")
	same(select({ at(1, 0, 5.01, -3) }), {}, "above")
	same(select({ at(1, 0, -5.01, -3) }), {}, "below")
	-- Height does not count toward range or angle: straight above and in front still hits.
	same(select({ at(1, 0, 4, -5.9) }), { 1 }, "range is measured on the ground plane")
end

suite["a target on top of the attacker counts as in front"] = function()
	same(select({ at(1, 0, 0, 0) }), { 1 }, "overlapping")
	same(select({ at(1, 0.0000001, 0, 0) }), { 1 }, "overlapping within epsilon")
end

suite["the attacker, the dead and malformed positions are ignored"] = function()
	same(
		select({ at(0, 0, 0, -2), at(1, 0, 0, -3, false), at(2, 0, 0, -4) }),
		{ 2 },
		"self and dead"
	)
	same(
		select({
			at(1, 0 / 0, 0, -3),
			at(2, math.huge, 0, -3),
			at(3, 0, -math.huge, -3),
			at(4, 0, 0, -3),
		}),
		{ 4 },
		"NaN and infinite coordinates"
	)
end

suite["a duplicated id is hit once"] = function()
	same(select({ at(1, 0, 0, -3), at(1, 0, 0, -3), at(2, 0, 0, -4) }), { 1, 2 }, "duplicates")
end

suite["targets are returned nearest first"] = function()
	-- Ids 4 and 9 are both sqrt(8) away, mirrored; 3 is nearer and 5 farther.
	local targets = { at(5, 0, 0, -5), at(3, 0, 0, -2), at(9, 2, 0, -2), at(4, -2, 0, -2) }
	same(select(targets, 10), { 3, 4, 9, 5 }, "nearest first, equal distances by id")
end

suite["ties at the same distance break by id, and the cap keeps the nearest"] = function()
	local targets = { at(9, 0, 0, -3), at(2, 0, 0, -3), at(5, 0, 0, -3), at(7, 0, 0, -1) }
	same(select(targets, 10), { 7, 2, 5, 9 }, "nearest first, ties by id")
	same(select(targets, 2), { 7, 2 }, "capped at two")
	same(select(targets, 1), { 7 }, "capped at one")
end

suite["the result does not depend on the order of the input"] = function()
	local a = { at(1, 0, 0, -3), at(2, 1, 0, -3), at(3, -1, 0, -2), at(4, 0, 0, -5) }
	local b = { a[4], a[2], a[1], a[3] }
	same(select(a), select(b), "reordered input")
end

suite["facing is read on the ground plane; no facing means no hit"] = function()
	local tilted: Hit.Vec = { x = 0, y = 0.8, z = -0.2 } -- looking mostly up, slightly forward
	same(
		Hit.select(ORIGIN, tilted, { at(1, 0, 0, -3) }, WEDGE, 5, 0),
		{ 1 },
		"the vertical part is ignored"
	)
	same(
		Hit.select(ORIGIN, { x = 0, y = 1, z = 0 }, { at(1, 0, 0, -3) }, WEDGE, 5, 0),
		{},
		"looking straight up"
	)
	same(
		Hit.select(ORIGIN, { x = 0, y = 0, z = 0 }, { at(1, 0, 0, -3) }, WEDGE, 5, 0),
		{},
		"zero vector"
	)
	same(
		Hit.select(ORIGIN, { x = 0 / 0, y = 0, z = -1 }, { at(1, 0, 0, -3) }, WEDGE, 5, 0),
		{},
		"NaN facing"
	)
	-- A facing that is not a unit vector works the same.
	same(
		Hit.select(ORIGIN, { x = 0, y = 0, z = -50 }, { at(1, 0, 0, -3) }, WEDGE, 5, 0),
		{ 1 },
		"long facing"
	)
end

suite["the wedge turns with the facing and the origin"] = function()
	local east: Hit.Vec = { x = 1, y = 0, z = 0 }
	same(
		Hit.select(ORIGIN, east, { at(1, 4, 0, 0), at(2, 0, 0, -4) }, WEDGE, 5, 0),
		{ 1 },
		"facing east"
	)
	local moved: Hit.Vec = { x = 100, y = 10, z = 100 }
	same(
		Hit.select(moved, FRONT, { at(1, 100, 10, 97), at(2, 0, 0, -4) }, WEDGE, 5, 0),
		{ 1 },
		"another origin"
	)
end

suite["a wide wedge reaches behind, a zero-height one needs the same level"] = function()
	same(
		select({ at(1, 0, 0, 3) }, 5, { range = 6, halfAngleDegrees = 180, heightStuds = 5 }),
		{ 1 },
		"180 degrees"
	)
	same(
		select({ at(1, 0, 0.1, -3) }, 5, { range = 6, halfAngleDegrees = 60, heightStuds = 0 }),
		{},
		"height 0"
	)
	same(
		select({ at(1, 0, 0, -3) }, 5, { range = 6, halfAngleDegrees = 60, heightStuds = 0 }),
		{ 1 },
		"same level"
	)
end

suite["bad arguments are programmer errors"] = function()
	TestKit.falsy(
		(pcall(Hit.select, { x = 0 / 0, y = 0, z = 0 }, FRONT, {}, WEDGE, 1, 0)),
		"NaN origin"
	)
	TestKit.falsy((pcall(Hit.select, ORIGIN, FRONT, {}, WEDGE, 0, 0)), "maxTargets 0")
end

suite["no targets, no hits"] = function()
	same(select({}), {}, "empty")
end

return suite
