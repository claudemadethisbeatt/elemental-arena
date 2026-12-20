--!strict
--[[
	Studio self-test checks of what the server tells clients (docs/STUDIO_TEST_PLAN.md S14, Shared/Presentation):
	the ability's ready-at time and the statuses' until-times on the character, in SERVER time, and the events on
	the CombatHappened remote. A client's view of the events cannot be seen from the server, so events are counted by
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

			task.wait(0.8) -- the pulse landed about 0.6 s after the request: Soaked has about 3 s left
			local soaked = secondsUntil(cb, Presentation.statusAttribute("Soaked"))
			detail = string.format("Soaked ends in %s s (expected 2.5 to 3.5)", tostring(soaked))
			if water ~= true then
				ctx.inconclusive("status_until", detail)
			else
				ctx.check("status_until", between(soaked, 2.5, 3.5), detail)
			end

			local fire = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(1)
			local soakedAfter = secondsUntil(cb, Presentation.statusAttribute("Soaked"))
			local burning = secondsUntil(cb, Presentation.statusAttribute("Burning"))
			detail = string.format(
				"Soaked %s and Burning %s after the reaction (expected neither), events sent %d (expected at least 9: two casts, two launches, two hits, a reaction, a cloud)",
				tostring(soakedAfter),
				tostring(burning),
				sent() - before
			)
			if fire ~= true or water ~= true then
				ctx.inconclusive("reaction_clears", detail)
			else
				ctx.check(
					"reaction_clears",
					soakedAfter == nil and burning == nil and sent() - before >= 9,
					detail
				)
			end
			task.wait(5.5) -- let the cloud end, so the next test starts clean
		end,
	},
}

return tests
