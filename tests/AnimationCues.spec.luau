--!strict
local Abilities = require("../src/shared/Config/Abilities")
local AnimationCues = require("../src/shared/AnimationCues")
local Animations = require("../src/shared/Config/Animations")
local Awakening = require("../src/shared/Config/Awakening")
local DashConfig = require("../src/shared/Config/Dash")
local LightCombo = require("../src/shared/Config/LightCombo")
local Presentation = require("../src/shared/Presentation")
local Styles = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")
local Brawler = Styles.defs.inferno_brawler

local suite: TestKit.Suite = {}

local ME, THEM = 1, 2

local function has(list: { string }?, key: string): boolean
	return list ~= nil and table.find(list, key) ~= nil
end

suite["every animation entry is well formed and no id is invented"] = function()
	local fits = { cast = true, swing = true, dash = true }
	for key, entry in Animations.moves do
		TestKit.equal(entry.id, nil, key .. " has an id nobody reported")
		TestKit.truthy(
			(entry.fitTo == nil) ~= (entry.speed == nil),
			key .. " needs exactly one of fitTo and speed"
		)
		TestKit.truthy(entry.fitTo == nil or fits[entry.fitTo], key .. " fits to an unknown timing")
		TestKit.truthy(entry.speed == nil or entry.speed > 0, key .. " speed must be positive")
		TestKit.truthy(entry.fadeIn >= 0 and entry.fadeOut >= 0, key .. " fades are not negative")
		if entry.fallback then
			local base = Animations.moves[entry.fallback]
			TestKit.truthy(
				base ~= nil and base.fallback == nil,
				key .. " falls back to one real move"
			)
		end
	end
	for ability, key in Animations.awakened do
		TestKit.truthy(Abilities.awakened[ability] ~= nil, ability .. " has no Awakened form")
		TestKit.equal(Animations.moves[key].fallback, ability, key .. " falls back to its base")
	end
	for stage in LightCombo.stages do
		TestKit.equal(Animations.moves["Light" .. stage].fitTo, "swing", "Light" .. stage)
	end
	TestKit.equal(Animations.moves.Dash.fitTo, "dash", "Dash fits the dash")
	TestKit.truthy(Animations.moves.Block.looped, "Block is held")
end

suite["a cast plays its ability stretched to its cast and recovery, and fades other moves"] = function()
	for _, id in Brawler.loadout do
		local cue = AnimationCues.forEvent(Presentation.cast(ME, id), false)
		assert(cue, id .. " has a cue")
		local def = Abilities.defs[id]
		TestKit.equal(cue.play, id, "plays its own key")
		TestKit.equal(cue.fitSeconds, def.castSeconds + def.recoverySeconds, id .. " timing")
		TestKit.truthy(has(cue.stop, "Light1") and has(cue.stop, "Dash"), "fades other moves")
		TestKit.falsy(has(cue.stop, id), "does not fade itself")
		TestKit.falsy(has(cue.stop, "HitHeavy"), "does not fade a hit reaction")
	end
	local awaken = AnimationCues.forEvent(Presentation.cast(ME, Awakening.cast.id), false)
	assert(awaken, "the activation cast has a cue")
	TestKit.equal(awaken.play, "Awaken", "the activation cast")
	TestKit.equal(
		awaken.fitSeconds,
		Awakening.cast.castSeconds + Awakening.cast.recoverySeconds,
		"Awaken timing"
	)
end

suite["an Awakened caster plays the Awakened form at the Awakened timing"] = function()
	local cue = AnimationCues.forEvent(Presentation.cast(ME, "InfernalRoar"), true)
	assert(cue, "a cue")
	local def = Abilities.awakened.InfernalRoar
	TestKit.equal(cue.play, "HookRoar", "Hook Roar")
	TestKit.equal(cue.fitSeconds, def.castSeconds + def.recoverySeconds, "the longer Awakened cast")
	TestKit.truthy(has(cue.stop, "InfernalRoar"), "the base form is another move")
	local breaker = AnimationCues.forEvent(Presentation.cast(ME, "IgnitionFist"), true)
	TestKit.equal(breaker and breaker.play, "BreakerFist", "Breaker Fist")
	local rebound = AnimationCues.forEvent(Presentation.cast(ME, "CrimsonRush"), true)
	TestKit.equal(rebound and rebound.play, "ReboundRush", "Rebound Rush")
end

