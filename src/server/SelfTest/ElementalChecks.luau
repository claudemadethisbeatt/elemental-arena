--!strict
--[[
	Studio self-test checks of the Fire and Water abilities (docs/STUDIO_TEST_PLAN.md S12). They run through the
	CombatDebug command `ability` ({ slot = 1 or 2, dx?, dz? }), which calls the same entry point as a player's
	Ability request. The numbers are the Provisional values of Shared/Config/Abilities, Statuses and Reactions
	(decisions M1 to M7, docs/ELEMENTAL_SLICE_PLAN.md): Ember Burst (slot 1) 12 damage and Burning (1 damage every
	0.5 s for 3 s, 6 in all); Tidal Pulse (slot 2) 10 damage, a 0.25 s stun and Soaked; a block cuts a hit to a
	quarter and does not cut Burning; Fire on a Soaked fighter makes Steam and leaves no Burning.

	Both fighters are anchored in a duel, 4 studs apart, so nothing here depends on physics. Health is judged
	by what it ends at, a few seconds after the last effect, so a check never sits on a timing edge. Whether
	the Steam zone itself appears is a later work package (W4) and is not checked here.
]]

local Fixture = require(script.Parent.Fixture)

-- Seconds for Ember Burst to land (cast 0.25 s, then the first slice 0.25 s later) and for the whole of
-- Burning (3 s after that) to be over, with a margin.
local BURN_OVER = 5

local function healthOf(character: Model): number
	return character:GetAttribute("CombatHealth") :: number
end

local function stateOf(character: Model): any
	return character:GetAttribute("CombatState")
end

