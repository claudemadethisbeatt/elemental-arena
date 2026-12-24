--!strict
--[[
	Studio self-test checks of the light combo and its hit volume (docs/STUDIO_TEST_PLAN.md S9). Player 1
	attacks, player 2 is the target; both are anchored so nothing drifts under a measurement.

	The numbers are the Temporary values of Shared/Config/LightCombo: stages 1 to 3 hit 0.10, 0.10 and 0.12 s
	after they start, for 6, 6 and 7 damage; stage 4 hits 0.16 s after it starts, for 10 damage, a 0.5 s
	stun and Burning (1 damage every 0.5 s for 3 s, 6 in all); a request in the last 0.2 s of a swing is held, one earlier than that is refused.
]]

local Fixture = require(script.Parent.Fixture)

-- S9's failure line: a hit more than 0.3 s from its time. Studio timers are frame-sized.
local HIT_TOLERANCE = 0.3
-- Where each hit falls, in seconds after the first click, when the clicks are 0.32 s apart.
local CLICK_TIMES = { 0, 0.32, 0.64, 0.96 }
local HIT_TIMES = { 0.10, 0.42, 0.76, 1.12 }
local COMBO_DAMAGE = { 94, 88, 81, 71 } -- the target's health after each stage
-- Temporary: the finisher's stun starts with its hit; allow the frame-sized difference of two clocks.
local FINISHER_TOLERANCE = 0.1
local STUN_SECONDS = 0.5
-- Temporary: how far the clicks may drift from their pace before the hit times mean nothing.
local CLICK_DRIFT = 0.15
-- A held request's hit lands 0.35 s after the first click; an immediate one 0.10 s after the second request.
local HELD_AT = 0.35
-- Stage 1 of the combo hits this long after it starts (Config/LightCombo, Temporary).
local HIT_DELAY = 0.10
local SECOND_HIT = 0.35 -- stage 2 of a held combo, from the start of stage 1 (S9-2)
local HELD_TOLERANCE = 0.08
-- A hit measured from the request that starts its stage (Studio timers are frame-sized).
local HIT_EDGE = 0.15

type Hit = { health: number, at: number }
type StateChange = { state: string, at: number }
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

local function watchStates(ctx: Fixture.Context, character: Model): { StateChange }
	local changes: { StateChange } = {}
	ctx.track(character:GetAttributeChangedSignal("CombatState"):Connect(function()
		table.insert(
			changes,
			{ state = tostring(character:GetAttribute("CombatState")), at = os.clock() }
		)
	end))
	return changes
end

local function describe(changes: { StateChange }): string
	local parts = {}
	for _, change in changes do
		table.insert(parts, string.format("%s %.2f", change.state, change.at))
	end
	return table.concat(parts, ", ")
end

