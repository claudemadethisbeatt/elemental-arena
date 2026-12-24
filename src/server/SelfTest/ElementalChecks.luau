--!strict
--[[
	Studio self-test checks of casting (docs/STUDIO_TEST_PLAN.md S12), with the Brawler's abilities through the CombatDebug
	command `ability` ({ slot = 1 to 3, dx?, dz? }), which calls the same entry point as a player's Ability request:
	states, cooldowns, walls, blocks, a stunned cast, a caster who dies, Burning and death. The numbers are the
	Provisional values of Shared/Config/Abilities and Statuses: Ignition Fist (slot 1) 9 damage and Burning (1 damage
	every 0.5 s for 3 s, 6 in all), Infernal Roar (slot 3) 14 and Burning; a block cuts a hit to a quarter and does not
	cut Burning.

	Both fighters are anchored in a duel, 4 studs apart, so nothing here depends on physics. Health is judged
	by what it ends at, a few seconds after the last effect, so a check never sits on a timing edge.
]]

local Fixture = require(script.Parent.Fixture)

-- Seconds for the Fist to land (its cast, 0.25 s) and for the whole of Burning (3 s after that) to be over, with a margin.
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

			step("slot 4 does not exist", ctx.invoke("ability", name, { slot = 4 }), false)
			step("no slot", ctx.invoke("ability", name, {}), false)
			-- Before any cast, so only the stun can be the reason.
			ctx.invoke("stun", name, 0.5)
			task.wait(0.05)
			step("a cast while stunned", ctx.invoke("ability", name, { slot = 1 }), false)
			task.wait(0.7)
			step("Ignition Fist starts", ctx.invoke("ability", name, { slot = 1 }), true)
			task.wait(0.1)
			step("state during the cast", stateOf(character), "Casting")
			step("a second cast while casting", ctx.invoke("ability", name, { slot = 3 }), false)
			task.wait(0.25)
			step("state after the cast", stateOf(character), "Recovering")
			task.wait(0.3)
			step("state after the recovery", stateOf(character), "Idle")
			step("Ignition Fist on cooldown", ctx.invoke("ability", name, { slot = 1 }), false)
			step(
				"Infernal Roar has its own cooldown",
				ctx.invoke("ability", name, { slot = 3 }),
				true
			)
			task.wait(4)
			-- 4.7 s after the Fist began: its 4 s cooldown is over, the Roar's 11 s is not.
			step(
				"Infernal Roar still on cooldown",
				ctx.invoke("ability", name, { slot = 3 }),
				false
			)
			step("Ignition Fist ready again", ctx.invoke("ability", name, { slot = 1 }), true)
			task.wait(0.8)
			ctx.invoke("damage", name, 500)
			task.wait(0.2)
			step("a cast when dead", ctx.invoke("ability", name, { slot = 2 }), false)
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
			-- Out of the lane before the effect arrives (it is checked 0.25 s after the request).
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
				"block raised %s, Ignition Fist accepted %s; target health %s (expected 91.75 = 100 - 2.25 - 6 burn ticks)",
				tostring(raised),
				tostring(fired),
				tostring(healthOf(cb))
			)
			if raised ~= true or fired ~= true then
				ctx.inconclusive("block", detail)
			else
				ctx.check("block", healthOf(cb) == 91.75, detail)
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
			accepted = ctx.invoke("ability", a.Name, { slot = 3 })
			task.wait(0.3)
			-- The Roar leaves at 0.25 s and arrives at 0.4 s: the caster dies in between.
			ctx.invoke("damage", a.Name, 500)
			task.wait(BURN_OVER)
			detail = string.format(
				"accepted %s; the caster died in flight, target health %s (expected 80 = 100 - 14 - 6 burn ticks)",
				tostring(accepted),
				tostring(healthOf(cb))
			)
			if accepted ~= true then
				ctx.inconclusive("flight", detail)
			else
				ctx.check("flight", healthOf(cb) == 80, detail)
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
