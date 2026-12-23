--!strict
--[[
	Studio self-test checks of what the server tells clients (docs/STUDIO_TEST_PLAN.md S14, Shared/Presentation):
	the ability's, dash's and block's ready-at times and the statuses' until-times on the character, in SERVER
	time, and the events on the CombatHappened remote. A client's view of the events cannot be seen from the server, so events are counted by
	the remote's Studio-only "Sent" attribute. Nothing here proves what a HUD shows; that is a Developer 2 test.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fixture = require(script.Parent.Fixture)
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local function sent(): number
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local event = if remotes then remotes:FindFirstChild("CombatHappened") else nil
	return if event then (event:GetAttribute("Sent") or 0) :: number else -1
end

-- Seconds from server now to a time attribute, or nil if it is not there.
local function secondsUntil(character: Model, attribute: string): number?
	local value = character:GetAttribute(attribute)
	return if type(value) == "number" then value - workspace:GetServerTimeNow() else nil
end

local function between(value: number?, low: number, high: number): boolean
	return value ~= nil and value >= low and value <= high
end

local tests: { Fixture.Test } = {
	{
		id = "S14-1",
		title = "Ready-at and status times are in server time, events are sent (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local ca, cb = ctx.duel()
			local before = sent()
			local water = ctx.invoke("ability", a.Name, { slot = 2 })
			task.wait(0.2)
			local ready2 = secondsUntil(ca, Presentation.readyAttribute(2))
			local ready1 = secondsUntil(ca, Presentation.readyAttribute(1))
			local detail = string.format(
				"Tidal Pulse accepted %s; slot 2 ready in %s s (expected 6.5 to 7.0), slot 1 %s (expected none)",
				tostring(water),
				tostring(ready2),
				tostring(ready1)
			)
			if water ~= true then
				ctx.inconclusive("ready_at", detail)
			else
				ctx.check("ready_at", between(ready2, 6.5, 7) and ready1 == nil, detail)
			end

			task.wait(0.8) -- the pulse lands under 0.7 s after the request: Soaked has 3.3 s or more left
			local soaked = secondsUntil(cb, Presentation.statusAttribute("Soaked"))
			detail = string.format("Soaked ends in %s s (expected 3 to 4)", tostring(soaked))
			if water ~= true then
				ctx.inconclusive("status_until", detail)
			else
				ctx.check("status_until", between(soaked, 3, 4), detail)
			end

			local fire = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(1)
			local soakedAfter = secondsUntil(cb, Presentation.statusAttribute("Soaked"))
			local burning = secondsUntil(cb, Presentation.statusAttribute("Burning"))
			detail = string.format(
				"Soaked %s and Burning %s after the reaction (expected neither), events sent %d (expected at least 8: two casts, two launches, two hits, a reaction, a cloud)",
				tostring(soakedAfter),
				tostring(burning),
				sent() - before
			)
			if fire ~= true or water ~= true then
				ctx.inconclusive("reaction_clears", detail)
			else
				ctx.check(
					"reaction_clears",
					soakedAfter == nil and burning == nil and sent() - before >= 8,
					detail
				)
			end
			task.wait(5.5) -- let the cloud end, so the next test starts clean
		end,
	},
	{
		id = "S14-2",
		title = "Swing, interrupted and dash events, dash and block ready-at (two players, open floor for the dash)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local ca, cb = ctx.duel()

			-- A light attack at a target 4 studs ahead: a Swing at its start and a Hit 0.1 s later, nothing else.
			local before = sent()
			local swung = ctx.invoke("light", a.Name)
			task.wait(0.4)
			local detail = string.format(
				"light attack accepted %s; events sent %d (expected 2: a Swing and a Hit)",
				tostring(swung),
				sent() - before
			)
			if swung ~= true then
				ctx.inconclusive("swing", detail)
			else
				ctx.check("swing", sent() - before == 2, detail)
			end
			task.wait(0.8) -- the swing and its recovery end, so the next action may start

			-- A block's ready-at is written once, when it is raised: its cooldown (0.6 s) runs from the raise.
			local raised = ctx.invoke("block", a.Name)
			local blockReady = secondsUntil(ca, Presentation.blockReadyAttribute())
			ctx.invoke("unblock", a.Name)
			detail = string.format(
				"block accepted %s; block ready in %s s (expected 0.5 to 0.65)",
				tostring(raised),
				tostring(blockReady)
			)
			if raised ~= true then
				ctx.inconclusive("block_ready", detail)
			else
				ctx.check("block_ready", between(blockReady, 0.5, 0.65), detail)
			end
			task.wait(0.8)

			-- A cast that a stun cancels: a Cast, then an Interrupted, and the ability never leaves (no Launch, so
			-- the target keeps the 94 health the swing left it).
			before = sent()
			local cast = ctx.invoke("ability", a.Name, { slot = 2 })
			local stunned = ctx.invoke("stun", a.Name, 0.5)
			task.wait(0.8)
			detail = string.format(
				"cast accepted %s, stun accepted %s; events sent %d (expected 2: a Cast and an Interrupted), target health %s (expected 94)",
				tostring(cast),
				tostring(stunned),
				sent() - before,
				tostring(cb:GetAttribute("CombatHealth"))
			)
			if cast ~= true or stunned ~= true then
				ctx.inconclusive("interrupted", detail)
			else
				ctx.check(
					"interrupted",
					sent() - before == 2 and cb:GetAttribute("CombatHealth") == 94,
					detail
				)
			end

			-- A dash needs an unanchored character on open floor (as S10-1): a Dash event, a ready-at 0.45 s ahead.
			local character = ctx.fresh(a, false)
			task.wait(2)
			before = sent()
			local dashed = ctx.invoke("dash", a.Name)
			local dashReady = secondsUntil(character, Presentation.dashReadyAttribute())
			task.wait(0.1)
			detail = string.format(
				"dash accepted %s; dash ready in %s s (expected 0.3 to 0.5), events sent %d (expected 1: a Dash)",
				tostring(dashed),
				tostring(dashReady),
				sent() - before
			)
			if dashed ~= true then
				ctx.inconclusive("dash", detail)
			else
				ctx.check("dash", between(dashReady, 0.3, 0.5) and sent() - before == 1, detail)
			end
			task.wait(1) -- the dash ends before the next test starts
		end,
	},
}

return tests
