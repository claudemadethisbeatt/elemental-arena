--!strict
-- Tests for src/shared/Fighter: health, timed states, recovery, cooldowns, stun, death.
-- Time is passed in, so every boundary is exact.

local CombatConfig = require("../src/shared/Config/Combat")
local CombatState = require("../src/shared/CombatState")
local Fighter = require("../src/shared/Fighter")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function spec(overrides: { [string]: any }?): Fighter.ActionSpec
	local base: { [string]: any } = {
		state = "Attacking",
		activeSeconds = 1,
		recoverySeconds = 0.5,
	}
	if overrides then
		for key, value in overrides do
			base[key] = value
		end
	end
	return base :: Fighter.ActionSpec
end

local function fresh(): Fighter.Fighter
	return Fighter.new(100)
end

local function throws(fn: () -> ()): boolean
	local ok = pcall(fn)
	return not ok
end

-- Config -----------------------------------------------------------------------------------

suite["Combat config gives a usable max health"] = function()
	TestKit.truthy(
		CombatConfig.maxHealth >= 1 and CombatConfig.maxHealth < math.huge,
		"maxHealth must be finite and >= 1"
	)
	TestKit.truthy(table.isfrozen(CombatConfig), "config must be frozen")
	TestKit.equal(Fighter.new(CombatConfig.maxHealth).health, CombatConfig.maxHealth)
end

-- Creation ---------------------------------------------------------------------------------

suite["a new fighter is Idle at full health with no timers or cooldowns"] = function()
	local f = Fighter.new(80)
	TestKit.equal(f.health, 80)
	TestKit.equal(f.maxHealth, 80)
	TestKit.equal(f.state, "Idle")
	TestKit.equal(f.stateEndsAt, nil)
	TestKit.equal(next(f.cooldownEnds), nil, "cooldowns must start empty")
end

suite["new rejects a bad max health"] = function()
	for _, bad in { 0, -5, 0.5, 0 / 0, math.huge, -math.huge } do
		TestKit.truthy(
			throws(function()
				Fighter.new(bad)
			end),
			"accepted " .. tostring(bad)
		)
	end
	TestKit.truthy(
		throws(function()
			Fighter.new("100" :: any)
		end),
		"accepted a string"
	)
end

suite["two fighters never share state"] = function()
	local a, b = fresh(), fresh()
	Fighter.start(a, spec({ cooldownKey = "k", cooldownSeconds = 5 }), 0)
	TestKit.equal(b.state, "Idle")
	TestKit.equal(next(b.cooldownEnds), nil, "cooldown table is shared")
	Fighter.damage(a, 30)
	TestKit.equal(b.health, 100)
end

-- Timed states and recovery ---------------------------------------------------------------------

suite["every timed action goes active, then recovering, then Idle"] = function()
	for _, state in { "Attacking", "Dodging", "Dashing", "Casting" } do
		local f = fresh()
		TestKit.truthy(
			Fighter.start(f, spec({ state = state, activeSeconds = 2, recoverySeconds = 1 }), 10),
			state .. " refused from Idle"
		)
		TestKit.equal(f.state, state)
		TestKit.equal(f.stateEndsAt, 12)
		Fighter.update(f, 11.99)
		TestKit.equal(f.state, state, state .. " ended early")
		Fighter.update(f, 12)
		TestKit.equal(f.state, "Recovering", state .. " boundary")
		TestKit.equal(f.stateEndsAt, 13)
		Fighter.update(f, 12.99)
		TestKit.equal(f.state, "Recovering", state .. " recovery ended early")
		Fighter.update(f, 13)
		TestKit.equal(f.state, "Idle", state .. " recovery boundary")
		TestKit.equal(f.stateEndsAt, nil)
	end
end

suite["a late update does not stretch recovery"] = function()
	local f = fresh()
	Fighter.start(f, spec({ activeSeconds = 1, recoverySeconds = 0.5 }), 0)
	Fighter.update(f, 1.4)
	TestKit.equal(f.state, "Recovering")
	TestKit.equal(f.stateEndsAt, 1.5, "recovery is measured from the real end of the action")
	Fighter.update(f, 1.6)
	TestKit.equal(f.state, "Idle")
end

suite["one update far in the future settles both phases"] = function()
	local f = fresh()
	Fighter.start(f, spec(), 0)
	Fighter.update(f, 1000)
	TestKit.equal(f.state, "Idle")
	TestKit.equal(f.stateEndsAt, nil)
