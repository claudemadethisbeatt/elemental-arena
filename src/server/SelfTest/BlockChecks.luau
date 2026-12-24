--!strict
--[[
	Studio self-test checks of blocking (docs/STUDIO_TEST_PLAN.md S11-1 to S11-4). The block is a held guard: it
	is raised and lowered through the CombatDebug commands `block` and `unblock`, lasts at most 5 s, has a 0.6 s
	cooldown counted from the press, and turns a hit from the front 160 degrees into a quarter of its damage
	and none of its stun; a stun breaks the guard. The numbers are the Temporary values of Shared/Config/Block.

	Several checks sit 0.05 to 0.2 s from a timing edge (Studio timers are frame-sized). A check that fails
	only on such an edge is reported as it came out: run it again with `only` before judging it.
]]

local Fixture = require(script.Parent.Fixture)

type TurnCase = { id: string, label: string, turn: number, blocking: boolean, lost: number }

type Part = { accepted: number, health: number?, state: string?, stunned: boolean }

local function healthOf(character: Model): number
	return character:GetAttribute("CombatHealth") :: number
end

local tests: { Fixture.Test } = {
	{
		id = "S11-1",
		title = "The block's own rules (one player)",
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
			local function state(): any
				return character:GetAttribute("CombatState")
			end

			step("block from Idle", ctx.invoke("block", name), true)
			task.wait(0.1)
			step("state while held", state(), "Blocking")
			step("a second block while held", ctx.invoke("block", name), false)
			step("light attack while blocking", ctx.invoke("light", name), false)
			step("dash while blocking", ctx.invoke("dash", name), false)
			step("release", ctx.invoke("unblock", name), true)
			step("state after release", state(), "Idle")
			step("a second release", ctx.invoke("unblock", name), false)
			task.wait(0.3)
			step(
				"block again 0.4 s after the first press (cooldown)",
				ctx.invoke("block", name),
				false
			)
			task.wait(0.5)
			step("block again 0.9 s after the first press", ctx.invoke("block", name), true)
			ctx.invoke("unblock", name)

			task.wait(0.7)
			-- The longest hold (5 s).
			step("raise", ctx.invoke("block", name), true)
			task.wait(4.5)
			step("still held at 4.5 s", state(), "Blocking")
			task.wait(1)
			step("ended by itself at 5.5 s", state(), "Idle")
			step("a release that arrives afterwards", ctx.invoke("unblock", name), false)

			-- What refuses a block.
			task.wait(0.7)
			step("light attack (starts)", ctx.invoke("light", name), true)
			task.wait(0.1)
			step("block while attacking", ctx.invoke("block", name), false)
			task.wait(0.3)
			step("state is the attack's recovery", state(), "Recovering")
			step("block while recovering", ctx.invoke("block", name), false)
			task.wait(0.5)
			step("block when Idle again", ctx.invoke("block", name), true)
			ctx.invoke("stun", name, 0.5)
			task.wait(0.05)
			step("a stun breaks the guard", state(), "Stunned")
			step("a release after a guard break", ctx.invoke("unblock", name), false)
			step("block while stunned", ctx.invoke("block", name), false)
			task.wait(0.7)
			step("block after the stun", ctx.invoke("block", name), true)
			ctx.invoke("damage", name, 500)
			task.wait(0.2)
			step("state after death", state(), "Dead")
			step("a release when dead", ctx.invoke("unblock", name), false)
			step("block when dead", ctx.invoke("block", name), false)
		end,
	},
	{
		id = "S11-2",
		title = "Which hits the block stops (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a, b = ctx.players[1], ctx.players[2]
			local ca = ctx.fresh(a, true)
			local cb = ctx.fresh(b, true)
			task.wait(1)
			-- `turn` is how many degrees player 2 has turned away from facing player 1.
			local cases: { TurnCase } = {
				{
					id = "facing",
					label = "facing the attacker",
					turn = 0,
					blocking = true,
					lost = 1.5,
				},
				{
					id = "turned_70",
					label = "turned 70 degrees",
					turn = 70,
					blocking = true,
					lost = 1.5,
				},
				{
					id = "turned_79",
					label = "turned 79 degrees",
					turn = 79,
					blocking = true,
					lost = 1.5,
				},
				{
					id = "turned_85",
					label = "turned 85 degrees",
					turn = 85,
					blocking = true,
					lost = 6,
				},
				{
					id = "turned_90",
					label = "turned 90 degrees (the side)",
					turn = 90,
					blocking = true,
					lost = 6,
				},
				{
					id = "turned_180",
					label = "turned 180 degrees (the back)",
					turn = 180,
					blocking = true,
					lost = 6,
				},
				{
					id = "not_blocking",
					label = "facing the attacker, not blocking",
					turn = 0,
					blocking = false,
					lost = 6,
				},
			}
			for _, case in cases do
				cb:PivotTo(
					ca:GetPivot()
						* CFrame.new(0, 0, -4)
						* CFrame.Angles(0, math.pi + math.rad(case.turn), 0)
				)
				task.wait(0.3)
				local raised = if case.blocking then ctx.invoke("block", b.Name) else true
				local before = healthOf(cb)
				local taken = ctx.invoke("light", a.Name)
				task.wait(0.6)
				local lost = before - healthOf(cb)
				local detail = string.format(
					"%s: raised %s, taken %s, lost %s (expected %s)",
					case.label,
					tostring(raised),
					tostring(taken),
					tostring(lost),
					tostring(case.lost)
				)
				if raised ~= true or taken ~= true then
					-- Without a raised block and an accepted attack the line says nothing.
					ctx.inconclusive(case.id, detail)
				else
					ctx.check(case.id, lost == case.lost, detail)
				end
				ctx.invoke("unblock", b.Name)
				task.wait(0.9)
			end
		end,
	},
	{
		id = "S11-3",
		title = "A full combo against a block, a guard break, a block between swings (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a, b = ctx.players[1], ctx.players[2]

			-- Parts 1 and 2: the whole four-hit combo against a raised block. The requests are sent as soon as the
			-- server will take them. Returns nil when the block was not up (the part then says nothing).
			local function combo(turn: number): Part?
				local _, cb = ctx.duel(turn)
				local raised = ctx.invoke("block", b.Name)
				task.wait(0.1)
				if raised ~= true or cb:GetAttribute("CombatState") ~= "Blocking" then
					return nil
				end
				local accepted, start = 0, os.clock()
				while accepted < 4 and os.clock() - start < 4 do
					if ctx.invoke("light", a.Name) == true then
						accepted += 1
					end
					task.wait(0.03)
				end
				local stunned = false
				local pollStart = os.clock()
				while os.clock() - pollStart < 4 do -- past the finisher's burn
					if cb:GetAttribute("CombatState") == "Stunned" then
						stunned = true
					end
					task.wait(0.05)
				end
				return {
					accepted = accepted,
					health = healthOf(cb),
					state = cb:GetAttribute("CombatState") :: string,
					stunned = stunned,
				}
			end

			local facing = combo(0)
			if facing == nil then
				ctx.inconclusive("blocked_facing", "the block was not up")
			else
				-- 1.5, 1.5, 1.75 and 2.5 damage and the whole burn (6); the finisher's 0.5 s stun is ignored.
				ctx.check(
					"blocked_facing",
					facing.accepted == 4
						and facing.health == 86.75
						and facing.state == "Blocking"
						and not facing.stunned,
					string.format(
						"%d requests accepted (4), health %s (86.75), state %s (Blocking), stunned %s (false)",
						facing.accepted,
						tostring(facing.health),
						tostring(facing.state),
						tostring(facing.stunned)
					)
				)
			end
			local back = combo(180)
			if back == nil then
				ctx.inconclusive("blocked_back_turned", "the block was not up")
			else
				-- 6, 6, 7 and 10 damage and the burn (6); the finisher stuns, which breaks the guard.
				ctx.check(
					"blocked_back_turned",
					back.accepted == 4
						and back.health == 65
						and back.state == "Idle"
						and back.stunned,
					string.format(
						"%d requests accepted (4), health %s (65), state %s (Idle), stunned %s (true)",
						back.accepted,
						tostring(back.health),
						tostring(back.state),
						tostring(back.stunned)
					)
				)
			end

			-- Part 3: a block raised and lowered between two swings ends the combo. Two attacks land (6 + 6), A goes Idle,
			-- then attacks again inside the combo's continue window (0.5 s after the swing ended): without a block that
			-- is stage 3 (7 damage), after a block it must be stage 1 (6) and the next one stage 2 (6 again).
			local function third(withBlock: boolean): (number, boolean, number, number?, boolean)
				local ca, cb = ctx.duel(0)
				local accepted, t0, firstSent = 0, os.clock(), nil :: number?
				while accepted < 2 and os.clock() - t0 < 4 do
					local sent = os.clock() -- before the request, so a slow reply cannot make the swing look later
					if ctx.invoke("light", a.Name) == true then
						accepted += 1
						firstSent = firstSent or sent
					end
					task.wait(0.03)
				end
				local sawSecondHit = ctx.waitUntil(function()
					return cb:GetAttribute("CombatHealth") == 88
				end, math.max(0, 6 - (os.clock() - t0)))
				local sawIdle = ctx.waitUntil(function()
					return ca:GetAttribute("CombatState") == "Idle"
				end, math.max(0, 6 - (os.clock() - t0)))
				local idleAt = os.clock()
				local raised, lowered = true, true
				if withBlock then
					raised = ctx.invoke("block", a.Name) == true
					lowered = ctx.invoke("unblock", a.Name) == true
				end
				local before = healthOf(cb)
				local thirdSent = os.clock()
				local started = ctx.invoke("light", a.Name) == true
				local late = os.clock() - idleAt
				-- The combo's window closes 1.0 s after the first attack at the earliest, however late this script
				-- saw the Idle: a request past 0.95 s proves nothing. The time is taken after the reply, so a slow
				-- reply can only make this stricter.
				local sinceFirst = os.clock() - (firstSent or t0)
				task.wait(0.6)
				local lost = before - healthOf(cb)
				local lost4: number? = nil
				local valid4 = true
				if withBlock then
					local before4 = healthOf(cb)
					local started4 = ctx.invoke("light", a.Name) == true
					valid4 = started and started4 and os.clock() - thirdSent < 0.95
					task.wait(0.6)
					lost4 = before4 - healthOf(cb)
				end
				local valid = accepted == 2
					and sawSecondHit
					and sawIdle
					and raised
					and lowered
					and started
					and late < 0.15
					and sinceFirst < 0.95
				return lost, valid, late, lost4, valid4
			end

			local control, controlValid, controlLate = third(false)
			local controlOk = controlValid and control == 7
			if not controlValid then
				ctx.inconclusive(
					"control_no_block",
					string.format(
						"the pacing missed the combo's window (late %.2f s): the control says nothing",
						controlLate
					)
				)
			else
				ctx.check(
					"control_no_block",
					control == 7,
					string.format(
						"the third attack did %s damage (expected 7: stage 3), late %.2f s",
						tostring(control),
						controlLate
					)
				)
			end
			local blocked, blockedValid, blockedLate, fourth, fourthValid = third(true)
			if not controlOk then
				-- A block line only counts when the control before it was ok.
				ctx.inconclusive("block_between_swings_third", "the control before it was not ok")
				ctx.inconclusive("block_between_swings_next", "the control before it was not ok")
			else
				if not blockedValid then
					ctx.inconclusive(
						"block_between_swings_third",
						string.format(
							"a request came late or the block was not raised (late %.2f s)",
							blockedLate
						)
					)
				else
					ctx.check(
						"block_between_swings_third",
						blocked == 6,
						string.format(
							"the third attack did %s damage (expected 6: stage 1; 7 would mean the combo continued)",
							tostring(blocked)
						)
					)
				end
				if not (blockedValid and fourthValid) then
					ctx.inconclusive(
						"block_between_swings_next",
						"a request came late or the block was not raised"
					)
				else
					ctx.check(
						"block_between_swings_next",
						fourth == 6,
						string.format(
							"the next attack did %s damage (expected 6: stage 2; 7 would mean the combo restarted at stage 2)",
							tostring(fourth)
						)
					)
				end
			end
		end,
	},
	{
		id = "S11-4",
		title = "A block does not survive a life, and neither does its cooldown (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local name = a.Name
			local character = ctx.fresh(a, false)
			task.wait(2)
			ctx.expect("block_raised", ctx.invoke("block", name), true)
			task.wait(0.2)
			ctx.expect("state_blocking", character:GetAttribute("CombatState"), "Blocking")
			-- The block of the first life is never released: the point is that the next life starts Idle.
			character = ctx.fresh(a, false)
			task.wait(0.2)
			ctx.expect("new_life_idle", character:GetAttribute("CombatState"), "Idle")

			-- A block cooldown does not survive a life. A debug action with a long cooldown on the key the real block uses.
			local long = {
				state = "Blocking",
				activeSeconds = 1,
				recoverySeconds = 0,
				cooldownKey = "Block",
				cooldownSeconds = 60,
			}
			ctx.expect("long_cooldown_act", ctx.invoke("act", name, long), true)
			ctx.expect("unblock_ends_it", ctx.invoke("unblock", name), true)
			ctx.expect("state_idle_after_unblock", character:GetAttribute("CombatState"), "Idle")
			ctx.expect("cooldown_refuses_a_real_block", ctx.invoke("block", name), false)
			ctx.invoke("damage", name, 500)
			character = ctx.fresh(a, false)
			ctx.expect("second_new_life_idle", character:GetAttribute("CombatState"), "Idle")
			ctx.expect("block_at_once_on_new_life", ctx.invoke("block", name), true)
			task.wait(0.2)
			ctx.expect("new_life_blocking", character:GetAttribute("CombatState"), "Blocking")
			ctx.invoke("damage", name, 500)
			task.wait(0.3)
			ctx.expect("dead_state", character:GetAttribute("CombatState"), "Dead")
		end,
	},
	{
		id = "S11-4f",
		title = "A player leaves while holding a block (destructive, one player)",
		players = 1,
		destructive = true,
		run = function(ctx: Fixture.Context)
			local leaver = ctx.players[#ctx.players]
			local character = ctx.fresh(leaver, false)
			task.wait(1)
			local raised = ctx.invoke("block", leaver.Name)
			task.wait(0.2)
			local blocking = character:GetAttribute("CombatState") == "Blocking"
			local removedAt = ctx.leave(leaver)
			-- Past the block's longest hold (5 s): the timer of a player who is gone must do nothing.
			task.wait(6.5)
			if raised ~= true or not blocking then
				ctx.check(
					"leaves_while_blocking",
					false,
					string.format(
						"block %s (expected true), state Blocking before the kick: %s",
						tostring(raised),
						tostring(blocking)
					)
				)
			elseif removedAt == nil then
				ctx.inconclusive(
					"leaves_while_blocking",
					"the server did not remove the kicked player in time: investigate the engine before blaming the project"
				)
			else
				ctx.expect(
					"leaves_while_blocking",
					ctx.invoke("damage", leaver.Name, 10),
					"no such player"
				)
			end
		end,
	},
}

return tests
