--!strict
local Fighter = require("../src/shared/Fighter")
local LightCombo = require("../src/shared/LightCombo")
local ShippedConfig = require("../src/shared/Config/LightCombo")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

-- A fixture with binary-friendly numbers, independent of the shipped balance. Three stages.
-- A stage started at t: hit at t+0.25, swing ends t+0.5, Recovering until t+1.0, window until t+1.5.
local function stage(stunSeconds: number): ShippedConfig.Stage
	return {
		damage = 10,
		startupSeconds = 0.25,
		activeSeconds = 0.25,
		recoverySeconds = 0.5,
		stunSeconds = stunSeconds,
		range = 6,
		halfAngleDegrees = 60,
		heightStuds = 5,
	}
end

local F: LightCombo.Config = {
	stages = { stage(0), stage(0), stage(1) },
	continueWindowSeconds = 1,
	bufferSeconds = 0.25,
	maxTargets = 2,
	finalCooldownSeconds = 1,
}

type World = {
	fighter: Fighter.Fighter,
	memory: LightCombo.Memory,
	hits: { LightCombo.Event },
	advance: (now: number) -> (),
	click: (now: number) -> (LightCombo.Outcome, LightCombo.Refusal?),
}

local function world(config: LightCombo.Config?): World
	local cfg = config or F
	local fighter = Fighter.new(100)
	local memory = LightCombo.new()
	local hits: { LightCombo.Event } = {}
	local function advance(now: number)
		for _, event in LightCombo.advance(fighter, memory, cfg, now) do
			table.insert(hits, event)
		end
	end
	local function click(now: number): (LightCombo.Outcome, LightCombo.Refusal?)
		advance(now)
		return LightCombo.request(fighter, memory, cfg, now)
	end
	return { fighter = fighter, memory = memory, hits = hits, advance = advance, click = click }
end

local function expectOutcome(w: World, now: number, outcome: LightCombo.Outcome, refusal: string?)
	local got, why = w.click(now)
	TestKit.equal(got, outcome, "outcome at t=" .. now)
	TestKit.equal(why, refusal, "reason at t=" .. now)
end

-- Configuration ---------------------------------------------------------------------------------