local tests: { Fixture.Test } = {
	{
		id = "S12-1",
		title = "Casting: states, cooldown per ability, refusals (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local name = a.Name
			local character = ctx.fresh(a, false)
			task.wait(2)
			local count = 0
			local function step(label: string, got: any, expected: any)
				count += 1
				ctx.check(
					string.format("%02d", count),
					got == expected,
					string.format(
						"%s: expected %s, got %s",
						label,
						tostring(expected),
						tostring(got)
					)
				)
			end

			step("slot 3 does not exist", ctx.invoke("ability", name, { slot = 3 }), false)
			step("no slot", ctx.invoke("ability", name, {}), false)
			-- Before any cast, so only the stun can be the reason.
			ctx.invoke("stun", name, 0.5)
			task.wait(0.05)
			step("a cast while stunned", ctx.invoke("ability", name, { slot = 1 }), false)
			task.wait(0.7)
			step("Ember Burst starts", ctx.invoke("ability", name, { slot = 1 }), true)
			task.wait(0.1)
			step("state during the cast", stateOf(character), "Casting")
			step("a second cast while casting", ctx.invoke("ability", name, { slot = 2 }), false)
			task.wait(0.25)
			step("state after the cast", stateOf(character), "Recovering")
			task.wait(0.3)
			step("state after the recovery", stateOf(character), "Idle")
			step("Ember Burst on cooldown", ctx.invoke("ability", name, { slot = 1 }), false)
			step(
				"Tidal Pulse has its own cooldown",
				ctx.invoke("ability", name, { slot = 2 }),
				true
			)
			task.wait(5.7)
			-- 6.4 s after Ember Burst began: its 6 s cooldown is over, Tidal Pulse's 7 s is not.
			step("Tidal Pulse still on cooldown", ctx.invoke("ability", name, { slot = 2 }), false)
			step("Ember Burst ready again", ctx.invoke("ability", name, { slot = 1 }), true)
			task.wait(0.8)
			ctx.invoke("damage", name, 500)
			task.wait(0.2)
			step("a cast when dead", ctx.invoke("ability", name, { slot = 2 }), false)
		end,
	},
	{
		id = "S12-2",
		title = "Ember Burst: damage and Burning to the end; Tidal Pulse: damage, stun (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a, b = ctx.players[1], ctx.players[2]
			local ca, cb = ctx.duel()
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(BURN_OVER)
			local detail = string.format(
				"Ember Burst accepted %s; target health %s (expected 82 = 100 - 12 - 6 burn ticks), caster %s",
				tostring(accepted),
				tostring(healthOf(cb)),
				tostring(healthOf(ca))
			)
			if accepted ~= true then
				ctx.inconclusive("ember", detail)
			else
				ctx.check("ember", healthOf(cb) == 82 and healthOf(ca) == 100, detail)
			end

			ca, cb = ctx.duel()
			accepted = ctx.invoke("ability", a.Name, { slot = 2 })
			-- Lands 0.6 s after the request (cast 0.35 s, then the first slice 0.25 s later); stunned until 0.85 s.
			task.wait(0.72)
			local stunned = stateOf(cb)
			task.wait(1)
			detail = string.format(
				"Tidal Pulse accepted %s; target health %s (expected 90), state 0.72 s after the cast began %s (expected Stunned)",
				tostring(accepted),
				tostring(healthOf(cb)),
				tostring(stunned)
			)
			if accepted ~= true then
				ctx.inconclusive("tidal", detail)
			else
				ctx.check("tidal", healthOf(cb) == 90 and stunned == "Stunned", detail)
			end
			local _ = b
		end,
	},
	{
		id = "S12-3",
		title = "Fire on a Soaked fighter reacts and leaves no Burning (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local _, cb = ctx.duel()
			local water = ctx.invoke("ability", a.Name, { slot = 2 })
			task.wait(1)
			local fire = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(BURN_OVER)
			-- The reaction leaves a Steam cloud (5 s, 2 damage per 0.5 s, W4) on the target. Wait for it to end,
			-- or the count of ticks taken depends on when this check looks. Burning would add up to 6 more.
			for _ = 1, 20 do
				if #(ctx.invoke("zones", "") :: { any }) == 0 then
					break
				end
				task.wait(0.25)
			end
			local detail = string.format(
				"Tidal Pulse accepted %s, Ember Burst accepted %s; target health %s (expected 58 = 100 - 10 - 12 - 20 from the whole Steam cloud, no burn ticks)",
				tostring(water),
				tostring(fire),
				tostring(healthOf(cb))
			)
			if water ~= true or fire ~= true then
				ctx.inconclusive("reaction", detail)
			else
				ctx.check("reaction", healthOf(cb) == 58, detail)
			end
		end,
	},
	{
		id = "S12-4",
		title = "A wall stops the ability; a target that moved away is missed (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local ca, cb = ctx.duel()
			local wall = ctx.wall(ca:GetPivot() * CFrame.new(0, 0, -2), Vector3.new(20, 12, 1))
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(BURN_OVER)
			local detail = string.format(
				"accepted %s; target behind a wall, health %s (expected 100)",
				tostring(accepted),
				tostring(healthOf(cb))
			)
			if accepted ~= true then
				ctx.inconclusive("wall", detail)
			else
				ctx.check("wall", healthOf(cb) == 100, detail)
			end

			wall:Destroy()
			ca, cb = ctx.duel()
			accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(0.1)
			-- Out of the lane before the effect arrives (it is checked 0.5 s after the request).
			cb:PivotTo(cb:GetPivot() * CFrame.new(12, 0, 0))
			task.wait(BURN_OVER)
			detail = string.format(
				"accepted %s; target left the lane during the cast, health %s (expected 100)",
				tostring(accepted),
				tostring(healthOf(cb))
			)
			if accepted ~= true then
				ctx.inconclusive("dodge", detail)
			else
				ctx.check("dodge", healthOf(cb) == 100, detail)
			end

			-- A wall that leaves the aim line clear but stands between the caster and a target 2.5 studs off it.
			wall:Destroy()
			ca, cb = ctx.duel()
			cb:PivotTo(cb:GetPivot() * CFrame.new(2.5, 0, 0))
			wall = ctx.wall(ca:GetPivot() * CFrame.new(2, 0, -2), Vector3.new(3, 12, 1))
			accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(BURN_OVER)
			detail = string.format(
				"accepted %s; target 2.5 studs off the aim line behind a wall corner, health %s (expected 100)",
				tostring(accepted),
				tostring(healthOf(cb))
			)
			if accepted ~= true then
				ctx.inconclusive("corner", detail)
			else
				ctx.check("corner", healthOf(cb) == 100, detail)
			end
		end,
	},
	{
		id = "S12-5",
		title = "A block cuts the hit to a quarter and not the Burning (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a, b = ctx.players[1], ctx.players[2]
			local _, cb = ctx.duel(0)
			local raised = ctx.invoke("block", b.Name)
			task.wait(0.2)
			local fired = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(BURN_OVER)
			local detail = string.format(
				"block raised %s, Ember Burst accepted %s; target health %s (expected 91 = 100 - 3 - 6 burn ticks)",
				tostring(raised),
				tostring(fired),
				tostring(healthOf(cb))
			)
			if raised ~= true or fired ~= true then
				ctx.inconclusive("block", detail)
			else
				ctx.check("block", healthOf(cb) == 91, detail)
			end
		end,
	},
	{
		id = "S12-6",
		title = "A stunned caster's ability never leaves; one already in flight outlives its caster (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local _, cb = ctx.duel()
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(0.1)
			ctx.invoke("stun", a.Name, 0.5)
			task.wait(BURN_OVER)
			local detail = string.format(
				"accepted %s; the cast was stunned, target health %s (expected 100)",
				tostring(accepted),
				tostring(healthOf(cb))
			)
			if accepted ~= true then
				ctx.inconclusive("stunned_cast", detail)
			else
				ctx.check("stunned_cast", healthOf(cb) == 100, detail)
			end

			_, cb = ctx.duel()
			accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(0.35)
			-- Launched at 0.25 s, arrives at 0.5 s: the caster dies in between.
			ctx.invoke("damage", a.Name, 500)
			task.wait(BURN_OVER)
			detail = string.format(
				"accepted %s; the caster died in flight, target health %s (expected 82)",
				tostring(accepted),
				tostring(healthOf(cb))
			)
			if accepted ~= true then
				ctx.inconclusive("flight", detail)
			else
				ctx.check("flight", healthOf(cb) == 82, detail)
			end
		end,
	},
	{
		id = "S12-7",
		title = "Burning does not survive a death (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a, b = ctx.players[1], ctx.players[2]
			ctx.duel()
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(0.8)
			ctx.invoke("damage", b.Name, 500)
			task.wait(0.2)
			local fresh = ctx.fresh(b, false)
			task.wait(4)
			local detail = string.format(
				"accepted %s; target died while burning and respawned, health %s after 4 s (expected 100)",
				tostring(accepted),
				tostring(healthOf(fresh))
			)
			if accepted ~= true then
				ctx.inconclusive("fresh_life", detail)
			else
				ctx.check("fresh_life", healthOf(fresh) == 100, detail)
			end
		end,
	},
}

return tests