suite["an Awakened form with no id falls back to its base move, and a move with neither is silent"] = function()
	local moves = {
		IgnitionFist = {
			priority = "Action2",
			fadeIn = 0,
			fadeOut = 0,
			looped = false,
			fitTo = "cast",
			id = "rbxassetid://1",
		},
		BreakerFist = {
			priority = "Action2",
			fadeIn = 0,
			fadeOut = 0,
			looped = false,
			fitTo = "cast",
			fallback = "IgnitionFist",
		},
		HookRoar = {
			priority = "Action2",
			fadeIn = 0,
			fadeOut = 0,
			looped = false,
			fitTo = "cast",
			fallback = "InfernalRoar",
		},
		InfernalRoar = {
			priority = "Action2",
			fadeIn = 0,
			fadeOut = 0,
			looped = false,
			fitTo = "cast",
		},
	} :: { [string]: Animations.Animation }
	TestKit.equal(AnimationCues.playable("BreakerFist", moves), "IgnitionFist", "falls back")
	TestKit.equal(AnimationCues.playable("IgnitionFist", moves), "IgnitionFist", "its own id")
	TestKit.equal(AnimationCues.playable("HookRoar", moves), nil, "neither has an id")
	TestKit.equal(AnimationCues.playable("Nope", moves), nil, "unknown key")
	local own = table.clone(moves)
	own.BreakerFist = table.clone(moves.BreakerFist)
	own.BreakerFist.id = "rbxassetid://2"
	TestKit.equal(AnimationCues.playable("BreakerFist", own), "BreakerFist", "its own id wins")
	TestKit.equal(
		AnimationCues.playable("Light1", Animations.moves),
		nil,
		"today nothing has an id"
	)
end

suite["light stages play their own key, the finisher included, stretched to the stage"] = function()
	for index, stage in LightCombo.stages do
		local cue = AnimationCues.forEvent(Presentation.swing(ME, index), false)
		assert(cue, "stage " .. index)
		TestKit.equal(cue.play, "Light" .. index, "stage key")
		TestKit.equal(
			cue.fitSeconds,
			stage.startupSeconds + stage.activeSeconds + stage.recoverySeconds,
			"stage timing"
		)
		TestKit.falsy(has(cue.stop, "Light" .. index), "does not fade itself")
	end
	local finisher = AnimationCues.forEvent(Presentation.swing(ME, 4), false)
	TestKit.equal(finisher and finisher.play, "Light4", "the finisher is its own key")
	TestKit.truthy(finisher and has(finisher.stop, "Light3"), "the finisher cuts stage 3")
	local over = #LightCombo.stages + 1
	TestKit.equal(AnimationCues.forEvent(Presentation.swing(ME, over), false), nil, "no such stage")
	TestKit.equal(
		AnimationCues.forEvent({ kind = "Swing", who = ME, stage = 1.5 }, false),
		nil,
		"half a stage"
	)
	TestKit.equal(
		AnimationCues.forEvent({ kind = "Swing", who = ME, stage = 0 }, false),
		nil,
		"stage 0"
	)
end

suite["a dash plays Dash for the dash and its recovery"] = function()
	local cue = AnimationCues.forEvent(Presentation.dash(ME, 1, 0), false)
	assert(cue, "a cue")
	TestKit.equal(cue.play, "Dash", "Dash")
	TestKit.equal(cue.fitSeconds, DashConfig.durationSeconds + DashConfig.recoverySeconds, "timing")
end

suite["hits: light, heavy by amount or knockback, none when blocked or with no attacker"] = function()
	local light = AnimationCues.forEvent(Presentation.hit(ME, THEM, nil, 6, false), false)
	TestKit.equal(light and light.play, "HitLight", "a light swing")
	TestKit.equal(light and light.stop, nil, "a reaction fades nothing")
	local big = AnimationCues.forEvent(
		Presentation.hit(ME, THEM, nil, Animations.heavyHitAmount, false),
		false
	)
	TestKit.equal(big and big.play, "HitHeavy", "the threshold itself is heavy")
	local roar = AnimationCues.forEvent(Presentation.hit(ME, THEM, "InfernalRoar", 1, false), false)
	TestKit.equal(roar and roar.play, "HitHeavy", "knockback is heavy whatever the amount")
	local fist = AnimationCues.forEvent(Presentation.hit(ME, THEM, "IgnitionFist", 9, false), false)
	TestKit.equal(fist and fist.play, "HitLight", "no knockback, under the threshold")
	local unknown =
		AnimationCues.forEvent(Presentation.hit(ME, THEM, "NoSuchAbility", 3, false), false)
	TestKit.equal(unknown and unknown.play, "HitLight", "an unknown ability reads by amount")
	TestKit.equal(
		AnimationCues.forEvent(Presentation.hit(ME, THEM, nil, 30, true), false),
		nil,
		"blocked"
	)
	TestKit.equal(
		AnimationCues.forEvent(Presentation.hit(ME, nil, nil, 3, false), false),
		nil,
		"a burn tick"
	)
	TestKit.equal(
		AnimationCues.forEvent(Presentation.hit(ME, THEM, nil, 0, false), false),
		nil,
		"no damage"
	)