local function stateNames(changes: { StateChange }): string
	local names = {}
	for _, change in changes do
		table.insert(names, change.state)
	end
	return table.concat(names, ",")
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
			local attacker, target = ctx.duel(nil)
			local hits = watchHealth(ctx, target)
			local attackerStates = watchStates(ctx, attacker)
			local targetStates = watchStates(ctx, target)
			ctx.expect("target_starts_at_100", healthOf(target), 100)

			local sent: { number } = {}
			local answers: { any } = {}
			for index, gap in { 0, 0.32, 0.32, 0.32 } do
				task.wait(gap)
				sent[index] = os.clock()
				answers[index] = ctx.invoke("light", a.Name)
			end
			task.wait(4) -- the finisher's burn is over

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
			for index = 1, math.min(#hits, 4) do -- what follows is the burn
				table.insert(healths, hits[index].health)
			end
			ctx.check(
				"damage_sequence",
				table.concat(healths, ",") == table.concat(COMBO_DAMAGE, ","),
				"health after each hit: "
					.. table.concat(healths, ",")
					.. " (expected 94,88,81,71: 6, 6, 7, 10 damage, once each)"
			)

			-- Hit times are measured from the first click, as the plan's timeline is. A request that was sent
			-- late would move every later hit, so a drifting pace says nothing about the combo.
			local drift = 0
			for index, planned in CLICK_TIMES do
				drift = math.max(drift, math.abs(sent[index] - sent[1] - planned))
			end
			local worst = 0
			for index, planned in HIT_TIMES do
				local at = if hits[index] then hits[index].at else math.huge
				worst = math.max(worst, math.abs(at - sent[1] - planned))
			end
			local timing = string.format(
				"the worst hit was %.2f s from the plan's time (limit %.1f s), the clicks %.2f s from their pace",
				worst,
				HIT_TOLERANCE,
				drift
			)
			if drift > CLICK_DRIFT then
				ctx.inconclusive(
					"hit_times",
					"the clicks were sent late, so the hit times say nothing: " .. timing
				)
			else
				ctx.check("hit_times", worst <= HIT_TOLERANCE, timing)
			end

			-- The attacker swings and recovers four times, each swing starting from the previous recovery (a
			-- buffered continuation, never through Idle), and ends Recovering then Idle.
			ctx.expect(
				"attacker_states",
				stateNames(attackerStates),
				"Attacking,Recovering,Attacking,Recovering,Attacking,Recovering,Attacking,Recovering,Idle"
			)

			-- The finisher, and only the finisher, stuns for about 0.5 s: exactly one Stunned then Idle.
			local stunDetail = "target states: "
				.. describe(targetStates)
				.. string.format(" (the fourth hit was at %.2f)", if hits[4] then hits[4].at else 0)
			local stunnedAt = if targetStates[1] then targetStates[1].at else 0
			local idleAt = if targetStates[2] then targetStates[2].at else 0
			ctx.check(
				"finisher_stuns",
				hits[4] ~= nil
					and stateNames(targetStates) == "Stunned,Idle"
					and math.abs(stunnedAt - hits[4].at) < FINISHER_TOLERANCE
					and math.abs(idleAt - stunnedAt - STUN_SECONDS) < HIT_TOLERANCE,
				stunDetail
					.. string.format(
						" (expected exactly Stunned with the fourth hit, then Idle %.1f s later)",
						STUN_SECONDS
					)
			)
			ctx.expect("target_ends_idle", target:GetAttribute("CombatState"), "Idle")
			ctx.expect("target_ends_at_65", healthOf(target), 65)
		end,
	},
	{
		id = "S9-2",
		title = "A held request, and one too early to hold (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local _, target = ctx.duel(nil)
			local hits = watchHealth(ctx, target)

			-- The second request comes early in the first swing (0.05 s), so that an implementation which started
			-- stage 2 at once would hit at about +0.15 s and a held one at +0.35 s: far enough apart to tell.
			local t0 = os.clock()
			local click1 = ctx.invoke("light", a.Name)
			task.wait(0.05)
			local click2At = os.clock() - t0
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
			-- Stage 1 hits 0.10 s after the first click; the held request starts stage 2 when the 0.25 s swing
			-- ends and its hit lands 0.10 s later (+0.35 s). Started at once it would land 0.10 s after the
			-- second request. If the second request came so late that the two are within reach of each other,
			-- the timing cannot tell them apart.
			local first, held = hits[1], hits[2]
			local separation = HELD_AT - (click2At + 0.10)
			local timing = string.format(
				"health after each hit: %s (expected 94,88), at +%s and +%s (expected +0.10 within %.2f s and +0.35 within %.2f s; the second request came at +%.2f s, so an immediate stage 2 would hit at +%.2f s)",
				table.concat(healths, ","),
				if first then string.format("%.2f", first.at - t0) else "-",
				if held then string.format("%.2f", held.at - t0) else "-",
				HIT_EDGE,
				HELD_TOLERANCE,
				click2At,
				click2At + 0.10
			)
			if separation <= 2 * HELD_TOLERANCE then
				ctx.inconclusive(
					"two_hits_exactly",
					"the second request came too late to tell a held request from an immediate one: "
						.. timing
				)
			else
				ctx.check(
					"two_hits_exactly",
					table.concat(healths, ",") == "94,88"
						and first ~= nil
						and held ~= nil
						and math.abs(first.at - t0 - 0.10) <= HIT_EDGE
						and math.abs(held.at - t0 - HELD_AT) <= HELD_TOLERANCE,
					timing
				)
			end

			-- A new combo: a request too early to hold is refused. The gap is read just before that request,
			-- as the plan does; a request in the last 0.20 s of a swing is held, not refused.
			local click4At = os.clock()
			local click4 = ctx.invoke("light", a.Name)
			task.wait(0.02)
			local gap = os.clock() - click4At
			local click5 = ctx.invoke("light", a.Name)
			task.wait(2)
			ctx.expect("new_combo_click", click4, true)
			if gap >= 0.05 then
				local why = string.format(
					"the second click came %.3f s after the first, past the 0.05 s window in which a request is refused",
					gap
				)
				ctx.inconclusive("too_early_refused", why)
				ctx.inconclusive("new_combo_hit", why .. ": it may have been held and hit")
			else
				ctx.expect("too_early_refused", click5, false)
				local third = hits[3]
				ctx.check(
					"new_combo_hit",
					#hits == 3
						and third ~= nil
						and third.health == 82
						and math.abs(third.at - click4At - 0.10) <= HIT_EDGE,
					string.format(
						"hits so far: %d, health now %d, the new combo's hit at +%s s after its click (expected exactly one more hit, to 82, at +0.10 within %.2f s)",
						#hits,
						healthOf(target),
						if third then string.format("%.2f", third.at - click4At) else "-",
						HIT_EDGE
					)
				)
			end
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
				local light = ctx.invoke("light", a.Name)
				task.wait(0.03)
				-- Destroy is synchronous: the character is gone when it returns. (Player.CharacterRemoving is
				-- not fired by it, so it cannot be used to time the removal.)
				attacker:Destroy()
				local removedAt = os.clock() - t0
				task.wait(1)
				if light ~= true then
					ctx.check(
						"attacker_removed_before_hit",
						false,
						"light " .. tostring(light) .. " (expected true)"
					)
				elseif removedAt >= 0.10 then
					ctx.inconclusive(
						"attacker_removed_before_hit",
						string.format(
							"the character was removed at +%.2f s, after the hit moment",
							removedAt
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
		title = "The attacker leaves the game around the hit moment (destructive, two players)",
		players = 2,
		destructive = true,
		run = function(ctx: Fixture.Context)
			local leaver = ctx.players[#ctx.players]
			local target = ctx.players[1]
			local ca, cb = ctx.fresh(leaver, true), ctx.fresh(target, true)
			task.wait(0.5)
			cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, -4))
			task.wait(0.4)
			-- Studio removes a kicked player a second or so after the kick (measured: 1.02 s to 1.17 s), and the
			-- moment moves by about 0.1 s from run to run, more than the 0.10 s between a swing's start and its
			-- hit. So one swing cannot be aimed to straddle the removal. Two can: a combo whose stage 1 hits at
			-- +0.10 s and stage 2 at +0.35 s leaves a 0.25 s window, and the swing is started so the expected
			-- removal falls in the middle of it. Then health says what happened: 94 = the first hit landed while
			-- the leaver was there and the second never did; 100 = removed before the first hit, and lower than
			-- 94 = the second landed; the last two count only when the times show the check was set up right.
			local swing: { at: number?, ok: any, held: any } = { at = nil, ok = nil, held = nil }
			local delay = math.max(0, ctx.kickLatency() - (HIT_DELAY + SECOND_HIT) / 2 - 0.07)
			ctx.after(delay, function()
				swing.at = os.clock()
				swing.ok = ctx.invoke("light", leaver.Name)
				task.wait(0.07) -- inside stage 1: a held request, started when stage 1 ends
				swing.held = ctx.invoke("light", leaver.Name)
			end)
			local removedAt = ctx.leave(leaver)
			task.wait(1.5)
			local started = swing.at
			local function both(why: string)
				ctx.inconclusive("leaves_before_hit", why)
				ctx.inconclusive("hit_follows_removal_order", why)
			end
			if removedAt == nil then
				both(
					"the server did not remove the kicked player in time: investigate the engine before blaming the project"
				)
			elseif started == nil or started + 0.07 > removedAt then
				both(
					string.format(
						"the swings were not both requested before the player was removed (removed after %.2f s, kick latency %.2f s)",
						removedAt - ctx.kickedAt(),
						ctx.kickLatency()
					)
				)
			elseif swing.ok ~= true or swing.held ~= true then
				ctx.check(
					"leaves_before_hit",
					false,
					"a swing was refused while the player was still there: "
						.. tostring(swing.ok)
						.. ", "
						.. tostring(swing.held)
				)
				ctx.check("hit_follows_removal_order", false, "no swing to judge")
			else
				local first = removedAt - (started + HIT_DELAY)
				local second = removedAt - (started + SECOND_HIT)
				local health = healthOf(cb)
				local detail = string.format(
					"removed %+.3f s from the first hit moment and %+.3f s from the second, target health %d",
					first,
					second,
					health
				)
				if health == 94 and first > 0.05 and second < -0.05 then
					ctx.check(
						"hit_follows_removal_order",
						true,
						detail .. " (expected 94: first hit only)"
					)
					ctx.check("leaves_before_hit", true, detail .. " (the second hit never landed)")
				elseif health < 94 and second < -0.10 then
					ctx.check("hit_follows_removal_order", true, detail)
					ctx.check(
						"leaves_before_hit",
						false,
						detail .. " (the second hit landed after the leaver was removed)"
					)
				elseif health == 100 and first > 0.10 then
					ctx.check(
						"hit_follows_removal_order",
						false,
						detail
							.. " (the first hit never landed although the leaver was still there)"
					)
					ctx.inconclusive("leaves_before_hit", detail)
				else
					both(
						detail
							.. ": the removal fell too close to a hit moment to say which came first"
					)
				end
			end
			if removedAt ~= nil then
				ctx.expect(
					"leaver_is_gone",
					ctx.invoke("damage", leaver.Name, 10),
					"no such player"
				)
			else
				ctx.inconclusive("leaver_is_gone", "the player was never removed")
			end
		end,
	},
}

return tests
