--!strict
--[[
	Studio self-test checks of the Steam cloud (docs/STUDIO_TEST_PLAN.md S13). Fire on a Soaked fighter makes a
	cloud where the fighter stands. The numbers are the Provisional values of Shared/Config/Reactions (decisions
	M1, M6): 8 studs across, 5 s, 2 damage every 0.5 s (ten ticks, 20 in all), 20% slower, its creator hurt too.
	The rules (admission, refresh, ticks) are tested in Lune (SteamField.spec); this checks what only the server
	can: the cloud at the right place, damage to everyone inside and only them, the slow and its end, and the
	cloud going when its owner leaves. Both fighters are anchored, 4 studs apart, so nothing depends on physics.
]]

local Fixture = require(script.Parent.Fixture)

-- Ember Burst lands 0.5 s after it is requested (cast 0.25 s, first slice 0.25 s later); the cloud then lasts
-- 5 s. This is when it is over, with a margin.
local CLOUD_OVER = 6.5
-- 0.7 s into the cloud: one tick has run and it is nowhere near the end.
local CLOUD_UNDER_WAY = 1.2
local SLOW = 0.8

local function healthOf(character: Model): number
	return character:GetAttribute("CombatHealth") :: number
end

local function speedOf(character: Model): number
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid.WalkSpeed else -1
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 0.01
end

local function zoneCount(ctx: Fixture.Context): number
	local zones = ctx.invoke("zones", "") :: { any }
	return #zones
end

-- The attacker (first player) hits the target 4 studs ahead with Tidal Pulse, then Ember Burst: the reaction.
-- Returns whether both were accepted.
local function makeSteam(ctx: Fixture.Context, attacker: Player): boolean
	local water = ctx.invoke("ability", attacker.Name, { slot = 2 })
	task.wait(1)
	local fire = ctx.invoke("ability", attacker.Name, { slot = 1 })
	return water == true and fire == true
end

local tests: { Fixture.Test } = {
	{
		id = "S13-1",
		title = "A cloud appears where the Soaked fighter stood, hurts and slows everyone in it, then ends (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local ca, cb = ctx.duel()
			local baseA, baseB = speedOf(ca), speedOf(cb)
			local accepted = makeSteam(ctx, a)
			task.wait(CLOUD_UNDER_WAY)
			local zones = ctx.invoke("zones", "") :: { any }
			local detail = string.format(
				"abilities accepted %s; clouds %d (expected 1), owner %s (expected %d), speeds %.1f and %.1f (expected %.1f and %.1f)",
				tostring(accepted),
				#zones,
				tostring(if zones[1] then zones[1].owner else nil),
				a.UserId,
				speedOf(ca),
				speedOf(cb),
				baseA * SLOW,
				baseB * SLOW
			)
			if not accepted then
				ctx.inconclusive("appears", detail)
			else
				ctx.check(
					"appears",
					#zones == 1
						and zones[1].owner == a.UserId
						and near(speedOf(ca), baseA * SLOW)
						and near(speedOf(cb), baseB * SLOW),
					detail
				)
			end
			task.wait(CLOUD_OVER - CLOUD_UNDER_WAY)
			detail = string.format(
				"target health %d (expected 58 = 100 - 10 - 12 - 20), creator %d (expected 80 = 100 - 20), clouds %d (expected 0), speeds %.1f and %.1f (expected %.1f and %.1f)",
				healthOf(cb),
				healthOf(ca),
				zoneCount(ctx),
				speedOf(ca),
				speedOf(cb),
				baseA,
				baseB
			)
			if not accepted then
				ctx.inconclusive("ends", detail)
			else
				ctx.check(
					"ends",
					healthOf(cb) == 58
						and healthOf(ca) == 80
						and zoneCount(ctx) == 0
						and near(speedOf(ca), baseA)
						and near(speedOf(cb), baseB),
					detail
				)
			end
		end,
	},
	{
		id = "S13-2",
		title = "A fighter outside the cloud is not hurt or slowed (two players)",
		players = 2,
		run = function(ctx: Fixture.Context)
			local a = ctx.players[1]
			local ca, cb = ctx.duel()
			local baseA = speedOf(ca)
			local water = ctx.invoke("ability", a.Name, { slot = 2 })
			task.wait(1)
			local fire = ctx.invoke("ability", a.Name, { slot = 1 })
			-- After the cast (0.25 s) so Ember Burst has left from where the creator stood, before it lands (0.5 s).
			task.wait(0.35)
			-- 12 studs to the side of the target, the cloud's centre: outside its 8 studs.
			ca:PivotTo(cb:GetPivot() * CFrame.new(12, 0, 0))
			task.wait(CLOUD_OVER)
			local detail = string.format(
				"abilities accepted %s and %s; creator outside the cloud: health %d (expected 100), speed %.1f (expected %.1f); target health %d (expected 58)",
				tostring(water),
				tostring(fire),
				healthOf(ca),
				speedOf(ca),
				baseA,
				healthOf(cb)
			)
			if water ~= true or fire ~= true then
				ctx.inconclusive("outside", detail)
			else
				ctx.check(
					"outside",
					healthOf(ca) == 100 and near(speedOf(ca), baseA) and healthOf(cb) == 58,
					detail
				)
			end
		end,
	},
	{
		id = "S13-3",
		title = "A cloud goes at once when its owner leaves, and so does the slow (two players)",
		players = 2,
		destructive = true,
		run = function(ctx: Fixture.Context)
			local a, b = ctx.players[1], ctx.players[2]
			local ca = ctx.fresh(a, true)
			local cb = ctx.fresh(b, true)
			task.wait(0.5)
			-- The second player stands 4 studs in front of the first and faces it: it is the attacker.
			cb:PivotTo(ca:GetPivot() * CFrame.new(0, 0, -4) * CFrame.Angles(0, math.pi, 0))
			task.wait(0.4)
			local baseA = speedOf(ca)
			local accepted = makeSteam(ctx, b)
			task.wait(CLOUD_UNDER_WAY)
			local before = zoneCount(ctx)
			local slowedBefore = near(speedOf(ca), baseA * SLOW)
			local left = ctx.leave(b)
			task.wait(0.7)
			local detail = string.format(
				"abilities accepted %s; before the owner left: clouds %d (expected 1), target slowed %s; owner removed %s; after: clouds %d (expected 0), target speed %.1f (expected %.1f)",
				tostring(accepted),
				before,
				tostring(slowedBefore),
				tostring(left ~= nil),
				zoneCount(ctx),
				speedOf(ca),
				baseA
			)
			if not accepted or left == nil or before ~= 1 or not slowedBefore then
				ctx.inconclusive("owner_leaves", detail)
			else
				ctx.check("owner_leaves", zoneCount(ctx) == 0 and near(speedOf(ca), baseA), detail)
			end
		end,
	},
}

return tests
