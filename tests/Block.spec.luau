--!strict
-- Tests for src/shared/Block: the block's Fighter action, which hits it stops, and what it leaves of them.

local Block = require("../src/shared/Block")
local BlockData = require("../src/shared/Config/Block")
local Fighter = require("../src/shared/Fighter")
local LightCombo = require("../src/shared/LightCombo")
local LightComboData = require("../src/shared/Config/LightCombo")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local C = BlockData
local SPEC = Block.spec(C)

local function near(actual: number, expected: number, message: string)
	TestKit.truthy(
		math.abs(actual - expected) < 1e-9,
		message .. ": expected " .. expected .. ", got " .. actual
	)
end

-- Configuration ---------------------------------------------------------------------------------

suite["the shipped configuration is valid and frozen"] = function()
	Block.check(C)
	TestKit.truthy(table.isfrozen(C), "config")
	TestKit.truthy(C.damageMultiplier < 1, "a block that reduces nothing is no block")
end

suite["invalid configurations are rejected"] = function()
	local function rejects(field: string, value: any)
		local copy: any = table.clone(C)
		copy[field] = value
		TestKit.falsy((pcall(Block.check, copy)), field .. " = " .. tostring(value))
	end
	for _, field in { "halfAngleDegrees", "damageMultiplier", "maxHoldSeconds", "cooldownSeconds" } do
		rejects(field, 0 / 0)
		rejects(field, math.huge)
	end
	rejects("halfAngleDegrees", 0)
	rejects("halfAngleDegrees", 181)
	rejects("damageMultiplier", -0.1)
	rejects("damageMultiplier", 1.1)
	rejects("blocksStun", "yes")
	rejects("blocksStun", nil)
	rejects("maxHoldSeconds", 0)
	rejects("cooldownSeconds", -1)
	-- The edges that are allowed.
	for _, ok in
		{ { "damageMultiplier", 0 }, { "damageMultiplier", 1 }, { "halfAngleDegrees", 180 } }
	do
		local copy: any = table.clone(C)
		copy[ok[1]] = ok[2]
		Block.check(copy)
	end
end

-- The Fighter action ---------------------------------------------------------------------------------

suite["a block starts from Idle, holds, and returns straight to Idle"] = function()
	local f = Fighter.new(100)
	TestKit.truthy(Fighter.start(f, SPEC, 10), "raised")
	TestKit.equal(f.state, "Blocking")
	Fighter.update(f, 10 + C.maxHoldSeconds - 0.01)
	TestKit.equal(f.state, "Blocking", "held")
	Fighter.update(f, 10 + C.maxHoldSeconds)
	TestKit.equal(f.state, "Idle", "the longest hold ended it")
end

suite["releasing returns to Idle at once, and a second release does nothing"] = function()
	local f = Fighter.new(100)
	Fighter.start(f, SPEC, 0)
	TestKit.truthy(Fighter.release(f, 0.2))
	TestKit.equal(f.state, "Idle")
	TestKit.falsy(Fighter.release(f, 0.3))
end

suite["a tap cannot be repeated before the cooldown, counted from the press"] = function()
	local f = Fighter.new(100)
	Fighter.start(f, SPEC, 0)
	Fighter.release(f, 0.1)
	local ok, why = Fighter.canStart(f, SPEC, C.cooldownSeconds - 0.01)
	TestKit.falsy(ok, "too soon")
	TestKit.equal(why, "cooldown")
	TestKit.truthy(Fighter.start(f, SPEC, C.cooldownSeconds), "at the cooldown's end")
	-- A long hold has used the cooldown up: letting go and raising again is allowed at once.
	local g = Fighter.new(100)
	Fighter.start(g, SPEC, 0)
	Fighter.release(g, 3)
	TestKit.truthy(Fighter.start(g, SPEC, 3), "after a long hold")
end

