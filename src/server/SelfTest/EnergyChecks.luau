--!strict
--[[
	Studio self-test checks of Elemental Energy (docs/STUDIO_TEST_PLAN.md S19): costs and refusals, charging (its
	startup, its rate, letting go, a full bar), a hit ending a charge, melee rewards, Awakening, and a new life.
	Every number is Provisional (Config/Energy). The CombatDebug command "energy", with a number, sets a fighter's
	energy, so each check starts from a known value; regeneration keeps running, so values are judged within a
	margin worked out from the time that passed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Energy)
local Fixture = require(script.Parent.Fixture)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local UltRules = require(ReplicatedStorage.Shared.UltRules)

local MARGIN = 1.5 -- energy: a server frame or two of regeneration either way, and the request's own delay

local function energyOf(ctx: Fixture.Context, player: Player): number
	local state = ctx.invoke("energy", player.Name)
	return if type(state) == "table" then state.value else -1
end

local function stateOf(character: Model): string
	return tostring(character:GetAttribute("CombatState"))
end

local function near(value: number, expected: number): boolean
	return math.abs(value - expected) <= MARGIN
end

local function prepare(ctx: Fixture.Context)
	ctx.invoke("style", "", "inferno_brawler")
	ctx.defer(function()
		for _, player in ctx.players do
			ctx.invoke("uncharge", player.Name)
			ctx.invoke("awakening", player.Name, 0)
		end
		ctx.invoke("style", "", "duo")
	end)
end

local tests: { Fixture.Test } = {
	{
		id = "S19-1",
		title = "Abilities cost energy, a request without enough is refused and takes nothing (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			ctx.fresh(a, true)
			task.wait(0.5)
			ctx.check(
				"spawn",
				near(energyOf(ctx, a), Config.max),
				string.format("a new life has %.1f (expected %d)", energyOf(ctx, a), Config.spawn)
			)
			ctx.invoke("energy", a.Name, 10)
			local refused = ctx.invoke("ability", a.Name, { slot = 3 })
			local after = energyOf(ctx, a)
			ctx.check(
				"refused",
				refused == false and near(after, 10),
				string.format(
					"Infernal Roar (cost %d) with 10: accepted %s (expected false), energy after %.1f (expected 10)",
					Config.costs.InfernalRoar,
					tostring(refused),
					after
				)
			)
			ctx.invoke("energy", a.Name, Config.costs.InfernalRoar)
			local paid = ctx.invoke("ability", a.Name, { slot = 3 })
			local left = energyOf(ctx, a)
			ctx.check(
				"paid",
				paid == true and near(left, 0),
				string.format(
					"with exactly %d: accepted %s (expected true), energy after %.1f (expected 0)",
					Config.costs.InfernalRoar,
					tostring(paid),
					left
				)
			)
		end,
	},
	{
		id = "S19-2",
		title = "R charges: nothing in the startup, then the charging rate, a second press refused, letting go recovers (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			local ca = ctx.fresh(a, true)
			task.wait(0.5)
			ctx.invoke("energy", a.Name, 40)
			local humanoid = ca:FindFirstChildOfClass("Humanoid")
			local function jumpOf(): string
				return if humanoid
					then string.format("%.1f/%.1f", humanoid.JumpHeight, humanoid.JumpPower)
					else "none"
			end
			local jumpBefore = jumpOf()
			local began = ctx.invoke("charge", a.Name)
			local startedAt = os.clock()
			local base = energyOf(ctx, a)
			local twice = ctx.invoke("charge", a.Name)
			local charging = stateOf(ca)
			local gainAt = ca:GetAttribute(Presentation.chargeGainAtAttribute())
			local jumpCharging = jumpOf()
			task.wait(Config.chargeStartupSeconds - 0.1)
			local inStartup = energyOf(ctx, a)
			local sampledAt = os.clock() - startedAt
			task.wait(1.1)
			local held = os.clock() - startedAt
			local gained = energyOf(ctx, a)
			local expected = base + (held - Config.chargeStartupSeconds) * Config.chargePerSecond
			local released = ctx.invoke("uncharge", a.Name)
			local recovering = stateOf(ca)
			task.wait(Config.chargeRecoverySeconds + 0.15)
			local jumpAfter = jumpOf()
			local plantedDetail = string.format(
				"jump height/power before %s, while charging %s (expected 0.0/0.0), after the release %s (expected as before)",
				jumpBefore,
				jumpCharging,
				jumpAfter
			)
			if began ~= true or jumpBefore == "none" or jumpBefore == "0.0/0.0" then
				ctx.inconclusive(
					"planted",
					plantedDetail .. " (no charge, or nothing to take away)"
				)
			else
				ctx.check(
					"planted",
					jumpCharging == "0.0/0.0" and jumpAfter == jumpBefore,
					plantedDetail
				)
			end
			local detail = string.format(
				"charge %s, second press %s (expected false), state %s, gain-at published %s; at the press %.2f, in the startup %.2f (expected the same: no passive either); after %.2f s %.1f (expected %.1f); release %s, then %s, then %s",
				tostring(began),
				tostring(twice),
				charging,
				tostring(type(gainAt) == "number"),
				base,
				inStartup,
				held,
				gained,
				expected,
				tostring(released),
				recovering,
				stateOf(ca)
			)
			if began ~= true or sampledAt >= Config.chargeStartupSeconds then
				-- A hitch that let the startup sample fall after the startup says nothing about the startup.
				ctx.inconclusive(
					"charge",
					detail .. string.format(" (startup sampled at +%.2f s)", sampledAt)
				)
			else
				ctx.check(
					"charge",
					twice == false
						and charging == "Charging"
						and type(gainAt) == "number"
						and math.abs(inStartup - base) < 0.2
						and near(gained, expected)
						and released == true
						and recovering == "Recovering"
						and stateOf(ca) == "Idle",
					detail
				)
			end
		end,
	},
	{
		id = "S19-3",
		title = "A charge stops by itself with the bar and the meter full, and is refused while both are (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			local ca = ctx.fresh(a, true)
			task.wait(0.5)
			ctx.invoke("awakening", a.Name, 100) -- or the charge would go on, to fill the meter
			local refused = ctx.invoke("charge", a.Name) -- a new life has a full bar
			ctx.invoke("energy", a.Name, Config.max - 5)
			local began = ctx.invoke("charge", a.Name)
			task.wait(Config.chargeStartupSeconds + 5 / Config.chargePerSecond + 0.5)
			local detail = string.format(
				"at full: accepted %s (expected false); from %d: accepted %s, then state %s (expected not Charging), energy %.1f (expected %d)",
				tostring(refused),
				Config.max - 5,
				tostring(began),
				stateOf(ca),
				energyOf(ctx, a),
				Config.max
			)
			ctx.check(
				"full",
				refused == false
					and began == true
					and stateOf(ca) ~= "Charging"
					and near(energyOf(ctx, a), Config.max),
				detail
			)
		end,
	},
	{
		id = "S19-4",
		title = "A damaging hit ends a charge; the victim gains only passive energy after it (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a, b = ctx.players[1], ctx.players[2]
			local _, cb = ctx.duel()
			ctx.invoke("energy", b.Name, 20)
			local began = ctx.invoke("charge", b.Name)
			task.wait(Config.chargeStartupSeconds + 0.2)
			ctx.invoke("light", a.Name)
			task.wait(0.4)
			local state = stateOf(cb)
			local atHit = energyOf(ctx, b)
			task.wait(1)
			local later = energyOf(ctx, b)
			local detail = string.format(
				"charge %s; after the hit state %s (expected not Charging), energy %.1f then %.1f a second later (expected about +%d, not +%d)",
				tostring(began),
				state,
				atHit,
				later,
				Config.passivePerSecond,
				Config.chargePerSecond
			)
			if began ~= true then
				ctx.inconclusive("interrupted", detail)
			else
				ctx.check(
					"interrupted",
					state ~= "Charging" and near(later - atHit, Config.passivePerSecond),
					detail
				)
			end
		end,
	},
	{
		id = "S19-5",
		title = "Four light hits that land earn 2, 2, 2 and 4 (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			local ca = ctx.duel()
			ctx.invoke("energy", a.Name, 50)
			task.wait(0.2)
			-- Each reward is written at once (Shared/Presentation): the change between two writes, less the passive
			-- regeneration between their times, is that hit's reward.
			local samples: { { value: number, at: number } } = {}
			local function sample()
				local value = ca:GetAttribute(Presentation.energyAttribute())
				local at = ca:GetAttribute(Presentation.energyAtAttribute())
				if type(value) == "number" and type(at) == "number" then
					table.insert(samples, { value = value, at = at })
				end
			end
			sample()
			ctx.track(
				ca:GetAttributeChangedSignal(Presentation.energyAtAttribute()):Connect(sample)
			)
			local from = os.clock()
			local accepted = 0
			-- The pace of S9-1's full combo: each request is held for the end of the swing before it.
			for _, gap in { 0, 0.32, 0.32, 0.32 } do
				task.wait(gap)
				if ctx.invoke("light", a.Name) == true then
					accepted += 1
				end
			end
			task.wait(1.5)
			local elapsed = os.clock() - from
			local rewards = 0
			for _, reward in Config.meleeRewards do
				rewards += reward
			end
			local expected = 50 + rewards + elapsed * Config.passivePerSecond
			local value = energyOf(ctx, a)
			local each: { string } = {}
			local matches = #samples == #Config.meleeRewards + 1
			for i = 2, #samples do
				local reward = samples[i].value
					- samples[i - 1].value
					- (samples[i].at - samples[i - 1].at) * Config.passivePerSecond
				table.insert(each, string.format("%.2f", reward))
				local want = Config.meleeRewards[i - 1]
				matches = matches and want ~= nil and math.abs(reward - want) < 0.2
			end
			local detail = string.format(
				"%d of 4 light requests taken; rewards written %s (expected %s); energy %.1f (expected %.1f = 50 + %d + %.1f s of passive)",
				accepted,
				table.concat(each, ", "),
				table.concat(Config.meleeRewards, ", "),
				value,
				expected,
				rewards,
				elapsed
			)
			if accepted < 4 then
				ctx.inconclusive("rewards", detail)
			else
				ctx.check("rewards", matches and near(value, expected), detail)
			end
		end,
	},
	{
		id = "S19-6",
		title = "Charging while Awakened: allowed, the meter is untouched and Awakening does not stop or grow (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			local ca = ctx.duel()
			ctx.invoke("awakening", a.Name, 100)
			ctx.invoke("awaken", a.Name)
			task.wait(0.9 + UltRules.CUTSCENE_SECONDS)
			local untilBefore = ca:GetAttribute(Presentation.awakeningUntilAttribute())
			ctx.invoke("energy", a.Name, 20)
			local began = ctx.invoke("charge", a.Name)
			task.wait(1.5)
			ctx.invoke("uncharge", a.Name)
			local untilAfter = ca:GetAttribute(Presentation.awakeningUntilAttribute())
			local meter = ctx.invoke("awakening", a.Name)
			local meterValue = if type(meter) == "table" then meter.meter else -1
			local detail = string.format(
				"Awakened until %s before the charge and %s after (expected the same); charge accepted %s; meter %s (expected 0)",
				tostring(untilBefore),
				tostring(untilAfter),
				tostring(began),
				tostring(meterValue)
			)
			if type(untilBefore) ~= "number" then
				ctx.inconclusive("awakened", detail)
			else
				ctx.check(
					"awakened",
					began == true and untilAfter == untilBefore and meterValue == 0,
					detail
				)
			end
		end,
	},
	{
		id = "S19-7",
		title = "A defeat while charging ends the charge; the next life starts full and can move (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			local ca = ctx.fresh(a, true)
			task.wait(0.5)
			ctx.invoke("energy", a.Name, 10)
			local began = ctx.invoke("charge", a.Name)
			task.wait(0.2)
			-- The engine's own death (a fall, a kill plane): no combat call settles anything afterwards.
			local humanoid0 = ca:FindFirstChildOfClass("Humanoid")
			if humanoid0 then
				humanoid0.Health = 0
			end
			task.wait(0.3)
			local deadState = stateOf(ca)
			local stillCharging = (ctx.invoke("energy", a.Name) :: any).charging == true
			local gainAtLeft = ca:GetAttribute(Presentation.chargeGainAtAttribute()) ~= nil
			local nextLife = ctx.fresh(a, false)
			task.wait(0.5)
			local humanoid = nextLife:FindFirstChildOfClass("Humanoid")
			local walk = if humanoid then humanoid.WalkSpeed else -1
			local detail = string.format(
				"charge %s; after the defeat %s, still charging %s, CombatChargeGainAt left %s (both expected false); the next life has %.1f energy (expected %d), state %s, WalkSpeed %.1f (expected above 0)",
				tostring(began),
				deadState,
				tostring(stillCharging),
				tostring(gainAtLeft),
				energyOf(ctx, a),
				Config.spawn,
				stateOf(nextLife),
				walk
			)
			ctx.check(
				"new_life",
				began == true
					and deadState == "Dead"
					and not stillCharging
					and not gainAtLeft
					and near(energyOf(ctx, a), Config.spawn)
					and stateOf(nextLife) == "Idle"
					and walk > 0,
				detail
			)
		end,
	},
}

return tests