end

suite["zero recovery returns straight to Idle"] = function()
	local f = fresh()
	Fighter.start(f, spec({ recoverySeconds = 0 }), 0)
	Fighter.update(f, 1)
	TestKit.equal(f.state, "Idle")
end

suite["update is idempotent"] = function()
	local f = fresh()
	Fighter.start(f, spec(), 0)
	Fighter.update(f, 1.2)
	local state, endsAt = f.state, f.stateEndsAt
	Fighter.update(f, 1.2)
	Fighter.update(f, 1.2)
	TestKit.equal(f.state, state)
	TestKit.equal(f.stateEndsAt, endsAt)
end

suite["time never runs backwards"] = function()
	local f = fresh()
	Fighter.start(f, spec({ cooldownKey = "k", cooldownSeconds = 10 }), 5)
	Fighter.update(f, 3)
	TestKit.equal(f.at, 5, "earlier now must not move the clock back")
	Fighter.update(f, 6.2)
	TestKit.equal(f.state, "Recovering", "timers still follow the latest time")
end

suite["update rejects a non-finite now"] = function()
	for _, bad in { 0 / 0, math.huge, -math.huge } do
		TestKit.truthy(
			throws(function()
				Fighter.update(fresh(), bad)
			end),
			"accepted " .. tostring(bad)
		)
	end
	TestKit.truthy(
		throws(function()
			Fighter.update(fresh(), "1" :: any)
		end),
		"accepted a string"
	)
end

-- Eligibility -----------------------------------------------------------------------------------

suite["an action cannot start while another is active"] = function()
	local f = fresh()
	Fighter.start(f, spec({ state = "Dashing" }), 0)
	local ok, reason = Fighter.canStart(f, spec({ state = "Casting" }), 0.5)
	TestKit.falsy(ok, "Casting started during a dash")
	TestKit.equal(reason, "state")
	TestKit.falsy(Fighter.start(f, spec({ state = "Casting" }), 0.5), "start must refuse too")
	TestKit.equal(f.state, "Dashing", "a refused start must not change anything")
	TestKit.equal(f.stateEndsAt, 1)
end

-- Written out by hand, not derived from CombatState, so a wrong table entry cannot hide here.
-- A fighter in `from` may start an action in `to` only if the entry is true.
local EXPECTED_START: { [string]: { [string]: boolean } } = {
	Idle = { Attacking = true, Dodging = true, Dashing = true, Casting = true },
	Attacking = { Attacking = true }, -- the next combo hit
	Recovering = { Attacking = true }, -- a buffered combo hit
	Dodging = {},
	Dashing = {},
	Casting = {},
	Stunned = {},
	Dead = {},
}

suite["eligibility follows the transition table in every state"] = function()
	-- Put a fighter in each state, then ask about each action state, and compare with CombatState.
	local targets: { Fighter.State } = { "Attacking", "Dodging", "Dashing", "Casting" }
	local setups: { [Fighter.State]: (Fighter.Fighter) -> () } = {
		Idle = function() end,
		Attacking = function(f)
			Fighter.start(f, spec({ state = "Attacking" }), 0)
		end,
		Dodging = function(f)
			Fighter.start(f, spec({ state = "Dodging" }), 0)
		end,
		Dashing = function(f)
			Fighter.start(f, spec({ state = "Dashing" }), 0)
		end,
		Casting = function(f)
			Fighter.start(f, spec({ state = "Casting" }), 0)
		end,
		Recovering = function(f)
			Fighter.start(f, spec(), 0)
			Fighter.update(f, 1)
		end,
		Stunned = function(f)
			Fighter.stun(f, 5, 0)
		end,
		Dead = function(f)
			Fighter.kill(f)
		end,
	}
	for from, setup in setups do
		for _, to in targets do
			local f = fresh()
			setup(f)
			TestKit.equal(f.state, from, "setup for " .. from)
			local ok, reason = Fighter.canStart(f, spec({ state = to }), 0.5)
			if from == "Dead" then
				TestKit.falsy(ok, "dead fighter allowed " .. to)
				TestKit.equal(reason, "dead")
			else
				local expected = EXPECTED_START[from][to] == true
				TestKit.equal(ok, expected, from .. " -> " .. to)
				TestKit.equal(
					ok,
					CombatState.canTransition(from, to),
					from .. " -> " .. to .. " vs table"
				)
				TestKit.equal(
					reason,
					if ok then nil else "state",
					from .. " -> " .. to .. " reason"
				)
			end
		end
	end
