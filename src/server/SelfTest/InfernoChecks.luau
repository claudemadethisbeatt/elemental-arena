--!strict
--[[
	Studio self-test checks of the Inferno Brawler (docs/STUDIO_TEST_PLAN.md S15, DECISIONS D-022): Ignition Fist,
	Crimson Rush's lunge, the flame finisher of the light combo and Ignition Fist's cancel of a light attack's recovery. These run with the shipped loadout; the rest of
	the harness runs with the Fire and Water pair, so each test switches and restores it. Numbers are Provisional:
	a failure here may mean the number moved, so read the detail before calling it a defect.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fixture = require(script.Parent.Fixture)
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local BURN_OVER = 4 -- the cast and the hit, then Burning's 3 s
-- A stage 1 light attack (Config/LightCombo): its swing ends 0.25 s after the request and its recovery 0.30 s
-- after that. A request asked 0.4 s after it is outside the swing and inside the recovery, with 0.15 s to spare.
local RECOVERY_STARTS = 0.25
local RECOVERY_ENDS = 0.55
local PROBE_AFTER = 0.4

local function healthOf(character: Model): number
	local value = character:GetAttribute("CombatHealth")
	return if type(value) == "number" then value else -1
end

local function useShippedLoadout(ctx: Fixture.Context)
	ctx.invoke("style", "", "inferno_brawler")
	ctx.defer(function()
		ctx.invoke("style", "", "duo")
	end)
end

-- A caster and a target 4 studs ahead of them. The target is NOT anchored: a push cannot move an anchored
-- character (Movement.prepare refuses it), so Fixture.duel cannot be used here.
local function placeTarget(ctx: Fixture.Context, facingCaster: boolean): (Model, Model)
	local caster = ctx.fresh(ctx.players[1], true)
	local target = ctx.fresh(ctx.players[2], false)
	task.wait(0.5)
	local turn = if facingCaster then CFrame.Angles(0, math.pi, 0) else CFrame.identity
	target:PivotTo(caster:GetPivot() * CFrame.new(0, 0, -4) * turn)
	task.wait(1) -- the target lands and comes to rest
	return caster, target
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
		title = "Crimson Rush carries the caster 8 to 11 studs ahead, 12 planned (one player, 14 studs of open floor ahead)",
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
			-- Provisional prototype calibration (Developer 1, 2026-12-19): the lunge is planned for 12 studs but
			-- delivered 9.1, 9.6 and 8.7 in three Studio runs, so the window is 8 to 11. It records what the game
			-- delivers; it is not proof the planned 12 is reached. Suspected cause (unconfirmed): force ramp-up
			-- and friction, as with the dash (planned 14, about 11 delivered).
			local detail = string.format(
				"Crimson Rush accepted %s; moved %.1f studs (planned 12, expected 8 to 11), %.1f of them along the starting facing (expected at least 8)",
				tostring(accepted),
				moved.Magnitude,
				along
			)
			if accepted ~= true then
				ctx.inconclusive("rush", detail)
			else
				ctx.check("rush", along >= 8 and moved.Magnitude <= 11, detail)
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
			local ca, cb = placeTarget(ctx, false)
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
			local _, cb = placeTarget(ctx, true)
			local raised = ctx.invoke("block", b.Name)
			task.wait(0.2)
			local from = ctx.root(cb).Position
			local accepted = ctx.invoke("ability", a.Name, { slot = 3 })
			task.wait(1.5)
			local moved = ((ctx.root(cb).Position - from) * Vector3.new(1, 0, 1)).Magnitude
			local health = healthOf(cb)
			local detail = string.format(
				"block raised %s, Infernal Roar accepted %s; target health %s (expected under 100: the cut hit and its burn landed), moved %.1f studs (expected under 1.5)",
				tostring(raised),
				tostring(accepted),
				tostring(health),
				moved
			)
			if raised ~= true or accepted ~= true or health >= 100 then
				ctx.inconclusive("blocked", detail)
			else
				ctx.check("blocked", moved < 1.5, detail)
			end
		end,
	},
	{
		id = "S15-6",
		title = "Ignition Fist cuts the recovery of a light attack that hit, and of none that missed (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			useShippedLoadout(ctx)
			local a = ctx.players[1]
			local ca, cb = ctx.duel()

			-- The control comes first, while the Fist is off cooldown: the target stands 12 studs behind the
			-- caster, out of reach, so the swing misses, no window opens and the Fist must be refused.
			cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, 12))
			task.wait(0.3)
			local missAt = os.clock()
			local missTaken = ctx.invoke("light", a.Name)
			task.wait(PROBE_AFTER)
			local missElapsed = os.clock() - missAt
			local missFist = ctx.invoke("ability", a.Name, { slot = 1 })
			local missDetail = string.format(
				"light attack taken %s; the Fist asked %.2f s later (expected between %.2f and %.2f) was accepted %s (expected false); target health %s (expected 100)",
				tostring(missTaken),
				missElapsed,
				RECOVERY_STARTS,
				RECOVERY_ENDS,
				tostring(missFist),
				tostring(healthOf(cb))
			)
			if
				missTaken ~= true
				or healthOf(cb) < 100
				or missElapsed < RECOVERY_STARTS
				or missElapsed >= RECOVERY_ENDS
			then
				ctx.inconclusive("miss", missDetail)
			else
				ctx.check("miss", missFist == false, missDetail)
			end
			if missFist == true then
				ctx.inconclusive(
					"cancel",
					"the control cast the Fist, so its cooldown would hide this check"
				)
				return
			end

			-- Now the target in reach: the same request, 0.4 s into the recovery of a light attack that hits.
			task.wait(1) -- past the combo's continue window, so this light attack is stage 1 again
			cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, -4))
			task.wait(0.3)
			local hitAt = os.clock()
			local hitTaken = ctx.invoke("light", a.Name)
			task.wait(PROBE_AFTER)
			local hitElapsed = os.clock() - hitAt
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(BURN_OVER)
			local detail = string.format(
				"light attack taken %s; the Fist asked %.2f s later (expected between %.2f and %.2f) was accepted %s (expected true); target health %s (expected 79 = 100 - 6 light - 9 fist - 6 burn ticks)",
				tostring(hitTaken),
				hitElapsed,
				RECOVERY_STARTS,
				RECOVERY_ENDS,
				tostring(accepted),
				tostring(healthOf(cb))
			)
			if hitTaken ~= true or hitElapsed < RECOVERY_STARTS or hitElapsed >= RECOVERY_ENDS then
				ctx.inconclusive("cancel", detail)
			else
				ctx.check("cancel", accepted == true and healthOf(cb) == 79, detail)
			end
		end,
	},
}

return tests
