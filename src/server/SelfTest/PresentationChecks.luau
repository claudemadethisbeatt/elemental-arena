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
			local cast = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(0.2)
			local ready1 = secondsUntil(ca, Presentation.readyAttribute(1))
			local ready3 = secondsUntil(ca, Presentation.readyAttribute(3))
			local detail = string.format(
				"Ignition Fist accepted %s; slot 1 ready in %s s (expected 3.5 to 4.0), slot 3 %s (expected none)",
				tostring(cast),
				tostring(ready1),
				tostring(ready3)
			)
			if cast ~= true then
				ctx.inconclusive("ready_at", detail)
			else
				ctx.check("ready_at", between(ready1, 3.5, 4) and ready3 == nil, detail)
			end

			task.wait(0.8) -- the Fist landed 0.25 s after the request: Burning has about 2.2 s left
			local burning = secondsUntil(cb, Presentation.statusAttribute("Burning"))
			detail = string.format(
				"Burning ends in %s s (expected 2 to 2.6), events sent %d (expected at least 3: a cast, a launch, a hit)",
				tostring(burning),
				sent() - before
			)
			if cast ~= true then
				ctx.inconclusive("status_until", detail)
			else
				ctx.check("status_until", between(burning, 2, 2.6) and sent() - before >= 3, detail)
			end
			task.wait(3) -- the burn ends, so the next test starts clean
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
			local cast = ctx.invoke("ability", a.Name, { slot = 1 })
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