end

suite["a buffered combo hit is legal from Recovering"] = function()
	local f = fresh()
	Fighter.start(f, spec(), 0)
	Fighter.update(f, 1)
	TestKit.equal(f.state, "Recovering")
	-- Checked while still Recovering, before the combo hit starts.
	local dashOk, dashReason = Fighter.canStart(f, spec({ state = "Dashing" }), 1.05)
	TestKit.falsy(dashOk, "Recovering -> Dashing must be refused")
	TestKit.equal(dashReason, "state")
	TestKit.truthy(Fighter.start(f, spec(), 1.1), "Recovering -> Attacking is a buffered combo")
	TestKit.equal(f.state, "Attacking")
	TestKit.equal(f.stateEndsAt, 2.1)
end

suite["canStart settles timers before it decides"] = function()
	local f = fresh()
	Fighter.start(f, spec({ state = "Dashing", activeSeconds = 1, recoverySeconds = 1 }), 0)
	-- Never updated between 0 and 2.5: the dash and its recovery are long over.
	local ok = Fighter.canStart(f, spec({ state = "Casting" }), 2.5)
	TestKit.truthy(ok, "elapsed timers must be settled first")
	TestKit.equal(f.state, "Idle")
end

suite["canStart does not start anything"] = function()
	local f = fresh()
	Fighter.canStart(f, spec({ cooldownKey = "k", cooldownSeconds = 5 }), 0)
	TestKit.equal(f.state, "Idle")
	TestKit.equal(next(f.cooldownEnds), nil)
end

-- Cooldowns -----------------------------------------------------------------------------------

suite["a cooldown blocks the same key until it ends"] = function()
	local f = fresh()
	local dash = spec({ state = "Dashing", cooldownKey = "Dash", cooldownSeconds = 3 })
	TestKit.truthy(Fighter.start(f, dash, 0))
	-- Back to Idle at 1.5, but the cooldown runs from the START of the action, until 3.
	Fighter.update(f, 2)
	TestKit.equal(f.state, "Idle")
	local ok, reason = Fighter.canStart(f, dash, 2.99)
	TestKit.falsy(ok, "cooldown ended early")
	TestKit.equal(reason, "cooldown")
	TestKit.truthy(Fighter.start(f, dash, 3), "cooldown must end exactly at its end time")
	TestKit.equal(f.cooldownEnds.Dash, 6)
end

suite["cooldown keys are independent"] = function()
	local f = fresh()
	TestKit.truthy(
		Fighter.start(f, spec({ state = "Dashing", cooldownKey = "Dash", cooldownSeconds = 9 }), 0)
	)
	Fighter.update(f, 5)
	TestKit.truthy(
		Fighter.start(
			f,
			spec({ state = "Casting", cooldownKey = "Ability1", cooldownSeconds = 9 }),
			5
		)
	)
	TestKit.equal(f.cooldownEnds.Dash, 9)
	TestKit.equal(f.cooldownEnds.Ability1, 14)
end

suite["an action without a cooldown key is never on cooldown"] = function()
	local f = fresh()
	for i = 0, 4 do
		TestKit.truthy(Fighter.start(f, spec({ activeSeconds = 0.1, recoverySeconds = 0 }), i))
	end
	TestKit.equal(next(f.cooldownEnds), nil)
end

suite["a refused start does not start its cooldown"] = function()
	local f = fresh()
	Fighter.start(f, spec({ state = "Dashing" }), 0)
	TestKit.falsy(
		Fighter.start(
			f,
			spec({ state = "Casting", cooldownKey = "Ability1", cooldownSeconds = 9 }),
			0.5
		)
	)
	TestKit.equal(f.cooldownEnds.Ability1, nil)
end

suite["refusal order is dead, then state, then cooldown"] = function()
	local f = fresh()
	local cast = spec({ state = "Casting", cooldownKey = "A", cooldownSeconds = 10 })
	Fighter.start(f, cast, 0)
	-- Casting is active (state refusal) AND on cooldown: state wins.
	local _, reason = Fighter.canStart(f, cast, 0.5)
	TestKit.equal(reason, "state")
	Fighter.update(f, 2)
	local _, reason2 = Fighter.canStart(f, cast, 2)
	TestKit.equal(reason2, "cooldown")
	Fighter.kill(f)
	local _, reason3 = Fighter.canStart(f, cast, 2)
	TestKit.equal(reason3, "dead")
