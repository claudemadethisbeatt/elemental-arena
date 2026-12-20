--!strict
--[[
	Studio self-test checks of the fighter lifecycle (docs/STUDIO_TEST_PLAN.md S7-1, server lines): damage,
	death, respawn, an action's states and cooldown, and that a cooldown does not survive a life.
]]

local Fixture = require(script.Parent.Fixture)

-- The plan's tolerance for a state change: "within about 0.2 s".
local STATE_TOLERANCE = 0.2
local LIFE_TIMEOUT = 20

type Transition = { state: string, at: number }

local function snap(character: Model): string
	return string.format(
		"%s %s %s",
		tostring(character:GetAttribute("CombatState")),
		tostring(character:GetAttribute("CombatHealth")),
		tostring(character:GetAttribute("CombatMaxHealth"))
	)
end

local tests: { Fixture.Test } = {
	{
		id = "S7-1",
		title = "Health, death, respawn, an action and its cooldown (one player)",
		players = 1,
		spatial = false, -- server state of one player only: nothing is measured in space
		run = function(ctx: Fixture.Context)
			local player = ctx.players[1]
			local name = player.Name
			-- Waits for a new character, in Idle, other than `old`.
			local function newLife(old: Model?): boolean
				return ctx.waitUntil(function()
					local character = player.Character
					return character ~= nil
						and character ~= old
						and character:GetAttribute("CombatState") == "Idle"
				end, LIFE_TIMEOUT)
			end

			local character = ctx.fresh(player, false)
			ctx.expect("start", snap(character), "Idle 100 100")
			ctx.expect("damage_result", ctx.invoke("damage", name, 30), 30)
			ctx.expect("damage_state", snap(character), "Idle 70 100")
			ctx.expect("lethal_result", ctx.invoke("damage", name, 500), 70)
			ctx.expect("lethal_state", snap(character), "Dead 0 100")
			ctx.expect("dead_takes_nothing", ctx.invoke("damage", name, 10), 0)
			local respawned = newLife(character)
			-- What the player had when the wait gave up: tells an engine that never respawned from a new
			-- character the server never made Idle (seen once, in a four-player run, with no change here).
			local now = player.Character
			local seen = if now == nil
				then "no character"
				elseif now == character then "still the dead character"
				else "a new character in state " .. tostring(now:GetAttribute("CombatState"))
			ctx.check(
				"respawn_idle",
				respawned,
				if respawned
					then "a new Idle character appeared"
					else "no new Idle character within "
						.. LIFE_TIMEOUT
						.. " s; the player had "
						.. seen
			)
			if not respawned then
				return
			end
			character = player.Character :: Model
			ctx.expect("respawn_state", snap(character), "Idle 100 100")

			-- An action's states, and its cooldown (counted from the start of the action).
			local spec = {
				state = "Attacking",
				activeSeconds = 2,
				recoverySeconds = 2,
				cooldownKey = "Test",
				cooldownSeconds = 6,
			}
			local transitions: { Transition } = {}
			local t0 = os.clock()
			ctx.track(character:GetAttributeChangedSignal("CombatState"):Connect(function()
				table.insert(transitions, {
					state = tostring(character:GetAttribute("CombatState")),
					at = os.clock() - t0,
				})
			end))
			local first = ctx.invoke("act", name, spec)
			local second = ctx.invoke("act", name, spec)
			ctx.check(
				"act_then_cooldown_refusal",
				first == true and second == false,
				string.format(
					"act, act gave %s, %s (expected true, false)",
					tostring(first),
					tostring(second)
				)
			)
			task.wait(4.6 - (os.clock() - t0))
			local expected: { Transition } = {
				{ state = "Attacking", at = 0 },
				{ state = "Recovering", at = 2 },
				{ state = "Idle", at = 4 },
			}
			local ok = #transitions == #expected
			local shown = {}
			for index, transition in transitions do
				table.insert(shown, string.format("%s +%.2f", transition.state, transition.at))
				local want = expected[index]
				if
					not want
					or transition.state ~= want.state
					or math.abs(transition.at - want.at) > STATE_TOLERANCE
				then
					ok = false
				end
			end
			ctx.check(
				"state_timeline",
				ok,
				table.concat(shown, ", ")
					.. " (expected exactly Attacking +0.0, Recovering +2.0, Idle +4.0, each within "
					.. STATE_TOLERANCE
					.. " s)"
			)
			ctx.expect("cooldown_holds", ctx.invoke("act", name, spec), false)
			task.wait(1.8)
			ctx.expect("cooldown_ends_after_6s", ctx.invoke("act", name, spec), true)
			task.wait(4.6)

			-- A cooldown does not survive a life.
			local long = {
				state = "Dashing",
				activeSeconds = 1,
				recoverySeconds = 1,
				cooldownKey = "Long",
				cooldownSeconds = 60,
			}
			ctx.expect("long_act", ctx.invoke("act", name, long), true)
			local old = player.Character
			ctx.invoke("damage", name, 500)
			local secondLife = newLife(old)
			ctx.check(
				"second_life",
				secondLife,
				if secondLife
					then "a new Idle character appeared"
					else "no new Idle character within " .. LIFE_TIMEOUT .. " s"
			)
			if not secondLife then
				return
			end
			ctx.expect("cooldown_cleared_by_new_life", ctx.invoke("act", name, long), true)
			task.wait(2.2)

			-- A death the combat code did not cause (the Humanoid's own).
			for round = 1, 2 do
				local before = player.Character :: Model
				local humanoid = before:FindFirstChildOfClass("Humanoid")
				if humanoid == nil then
					ctx.check("external_death_" .. round, false, "the character has no Humanoid")
					return
				end
				humanoid.Health = 0
				task.wait(0.2)
				ctx.expect("external_death_" .. round, snap(before), "Dead 0 100")
				local lived = newLife(before)
				ctx.check(
					"external_life_" .. round,
					lived,
					if lived
						then "a new Idle character appeared"
						else "no new Idle character within " .. LIFE_TIMEOUT .. " s"
				)
				if not lived then
					return
				end
				ctx.expect(
					"external_respawn_" .. round,
					snap(player.Character :: Model),
					"Idle 100 100"
				)
			end
		end,
	},
}

return tests
