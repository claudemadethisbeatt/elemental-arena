--!strict
--[[
	Studio self-test checks of the Inferno Brawler (docs/STUDIO_TEST_PLAN.md S15, DECISIONS D-022): Ignition Fist,
	Crimson Rush's lunge and the flame finisher of the light combo. These run with the shipped loadout; the rest of
	the harness runs with the Fire and Water pair, so each test switches and restores it. Numbers are Provisional:
	a failure here may mean the number moved, so read the detail before calling it a defect.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fixture = require(script.Parent.Fixture)
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local BURN_OVER = 4 -- the cast and the hit, then Burning's 3 s

local function healthOf(character: Model): number
	local value = character:GetAttribute("CombatHealth")
	return if type(value) == "number" then value else -1
end

local function useShippedLoadout(ctx: Fixture.Context)
	ctx.invoke("loadout", "", "default")
	ctx.defer(function()
		ctx.invoke("loadout", "", "duo")
	end)
end

local tests: { Fixture.Test } = {
	{
		id = "S15-1",
		title = "Ignition Fist: 9 damage and Burning to the end, 4 studs away (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			useShippedLoadout(ctx)
			local a = ctx.players[1]
			local _, cb = ctx.duel()
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(BURN_OVER)
			local detail = string.format(
				"Ignition Fist accepted %s; target health %s (expected 85 = 100 - 9 - 6 burn ticks)",
				tostring(accepted),
				tostring(healthOf(cb))
			)
			if accepted ~= true then
				ctx.inconclusive("fist", detail)
			else
				ctx.check("fist", healthOf(cb) == 85, detail)
			end
		end,
	},
	{
		id = "S15-2",
		title = "The fourth light attack sets Burning (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			useShippedLoadout(ctx)
			local a = ctx.players[1]
			local _, cb = ctx.duel()
			local taken = 0
			for _ = 1, 4 do
				if ctx.invoke("light", a.Name) == true then
					taken += 1
				end
				task.wait(0.4)
			end
			-- Stage 4 started at 1.2 s and hits 0.16 s later: 0.4 s after the last request it has landed.
			local until_ = cb:GetAttribute(Presentation.statusAttribute("Burning"))
			local burning = type(until_) == "number" and until_ > workspace:GetServerTimeNow()
			task.wait(BURN_OVER)
			local detail = string.format(
				"%d of 4 requests taken; Burning after the finisher %s (expected true); target health %s (expected 65 = 100 - 29 combat - 6 burn ticks)",
				taken,
				tostring(burning),
				tostring(healthOf(cb))
			)
			if taken ~= 4 then
				ctx.inconclusive("finisher", detail)
			else
				ctx.check("finisher", burning and healthOf(cb) == 65, detail)
			end
		end,
	},
	{
		id = "S15-3",
		title = "Crimson Rush carries the caster about 12 studs ahead (one player, 14 studs of open floor ahead)",
		players = 1,
		run = function(ctx: Fixture.Context)
			useShippedLoadout(ctx)
			local a = ctx.players[1]
			local character = ctx.fresh(a, false)
			task.wait(2)
			local root = ctx.root(character)
			local start = root.Position
			local facing = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			local accepted = ctx.invoke("ability", a.Name, { slot = 2 })
			task.wait(0.6)
			local moved = (root.Position - start) * Vector3.new(1, 0, 1)
			local along = moved:Dot(facing.Unit)
			local detail = string.format(
				"Crimson Rush accepted %s; moved %.1f studs (expected 9 to 13), %.1f of them along the starting facing (expected at least 9)",
				tostring(accepted),
				moved.Magnitude,
				along
			)
			if accepted ~= true then
				ctx.inconclusive("rush", detail)
			else
				ctx.check("rush", along >= 9 and moved.Magnitude <= 13, detail)
			end
		end,
	},
	{
		id = "S15-4",
		title = "Infernal Roar pushes the target about 6 studs away (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			useShippedLoadout(ctx)
			local a = ctx.players[1]
			local ca, cb = ctx.duel()
			local from = ctx.root(cb).Position
			local facing = ctx.root(ca).CFrame.LookVector * Vector3.new(1, 0, 1)
			local accepted = ctx.invoke("ability", a.Name, { slot = 3 })
			task.wait(1.5)
			local moved = (ctx.root(cb).Position - from) * Vector3.new(1, 0, 1)
			local along = moved:Dot(facing.Unit)
			local detail = string.format(
				"Infernal Roar accepted %s; target moved %.1f studs, %.1f of them away from the caster (expected 4 to 7.5)",
				tostring(accepted),
				moved.Magnitude,
				along
			)
			if accepted ~= true then
				ctx.inconclusive("knockback", detail)
			else
				ctx.check("knockback", along >= 4 and moved.Magnitude <= 7.5, detail)
			end
		end,
	},
	{
		id = "S15-5",
		title = "A block stops the knockback (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			useShippedLoadout(ctx)
			local a, b = ctx.players[1], ctx.players[2]
			local _, cb = ctx.duel(0)
			local raised = ctx.invoke("block", b.Name)
			task.wait(0.2)
			local from = ctx.root(cb).Position
			local accepted = ctx.invoke("ability", a.Name, { slot = 3 })
			task.wait(1.5)
			local moved = ((ctx.root(cb).Position - from) * Vector3.new(1, 0, 1)).Magnitude
			local detail = string.format(
				"block raised %s, Infernal Roar accepted %s; target moved %.1f studs (expected under 1.5)",
				tostring(raised),
				tostring(accepted),
				moved
			)
			if raised ~= true or accepted ~= true then
				ctx.inconclusive("blocked", detail)
			else
				ctx.check("blocked", moved < 1.5, detail)
			end
		end,
	},
}

return tests