end

-- Bad specs are programmer errors -----------------------------------------------------------------

suite["canStart rejects malformed specs"] = function()
	local bad: { { [string]: any } } = {
		{ state = "Idle" },
		{ state = "Stunned" },
		{ state = "Dead" },
		{ state = "Blocking", recoverySeconds = 2 }, -- the table has no Blocking -> Recovering
		{ state = "Recovering" },
		{ state = "Nonsense" },
		{ activeSeconds = 0 },
		{ activeSeconds = -1 },
		{ activeSeconds = 0 / 0 },
		{ activeSeconds = math.huge },
		{ recoverySeconds = -0.1 },
		{ recoverySeconds = 0 / 0 },
		{ cooldownKey = "k" },
		{ cooldownSeconds = 1 },
		{ cooldownKey = "k", cooldownSeconds = -1 },
		{ cooldownKey = "k", cooldownSeconds = math.huge },
		{ cooldownKey = 123, cooldownSeconds = 1 },
		{ cooldownKey = true, cooldownSeconds = 1 },
		{ cooldownKey = "", cooldownSeconds = 1 },
	}
	for index, overrides in bad do
		TestKit.truthy(
			throws(function()
				Fighter.canStart(fresh(), spec(overrides), 0)
			end),
			"accepted bad spec #" .. index
		)
	end
end

-- Blocking ------------------------------------------------------------------------------------

local function block(overrides: { [string]: any }?): Fighter.ActionSpec
	local base: { [string]: any } = { state = "Blocking", activeSeconds = 5, recoverySeconds = 0 }
	for key, value in overrides or {} do
		base[key] = value
	end
	return base :: Fighter.ActionSpec
end

suite["a block is held until released, and ends by itself at its longest hold"] = function()
	local f = fresh()
	TestKit.truthy(Fighter.start(f, block(), 10), "starts from Idle")
	TestKit.equal(f.state, "Blocking")
	Fighter.update(f, 14.9)
	TestKit.equal(f.state, "Blocking", "still held")
	Fighter.update(f, 15)
	TestKit.equal(f.state, "Idle", "straight to Idle at the longest hold, no recovery")
	TestKit.equal(f.stateEndsAt, nil)
	-- One call long after: the same.
	local g = fresh()
	Fighter.start(g, block(), 0)
	Fighter.update(g, 1000)
	TestKit.equal(g.state, "Idle")
end

suite["release ends a block at once and only a block"] = function()
	local f = fresh()
	Fighter.start(f, block(), 0)
	TestKit.truthy(Fighter.release(f, 1), "released")
	TestKit.equal(f.state, "Idle")
	TestKit.equal(f.stateEndsAt, nil)
	TestKit.falsy(Fighter.release(f, 2), "nothing to release")

	local attacking = fresh()
	Fighter.start(attacking, spec(), 0)
	TestKit.falsy(Fighter.release(attacking, 0.1), "an attack is not a block")
	TestKit.equal(attacking.state, "Attacking")

	local stunned = fresh()
	Fighter.start(stunned, block(), 0)
	Fighter.stun(stunned, 1, 0.5)
	TestKit.falsy(
		Fighter.release(stunned, 0.6),
		"a late release after a guard break changes nothing"
	)
	TestKit.equal(stunned.state, "Stunned")

	local dead = fresh()
	Fighter.start(dead, block(), 0)
	Fighter.kill(dead)
	TestKit.falsy(Fighter.release(dead, 1), "the dead")
	TestKit.equal(dead.state, "Dead")

	local lapsed = fresh()
	Fighter.start(lapsed, block(), 0)
	TestKit.falsy(Fighter.release(lapsed, 6), "the hold ended by itself before the release arrived")
end

