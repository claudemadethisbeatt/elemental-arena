--!strict
--[[
	Studio self-test checks of pace, stamina, parry and guard break (docs/STUDIO_TEST_PLAN.md S26). They prove what the
	paper tests cannot: that the engine really moves a body at the pace the server sets, and that the movement check
	leaves an honest dasher alone.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BlockConfig = require(ReplicatedStorage.Shared.Config.Block)
local Fixture = require(script.Parent.Fixture)
local MotionGuard = require(script.Parent.Parent.MotionGuard)
local MovementConfig = require(ReplicatedStorage.Shared.Config.Movement)

local function humanoidOf(character: Model): Humanoid?
	return character:FindFirstChildOfClass("Humanoid")
end

local tests: { Fixture.Test } = {
	{
		id = "S26-1",
		title = "Pace: a walk, a sprint and a guard each get their own speed (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local character = ctx.fresh(a, true)
			local humanoid = humanoidOf(character)
			local function pace(id: string, wanted: number)
				task.wait(0.4) -- longer than the ramp
				local got = if humanoid then humanoid.WalkSpeed else -1
				ctx.check(
					id,
					math.abs(got - wanted) < 0.01,
					string.format("%.1f, expected %.1f", got, wanted)
				)
			end
			pace("walk", MovementConfig.walk)
			ctx.invoke("sprint", a.Name, true)
			pace("sprint", MovementConfig.sprint)
			ctx.invoke("block", a.Name)
			pace("guard", MovementConfig.guard)
			ctx.invoke("unblock", a.Name)
			pace("sprint_again", MovementConfig.sprint)
			ctx.invoke("sprint", a.Name, false)
			pace("walk_again", MovementConfig.walk)
		end,
	},
	{
		id = "S26-2",
		title = "Dash chain: stamina, not the cooldown, ends it, and nobody is pulled back (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			ctx.fresh(a, false)
			task.wait(1.5)
			ctx.invoke("stamina", a.Name, 100)
			local before = MotionGuard.corrections()
			local dashes = 0
			for i = 1, 6 do
				-- back and forth, so it needs little room
				if
					ctx.invoke("dash", a.Name, { dx = 0, dz = if i % 2 == 0 then 1 else -1 })
					== true
				then
					dashes += 1
				end
				task.wait(0.55)
			end
			ctx.check(
				"chain",
				dashes >= 3 and dashes <= 5,
				dashes .. " dashes in 3.3 s (expected 3 to 5)"
			)
			local moved = MotionGuard.corrections() - before
			ctx.check("not_pulled_back", moved == 0, moved .. " corrections (expected 0)")
			ctx.invoke("stamina", a.Name, 100)
		end,
	},
	{
		id = "S26-3",
		title = "Parry and guard break (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a, b = ctx.players[1], ctx.players[2]
			local ca, cb = ctx.fresh(a, true), ctx.fresh(b, true)
			task.wait(0.5)
			local root = cb:FindFirstChild("HumanoidRootPart") :: BasePart
			ca:PivotTo(root.CFrame * CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0))
			task.wait(0.3)
			ctx.invoke("light", a.Name)
			ctx.invoke("block", b.Name, "timed")
			task.wait(0.25)
			ctx.check(
				"parry",
				cb:GetAttribute("CombatHealth") == 100
					and ca:GetAttribute("CombatState") == "Stunned",
				string.format(
					"defender %s health (expected 100), attacker %s (expected Stunned)",
					tostring(cb:GetAttribute("CombatHealth")),
					tostring(ca:GetAttribute("CombatState"))
				)
			)
			ctx.invoke("unblock", b.Name)
			task.wait(BlockConfig.parryStunMs / 1000 + 0.6)
			ctx.invoke("stamina", b.Name, 9)
			ctx.invoke("block", b.Name)
			ctx.invoke("light", a.Name)
			task.wait(0.25)
			ctx.check(
				"guard_break",
				cb:GetAttribute("CombatState") == "Stunned",
				tostring(cb:GetAttribute("CombatState")) .. " (expected Stunned: the guard broke)"
			)
			ctx.invoke("stamina", b.Name, 100)
		end,
	},
}

return tests