suite["the shipped configuration is valid and frozen"] = function()
	LightCombo.check(ShippedConfig)
	TestKit.truthy(table.isfrozen(ShippedConfig), "config")
	TestKit.truthy(table.isfrozen(ShippedConfig.stages), "stages")
	for index, s in ShippedConfig.stages do
		TestKit.truthy(table.isfrozen(s), "stage " .. index)
	end
	TestKit.truthy(#ShippedConfig.stages >= 3 and #ShippedConfig.stages <= 4, "three or four hits")
	local last = ShippedConfig.stages[#ShippedConfig.stages]
	TestKit.truthy(last.stunSeconds > 0, "the final hit stuns")
end

suite["the fixture is valid"] = function()
	LightCombo.check(F)
end

suite["invalid configurations are rejected"] = function()
	local function copy(): any
		local c: any = table.clone(F)
		c.stages = {}
		for i, s in F.stages do
			c.stages[i] = table.clone(s)
		end
		return c
	end
	local function rejects(mutate: (c: any) -> (), label: string)
		local c = copy()
		mutate(c)
		TestKit.falsy((pcall(LightCombo.check, c)), label)
	end
	rejects(function(c)
		c.stages = {}
	end, "no stages")
	rejects(function(c)
		c.stages[1].damage = -1
	end, "negative damage")
	rejects(function(c)
		c.stages[1].damage = 0 / 0
	end, "NaN damage")
	rejects(function(c)
		c.stages[2].startupSeconds = -0.1
	end, "negative startup")
	rejects(function(c)
		c.stages[2].activeSeconds = 0
	end, "zero active time")
	rejects(function(c)
		c.stages[1].recoverySeconds = math.huge
	end, "infinite recovery")
	rejects(function(c)
		c.stages[1].stunSeconds = -1
	end, "negative stun")
	rejects(function(c)
		c.stages[1].range = 0
	end, "zero range")
	rejects(function(c)
		c.stages[1].halfAngleDegrees = 0
	end, "zero angle")
	rejects(function(c)
		c.stages[1].halfAngleDegrees = 181
	end, "angle past 180")
	rejects(function(c)
		c.stages[1].heightStuds = -1
	end, "negative height")
	rejects(function(c)
		c.continueWindowSeconds = 0
	end, "no continuation window")
	rejects(function(c)
		c.bufferSeconds = -1
	end, "negative buffer")
	rejects(function(c)
		c.finalCooldownSeconds = -1
	end, "negative final cooldown")
	rejects(function(c)
		c.maxTargets = 0
	end, "no targets")
	rejects(function(c)
		c.maxTargets = 1.5
	end, "fractional targets")
	rejects(function(c)
		c.stages[1].recoverySeconds = 2
	end, "a non-final recovery longer than the window")
	-- The final stage may recover longer than the window: nothing continues after it.
	local ok = copy()
	ok.stages[3].recoverySeconds = 5
	LightCombo.check(ok)
end

-- Starting and continuing -------------------------------------------------------------------------

suite["the first request starts stage 1 and its hit lands once, at the hit moment"] = function()
	local w = world()
	expectOutcome(w, 10, "started", nil)
	TestKit.equal(w.fighter.state, "Attacking")
	TestKit.equal(w.memory.stage, 1)
	TestKit.equal(w.memory.attackId, 1)
	w.advance(10.24)
	TestKit.equal(#w.hits, 0, "not before the hit moment")
	w.advance(10.25)
	TestKit.equal(#w.hits, 1, "at the hit moment")
	TestKit.equal(w.hits[1].stage, 1)
	TestKit.equal(w.hits[1].attackId, 1)
	TestKit.equal(w.hits[1].at, 10.25)
	w.advance(10.3)
	w.advance(11)
	w.advance(1000)
	TestKit.equal(#w.hits, 1, "never twice")
end

suite["a request after the swing continues the combo and cuts recovery short"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.5, "started", nil) -- swing over, Recovering: cut short
	TestKit.equal(w.memory.stage, 2)
	TestKit.equal(w.fighter.state, "Attacking")
	w.advance(0.75)
	TestKit.equal(#w.hits, 2)
	TestKit.equal(w.hits[2].stage, 2)
	TestKit.equal(w.hits[2].at, 0.75)
end

suite["a request after recovery, inside the window, still continues"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	w.advance(1.1)
	TestKit.equal(w.fighter.state, "Idle", "recovery is over")
	expectOutcome(w, 1.25, "started", nil)
	TestKit.equal(w.memory.stage, 2)
end

suite["the continuation window ends at swing end plus the window, inclusive"] = function()
	local inside = world()
	expectOutcome(inside, 0, "started", nil)
	expectOutcome(inside, 1.5, "started", nil)
	TestKit.equal(inside.memory.stage, 2, "exactly at the edge")

	local outside = world()
	expectOutcome(outside, 0, "started", nil)
	expectOutcome(outside, 1.5001, "started", nil)
	TestKit.equal(outside.memory.stage, 1, "just past the edge: a new combo")
	TestKit.equal(outside.memory.attackId, 2)
end

suite["the whole combo, then the final stage, its recovery and the reset cooldown"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.5, "started", nil)
	expectOutcome(w, 1.0, "started", nil)
	TestKit.equal(w.memory.stage, 3)
	-- During the final swing (1.0 to 1.5): nothing to hold, nothing continues.
	expectOutcome(w, 1.3, "refused", "busy")
	expectOutcome(w, 1.45, "refused", "busy")
	-- After the swing the fighter recovers until 2.0; the cooldown runs until 1.0 + 0.5 + 0.5 + 1 = 3.0.
	expectOutcome(w, 1.6, "refused", "cooldown")
	expectOutcome(w, 2.5, "refused", "cooldown")
	expectOutcome(w, 2.99, "refused", "cooldown")
	expectOutcome(w, 3.0, "started", nil)
	TestKit.equal(w.memory.stage, 1, "a new combo starts over")
	-- Three stages hit, then stage 1 of the next combo is in its swing.
	w.advance(3.25)
	local stages = {}
	for _, hit in w.hits do
		table.insert(stages, hit.stage)
	end
	TestKit.equal(table.concat(stages, ","), "1,2,3,1")
end

suite["the final stage starts no new combo while its cooldown runs, however often it is asked"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.5, "started", nil)
	expectOutcome(w, 1.0, "started", nil)
	local started = 0
	for i = 1, 200 do
		local outcome = w.click(1.5 + i * 0.0049) -- 1.5 to 2.48, all inside the cooldown
		if outcome ~= "refused" then
			started += 1
		end
	end
	TestKit.equal(started, 0, "no restart during the cooldown")
end

-- Buffering ---------------------------------------------------------------------------------------

suite["a request in the last part of a swing is held and starts when the swing ends"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.25, "held", nil) -- 0.25 before the swing ends: the buffer's edge, inclusive
	TestKit.equal(w.memory.holdUntil, 0.5)
	TestKit.equal(w.memory.stage, 1, "not started yet")
	w.advance(0.49)
	TestKit.equal(w.memory.stage, 1)
	w.advance(0.5)
	TestKit.equal(w.memory.stage, 2, "started exactly when the swing ended")
	TestKit.equal(w.fighter.state, "Attacking")
	TestKit.equal(w.memory.holdUntil, nil)
	w.advance(0.75)
	TestKit.equal(#w.hits, 2, "both hits landed, one each")
end

suite["too early to hold is refused, and only one request is held"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.2, "refused", "early")
	expectOutcome(w, 0.2499, "refused", "early")
	expectOutcome(w, 0.26, "held", nil)
	expectOutcome(w, 0.3, "refused", "held")
	expectOutcome(w, 0.45, "refused", "held")
	w.advance(0.5)
	TestKit.equal(w.memory.stage, 2, "the one held request started, once")
	TestKit.equal(w.memory.attackId, 2)
end

suite["the held request never skips a stage and is not held during the final swing"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.3, "held", nil)
	expectOutcome(w, 0.5, "refused", "early") -- stage 2 started at 0.5 and is mid-swing, too early to hold
	expectOutcome(w, 0.8, "held", nil)
	w.advance(1.0)
	TestKit.equal(w.memory.stage, 3)
	expectOutcome(w, 1.3, "refused", "busy") -- final stage: nothing is held
	TestKit.equal(w.memory.holdUntil, nil)
	w.advance(1.5)
	TestKit.equal(w.memory.stage, 3, "nothing started after the final swing")
end

suite["a held request is dropped when the fighter is stunned first"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.3, "held", nil)
	w.advance(0.4)
	TestKit.truthy(Fighter.stun(w.fighter, 0.5, 0.4), "stunned")
	LightCombo.interrupt(w.memory)
	TestKit.equal(w.memory.stage, 0, "interrupt forgets the combo")
	TestKit.equal(w.memory.holdUntil, nil, "interrupt forgets the held request")
	TestKit.equal(w.memory.hitAt, nil, "interrupt forgets the pending hit")
	w.advance(0.6)
	TestKit.equal(w.fighter.state, "Stunned", "no attack started by the held request")
	w.advance(0.9)
	TestKit.equal(w.fighter.state, "Idle")
	TestKit.equal(w.memory.stage, 0)
	TestKit.equal(#w.hits, 1, "stage 1's hit landed at 0.25 before the stun; nothing after")
	expectOutcome(w, 1.0, "started", nil)
	TestKit.equal(w.memory.stage, 1, "a fresh combo after the stun")
end

suite["a held request is dropped when the fighter dies first"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.3, "held", nil)
	w.advance(0.4)
	Fighter.kill(w.fighter)
	LightCombo.interrupt(w.memory)
	w.advance(2)
	TestKit.equal(w.fighter.state, "Dead")
	TestKit.equal(w.memory.stage, 0)
	expectOutcome(w, 3, "refused", "dead")
end

suite["a request that skipped advance still starts cleanly: no stale held request fires later"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.3, "held", nil)
	-- The caller broke the contract and did not advance first. The swing ended at 0.5.
	TestKit.equal((LightCombo.request(w.fighter, w.memory, F, 0.6)), "started")
	TestKit.equal(w.memory.stage, 2)
	TestKit.equal(w.memory.holdUntil, nil, "the held request was consumed by this start")
	w.advance(0.7)
	TestKit.equal(w.memory.stage, 2, "nothing started a third stage")
	TestKit.equal(w.memory.attackId, 2)
end

suite["a held request is checked again when it fires"] = function()
	-- The fighter is stunned without the caller reporting it: advance notices at the next event.
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.3, "held", nil)
	TestKit.truthy(Fighter.stun(w.fighter, 2, 0.35), "stunned, no interrupt call")
	w.advance(0.5)
	TestKit.equal(w.fighter.state, "Stunned")
	TestKit.equal(w.memory.stage, 0, "advance cancelled the combo on its own")
	TestKit.equal(w.memory.holdUntil, nil)
end

suite["the buffer opens exactly at the swing's end minus the buffer, with the shipped decimals too"] = function()
	-- Seconds computed as timestamps, not as a remaining duration: 2.25 - 2.05 is a hair above 0.2.
	local w = world(ShippedConfig)
	expectOutcome(w, 2, "started", nil)
	expectOutcome(w, 2.05, "held", nil)

	-- The boundary for any start time: held at the opening instant, refused just before it.
	for _, start in { 0, 0.1, 1.15, 7.3, 33.33, 100.7, 1234.5678 } do
		local opens = start
			+ ShippedConfig.stages[1].startupSeconds
			+ ShippedConfig.stages[1].activeSeconds
			- ShippedConfig.bufferSeconds
		local early = world(ShippedConfig)
		expectOutcome(early, start, "started", nil)
		expectOutcome(early, opens - 1e-6, "refused", "early")
		local boundary = world(ShippedConfig)
		expectOutcome(boundary, start, "started", nil)
		expectOutcome(
			boundary,
			boundary.memory.swingEndsAt - ShippedConfig.bufferSeconds,
			"held",
			nil
		)
	end
end

suite["the swing's end is the Fighter's own deadline, to the last bit"] = function()
	-- 63.77114701496212 + 0.10 + 0.15 is not 63.77114701496212 + 0.25: the combo must agree with the Fighter.
	for _, start in { 63.77114701496212, 0, 1.5, 100.7 } do
		local w = world(ShippedConfig)
		expectOutcome(w, start, "started", nil)
		TestKit.equal(w.memory.swingEndsAt, w.fighter.stateEndsAt, "swing end at " .. start)
	end
end

suite["a request stamped earlier than the clock cannot reopen the continuation window"] = function()
	local w = world()
	expectOutcome(w, 1, "started", nil)
	-- The window closed at 1.5 + 1 = 2.5. The fighter's clock is at 3 once this advance has run.
	w.advance(3)
	expectOutcome(w, 2.0, "started", nil) -- stamped inside the old window, but the clock says 3
	TestKit.equal(w.memory.stage, 1, "stage 1 again, not stage 2")
end

suite["a short stun nobody reported still cancels the hit, even if it ended before the hit moment"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	TestKit.truthy(Fighter.stun(w.fighter, 0.1, 0.05), "stunned 0.05 to 0.15, interrupt not called")
	w.advance(5)
	TestKit.equal(#w.hits, 0, "the hit at 0.25 is dropped")
	TestKit.equal(w.memory.stage, 0)
end

suite["a held final stage that is stunned leaves its cooldown in force"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil) -- stage 1: swing to 0.5
	expectOutcome(w, 0.3, "held", nil)
	expectOutcome(w, 0.8, "held", nil) -- stage 2 started at 0.5, swing to 1.0: stage 3 will start at 1.0
	w.advance(1.0)
	TestKit.equal(w.memory.stage, 3, "the held request started the final stage")
	TestKit.truthy(Fighter.stun(w.fighter, 0.2, 1.1), "stunned during the final swing")
	LightCombo.interrupt(w.memory)
	w.advance(1.5)
	TestKit.equal(w.fighter.state, "Idle")
	TestKit.equal(#w.hits, 2, "stages 1 and 2 landed; the stunned stage 3 did not")
	-- The final stage's cooldown started when it did (1.0) and lasts swing + recovery + 1 = 2 s.
	expectOutcome(w, 1.5, "refused", "cooldown")
	expectOutcome(w, 2.9, "refused", "cooldown")
	expectOutcome(w, 3.0, "started", nil)
	TestKit.equal(w.memory.stage, 1, "a new combo")
end

-- Interruption --------------------------------------------------------------------------------------

suite["a stun before the hit moment cancels the hit"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	w.advance(0.1)
	TestKit.truthy(Fighter.stun(w.fighter, 0.5, 0.1), "stunned")
	LightCombo.interrupt(w.memory)
	w.advance(5)
	TestKit.equal(#w.hits, 0)
end

suite["an unreported stun before the hit moment still cancels the hit"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	TestKit.truthy(Fighter.stun(w.fighter, 0.5, 0.1), "stunned, interrupt not called")
	w.advance(5)
	TestKit.equal(#w.hits, 0)
	TestKit.equal(w.memory.stage, 0)
end

suite["a stun after the hit moment does not undo the hit"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	w.advance(0.3)
	TestKit.equal(#w.hits, 1)
	Fighter.stun(w.fighter, 0.5, 0.3)
	LightCombo.interrupt(w.memory)
	w.advance(5)
	TestKit.equal(#w.hits, 1)
end

suite["death before the hit moment cancels the hit"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	Fighter.kill(w.fighter)
	LightCombo.interrupt(w.memory)
	w.advance(5)
	TestKit.equal(#w.hits, 0)
	TestKit.equal(w.fighter.state, "Dead")
end

suite["a new life starts clean: a new Fighter and a new Memory"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.5, "started", nil)
	Fighter.kill(w.fighter)
	local fresh = world()
	expectOutcome(fresh, 100, "started", nil)
	TestKit.equal(fresh.memory.stage, 1, "stage 1, not 3")
	TestKit.equal(fresh.memory.attackId, 1)
end

suite["requests are refused for the dead, the stunned and fighters doing something else"] = function()
	local dead = world()
	Fighter.kill(dead.fighter)
	expectOutcome(dead, 1, "refused", "dead")

	local stunned = world()
	Fighter.stun(stunned.fighter, 1, 0)
	expectOutcome(stunned, 0.5, "refused", "state")
	expectOutcome(stunned, 1.0, "started", nil)

	local dashing = world()
	TestKit.truthy(
		Fighter.start(
			dashing.fighter,
			{ state = "Dashing", activeSeconds = 1, recoverySeconds = 1 },
			0
		),
		"dash started"
	)
	expectOutcome(dashing, 0.5, "refused", "state")

	local dodging = world()
	Fighter.start(
		dodging.fighter,
		{ state = "Dodging", activeSeconds = 1, recoverySeconds = 0.5 },
		0
	)
	expectOutcome(dodging, 0.5, "refused", "state")
end

suite["an attack started outside the combo (not by it) is busy, never held"] = function()
	local w = world()
	Fighter.start(w.fighter, { state = "Attacking", activeSeconds = 1, recoverySeconds = 1 }, 0)
	expectOutcome(w, 0.9, "refused", "busy")
end

-- Time -----------------------------------------------------------------------------------------------

suite["a late advance runs every event in order, once"] = function()
	local w = world()
	expectOutcome(w, 0, "started", nil)
	expectOutcome(w, 0.3, "held", nil)
	w.advance(10) -- one call, long after everything
	local order = {}
	for _, hit in w.hits do
		table.insert(order, hit.stage .. "@" .. hit.at)
	end
	TestKit.equal(table.concat(order, " "), "1@0.25 2@0.75")
	TestKit.equal(w.fighter.state, "Idle")
	TestKit.equal(w.memory.stage, 2)
	TestKit.equal(w.memory.hitAt, nil)
end

suite["nextEventAt is the soonest of the state end, the hit and the held start"] = function()
	local w = world()
	TestKit.equal(LightCombo.nextEventAt(w.fighter, w.memory), nil, "idle: nothing due")
	expectOutcome(w, 0, "started", nil)
	TestKit.equal(
		LightCombo.nextEventAt(w.fighter, w.memory),
		0.25,
		"the hit, before the swing ends"
	)
	w.advance(0.25)
	TestKit.equal(LightCombo.nextEventAt(w.fighter, w.memory), 0.5, "the swing ends")
	expectOutcome(w, 0.3, "held", nil)
	TestKit.equal(
		LightCombo.nextEventAt(w.fighter, w.memory),
		0.5,
		"state end and held start together"
	)
	w.advance(0.5)
	TestKit.equal(LightCombo.nextEventAt(w.fighter, w.memory), 0.75, "the next stage's hit")
end

suite["a clock that goes backwards changes nothing"] = function()
	local w = world()
	expectOutcome(w, 5, "started", nil)
	w.advance(5.3)
	TestKit.equal(#w.hits, 1)
	w.advance(1) -- an earlier time
	TestKit.equal(#w.hits, 1)
	TestKit.equal(w.fighter.state, "Attacking")
	w.advance(5.5)
	TestKit.equal(w.fighter.state, "Recovering")
end

suite["a non-finite time is a programmer error"] = function()
	local w = world()
	TestKit.falsy((pcall(LightCombo.advance, w.fighter, w.memory, F, 0 / 0)), "NaN advance")
	TestKit.falsy(
		(pcall(LightCombo.advance, w.fighter, w.memory, F, math.huge)),
		"infinite advance"
	)
	TestKit.falsy((pcall(LightCombo.request, w.fighter, w.memory, F, 0 / 0)), "NaN request")
end

suite["fighters are isolated from each other"] = function()
	local a, b = world(), world()
	expectOutcome(a, 0, "started", nil)
	expectOutcome(a, 0.5, "started", nil)
	expectOutcome(b, 0.6, "started", nil)
	TestKit.equal(a.memory.stage, 2)
	TestKit.equal(b.memory.stage, 1, "b is on its own first stage")
	a.advance(5)
	TestKit.equal(#b.hits, 0, "b's hit has not landed yet")
	TestKit.equal(#a.hits, 2)
end

-- Several fighters ---------------------------------------------------------------------------------------

type Duel = {
	slots: { LightCombo.Slot },
	byId: { [number]: LightCombo.Slot },
	resolved: { string },
	advance: (now: number) -> (),
	click: (id: number, now: number) -> (LightCombo.Outcome, LightCombo.Refusal?),
}

-- Every hit lands on "the other fighter" for the stage's damage. Fighter 2's hits also stun, for 1 s.
-- This is what the server adapter does with Shared/Hit's answer, minus the geometry.
local function duel(health: number, order: { number }): Duel
	local byId: { [number]: LightCombo.Slot } = {}
	for id = 1, 2 do
		byId[id] = { id = id, fighter = Fighter.new(health), combo = LightCombo.new() }
	end
	local slots: { LightCombo.Slot } = {}
	for _, id in order do
		table.insert(slots, byId[id])
	end
	local resolved: { string } = {}
	local function resolve(slot: LightCombo.Slot, event: LightCombo.Event)
		table.insert(resolved, slot.id .. "@" .. event.at)
		local victim = byId[3 - slot.id]
		local _, died = Fighter.damage(victim.fighter, F.stages[event.stage].damage)
		local stunned = not died and slot.id == 2 and Fighter.stun(victim.fighter, 1, event.at)
		if died or stunned then
			LightCombo.interrupt(victim.combo)
		end
	end
	local function advance(now: number)
		LightCombo.advanceAll(slots, F, now, resolve)
	end
	local function click(id: number, now: number): (LightCombo.Outcome, LightCombo.Refusal?)
		advance(now)
		return LightCombo.request(byId[id].fighter, byId[id].combo, F, now)
	end
	return { slots = slots, byId = byId, resolved = resolved, advance = advance, click = click }
end

suite["the earlier hit lands first, whichever fighter is listed first"] = function()
	for _, order in { { 1, 2 }, { 2, 1 } } do
		-- Fighter 1 hits at 0.25 and kills fighter 2, who would have hit at 0.26.
		local d = duel(10, order)
		TestKit.equal((d.click(1, 0)), "started")
		TestKit.equal((d.click(2, 0.01)), "started")
		d.advance(1) -- one late call, long after both
		TestKit.equal(table.concat(d.resolved, " "), "1@0.25", "fighter 2's hit was cancelled")
		TestKit.equal(d.byId[2].fighter.state, "Dead")
		TestKit.equal(d.byId[1].fighter.health, 10, "fighter 1 was never hit")
		TestKit.equal(d.byId[2].combo.hitAt, nil)
	end
end

suite["hits at the same instant are a trade, resolved in id order"] = function()
	for _, order in { { 1, 2 }, { 2, 1 } } do
		local d = duel(10, order)
		TestKit.equal((d.click(1, 0)), "started")
		TestKit.equal((d.click(2, 0)), "started")
		d.advance(1)
		TestKit.equal(table.concat(d.resolved, " "), "1@0.25 2@0.25")
		TestKit.equal(d.byId[1].fighter.state, "Dead", "neither is spared")
		TestKit.equal(d.byId[2].fighter.state, "Dead", "neither is spared")
	end
end

suite["a stun that lands between two pending hits cancels the later one"] = function()
	local d = duel(100, { 1, 2 })
	TestKit.equal((d.click(1, 0)), "started") -- hit at 0.25, swing to 0.5
	TestKit.equal((d.click(1, 0.3)), "held") -- stage 2 starts at 0.5, hits at 0.75
	TestKit.equal((d.click(2, 0.35)), "started") -- fighter 2 hits at 0.6 and stuns
	d.advance(2) -- everything at once
	TestKit.equal(table.concat(d.resolved, " "), "1@0.25 2@0.6", "no hit at 0.75")
	TestKit.equal(d.byId[1].fighter.health, 90)
	TestKit.equal(d.byId[2].fighter.health, 90)
	TestKit.equal(d.byId[1].combo.stage, 0, "fighter 1's combo was interrupted")
end

suite["advanceAll brings every fighter to the same time and handles nothing, or nobody"] = function()
	local d = duel(100, { 1, 2 })
	d.advance(5)
	TestKit.equal(d.byId[1].fighter.at, 5)
	TestKit.equal(d.byId[2].fighter.at, 5)
	TestKit.equal(#d.resolved, 0)
	LightCombo.advanceAll({}, F, 5, function()
		error("nothing to resolve")
	end)
	TestKit.falsy((pcall(LightCombo.advanceAll, d.slots, F, 0 / 0, function() end)), "NaN time")
end

-- Properties ------------------------------------------------------------------------------------------

suite["random play: hits land exactly when the fixture's swings say, and never after a stun or death"] = function()
	-- Park-Miller generator: reproducible, and good enough for a test.
	local seed = 48271
	local function random(): number
		seed = (seed * 48271) % 2147483647
		return seed / 2147483647
	end

	-- An independent model of the fixture, kept from the click outcomes and the test's own stuns and kills,
	-- never from the implementation's memory: every swing lasts 0.5 s and its hit lands 0.25 s in, in every
	-- stage. A held request starts the instant the swing ends. A stun or death takes away every hit and
	-- every held start that has not happened yet.
	local SWING, HIT = 0.5, 0.25
	type Model = { expected: { number }, lastStart: number, hold: boolean, holdStarts: number }
	local function newModel(): Model
		return { expected = {}, lastStart = -100, hold = false, holdStarts = 0 }
	end
	local function settle(m: Model, now: number)
		if m.hold and m.lastStart + SWING <= now then
			m.lastStart += SWING
			table.insert(m.expected, m.lastStart + HIT)
			m.hold = false
			m.holdStarts += 1
		end
	end
	local function cancel(m: Model, now: number)
		settle(m, now)
		m.hold = false
		for index = #m.expected, 1, -1 do
			if m.expected[index] > now then
				table.remove(m.expected, index)
			end
		end
	end

	local starts, holds, stuns, deaths, cooldownRefusals = 0, 0, 0, 0, 0
	local modelHits, modelHoldStarts = 0, 0

	-- One life is over: the hits that landed are the hits the model expected, at the same times.
	local function audit(w: World, m: Model, label: string)
		table.sort(m.expected)
		TestKit.equal(#w.hits, #m.expected, label .. ": number of hits")
		local seen: { [number]: boolean } = {}
		for index, hit in w.hits do
			TestKit.falsy(seen[hit.attackId], label .. ": attack " .. hit.attackId .. " hit twice")
			seen[hit.attackId] = true
			TestKit.truthy(
				math.abs(hit.at - m.expected[index]) < 1e-9,
				label .. ": hit " .. index .. " at " .. hit.at .. ", expected " .. m.expected[index]
			)
			TestKit.truthy(hit.attackId >= 1 and hit.attackId <= w.memory.attackId, label)
		end
		modelHits += #m.expected
		modelHoldStarts += m.holdStarts
	end

	for run = 1, 60 do
		local w = world()
		local m = newModel()
		local now = 0
		for _ = 1, 120 do
			now += random() * 0.4
			local roll = random()
			if roll < 0.7 then
				local outcome, why = w.click(now)
				settle(m, now)
				if outcome == "started" then
					starts += 1
					m.lastStart = now
					table.insert(m.expected, now + HIT)
				elseif outcome == "held" then
					holds += 1
					m.hold = true
				elseif why == "cooldown" then
					cooldownRefusals += 1
				end
			elseif roll < 0.85 then
				w.advance(now)
				if Fighter.stun(w.fighter, 0.2 + random() * 0.6, now) then
					LightCombo.interrupt(w.memory)
					stuns += 1
					cancel(m, now)
				end
			elseif roll < 0.88 then
				w.advance(now)
				local hitsBefore = #w.hits
				if Fighter.kill(w.fighter) then
					LightCombo.interrupt(w.memory)
					deaths += 1
					cancel(m, now)
					w.advance(now + 10)
					TestKit.equal(#w.hits, hitsBefore, "a hit landed after death")
					TestKit.equal(w.fighter.state, "Dead")
				end
				audit(w, m, "run " .. run .. " life")
				w = world() -- a new life: a new Fighter and Memory, as the server does
				m = newModel()
			else
				w.advance(now)
			end
			TestKit.truthy(
				w.memory.stage >= 0 and w.memory.stage <= #F.stages,
				"stage out of range"
			)
			TestKit.equal(w.fighter.health, 100, "health is not the combo's business")
		end
		w.advance(now + 100) -- let every pending hit land
		settle(m, now + 100)
		audit(w, m, "run " .. run)
	end
	TestKit.truthy(starts >= 100, "coverage: starts " .. starts)
	TestKit.truthy(holds >= 10, "coverage: holds " .. holds)
	TestKit.truthy(modelHoldStarts >= 5, "coverage: held starts the model saw " .. modelHoldStarts)
	TestKit.truthy(modelHits >= 50, "coverage: hits " .. modelHits)
	TestKit.truthy(stuns >= 20, "coverage: stuns " .. stuns)
	TestKit.truthy(deaths >= 5, "coverage: deaths " .. deaths)
	TestKit.truthy(cooldownRefusals >= 1, "coverage: cooldown refusals " .. cooldownRefusals)
end

return suite