suite["a block starts from Idle only, and nothing else starts while it is held"] = function()
	for _, from in { "Attacking", "Recovering", "Stunned", "Dashing", "Dodging", "Casting" } do
		local f = fresh()
		if from == "Stunned" then
			Fighter.stun(f, 1, 0)
		elseif from == "Recovering" then
			Fighter.start(f, spec({ activeSeconds = 0.1 }), 0)
			Fighter.update(f, 0.2)
		else
			Fighter.start(f, spec({ state = from }), 0)
		end
		local ok, why =
			Fighter.canStart(f, block(), 0.3 * (if from == "Recovering" then 1 else 0.1))
		TestKit.falsy(ok, "block from " .. from)
		TestKit.equal(why, "state", from)
	end
	local f = fresh()
	Fighter.start(f, block(), 0)
	for _, to in { "Attacking", "Dashing", "Dodging", "Casting", "Blocking" } do
		-- A block has no recovery (checkSpec enforces it), so the second block is built without one.
		local ok, why = Fighter.canStart(
			f,
			spec({ state = to, recoverySeconds = if to == "Blocking" then 0 else nil }),
			1
		)
		TestKit.falsy(ok, to .. " while blocking")
		TestKit.equal(why, "state", to)
	end
	TestKit.truthy(Fighter.stun(f, 0.5, 1), "a guard break (stun) is allowed")
end

suite["a block's cooldown runs from its start, so a tap cannot be repeated at once"] = function()
	local f = fresh()
	local tap = block({ cooldownKey = "Block", cooldownSeconds = 0.6 })
	Fighter.start(f, tap, 0)
	Fighter.release(f, 0.1)
	local ok, why = Fighter.canStart(f, tap, 0.3)
	TestKit.falsy(ok, "too soon after a tap")
	TestKit.equal(why, "cooldown")
	TestKit.truthy(Fighter.start(f, tap, 0.6), "at the cooldown's end")
end

-- Stun ----------------------------------------------------------------------------------------

suite["a stun interrupts an action and skips its recovery"] = function()
	local f = fresh()
	Fighter.start(f, spec({ activeSeconds = 2, recoverySeconds = 5 }), 0)
	TestKit.truthy(Fighter.stun(f, 1, 0.5))
	TestKit.equal(f.state, "Stunned")
	TestKit.equal(f.stateEndsAt, 1.5)
	Fighter.update(f, 1.5)
	TestKit.equal(f.state, "Idle", "Stunned ends in Idle, not Recovering")
	Fighter.update(f, 100)
	TestKit.equal(f.state, "Idle", "the cancelled action must not come back")
end

suite["a stunned fighter cannot start an action until the stun ends"] = function()
	local f = fresh()
	Fighter.stun(f, 2, 0)
	local ok, reason = Fighter.canStart(f, spec(), 1.99)
	TestKit.falsy(ok)
	TestKit.equal(reason, "state")
	TestKit.truthy(Fighter.start(f, spec(), 2))
end

suite["a second stun extends and never shortens"] = function()
	local f = fresh()
	Fighter.stun(f, 5, 0)
	TestKit.truthy(Fighter.stun(f, 1, 1), "re-stun is legal")
	TestKit.equal(f.stateEndsAt, 5, "a shorter stun must not shorten the longer one")
	TestKit.truthy(Fighter.stun(f, 10, 2))
	TestKit.equal(f.stateEndsAt, 12)
end

suite["a dodge cannot be stunned"] = function()
	local f = fresh()
	Fighter.start(f, spec({ state = "Dodging" }), 0)
	TestKit.falsy(Fighter.stun(f, 1, 0.5))
	TestKit.equal(f.state, "Dodging")
	TestKit.equal(f.stateEndsAt, 1)
end

suite["the dead cannot be stunned"] = function()
	local f = fresh()
	Fighter.kill(f)
	TestKit.falsy(Fighter.stun(f, 1, 0))
	TestKit.equal(f.state, "Dead")
end

suite["stun rejects bad durations"] = function()
	for _, bad in { 0, -1, 0 / 0, math.huge } do
		TestKit.truthy(
			throws(function()
				Fighter.stun(fresh(), bad, 0)
			end),
			"accepted " .. tostring(bad)
		)
	end
end

-- Damage and death ------------------------------------------------------------------------------

suite["damage removes health and reports what it removed"] = function()
	local f = fresh()
	local applied, died = Fighter.damage(f, 30)
	TestKit.equal(applied, 30)
	TestKit.falsy(died, "30 of 100 must not kill")
	TestKit.equal(f.health, 70)
end