suite["a block cannot be raised while attacking, dashing, recovering, stunned or dead"] = function()
	local function refused(label: string, prepare: (f: Fighter.Fighter) -> (), reason: string)
		local f = Fighter.new(100)
		prepare(f)
		local ok, why = Fighter.canStart(f, SPEC, 0.05)
		TestKit.falsy(ok, label)
		TestKit.equal(why, reason, label)
	end
	refused("attacking", function(f)
		Fighter.start(f, { state = "Attacking", activeSeconds = 1, recoverySeconds = 1 }, 0)
	end, "state")
	refused("dashing", function(f)
		Fighter.start(f, { state = "Dashing", activeSeconds = 1, recoverySeconds = 1 }, 0)
	end, "state")
	refused("recovering", function(f)
		Fighter.start(f, { state = "Attacking", activeSeconds = 0.01, recoverySeconds = 1 }, 0)
	end, "state")
	refused("stunned", function(f)
		Fighter.stun(f, 1, 0)
	end, "state")
	refused("dead", function(f)
		Fighter.kill(f)
	end, "dead")
end

suite["nothing starts while a block is held, but a stun breaks it"] = function()
	local f = Fighter.new(100)
	Fighter.start(f, SPEC, 0)
	local memory = LightCombo.new()
	local outcome, why = LightCombo.request(f, memory, LightComboData, 0.5)
	TestKit.equal(outcome, "refused", "no attack while blocking")
	TestKit.equal(why, "state")
	TestKit.truthy(Fighter.stun(f, 0.5, 1), "a guard break")
	TestKit.equal(f.state, "Stunned")
end

-- Which hits are blocked ----------------------------------------------------------------------------------

local ORIGIN = { x = 10, y = 3, z = 10 }
local FACING = { x = 0, y = 0, z = -1 }

local function blocks(attacker: Block.Vec, state: string?, facing: Block.Vec?): boolean
	return Block.blocks(state or "Blocking", ORIGIN, facing or FACING, attacker, C)
end

suite["a block stops hits from the front and not from behind or beside"] = function()
	TestKit.truthy(blocks({ x = 10, y = 3, z = 5 }), "in front")
	TestKit.truthy(blocks({ x = 12, y = 3, z = 6 }), "front and a little to one side")
	TestKit.falsy(blocks({ x = 10, y = 3, z = 15 }), "behind")
	TestKit.falsy(blocks({ x = 15, y = 3, z = 10 }), "beside, 90 degrees")
	TestKit.falsy(blocks({ x = 5, y = 3, z = 10 }), "beside, the other way")
	TestKit.falsy(blocks({ x = 15, y = 3, z = 12 }), "behind and to the side")
end

suite["the arc's edge is exact and its tolerance is only floating-point slack"] = function()
	for _, degrees in { 79, 79.9999, 80 } do
		local radians = math.rad(degrees)
		local attacker = { x = 10 + math.sin(radians) * 5, y = 3, z = 10 - math.cos(radians) * 5 }
		TestKit.truthy(blocks(attacker), degrees .. " degrees is inside")
	end
	for _, degrees in { 80.01, 81, 100 } do
		local radians = math.rad(degrees)
		local attacker = { x = 10 + math.sin(radians) * 5, y = 3, z = 10 - math.cos(radians) * 5 }
		TestKit.falsy(blocks(attacker), degrees .. " degrees is outside")
	end
end

suite["the arc's edge holds at any distance and facing despite rounding"] = function()
	-- Build attackers exactly on the edge from many distances and turns: the computed cosine can land a
	-- hair either side of cos(80 degrees), and only the tolerance keeps them inside.
	for turn = 0, 350, 10 do
		local facing = { x = math.sin(math.rad(turn)), y = 0, z = -math.cos(math.rad(turn)) }
		for _, side in { -1, 1 } do
			local edge = math.rad(turn + side * C.halfAngleDegrees)
			for distance = 1, 30, 0.37 do
				local attacker = {
					x = ORIGIN.x + math.sin(edge) * distance,
					y = 3,
					z = ORIGIN.z - math.cos(edge) * distance,
				}
				TestKit.truthy(
					blocks(attacker, nil, facing),
					"turn " .. turn .. ", side " .. side .. ", distance " .. distance
				)
			end
		end
	end
end

suite["a facing with no horizontal part has no front, however slight the lean"] = function()
	local ahead = { x = 10, y = 3, z = 5 }
	TestKit.falsy(blocks(ahead, nil, { x = 0, y = 1, z = -1e-7 }), "almost straight up")
	TestKit.falsy(blocks(ahead, nil, { x = 0, y = -1, z = -1e-7 }), "almost straight down")
	TestKit.truthy(
		blocks(ahead, nil, { x = 0, y = 1, z = -0.01 }),
		"a steep look still faces the way it leans"
	)
