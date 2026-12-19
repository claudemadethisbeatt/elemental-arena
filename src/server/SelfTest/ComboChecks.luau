--!strict
--[[
	Studio self-test checks of the light combo and its hit volume (docs/STUDIO_TEST_PLAN.md S9). Player 1
	attacks, player 2 is the target; both are anchored so nothing drifts under a measurement.

	The numbers are the Temporary values of Shared/Config/LightCombo: stages 1 to 3 hit 0.10, 0.10 and 0.12 s
	after they start, for 6, 6 and 7 damage; stage 4 hits 0.16 s after it starts, for 10 damage and a 0.5 s
	stun; a request in the last 0.2 s of a swing is held, one earlier than that is refused.
]]

local Fixture = require(script.Parent.Fixture)

-- S9's failure line: a hit more than 0.3 s from its time. Studio timers are frame-sized.
local HIT_TOLERANCE = 0.3
local HIT_DELAYS = { 0.10, 0.10, 0.12, 0.16 }
local COMBO_DAMAGE = { 94, 88, 81, 71 } -- B's health after each stage

type Hit = { health: number, at: number }
type VolumeCase = { id: string, label: string, at: CFrame, hit: boolean }

local function watchHealth(ctx: Fixture.Context, character: Model): { Hit }
	local hits: { Hit } = {}
	ctx.track(character:GetAttributeChangedSignal("CombatHealth"):Connect(function()
		table.insert(
			hits,
			{ health = character:GetAttribute("CombatHealth") :: number, at = os.clock() }
		)
	end))
	return hits
end

local function healthOf(character: Model): number
	return character:GetAttribute("CombatHealth") :: number
end