suite["damage that adds up to the health on paper kills, whatever the float dust"] = function()
	local f = fresh()
	Fighter.damage(f, 6.6)
	for _ = 1, 13 do
		Fighter.damage(f, 6)
	end
	local _, died = Fighter.damage(f, 15.4)
	TestKit.truthy(died, "100 = 6.6 + 13 * 6 + 15.4 must kill")
	TestKit.equal(f.health, 0)
end

suite["damage does not change the action state of a survivor"] = function()
	local f = fresh()
	Fighter.start(f, spec(), 0)
	Fighter.damage(f, 10)
	TestKit.equal(f.state, "Attacking", "damage alone does not interrupt; stun does")
	TestKit.equal(f.stateEndsAt, 1)
end

suite["lethal damage kills exactly once and clamps health at 0"] = function()
	local f = fresh()
	Fighter.damage(f, 99)
	local applied, died = Fighter.damage(f, 500)
	TestKit.equal(applied, 1, "only the remaining health is removed")
	TestKit.truthy(died)
	TestKit.equal(f.health, 0)
	TestKit.equal(f.state, "Dead")
	local applied2, died2 = Fighter.damage(f, 500)
	TestKit.equal(applied2, 0, "the dead take no damage")
	TestKit.falsy(died2, "death must be reported once")
	TestKit.equal(f.health, 0)
end

suite["damage equal to current health kills"] = function()
	local f = fresh()
	local _, died = Fighter.damage(f, 100)
	TestKit.truthy(died)
	TestKit.equal(f.state, "Dead")
end

suite["zero damage changes nothing"] = function()
	local f = fresh()
	local applied, died = Fighter.damage(f, 0)
	TestKit.equal(applied, 0)
	TestKit.falsy(died)
	TestKit.equal(f.health, 100)
end

suite["damage rejects bad amounts"] = function()
	for _, bad in { -1, 0 / 0, math.huge, -math.huge } do
		local f = fresh()
		TestKit.truthy(
			throws(function()
				Fighter.damage(f, bad)
			end),
			"accepted " .. tostring(bad)
		)
		TestKit.equal(f.health, 100, "a rejected amount must not change health")
	end
end

suite["death drops timers and cooldowns and nothing revives it"] = function()
	local f = fresh()
	Fighter.start(f, spec({ cooldownKey = "k", cooldownSeconds = 10 }), 0)
	TestKit.truthy(Fighter.kill(f))
	TestKit.equal(f.state, "Dead")
	TestKit.equal(f.health, 0)
	TestKit.equal(f.stateEndsAt, nil)
	TestKit.equal(next(f.cooldownEnds), nil, "cooldowns must be cleared on death")
	Fighter.update(f, 1000)
	TestKit.equal(f.state, "Dead", "a timer must not resurrect the dead")
	TestKit.falsy(Fighter.start(f, spec(), 1000))
	TestKit.falsy(Fighter.kill(f), "killing twice reports false")
end

suite["a kill from every state ends in Dead"] = function()
	local makers: { (Fighter.Fighter) -> () } = {
		function() end,
		function(f)
			Fighter.start(f, spec({ state = "Attacking" }), 0)
		end,
		function(f)
			Fighter.start(f, spec({ state = "Dodging" }), 0)
		end,
		function(f)
			Fighter.start(f, spec({ state = "Dashing" }), 0)
		end,
		function(f)
			Fighter.start(f, spec({ state = "Casting" }), 0)
		end,
		function(f)
			Fighter.start(f, spec(), 0)
			Fighter.update(f, 1)
		end,
		function(f)
			Fighter.stun(f, 5, 0)
		end,
	}
	for index, make in makers do
		local f = fresh()
		make(f)
		TestKit.truthy(
			CombatState.canTransition(f.state, "Dead"),
			"table must allow Dead from " .. f.state
		)
		TestKit.truthy(Fighter.kill(f), "state setup #" .. index)
		TestKit.equal(f.state, "Dead")
	end
end

-- Invariants under random play ------------------------------------------------------------------------

