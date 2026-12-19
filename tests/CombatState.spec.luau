--!strict

local CombatState = require("../src/shared/CombatState")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local STATES: { CombatState.State } = {}
for state in CombatState.TRANSITIONS do
	table.insert(STATES, state)
end

-- Written out independently of the implementation, so removing a state or edge fails a test.
local EXPECTED_STATES = {
	"Idle",
	"Attacking",
	"Recovering",
	"Blocking",
	"Dodging",
	"Dashing",
	"Casting",
	"Stunned",
	"Dead",
}

local REQUIRED_EDGES: { { CombatState.State } } = {
	{ "Idle", "Attacking" },
	{ "Idle", "Blocking" },
	{ "Idle", "Dodging" },
	{ "Idle", "Dashing" },
	{ "Idle", "Casting" },
	{ "Attacking", "Attacking" }, -- next combo hit
	{ "Attacking", "Recovering" },
	{ "Recovering", "Attacking" }, -- buffered combo
	{ "Recovering", "Idle" },
	{ "Blocking", "Idle" }, -- block release does not recover
	{ "Blocking", "Stunned" }, -- guard break
	{ "Dodging", "Recovering" },
	{ "Dashing", "Recovering" },
	{ "Casting", "Recovering" },
	{ "Stunned", "Stunned" }, -- stun refresh
	{ "Stunned", "Idle" },
	{ "Dead", "Idle" }, -- respawn
}

suite["exactly the expected states exist"] = function()
	for _, state in EXPECTED_STATES do
		TestKit.truthy(CombatState.isState(state), "missing state " .. state)
	end
	TestKit.equal(#STATES, #EXPECTED_STATES, "state count")
end

suite["required transitions are legal"] = function()
	for _, edge in REQUIRED_EDGES do
		TestKit.truthy(CombatState.canTransition(edge[1], edge[2]), edge[1] .. " -> " .. edge[2])
	end
end

suite["the transition table cannot be changed at runtime"] = function()
	TestKit.truthy(table.isfrozen(CombatState.TRANSITIONS), "outer table not frozen")
	for from, targets in CombatState.TRANSITIONS do
		TestKit.truthy(table.isfrozen(targets), from .. " targets not frozen")
	end
end

suite["every transition target is a known state"] = function()
	for from, targets in CombatState.TRANSITIONS do
		for to in targets do
			TestKit.truthy(CombatState.isState(to), from .. " -> unknown state " .. to)
		end
	end
end

suite["every living state can die"] = function()
	for _, state in STATES do
		if state ~= "Dead" then
			TestKit.truthy(CombatState.canTransition(state, "Dead"), state .. " cannot die")
		end
	end
end

suite["dead characters only respawn into Idle"] = function()
	for _, state in STATES do
		TestKit.equal(
			CombatState.canTransition("Dead", state),
			state == "Idle",
			"Dead -> " .. state
		)
	end
end

suite["every state is reachable from Idle"] = function()
	local reached: { [string]: boolean } = { Idle = true }
	local frontier: { CombatState.State } = { "Idle" }
	while #frontier > 0 do
		local from = table.remove(frontier) :: CombatState.State
		for to in CombatState.TRANSITIONS[from] do
			if not reached[to] then
				reached[to] = true
				table.insert(frontier, to)
			end
		end
	end
	for _, state in STATES do
		TestKit.truthy(reached[state], state .. " is unreachable")
	end
end

suite["every living state can get back to Idle"] = function()
	for _, start in STATES do
		local reached: { [string]: boolean } = { [start] = true }
		local frontier: { CombatState.State } = { start }
		while #frontier > 0 and not reached.Idle do
			local from = table.remove(frontier) :: CombatState.State
			for to in CombatState.TRANSITIONS[from] do
				if not reached[to] and to ~= "Dead" then
					reached[to] = true
					table.insert(frontier, to)
				end
			end
		end
		TestKit.truthy(
			start == "Dead" or reached.Idle,
			start .. " can never return to Idle without dying"
		)
	end
end

suite["a dodge cannot be stunned"] = function()
	TestKit.falsy(CombatState.canTransition("Dodging", "Stunned"), "Dodging -> Stunned")
end

suite["acting while stunned or blocking is illegal"] = function()
	for _, action in { "Attacking", "Casting", "Dashing", "Dodging" } :: { CombatState.State } do
		TestKit.falsy(CombatState.canTransition("Stunned", action), "Stunned -> " .. action)
		TestKit.falsy(CombatState.canTransition("Blocking", action), "Blocking -> " .. action)
	end
end

suite["isState rejects anything that is not a state name"] = function()
	for _, value in { "idle", "Moving", "Airborne", "", 1, true, {} } :: { unknown } do
		TestKit.falsy(CombatState.isState(value), "isState(" .. tostring(value) .. ")")
	end
	TestKit.falsy(CombatState.isState(nil), "isState(nil)")
end

return suite
