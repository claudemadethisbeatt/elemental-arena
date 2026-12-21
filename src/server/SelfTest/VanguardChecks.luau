--!strict
--[[
	Studio self-test checks of the Tidal Vanguard (docs/STUDIO_TEST_PLAN.md S23, docs/PHASE3_PLAN.md A2, Proposed):
	Tidal Lance, the three-stroke light combo with its Soaking finisher, Current Shift's lunge, Crushing Wave's
	shove, and what a style decides: a Vanguard has no Awakening. These run as the Vanguard; the rest of the harness
	runs with the Fire and Water pair, so each test switches and restores it. Numbers are Provisional and nobody has
	played them: a failure here may mean a number moved, so read the detail before calling it a defect.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fixture = require(script.Parent.Fixture)
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local function healthOf(character: Model): number
	local value = character:GetAttribute("CombatHealth")
	return if type(value) == "number" then value else -1
end

-- Whether `status` is on the fighter now (its attribute is the server time it ends).
local function has(character: Model, status: string): boolean
	local ends = character:GetAttribute(Presentation.statusAttribute(status))
	return type(ends) == "number" and ends > workspace:GetServerTimeNow()
end

local function useVanguard(ctx: Fixture.Context)
	ctx.invoke("style", "", "tidal_vanguard")
	ctx.defer(function()
		for _, player in ctx.players do
			ctx.invoke("awakening", player.Name, 0)
		end
		ctx.invoke("style", "", "duo")
	end)
end

-- A caster and a target 4 studs ahead. The target is NOT anchored: a push cannot move an anchored character
-- (Movement.prepare refuses it), so Fixture.duel cannot be used where the target must move.
local function placeTarget(ctx: Fixture.Context): (Model, Model)
	local caster = ctx.fresh(ctx.players[1], true)
	local target = ctx.fresh(ctx.players[2], false)
	task.wait(0.5)
	target:PivotTo(caster:GetPivot() * CFrame.new(0, 0, -4))
	task.wait(1) -- the target lands and comes to rest
	return caster, target
end

local tests: { Fixture.Test } = {
	{
		id = "S23-1",
		title = "Tidal Lance: 6 damage and Soaked, nothing burns, 4 studs away (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			useVanguard(ctx)
			local a = ctx.players[1]
			local _, cb = ctx.duel()
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(1)
			local soaked, burning = has(cb, "Soaked"), has(cb, "Burning")
			local detail = string.format(
				"Tidal Lance accepted %s; target health %s (expected 94), Soaked %s (expected true), Burning %s (expected false)",
				tostring(accepted),
				tostring(healthOf(cb)),
				tostring(soaked),
				tostring(burning)
			)
			if accepted ~= true then
				ctx.inconclusive("lance", detail)
			else
				ctx.check("lance", healthOf(cb) == 94 and soaked and not burning, detail)
			end
		end,
	},
	{
		id = "S23-2",
		title = "Three light attacks hit for 4, 4 and 7, and the finisher Soaks (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			useVanguard(ctx)
			local a = ctx.players[1]
			local _, cb = ctx.duel()
			local taken = 0
			for _ = 1, 3 do
				if ctx.invoke("light", a.Name) == true then
					taken += 1
				end
				task.wait(0.4)
			end
			-- Stage 3 started at 0.8 s and hits 0.18 s later: 0.4 s after the last request it has landed. A fourth
			-- request 0.2 s on (about 1.4 s) is refused by the finisher's recovery and the final cooldown, which end
			-- at about 2.25 s.
			task.wait(0.2)
			local fourth = ctx.invoke("light", a.Name)
			local detail = string.format(
				"%d of 3 requests taken; target health %s (expected 85 = 100 - 4 - 4 - 7), Soaked %s (expected true), a fourth request accepted %s (expected false: the finisher's recovery and the final cooldown last until about 2.25 s)",
				taken,
				tostring(healthOf(cb)),
				tostring(has(cb, "Soaked")),
				tostring(fourth)
			)
			if taken ~= 3 then
				ctx.inconclusive("combo", detail)
			else
				ctx.check(
					"combo",
					healthOf(cb) == 85 and has(cb, "Soaked") and fourth == false,
					detail
				)
			end
		end,
	},
	{
		id = "S23-3",
		title = "Current Shift carries the caster 4 to 8.5 studs ahead, 8 planned (one player, 10 studs of open floor ahead)",
		players = 1,
		run = function(ctx: Fixture.Context)
			useVanguard(ctx)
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
			-- Provisional: Crimson Rush delivers 8.7 to 9.6 of its planned 12 (S15-3); a model fitted to that puts this
			-- lunge at about 5 to 6 of its planned 8, so the window is 4 to 8.5. Nobody has run this lunge yet.
			local detail = string.format(
				"Current Shift accepted %s; moved %.1f studs (planned 8, expected 4 to 8.5, most likely 5 to 6), %.1f of them along the starting facing (expected at least 4)",
				tostring(accepted),
				moved.Magnitude,
				along
			)
			if accepted ~= true then
				ctx.inconclusive("shift", detail)
			else
				ctx.check("shift", along >= 4 and moved.Magnitude <= 8.5, detail)
			end
		end,
	},
	{
		id = "S23-4",
		title = "Crushing Wave: 4 damage, Soaked, and a shove of about 8 studs (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			useVanguard(ctx)
			local a = ctx.players[1]
			local ca, cb = placeTarget(ctx)
			local from = ctx.root(cb).Position
			local facing = ctx.root(ca).CFrame.LookVector * Vector3.new(1, 0, 1)
			local accepted = ctx.invoke("ability", a.Name, { slot = 3 })
			task.wait(2)
			local moved = (ctx.root(cb).Position - from) * Vector3.new(1, 0, 1)
			local along = moved:Dot(facing.Unit)
			local detail = string.format(
				"Crushing Wave accepted %s; target moved %.1f studs, %.1f of them away from the caster (expected 5.5 to 9), health %s (expected 96), Soaked %s (expected true)",
				tostring(accepted),
				moved.Magnitude,
				along,
				tostring(healthOf(cb)),
				tostring(has(cb, "Soaked"))
			)
			if accepted ~= true then
				ctx.inconclusive("wave", detail)
			else
				ctx.check(
					"wave",
					along >= 5.5
						and moved.Magnitude <= 9
						and healthOf(cb) == 96
						and has(cb, "Soaked"),
					detail
				)
			end
		end,
	},
	{
		id = "S23-5",
		title = "A style decides: a Vanguard cannot Awaken with a full meter, the same player as a Brawler can (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			useVanguard(ctx)
			local a = ctx.players[1]
			ctx.fresh(a, false)
			task.wait(1)
			ctx.invoke("awakening", a.Name, 100)
			local asVanguard = ctx.invoke("awaken", a.Name)
			ctx.invoke("style", a.Name, "inferno_brawler")
			local asBrawler = ctx.invoke("awaken", a.Name)
			task.wait(1)
			local detail = string.format(
				"a Vanguard's G with a full meter was accepted %s (expected false); the same player as a Brawler %s (expected true)",
				tostring(asVanguard),
				tostring(asBrawler)
			)
			ctx.check("awaken", asVanguard == false and asBrawler == true, detail)
		end,
	},
	{
		id = "S23-6",
		title = "A player's own style holds across their next life, whatever the default is, and leaves the other player's alone (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			useVanguard(ctx)
			local a, b = ctx.players[1], ctx.players[2]
			-- The default is the opposite of what each player chose, so a choice lost on respawn shows.
			-- Phase 1: default Brawler, player 1 a Vanguard. duel respawns both: player 1's slot 1 is a Lance, so
			-- player 2 in front of it is Soaked and not burning and loses 6, not the Fist's 9.
			ctx.invoke("style", "", "inferno_brawler")
			ctx.invoke("style", a.Name, "tidal_vanguard")
			local _, cb = ctx.duel()
			local lance = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(1)
			local lanceDetail = string.format(
				"after a new life, slot 1 accepted %s; the other player's health %s (expected 94: a Lance, not a Fist), Soaked %s (expected true), Burning %s (expected false), style %s (expected inferno_brawler: the choice was player 1's only)",
				tostring(lance),
				tostring(healthOf(cb)),
				tostring(has(cb, "Soaked")),
				tostring(has(cb, "Burning")),
				tostring(cb:GetAttribute(Presentation.styleAttribute()))
			)
			if lance ~= true then
				ctx.inconclusive("vanguard_kept", lanceDetail)
			else
				ctx.check(
					"vanguard_kept",
					healthOf(cb) == 94
						and has(cb, "Soaked")
						and not has(cb, "Burning")
						and cb:GetAttribute(Presentation.styleAttribute()) == "inferno_brawler",
					lanceDetail
				)
			end
			-- Phase 2: default Vanguard, player 2 a Brawler (setting the default drops player 1's choice, which
			-- is fine: player 1 is the target now). Player 2's slot 1 is a Fist: player 1 burns and is not Soaked.
			ctx.invoke("style", "", "tidal_vanguard")
			ctx.invoke("style", b.Name, "inferno_brawler")
			local caster = ctx.fresh(b, true)
			local target = ctx.fresh(a, true)
			task.wait(0.5)
			target:PivotTo(caster:GetPivot() * CFrame.new(0, 0, -4))
			task.wait(0.4)
			local fist = ctx.invoke("ability", b.Name, { slot = 1 })
			task.wait(1)
			local fistDetail = string.format(
				"after a new life, slot 1 accepted %s; the other player is Burning %s (expected true: a Fist) and Soaked %s (expected false), style %s (expected tidal_vanguard: the default, not player 2's choice)",
				tostring(fist),
				tostring(has(target, "Burning")),
				tostring(has(target, "Soaked")),
				tostring(target:GetAttribute(Presentation.styleAttribute()))
			)
			if fist ~= true then
				ctx.inconclusive("brawler_kept", fistDetail)
			else
				ctx.check(
					"brawler_kept",
					has(target, "Burning")
						and not has(target, "Soaked")
						and target:GetAttribute(Presentation.styleAttribute())
							== "tidal_vanguard",
					fistDetail
				)
			end
		end,
	},
}

return tests