suite["invariants hold across random sequences"] = function()
	local actions: { Fighter.ActionSpec } = {
		spec({ state = "Attacking", activeSeconds = 0.4, recoverySeconds = 0.3 }),
		spec({ state = "Dodging", activeSeconds = 0.3, recoverySeconds = 0.2 }),
		spec({
			state = "Dashing",
			activeSeconds = 0.5,
			recoverySeconds = 0.1,
			cooldownKey = "Dash",
			cooldownSeconds = 2,
		}),
		spec({
			state = "Casting",
			activeSeconds = 0.6,
			recoverySeconds = 0.4,
			cooldownKey = "Ability",
			cooldownSeconds = 4,
		}),
	}
	-- Coverage: the run must actually reach every branch it claims to exercise.
	local started: { [string]: number } = {}
	local refusals: { [string]: number } = {}
	local deaths, stuns = 0, 0

	for seed = 1, 20 do
		-- Park-Miller (multiplier 16807, modulus 2^31 - 1). Every product stays below 2^53, so the
		-- sequence is exact in doubles and the same on every machine.
		local value = seed * 7919
		local function roll(n: number): number
			value = (value * 16807) % 2147483647
			return value % n
		end
		local f = fresh()
		local now = 0
		local lastAt = 0
		for step = 1, 400 do
			local op = roll(10)
			now += roll(5) * 0.17
			if op <= 4 then
				local chosen = actions[roll(#actions) + 1]
				local ok, reason = Fighter.canStart(f, chosen, now)
				if ok then
					TestKit.truthy(
						Fighter.start(f, chosen, now),
						"canStart said yes, start said no"
					)
					started[chosen.state] = (started[chosen.state] or 0) + 1
				else
					local key = tostring(reason)
					refusals[key] = (refusals[key] or 0) + 1
				end
			elseif op == 5 then
				if Fighter.stun(f, 0.2 + roll(5) * 0.2, now) then
					stuns += 1
				end
			elseif op == 6 then
				Fighter.damage(f, roll(8) * 3)
			elseif op == 7 then
				Fighter.update(f, now - roll(3)) -- sometimes an older time
			else
				Fighter.update(f, now)
			end
			local where = string.format("seed %d step %d", seed, step)
			TestKit.truthy(
				CombatState.isState(f.state),
				where .. ": invalid state " .. tostring(f.state)
			)
			TestKit.truthy(
				f.health >= 0 and f.health <= f.maxHealth,
				where .. ": health out of range"
			)
			TestKit.equal(
				f.state == "Dead",
				f.health == 0,
				where .. ": Dead must match zero health"
			)
			TestKit.truthy(f.at >= lastAt, where .. ": clock went backwards")
			lastAt = f.at
			if f.state == "Dead" then
				TestKit.equal(f.stateEndsAt, nil, where .. ": dead with a timer")
				TestKit.equal(next(f.cooldownEnds), nil, where .. ": dead with cooldowns")
				deaths += 1
				-- A new life is a new Fighter, exactly as the server does it.
				f = fresh()
				lastAt = 0
			elseif f.state == "Idle" then
				TestKit.equal(f.stateEndsAt, nil, where .. ": Idle with a timer")
			else
				TestKit.truthy(f.stateEndsAt ~= nil, where .. ": " .. f.state .. " has no end time")
			end
		end
	end

	for _, action in actions do
		TestKit.truthy((started[action.state] or 0) >= 20, action.state .. " was barely exercised")
	end
	TestKit.truthy(deaths >= 20, "too few deaths: " .. deaths)
	TestKit.truthy(stuns >= 20, "too few stuns: " .. stuns)
	for _, reason in { "state", "cooldown" } do
		TestKit.truthy((refusals[reason] or 0) >= 20, "too few '" .. reason .. "' refusals")
	end
end

-- Starting out of a recovery -----------------------------------------------------------------

local function recovering(): Fighter.Fighter
	local f = fresh()
	-- Attacking 0 to 1, Recovering 1 to 1.5.
	Fighter.start(f, spec(), 0)
	Fighter.update(f, 1.2)
	TestKit.equal(f.state, "Recovering", "set up")
	return f
end

suite["startFromRecovery starts the cast at once and skips the rest of the recovery"] = function()
	local f = recovering()
	local cast = spec({ state = "Casting", activeSeconds = 0.25, recoverySeconds = 0.125 })
	cast.cooldownKey, cast.cooldownSeconds = "Cast", 4
	TestKit.truthy(Fighter.startFromRecovery(f, cast, 1.25), "started")
	TestKit.equal(f.state, "Casting")
	TestKit.equal(f.stateEndsAt, 1.5, "the cast time runs from now, not from the old recovery")
	TestKit.equal(f.cooldownEnds.Cast, 5.25, "the cooldown is spent once, from now")
	Fighter.update(f, 1.5)
	TestKit.equal(f.state, "Recovering", "then the cast's own recovery")
	TestKit.equal(f.stateEndsAt, 1.625)
end

suite["startFromRecovery needs a Recovering fighter and changes nothing otherwise"] = function()
	local cast = spec({ state = "Casting", cooldownKey = "Cast", cooldownSeconds = 4 })
	local idle, attacking, stunned, dead = fresh(), fresh(), fresh(), fresh()
	Fighter.start(attacking, spec(), 0)
	Fighter.stun(stunned, 5, 0)
	Fighter.kill(dead)
	for label, f in { idle = idle, attacking = attacking, stunned = stunned, dead = dead } do
		local state, endsAt = f.state, f.stateEndsAt
		TestKit.falsy(Fighter.startFromRecovery(f, cast, 0.5), label .. " must refuse")
		TestKit.equal(f.state, state, label .. " state")
		TestKit.equal(f.stateEndsAt, endsAt, label .. " timer")
		TestKit.equal(f.cooldownEnds.Cast, nil, label .. " cooldown")
	end
	-- A recovery that has run out by `now` is Idle by then: nothing to skip, and the plain start is the way.
	local late = recovering()
	TestKit.falsy(Fighter.startFromRecovery(late, cast, 1.5), "recovery over")
	TestKit.equal(late.state, "Idle")
end

suite["a refused startFromRecovery leaves the recovery exactly as it was"] = function()
	local f = recovering()
	f.cooldownEnds.Cast = 9 -- the ability is on cooldown
	local cast = spec({ state = "Casting", cooldownKey = "Cast", cooldownSeconds = 4 })
	TestKit.falsy(Fighter.startFromRecovery(f, cast, 1.25), "cooldown refuses")
	TestKit.equal(f.state, "Recovering")
	TestKit.equal(f.stateEndsAt, 1.5)
	TestKit.equal(f.cooldownEnds.Cast, 9, "the cooldown is untouched")
	-- A spec that could never start (a programmer error) raises before the fighter is touched.
	TestKit.truthy(
		throws(function()
			Fighter.startFromRecovery(f, spec({ state = "Idle" }), 1.25)
		end),
		"a bad spec raises"
	)
	TestKit.equal(f.state, "Recovering", "still Recovering after the raise")
	TestKit.equal(f.stateEndsAt, 1.5)
end

suite["the transition table still refuses a cast from Recovering: only startFromRecovery cuts it"] = function()
	local f = recovering()
	local cast = spec({ state = "Casting" })
	local allowed, why = Fighter.canStart(f, cast, 1.25)
	TestKit.falsy(allowed, "canStart")
	TestKit.equal(why, "state")
	TestKit.falsy(Fighter.start(f, cast, 1.25), "start")
	TestKit.equal(f.state, "Recovering")
end

suite["releasing a charge starts its recovery, once, and only while charging"] = function()
	local fighter = fresh()
	local charge = spec({ state = "Charging", activeSeconds = 10, recoverySeconds = 0.4 })
	TestKit.falsy(Fighter.release(fighter, 0, "Charging"), "nothing to release while Idle")
	TestKit.truthy(Fighter.start(fighter, charge, 1), "the charge starts")
	TestKit.truthy(Fighter.release(fighter, 3, "Charging"), "released")
	TestKit.equal(fighter.state, "Recovering", "recovery follows")
	TestKit.equal(fighter.stateEndsAt, 3.4, "for the action's recovery")
	TestKit.falsy(Fighter.release(fighter, 3.1, "Charging"), "a second release changes nothing")
	Fighter.update(fighter, 3.5)
	TestKit.equal(fighter.state, "Idle", "Idle once the recovery is over")
end

suite["a release after a stun changes nothing"] = function()
	local fighter = fresh()
	local charge = spec({ state = "Charging", activeSeconds = 10, recoverySeconds = 0.4 })
	TestKit.truthy(Fighter.start(fighter, charge, 0), "the charge starts")
	TestKit.truthy(Fighter.stun(fighter, 1, 2), "stunned mid-charge")
	TestKit.falsy(Fighter.release(fighter, 2.5, "Charging"), "the late release is refused")
	TestKit.equal(fighter.state, "Stunned", "still stunned")
end

return suite
