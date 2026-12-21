--!strict
local Contract = require("../src/shared/Net/Contract")
local MeleeRules = require("../src/shared/MeleeRules")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local ORIGIN = { x = 0, y = 0, z = 0 }

local function target(id: any, x: number, y: number, z: number): MeleeRules.Candidate
	return { id = id, x = x, y = y, z = z }
end

-- the attacker faces -Z, like an R15 character
local function pick(stage: number, candidates: { MeleeRules.Candidate })
	return MeleeRules.pickTargets(ORIGIN, 0, -1, stage, candidates)
end

suite["a target straight ahead inside reach is hit, with the push pointing away from the attacker"] = function()
	local hits = pick(1, { target("dummy", 0, 0, -5) })
	TestKit.equal(#hits, 1)
	TestKit.equal(hits[1].id, "dummy")
	TestKit.truthy(math.abs(hits[1].dirZ + 1) < 1e-6, "push direction should be -Z")
end

suite["a target beyond reach plus slack is a miss, and one just inside the slack still lands"] = function()
	local stage = MeleeRules.stage(1)
	local reach = stage.range + MeleeRules.REACH_SLACK + MeleeRules.TARGET_RADIUS
	TestKit.equal(#pick(1, { target("far", 0, 0, -(reach + 0.5)) }), 0, "past reach")
	TestKit.equal(#pick(1, { target("edge", 0, 0, -(reach - 0.2)) }), 1, "inside the slack")
end

suite["targets behind the attacker or far off to the side are missed; the cone is wide but finite"] = function()
	TestKit.equal(#pick(1, { target("behind", 0, 0, 5) }), 0, "behind")
	TestKit.equal(#pick(1, { target("side", 5, 0, 0) }), 0, "90 degrees off")
	TestKit.equal(#pick(1, { target("diag", 3.5, 0, -3.5) }), 1, "45 degrees off is generous")
end

suite["a target standing inside the attacker is hit from any facing"] = function()
	TestKit.equal(#pick(1, { target("overlap", 0.5, 0, 0.5) }), 1)
end

suite["height difference beyond the tolerance is a miss"] = function()
	TestKit.equal(#pick(1, { target("above", 0, MeleeRules.VERTICAL_TOLERANCE + 1, -4) }), 0)
	TestKit.equal(#pick(1, { target("step", 0, 2, -4) }), 1)
end

suite["stages 1-3 hit only the nearest target; the finisher hits up to three, nearest first"] = function()
	local crowd = {
		target("c", 0, 0, -6),
		target("a", 0, 0, -3),
		target("b", 1, 0, -4),
		target("d", 0, 0, -5),
	}
	local single = pick(1, crowd)
	TestKit.equal(#single, 1)
	TestKit.equal(single[1].id, "a")
	local finisher = pick(4, crowd)
	TestKit.equal(#finisher, 3)
	TestKit.equal(finisher[1].id, "a")
	TestKit.equal(finisher[2].id, "b")
end

suite["malformed input never errors and never hits: zero facing, NaN positions"] = function()
	TestKit.equal(
		#MeleeRules.pickTargets(ORIGIN, 0, 0, 1, { target("x", 0, 0, -3) }),
		0,
		"zero look"
	)
	TestKit.equal(#pick(1, { target("nan", 0 / 0, 0, -3) }), 0, "NaN x")
	TestKit.equal(#pick(1, { target("inf", 0, 0, -math.huge) }), 0, "infinite z")
	TestKit.equal(
		#pick(99, { target("a", 0, 0, -3) }),
		1,
		"an out-of-range stage clamps to the finisher"
	)
end

suite["the combo advances 1-2-3-4, wraps after the finisher and resets after a pause"] = function()
	TestKit.equal(MeleeRules.nextStage(nil, nil), 1)
	TestKit.equal(MeleeRules.nextStage(1, 0.3), 2)
	TestKit.equal(MeleeRules.nextStage(2, 0.3), 3)
	TestKit.equal(MeleeRules.nextStage(3, 0.3), 4)
	TestKit.equal(MeleeRules.nextStage(4, 0.3), 1, "finisher wraps")
	TestKit.equal(MeleeRules.nextStage(3, MeleeRules.COMBO_RESET_SECONDS + 0.01), 1, "too slow")
	TestKit.equal(MeleeRules.nextStage(2, -1), 1, "a clock that ran backwards")
	TestKit.equal(MeleeRules.nextStage(2, 0 / 0), 1, "NaN clock")
end

suite["every stage has positive damage and the finisher is the heaviest, with the longest reach"] = function()
	local previous = 0
	for i = 1, MeleeRules.STAGE_COUNT do
		local s = MeleeRules.stage(i)
		TestKit.truthy(
			s.damage > 0 and s.impactDelay > 0 and s.activeSeconds >= s.impactDelay,
			"stage " .. i
		)
		TestKit.truthy(s.range >= previous, "reach should not shrink at stage " .. i)
		previous = s.range
	end
	TestKit.truthy(MeleeRules.stage(4).damage > MeleeRules.stage(3).damage, "finisher hits hardest")
end

suite["the new remotes are declared: HitConfirm to clients, SpawnDummy and RequestSkyDrop empty-payload"] = function()
	TestKit.equal(Contract.remotes.HitConfirm.direction, "ServerToClient")
	for _, name in { "SpawnDummy", "RequestSkyDrop" } do
		local validate = assert(Contract.remotes[name].validate, name .. " has no validator")
		TestKit.truthy(validate(nil), name .. " accepts no payload")
		TestKit.truthy(validate({}), name .. " accepts an empty table")
		TestKit.falsy(validate({ extra = 1 }), name .. " rejects unknown keys")
		TestKit.falsy(validate("hi"), name .. " rejects a string")
	end
end

return suite
