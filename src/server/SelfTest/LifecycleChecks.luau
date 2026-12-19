--!strict
--[[
	Studio self-test checks of the fighter lifecycle (docs/STUDIO_TEST_PLAN.md S7-1, server lines): damage,
	death, respawn, an action's states and cooldown, and that a cooldown does not survive a life.
]]

local Fixture = require(script.Parent.Fixture)

-- The plan's tolerance for a state change: "within about 0.2 s", plus the 0.05 s polling step.
local STATE_TOLERANCE = 0.25
local LIFE_TIMEOUT = 20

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
		run = function(ctx: Fixture.Context)
			local player = ctx.players[1]
			local name = player.Name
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
			ctx.check(
				"respawn_idle",
				respawned,
				"no new Idle character within " .. LIFE_TIMEOUT .. " s"
			)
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
			local t0 = os.clock()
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
			local seen: { [string]: number } = {}
			while os.clock() - t0 < 4.6 do
				local state = tostring(character:GetAttribute("CombatState"))
				if seen[state] == nil then
					seen[state] = os.clock() - t0
				end
				task.wait(0.05)
			end
			local timeline = string.format(
				"Attacking +%s, Recovering +%s, Idle +%s",
				tostring(seen.Attacking),
				tostring(seen.Recovering),
				tostring(seen.Idle)
			)
			ctx.check(
				"state_timeline",
				seen.Attacking ~= nil
					and seen.Recovering ~= nil
					and seen.Idle ~= nil
					and seen.Attacking < STATE_TOLERANCE
					and math.abs(seen.Recovering - 2) < STATE_TOLERANCE
					and math.abs(seen.Idle - 4) < STATE_TOLERANCE,
				timeline .. " (expected +0.0, +2.0, +4.0, each within " .. STATE_TOLERANCE .. " s)"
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
			newLife(old)
			ctx.expect("cooldown_cleared_by_new_life", ctx.invoke("act", name, long), true)
			task.wait(2.2)

			-- A death the combat code did not cause (the Humanoid's own).
			for round = 1, 2 do
				local before = player.Character :: Model
				local humanoid = before:FindFirstChildOfClass("Humanoid")
				ctx.check("external_death_" .. round .. "_setup", humanoid ~= nil, "no Humanoid")
				if humanoid then
					humanoid.Health = 0
				end
				task.wait(0.2)
				ctx.expect("external_death_" .. round, snap(before), "Dead 0 100")
				newLife(before)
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
