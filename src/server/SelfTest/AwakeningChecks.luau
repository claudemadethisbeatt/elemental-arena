--!strict
--[[
	Studio self-test checks of Inferno Awakening (docs/STUDIO_TEST_PLAN.md S17, docs/AWAKENING_AND_INTERACTIONS.md
	Part 1): the meter, the activation cast, what the state changes, and what defeat does. Every number is
	Provisional (Config/Awakening); a failure may mean a number moved. They run with the shipped loadout and give
	each player a known meter first (the CombatDebug command "awakening", with a number, starts a player's state
	afresh), and end by emptying it again.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Awakening)
local Fixture = require(script.Parent.Fixture)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local UltRules = require(ReplicatedStorage.Shared.UltRules)

local BURN_OVER = 6 -- the Fist's cast and hit, then Burning's 3 s (4.5 s when Awakened)
local ACTIVATED = 0.9 -- the 0.5 s cast and a margin
local PLANTED = UltRules.CUTSCENE_SECONDS -- after it, the caster cannot act for this long

local function healthOf(character: Model): number
	local value = character:GetAttribute("CombatHealth")
	return if type(value) == "number" then value else -1
end

local function meterOf(ctx: Fixture.Context, player: Player): number
	local state = ctx.invoke("awakening", player.Name)
	return if type(state) == "table" then state.meter else -1
end

local function activeOf(ctx: Fixture.Context, player: Player): boolean
	local state = ctx.invoke("awakening", player.Name)
	return type(state) == "table" and state.active == true
end

-- The shipped loadout, and every player's meter empty again when the test ends.
local function prepare(ctx: Fixture.Context)
	ctx.invoke("style", "", "inferno_brawler")
	for _, player in ctx.players do
		ctx.invoke("awakening", player.Name, 0)
	end
	ctx.defer(function()
		for _, player in ctx.players do
			ctx.invoke("awakening", player.Name, 0)
		end
		ctx.invoke("style", "", "duo")
	end)
end

-- Put `player` through the whole activation: a full meter, G, the end of the cast and of the cutscene.
local function awaken(ctx: Fixture.Context, player: Player): boolean
	ctx.invoke("awakening", player.Name, Config.meterMax)
	local accepted = ctx.invoke("awaken", player.Name)
	task.wait(ACTIVATED + PLANTED)
	return accepted == true and activeOf(ctx, player)
end

-- A caster and a target 4 studs ahead, as in InfernoChecks: the target is not anchored, so a push can move it.
local function placeTarget(ctx: Fixture.Context, facingCaster: boolean): (Model, Model)
	local caster = ctx.fresh(ctx.players[1], true)
	local target = ctx.fresh(ctx.players[2], false)
	task.wait(0.5)
	local turn = if facingCaster then CFrame.Angles(0, math.pi, 0) else CFrame.identity
	target:PivotTo(caster:GetPivot() * CFrame.new(0, 0, -4) * turn)
	task.wait(1)
	return caster, target
end

local tests: { Fixture.Test } = {
	{
		id = "S17-1",
		title = "A Fist that lands fills both meters by half the health it took; burn ticks add nothing (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a, b = ctx.players[1], ctx.players[2]
			ctx.duel()
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(0.8)
			local atHit = { meterOf(ctx, a), meterOf(ctx, b) }
			task.wait(4) -- Burning runs out: ticks have no cause, so they must add nothing
			local expected = 9 * Config.gainPerHealth
			local detail = string.format(
				"Fist accepted %s; meters after the hit %.1f and %.1f, after the burn %.1f and %.1f (expected %.1f each)",
				tostring(accepted),
				atHit[1],
				atHit[2],
				meterOf(ctx, a),
				meterOf(ctx, b),
				expected
			)
			if accepted ~= true then
				ctx.inconclusive("gain", detail)
			else
				local function near(value: number): boolean
					return math.abs(value - expected) < 0.01
				end
				ctx.check(
					"gain",
					near(atHit[1])
						and near(atHit[2])
						and near(meterOf(ctx, a))
						and near(meterOf(ctx, b)),
					detail
				)
			end
		end,
	},
	{
		id = "S17-2",
		title = "G with a full meter casts for 0.5 s, then Awakens for 20 s and spends the meter; a meter not full is refused (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			local ca = ctx.duel()
			ctx.invoke("awakening", a.Name, Config.meterMax - 1)
			local refused = ctx.invoke("awaken", a.Name)
			ctx.check(
				"refused",
				refused == false and not activeOf(ctx, a),
				string.format(
					"a meter of %d accepted %s (expected false)",
					Config.meterMax - 1,
					tostring(refused)
				)
			)
			ctx.invoke("awakening", a.Name, Config.meterMax)
			local accepted = ctx.invoke("awaken", a.Name)
			task.wait(0.2)
			local during = activeOf(ctx, a) -- the cast is still going: nothing has started or been spent
			local meterDuring = meterOf(ctx, a)
			task.wait(ACTIVATED - 0.2)
			local untilAt = ca:GetAttribute(Presentation.awakeningUntilAttribute())
			local left = if type(untilAt) == "number"
				then untilAt - workspace:GetServerTimeNow()
				else -1
			local detail = string.format(
				"accepted %s; active during the cast %s (expected false), meter %.0f then (expected 100); after it: active %s (expected true), meter %.0f (expected 0), %.1f s left on the attribute (expected %d, a little less)",
				tostring(accepted),
				tostring(during),
				meterDuring,
				tostring(activeOf(ctx, a)),
				meterOf(ctx, a),
				left,
				Config.durationSeconds
			)
			if accepted ~= true then
				ctx.inconclusive("activation", detail)
			else
				ctx.check(
					"activation",
					not during
						and meterDuring == Config.meterMax
						and activeOf(ctx, a)
						and meterOf(ctx, a) == 0
						and left > Config.durationSeconds - 2
						and left <= Config.durationSeconds,
					detail
				)
			end
		end,
	},
	{
		id = "S17-3",
		title = "A stun during the activation cast cancels it and keeps the meter (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			ctx.duel()
			ctx.invoke("awakening", a.Name, Config.meterMax)
			local accepted = ctx.invoke("awaken", a.Name)
			task.wait(0.2)
			local stunned = ctx.invoke("stun", a.Name, 0.5)
			task.wait(ACTIVATED)
			local detail = string.format(
				"accepted %s, stun %s; after the cast would have ended: active %s (expected false), meter %.0f (expected 100)",
				tostring(accepted),
				tostring(stunned),
				tostring(activeOf(ctx, a)),
				meterOf(ctx, a)
			)
			if accepted ~= true or stunned ~= true then
				ctx.inconclusive("cancelled", detail)
			else
				ctx.check(
					"cancelled",
					not activeOf(ctx, a) and meterOf(ctx, a) == Config.meterMax,
					detail
				)
			end
		end,
	},
	{
		id = "S17-4",
		title = "Awakened, the Fist does 10% more and Burning lasts 50% longer (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			local _, cb = ctx.duel()
			local on = awaken(ctx, a)
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(BURN_OVER)
			-- 9 * 1.1 = 9.9 for the hit, then Burning for 4.5 s: 9 ticks of 1 (ticks are not scaled)
			local expected = 100 - 9 * Config.damageMultiplier - 3 * Config.burnMultiplier * 2
			local health = healthOf(cb)
			local detail = string.format(
				"Awakened %s, Fist accepted %s; target health %.2f (expected %.2f = 100 - 9.9 hit - 9 burn ticks)",
				tostring(on),
				tostring(accepted),
				health,
				expected
			)
			if not on or accepted ~= true then
				ctx.inconclusive("bonus", detail)
			else
				ctx.check("bonus", math.abs(health - expected) < 0.6, detail)
			end
		end,
	},
	{
		id = "S17-5",
		title = "Awakening is not a free cast: a Roar cast just before it is still on cooldown after (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			ctx.duel()
			local castAt = os.clock()
			local first = ctx.invoke("ability", a.Name, { slot = 3 })
			task.wait(0.7) -- the Roar's cast and recovery (0.6 s) are over: the fighter is Idle again
			local on = awaken(ctx, a)
			local second = ctx.invoke("ability", a.Name, { slot = 3 })
			local detail = string.format(
				"first Roar %s, Awakened %s; the Awakened Roar right after was accepted %s (expected false, the 11 s cooldown is shared)",
				tostring(first),
				tostring(on),
				tostring(second)
			)
			-- a slow server can outlast the Roar's 11 s cooldown, and then there is nothing to conclude
			if first ~= true or not on or os.clock() - castAt >= 11 then
				ctx.inconclusive("cooldown", detail)
			else
				ctx.check("cooldown", second == false, detail)
			end
		end,
	},
	{
		id = "S17-6",
		title = "Breaker Fist stuns a blocking target; the ordinary Fist does not (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a, b = ctx.players[1], ctx.players[2]
			local _, cb = placeTarget(ctx, true)
			local function stunnedAfterFist(): (boolean, boolean)
				local raised = ctx.invoke("block", b.Name)
				task.wait(0.2)
				local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
				local stunned = ctx.waitUntil(function()
					return cb:GetAttribute("CombatState") == "Stunned"
				end, 1)
				ctx.invoke("unblock", b.Name)
				return raised == true and accepted == true, stunned
			end
			local controlOk, controlStunned = stunnedAfterFist()
			ctx.check(
				"ordinary",
				controlOk and not controlStunned and healthOf(cb) < 100, -- it landed, and the block cut it
				string.format(
					"ordinary Fist into a block: accepted %s, target stunned %s (expected false), target health %.1f (expected under 100: it landed)",
					tostring(controlOk),
					tostring(controlStunned),
					healthOf(cb)
				)
			)
			task.wait(5) -- past the Fist's cooldown and the control's burn, and the block's own cooldown
			local on = awaken(ctx, a)
			local breakerOk, breakerStunned = stunnedAfterFist()
			local detail = string.format(
				"Awakened %s; Breaker Fist into a block: accepted %s, target stunned %s (expected true)",
				tostring(on),
				tostring(breakerOk),
				tostring(breakerStunned)
			)
			if not on or not breakerOk then
				ctx.inconclusive("breaker", detail)
			else
				ctx.check("breaker", breakerStunned, detail)
			end
		end,
	},
	{
		id = "S17-7",
		title = "Hook Roar pulls a target 4 studs ahead toward the caster (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			local ca, cb = placeTarget(ctx, false)
			local on = awaken(ctx, a)
			local before = ((ctx.root(cb).Position - ctx.root(ca).Position) * Vector3.new(1, 0, 1)).Magnitude
			local accepted = ctx.invoke("ability", a.Name, { slot = 3 })
			-- Which half of the pull went wrong, when it does: the server never drove the target (no stun, no
			-- constraint) or it drove a target that did not move (the target's own client simulates it).
			local stunned, driven, owner = false, false, "none seen"
			local watchUntil = os.clock() + 1.5
			while os.clock() < watchUntil do
				local root = ctx.root(cb)
				stunned = stunned or cb:GetAttribute("CombatState") == "Stunned"
				if root:FindFirstChild("DashVelocity") and not driven then
					driven = true
					local ok, who = pcall(root.GetNetworkOwner, root)
					owner = if not ok then "unknown" elseif who then who.Name else "server"
				end
				task.wait()
			end
			local after = ((ctx.root(cb).Position - ctx.root(ca).Position) * Vector3.new(1, 0, 1)).Magnitude
			local detail = string.format(
				"Awakened %s, Hook Roar accepted %s; distance to the caster %.1f before, %.1f after (expected closer by over 0.5 stud, and not through the caster: over 0.5 stud away); target health %.1f, state %s; stunned seen %s, pull constraint seen %s, owner while pulled %s",
				tostring(on),
				tostring(accepted),
				before,
				after,
				healthOf(cb),
				tostring(cb:GetAttribute("CombatState")),
				tostring(stunned),
				tostring(driven),
				owner
			)
			if not on or accepted ~= true then
				ctx.inconclusive("pull", detail)
			else
				ctx.check("pull", after < before - 0.5 and after > 0.5, detail)
			end
		end,
	},
	{
		id = "S17-8",
		title = "Defeat ends Awakening and caps a meter of 80 at 50 (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			prepare(ctx)
			local a = ctx.players[1]
			ctx.fresh(a, false)
			task.wait(1)
			local on = awaken(ctx, a)
			ctx.invoke("damage", a.Name, 1000)
			task.wait(0.5)
			local detail = string.format(
				"Awakened %s; after defeat: active %s (expected false)",
				tostring(on),
				tostring(activeOf(ctx, a))
			)
			if not on then
				ctx.inconclusive("ends", detail)
			else
				ctx.check("ends", not activeOf(ctx, a), detail)
			end
			ctx.fresh(a, false)
			task.wait(1)
			ctx.invoke("awakening", a.Name, 80)
			ctx.invoke("damage", a.Name, 1000)
			task.wait(0.5)
			ctx.check(
				"capped",
				meterOf(ctx, a) == Config.defeatCap,
				string.format(
					"a meter of 80 after defeat is %.0f (expected %d)",
					meterOf(ctx, a),
					Config.defeatCap
				)
			)
		end,
	},
}

return tests