end

suite["the defender's facing decides the arc, not the world"] = function()
	local attacker = { x = 15, y = 3, z = 10 } -- east of the defender
	TestKit.falsy(blocks(attacker, nil, { x = 0, y = 0, z = -1 }), "facing north: east is the side")
	TestKit.truthy(blocks(attacker, nil, { x = 1, y = 0, z = 0 }), "facing east")
	TestKit.truthy(
		blocks(attacker, nil, { x = 0.7, y = 0.7, z = 0 }),
		"a tilted facing counts on the ground plane"
	)
	near(Block.mitigate(C, 10, 0), 10 * C.damageMultiplier, "unaffected by facing")
end

suite["height is ignored, as it is for the hit volume"] = function()
	TestKit.truthy(blocks({ x = 10, y = 30, z = 5 }), "above")
	TestKit.truthy(blocks({ x = 10, y = -30, z = 5 }), "below")
	-- A defender looking down or up (a tilted LookVector) still guards the same ground arc.
	local down = { x = 0, y = -0.7, z = -0.7 }
	TestKit.truthy(blocks({ x = 10, y = 30, z = 5 }, nil, down), "tilted down, attacker above")
	TestKit.truthy(blocks({ x = 10, y = -30, z = 5 }, nil, down), "tilted down, attacker below")
	TestKit.falsy(blocks({ x = 10, y = 30, z = 15 }, nil, down), "tilted down, attacker behind")
end

suite["only a Blocking fighter blocks"] = function()
	for _, state in
		{ "Idle", "Attacking", "Recovering", "Dashing", "Dodging", "Casting", "Stunned", "Dead" }
	do
		TestKit.falsy(blocks({ x = 10, y = 3, z = 5 }, state), state)
	end
end

suite["a hit from the same spot counts as in front, and broken numbers are never blocked"] = function()
	TestKit.truthy(blocks(ORIGIN), "same place")
	TestKit.truthy(blocks({ x = 10, y = 99, z = 10 }), "same ground position, other height")
	for label, attacker in
		{
			nan = { x = 0 / 0, y = 3, z = 5 },
			infinite = { x = 10, y = 3, z = -math.huge },
			nanHeight = { x = 10, y = 0 / 0, z = 5 },
		}
	do
		TestKit.falsy(blocks(attacker), label)
	end
	TestKit.falsy(
		blocks({ x = 10, y = 3, z = 5 }, nil, { x = 0, y = 1, z = 0 }),
		"facing straight up"
	)
	TestKit.falsy(blocks({ x = 10, y = 3, z = 5 }, nil, { x = 0 / 0, y = 0, z = 1 }), "NaN facing")
	TestKit.falsy(
		blocks({ x = 10, y = 3, z = 5 }, nil, { x = 0, y = math.huge, z = -1 }),
		"infinite facing"
	)
	TestKit.falsy(
		Block.blocks("Blocking", { x = 0 / 0, y = 0, z = 0 }, FACING, { x = 0, y = 0, z = -3 }, C),
		"NaN defender"
	)
end

-- What is left of a blocked hit ----------------------------------------------------------------------------

suite["a blocked hit keeps a fraction of its damage and, if configured, none of its stun"] = function()
	local damage, stun = Block.mitigate(C, 10, 0.5)
	near(damage, 10 * C.damageMultiplier, "damage")
	near(stun, if C.blocksStun then 0 else 0.5, "stun")
	local custom: any = table.clone(C)
	custom.damageMultiplier = 0
	custom.blocksStun = false
	damage, stun = Block.mitigate(custom, 10, 0.5)
	near(damage, 0, "a perfect block prevents the damage")
	near(stun, 0.5, "and leaves the stun when asked to")
	custom.damageMultiplier = 1
	damage, stun = Block.mitigate(custom, 10, 0.5)
	near(damage, 10, "a multiplier of 1 changes nothing")
	damage, stun = Block.mitigate(C, 0, 0)
	near(damage, 0, "no damage stays none")
	near(stun, 0, "no stun stays none")
end

return suite