end

suite["an interrupted cast fades both forms of its animation and plays nothing"] = function()
	local cue = AnimationCues.forEvent(Presentation.interrupted(ME, "InfernalRoar"), false)
	assert(cue, "a cue")
	TestKit.equal(cue.play, nil, "plays nothing")
	TestKit.truthy(has(cue.stop, "InfernalRoar") and has(cue.stop, "HookRoar"), "both forms")
	local awaken = AnimationCues.forEvent(Presentation.interrupted(ME, Awakening.cast.id), true)
	TestKit.truthy(awaken and has(awaken.stop, "Awaken"), "the activation cast")
	TestKit.equal(
		AnimationCues.forEvent(Presentation.interrupted(ME, "Nope"), false),
		nil,
		"unknown"
	)
end

suite["malformed, unknown and unanimated events give no cue"] = function()
	local cases: { [string]: unknown } = {
		["not a table"] = "Cast",
		["unknown kind"] = { kind = "Teleport", who = ME },
		["missing ability"] = { kind = "Cast", who = ME },
		["extra field"] = { kind = "Cast", who = ME, ability = "IgnitionFist", damage = 99 },
		["NaN who"] = { kind = "Dash", who = 0 / 0, dx = 1, dz = 0 },
		["unknown ability"] = Presentation.cast(ME, "NoSuchAbility"),
		["an ability with no animation"] = Presentation.cast(ME, "EmberBurst"),
		["a launch"] = Presentation.launch(ME, "IgnitionFist", 0, 0, 0, 1, 0, 8),
		["awakened"] = Presentation.awakened(ME),
		["a cloud"] = Presentation.cloudEnd(3),
	}
	for name, event in cases do
		TestKit.equal(AnimationCues.forEvent(event, false), nil, name)
	end
	TestKit.equal(AnimationCues.forEvent(nil, false), nil, "nil")
end

suite["combat states: Block held, Stunned cuts moves, Dead stops all and plays Defeat"] = function()
	local block = AnimationCues.forState("Idle", "Blocking")
	TestKit.equal(block and block.play, "Block", "raise")
	local lower = AnimationCues.forState("Blocking", "Idle")
	TestKit.truthy(lower and lower.play == nil and has(lower.stop, "Block"), "lower")
	local stunned = AnimationCues.forState("Attacking", "Stunned")
	assert(stunned, "a stun cue")
	TestKit.equal(stunned.play, nil, "a stun plays nothing itself")
	TestKit.truthy(has(stunned.stop, "Light2") and has(stunned.stop, "IgnitionFist"), "cuts moves")
	TestKit.truthy(has(stunned.stop, "Block"), "cuts a block")
	TestKit.falsy(has(stunned.stop, "HitHeavy"), "keeps the hit reaction that caused it")
	local dead = AnimationCues.forState("Stunned", "Dead")
	assert(dead, "a death cue")
	TestKit.equal(dead.play, "Defeat", "Defeat")
	for key in Animations.moves do
		TestKit.truthy(has(dead.stop, key), "death stops " .. key)
	end
	local back = AnimationCues.forState("Dead", "Idle")
	TestKit.truthy(
		back and back.play == nil and has(back.stop, "Defeat"),
		"a respawn clears Defeat"
	)
	TestKit.equal(
		AnimationCues.forState("Idle", "Attacking"),
		nil,
		"the swing event animates attacks"
	)
	TestKit.equal(AnimationCues.forState("Blocking", "Blocking"), nil, "no change")
	TestKit.equal(AnimationCues.forState("Idle", "Flying"), nil, "not a state")
	TestKit.equal(AnimationCues.forState("Idle", nil), nil, "attribute removed")
	local first = AnimationCues.forState(nil, "Blocking")
	TestKit.equal(first and first.play, "Block", "first seen while blocking")