local tests: { Fixture.Test } = {
	{
		id = "S9-1",
		title = "A full four-hit combo (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local _, cb = ctx.duel(nil)
			local hits = watchHealth(ctx, cb)
			local states: { string } = {}
			ctx.track(cb:GetAttributeChangedSignal("CombatState"):Connect(function()
				table.insert(states, tostring(cb:GetAttribute("CombatState")))
			end))
			ctx.expect("target_starts_at_100", healthOf(cb), 100)

			local sent: { number } = {}
			local answers: { any } = {}
			for index, gap in { 0, 0.32, 0.32, 0.32 } do
				task.wait(gap)
				sent[index] = os.clock()
				answers[index] = ctx.invoke("light", a.Name)
			end
			task.wait(2.5)

			ctx.check(
				"four_requests_accepted",
				answers[1] == true
					and answers[2] == true
					and answers[3] == true
					and answers[4] == true,
				string.format(
					"answers %s, %s, %s, %s",
					tostring(answers[1]),
					tostring(answers[2]),
					tostring(answers[3]),
					tostring(answers[4])
				)
			)
			local healths = {}
			for _, hit in hits do
				table.insert(healths, hit.health)
			end
			ctx.check(
				"damage_sequence",
				table.concat(healths, ",") == table.concat(COMBO_DAMAGE, ","),
				"health after each hit: "
					.. table.concat(healths, ",")
					.. " (expected 94,88,81,71: 6, 6, 7, 10 damage, once each)"
			)
			local worst = 0
			for index, hit in hits do
				if sent[index] then
					worst = math.max(worst, math.abs(hit.at - sent[index] - HIT_DELAYS[index]))
				end
			end
			ctx.check(
				"hit_times",
				#hits == 4 and worst <= HIT_TOLERANCE,
				string.format(
					"the worst hit was %.2f s from its time (limit %.1f s)",
					worst,
					HIT_TOLERANCE
				)
			)
			ctx.check(
				"finisher_stuns",
				table.find(states, "Stunned") ~= nil,
				"target states seen: " .. table.concat(states, ", ")
			)
			ctx.expect("target_ends_idle", cb:GetAttribute("CombatState"), "Idle")
			ctx.expect("target_ends_at_71", healthOf(cb), 71)
		end,
	},
	{
		id = "S9-2",
		title = "A held request, and one too early to hold (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local _, cb = ctx.duel(nil)
			local hits = watchHealth(ctx, cb)

			local click1 = ctx.invoke("light", a.Name)
			task.wait(0.10)
			local click2 = ctx.invoke("light", a.Name)
			task.wait(0.05)
			local click3 = ctx.invoke("light", a.Name)
			task.wait(2)
			ctx.expect("first_click", click1, true)
			ctx.expect("held_click", click2, true)
			ctx.expect("second_hold_refused", click3, false)
			local healths = {}
			for _, hit in hits do
				table.insert(healths, hit.health)
			end
			ctx.check(
				"two_hits_exactly",
				table.concat(healths, ",") == "94,88",
				"health after each hit: "
					.. table.concat(healths, ",")
					.. " (expected 94,88: stage 1, then the held request as stage 2)"
			)

			local before = healthOf(cb)
			local click4 = ctx.invoke("light", a.Name)
			local clickedAt = os.clock()
			task.wait(0.02)
			local click5 = ctx.invoke("light", a.Name)
			local gap = os.clock() - clickedAt
			task.wait(2)
			ctx.expect("new_combo_click", click4, true)
			if gap >= 0.05 then
				ctx.inconclusive(
					"too_early_refused",
					string.format(
						"the second click came %.3f s after the first, inside the 0.05 s window",
						gap
					)
				)
			else
				ctx.expect("too_early_refused", click5, false)
			end
			ctx.expect("new_combo_hit", before - healthOf(cb), 6)
		end,
	},
	{
		id = "S9-3",
		title = "The hit volume: who an attack reaches (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local ca = ctx.fresh(a, true)
			local cb = ctx.fresh(ctx.players[2], true)
			local cases: { VolumeCase } = {
				{
					id = "front_4",
					label = "4 studs in front",
					at = CFrame.new(0, 0, -4),
					hit = true,
				},
				{
					id = "behind_4",
					label = "4 studs behind",
					at = CFrame.new(0, 0, 4),
					hit = false,
				},
				{
					id = "side_4",
					label = "4 studs to the side",
					at = CFrame.new(4, 0, 0),
					hit = false,
				},
				{
					id = "front_6",
					label = "6 studs in front (range 6.5)",
					at = CFrame.new(0, 0, -6),
					hit = true,
				},
				{
					id = "front_7",
					label = "7 studs in front",
					at = CFrame.new(0, 0, -7),
					hit = false,
				},
				{
					id = "angle_37",
					label = "3 right, 4 ahead (37 degrees)",
					at = CFrame.new(3, 0, -4),
					hit = true,
				},
				{
					id = "angle_59",
					label = "5 right, 3 ahead (59 degrees)",
					at = CFrame.new(5, 0, -3),
					hit = false,
				},
				{
					id = "above_8",
					label = "4 in front, 8 above (height 5)",
					at = CFrame.new(0, 8, -4),
					hit = false,
				},
			}
			for _, case in cases do
				cb:PivotTo(ca:GetPivot() * case.at)
				task.wait(0.2)
				local before = healthOf(cb)
				local taken = ctx.invoke("light", a.Name)
				task.wait(0.5)
				local lost = before - healthOf(cb)
				local expected = if case.hit then 6 else 0
				local detail = string.format(
					"%s: attack %s, lost %d (expected %d)",
					case.label,
					if taken == true then "taken" else "refused",
					lost,
					expected
				)
				if taken ~= true then
					-- A refused attack makes a "miss" meaningless.
					ctx.inconclusive(case.id, detail)
				else
					ctx.check(case.id, lost == expected, detail)
				end
				task.wait(0.5)
			end
		end,
	},
	{
		id = "S9-4",
		title = "Attacker stunned, killed, removed or target already dead (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a, b = ctx.players[1], ctx.players[2]

			-- 1. Stunned before the hit moment (+0.10 s): the hit never lands.
			do
				local _, target = ctx.duel(nil)
				local t0 = os.clock()
				local light = ctx.invoke("light", a.Name)
				task.wait(0.05)
				local stun = ctx.invoke("stun", a.Name, 1)
				local stunAt = os.clock() - t0
				task.wait(1.5)
				if light ~= true or stun ~= true then
					ctx.check(
						"stunned_before_hit",
						false,
						string.format(
							"light %s, stun %s (expected true each)",
							tostring(light),
							tostring(stun)
						)
					)
				elseif stunAt >= 0.10 then
					ctx.inconclusive(
						"stunned_before_hit",
						string.format("the stun came at +%.2f s, after the hit moment", stunAt)
					)
				else
					ctx.expect("stunned_before_hit", healthOf(target), 100)
				end
			end

			-- 2. Stunned after stage 1 landed, with a request held: the held request never starts.
			do
				local attacker, target = ctx.duel(nil)
				local t0 = os.clock()
				local light = ctx.invoke("light", a.Name)
				task.wait(0.15)
				local heldAt = os.clock() - t0
				local held = ctx.invoke("light", a.Name)
				task.wait(0.03)
				local stun = ctx.invoke("stun", a.Name, 1)
				local stunAt = os.clock() - t0
				task.wait(2)
				if light ~= true or held ~= true or stun ~= true then
					ctx.check(
						"stunned_with_held_request",
						false,
						string.format(
							"light %s, held %s, stun %s (expected true each)",
							tostring(light),
							tostring(held),
							tostring(stun)
						)
					)
				elseif heldAt < 0.10 or stunAt >= 0.25 then
					ctx.inconclusive(
						"stunned_with_held_request",
						string.format(
							"held at +%.2f s, stunned at +%.2f s (needed 0.10 <= held and stun < 0.25)",
							heldAt,
							stunAt
						)
					)
				else
					ctx.check(
						"stunned_with_held_request",
						healthOf(target) == 94 and attacker:GetAttribute("CombatState") == "Idle",
						string.format(
							"target %d (expected 94), attacker %s (expected Idle)",
							healthOf(target),
							tostring(attacker:GetAttribute("CombatState"))
						)
					)
				end
			end

			-- 3. The target is already dead.
			do
				local _, target = ctx.duel(nil)
				local dealt = ctx.invoke("damage", b.Name, 500)
				local light = ctx.invoke("light", a.Name)
				task.wait(1)
				ctx.check(
					"target_already_dead",
					dealt == 100 and light == true and healthOf(target) == 0,
					string.format(
						"damage %s (expected 100), light %s (expected true), target %d (expected 0)",
						tostring(dealt),
						tostring(light),
						healthOf(target)
					)
				)
			end

			-- 4. The attacker dies before the hit moment.
			do
				local _, target = ctx.duel(nil)
				local t0 = os.clock()
				local light = ctx.invoke("light", a.Name)
				task.wait(0.05)
				local dealt = ctx.invoke("damage", a.Name, 500)
				local diedAt = os.clock() - t0
				task.wait(1)
				if light ~= true or dealt ~= 100 then
					ctx.check(
						"attacker_dies_before_hit",
						false,
						string.format(
							"light %s, damage %s (expected true, 100)",
							tostring(light),
							tostring(dealt)
						)
					)
				elseif diedAt >= 0.10 then
					ctx.inconclusive(
						"attacker_dies_before_hit",
						string.format("the attacker died at +%.2f s, after the hit moment", diedAt)
					)
				else
					ctx.expect("attacker_dies_before_hit", healthOf(target), 100)
				end
			end

			-- 5. The attacker's character is removed before the hit moment.
			do
				local attacker, target = ctx.duel(nil)
				local t0 = os.clock()
				local removal: { at: number? } = { at = nil }
				ctx.track(a.CharacterRemoving:Connect(function()
					removal.at = os.clock() - t0
				end))
				local light = ctx.invoke("light", a.Name)
				task.wait(0.03)
				attacker:Destroy()
				task.wait(1)
				if light ~= true then
					ctx.check(
						"attacker_removed_before_hit",
						false,
						"light " .. tostring(light) .. " (expected true)"
					)
				elseif removal.at == nil then
					ctx.inconclusive(
						"attacker_removed_before_hit",
						"the engine did not report CharacterRemoving for a destroyed character"
					)
				elseif removal.at >= 0.10 then
					ctx.inconclusive(
						"attacker_removed_before_hit",
						string.format(
							"the character was removed at +%.2f s, after the hit moment",
							removal.at
						)
					)
				else
					ctx.expect("attacker_removed_before_hit", healthOf(target), 100)
				end
			end
		end,
	},
	{
		id = "S9-4f",
		title = "The attacker leaves the game before the hit moment (destructive, two players)",
		players = 2,
		destructive = true,
		run = function(ctx: Fixture.Context)
			local leaver = ctx.players[#ctx.players]
			local target = ctx.players[1]
			local ca, cb = ctx.fresh(leaver, true), ctx.fresh(target, true)
			task.wait(0.5)
			cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, -4))
			task.wait(0.4)
			local t0 = os.clock()
			local light = ctx.invoke("light", leaver.Name)
			task.wait(0.03)
			local removedAt = ctx.leave(leaver)
			task.wait(1)
			if light ~= true then
				ctx.check(
					"leaves_before_hit",
					false,
					"light " .. tostring(light) .. " (expected true)"
				)
			elseif removedAt == nil then
				ctx.inconclusive(
					"leaves_before_hit",
					"the server did not remove the kicked player in time: investigate the engine before blaming the project"
				)
			elseif removedAt - t0 >= 0.10 then
				ctx.inconclusive(
					"leaves_before_hit",
					string.format(
						"the player was removed at +%.2f s, after the hit moment, so the hit rightly landed",
						removedAt - t0
					)
				)
			else
				ctx.check(
					"leaves_before_hit",
					healthOf(cb) == 100,
					string.format(
						"target health %d (expected 100: the leaver's hit must never land)",
						healthOf(cb)
					)
				)
			end
			ctx.expect("leaver_is_gone", ctx.invoke("damage", leaver.Name, 10), "no such player")
		end,
	},
}

return tests