end

suite["speed stretches a fitted clip to the move and keeps a fixed one"] = function()
	local fitted = Animations.moves.IgnitionFist
	TestKit.equal(AnimationCues.speed(fitted, 0.7, 0.35), 2, "0.7 s clip over 0.35 s")
	TestKit.equal(AnimationCues.speed(fitted, 0, 0.35), 1, "not loaded yet: as authored")
	TestKit.equal(AnimationCues.speed(fitted, 0.7, nil), 1, "no timing given")
	TestKit.equal(AnimationCues.speed(fitted, 0.7, 0), 1, "zero timing")
	TestKit.equal(
		AnimationCues.speed(Animations.moves.Block, 2, 0.5),
		1,
		"a fixed speed ignores timing"
	)
end

suite["Charging holds Charge, and leaving it, a stun or a defeat ends it"] = function()
	local start = AnimationCues.forState("Idle", "Charging") :: AnimationCues.Cue
	TestKit.equal(start.play, "Charge", "charging plays Charge")
	TestKit.truthy(table.find(start.stop :: { string }, "Light1") ~= nil, "and stops the moves")
	local stop = AnimationCues.forState("Charging", "Recovering") :: AnimationCues.Cue
	TestKit.equal(stop.play, nil, "letting go plays nothing")
	TestKit.truthy(table.find(stop.stop :: { string }, "Charge") ~= nil, "and ends Charge")
	local stunned = AnimationCues.forState("Charging", "Stunned") :: AnimationCues.Cue
	TestKit.truthy(table.find(stunned.stop :: { string }, "Charge") ~= nil, "a hit cuts the charge")
end

suite["a dash plays the clip of the way the body went, each falling back to Dash"] = function()
	local cases = {
		{ 1, 0, "DashForward" },
		{ -1, 0, "DashBack" },
		{ 0, 1, "DashRight" },
		{ 0, -1, "DashLeft" },
	}
	for _, case in cases do
		local cue = AnimationCues.forEvent(
			Presentation.dash(ME, 1, 0),
			false,
			{ forward = case[1] :: number, right = case[2] :: number }
		)
		TestKit.equal(cue and cue.play, case[3], case[3])
		TestKit.truthy(cue ~= nil and has(cue.stop, "Dash"), case[3] .. " fades the plain Dash")
		TestKit.equal(
			Animations.moves[case[3] :: string].fallback,
			"Dash",
			case[3] .. " falls back"
		)
	end
end

suite["locomotion stances fade each other, never a move, and only a defeat fades them"] = function()
	local run = AnimationCues.forStance("Run", 1.2) :: AnimationCues.Cue
	TestKit.equal(run.play, "Run", "plays Run")
	TestKit.equal(run.rate, 1.2, "at the body's rate")
	TestKit.truthy(has(run.stop, "Idle") and has(run.stop, "Fall"), "fades the other stances")
	TestKit.falsy(
		has(run.stop, "Run") or has(run.stop, "Land"),
		"not itself, not the Land one-shot"
	)
	TestKit.falsy(has(run.stop, "Light1") or has(run.stop, "Block"), "no move")
	TestKit.equal(AnimationCues.forStance("Land", 1), nil, "Land is no stance")
	local land = AnimationCues.forLand()
	TestKit.equal(land.play, "Land", "Land")
	TestKit.truthy(has(land.stop, "Fall"), "ends the fall")
	local stun = AnimationCues.forState("Idle", "Stunned") :: AnimationCues.Cue
	TestKit.falsy(has(stun.stop, "Run") or has(stun.stop, "Idle"), "a stun keeps the body moving")
	local move = AnimationCues.forEvent(Presentation.dash(ME, 1, 0), false) :: AnimationCues.Cue
	TestKit.falsy(has(move.stop, "Run"), "a move leaves locomotion alone")
	TestKit.truthy(has(move.stop, "DashLeft"), "a move fades the other moves")
	local dead = AnimationCues.forState("Idle", "Dead") :: AnimationCues.Cue
	TestKit.truthy(
		has(dead.stop, "Run") and has(dead.stop, "CombatIdle"),
		"a defeat fades locomotion"
	)
end

return suite
