--!strict
--[[
	Studio self-test checks of the training dummy (docs/STUDIO_TEST_PLAN.md S18): a fighter with no Player that the
	real combat rules treat like a player victim. One player each, with the shipped loadout; every dummy a test makes
	is removed when it ends (CombatDebug "dummyclear"). The numbers are the S15 and S17 ones, against a dummy
	instead of a second player: a failure where S15 or S17 passes is a dummy defect.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local Fixture = require(script.Parent.Fixture)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local UltRules = require(ReplicatedStorage.Shared.UltRules)

local BURN_OVER = 4 -- the cast and the hit, then Burning's 3 s
local ACTIVATED = 0.7 -- the activation cast's 0.5 s, and a little more
local RESPAWNED = 4.5 -- the dummy's 3 s respawn delay, and the time to build its body

local function healthOf(character: Model?): number
	local value = if character then character:GetAttribute("CombatHealth") else nil
	return if type(value) == "number" then value else -1
end

local function meterOf(ctx: Fixture.Context, player: Player): number
	local state = ctx.invoke("awakening", player.Name)
	return if type(state) == "table" then state.meter else -1
end

local function dummyModel(id: any): Model?
	local folder = workspace:FindFirstChild("TrainingDummies")
	if type(id) ~= "number" or not folder then
		return nil
	end
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("CombatFighterId") == id then
			return child
		end
	end
	return nil
end

-- The shipped loadout, an empty meter, the player anchored and a dummy 4 studs in front of them, at rest. Every
-- dummy, the meter and the loadout are put back when the test ends.
local function withDummy(ctx: Fixture.Context): (Player, Model, any, Model?)
	local a = ctx.players[1]
	ctx.invoke("style", "", "inferno_brawler")
	ctx.defer(function()
		ctx.invoke("dummyclear", "")
		ctx.invoke("awakening", a.Name, 0)
		ctx.invoke("style", "", "duo")
	end)
	local character = ctx.fresh(a, true)
	ctx.invoke("awakening", a.Name, 0)
	local id = ctx.invoke("dummy", a.Name, { distance = 4 })
	task.wait(1) -- the dummy lands and comes to rest
	return a, character, id, dummyModel(id)
end

local function flat(vector: Vector3): Vector3
	return vector * Vector3.new(1, 0, 1)
end

local tests: { Fixture.Test } = {
	{
		id = "S18-1",
		title = "A dummy is a server-owned fighter in TrainingDummies, full health, negative id, no meter (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a, character, id, dummy = withDummy(ctx)
			local root = if dummy then dummy:FindFirstChild("HumanoidRootPart") else nil
			local serverOwned = root ~= nil
				and root:IsA("BasePart")
				and root:GetNetworkOwner() == nil
			ctx.check(
				"spawned",
				dummy ~= nil
					and type(id) == "number"
					and id < 0
					and healthOf(dummy) == 100
					and dummy:GetAttribute("CombatState") == "Idle"
					and dummy:GetAttribute(Presentation.awakeningMeterAttribute()) == 0
					and serverOwned,
				string.format(
					"command returned %s; model %s; health %s (expected 100), state %s (expected Idle), meter %s (expected 0), server-owned %s",
					tostring(id),
					tostring(dummy ~= nil),
					tostring(healthOf(dummy)),
					tostring(if dummy then dummy:GetAttribute("CombatState") else nil),
					tostring(
						if dummy
							then dummy:GetAttribute(Presentation.awakeningMeterAttribute())
							else nil
					),
					tostring(serverOwned)
				)
			)
			ctx.expect("player_id", character:GetAttribute("CombatFighterId"), a.UserId)
		end,
	},
	{
		id = "S18-2",
		title = "Ignition Fist on a dummy: 85 after the burn, and the attacker's meter gains 4.5 as against a player (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a, _, _, dummy = withDummy(ctx)
			local accepted = ctx.invoke("ability", a.Name, { slot = 1 })
			task.wait(BURN_OVER)
			local expected = 9 * AwakeningConfig.gainPerHealth
			local detail = string.format(
				"Ignition Fist accepted %s; dummy health %s (expected 85 = 100 - 9 - 6 burn ticks); attacker meter %.2f (expected %.2f: burn ticks add nothing)",
				tostring(accepted),
				tostring(healthOf(dummy)),
				meterOf(ctx, a),
				expected
			)
			if accepted ~= true or not dummy then
				ctx.inconclusive("fist", detail)
			else
				ctx.check(
					"fist",
					healthOf(dummy) == 85 and math.abs(meterOf(ctx, a) - expected) < 0.01,
					detail
				)
			end
		end,
	},
	{
		id = "S18-3",
		title = "The four light attacks hit a dummy and the finisher burns it: 65 (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a, _, _, dummy = withDummy(ctx)
			local taken = 0
			for _ = 1, 4 do
				if ctx.invoke("light", a.Name) == true then
					taken += 1
				end
				task.wait(0.4)
			end
			task.wait(BURN_OVER)
			local detail = string.format(
				"%d of 4 requests taken; dummy health %s (expected 65 = 100 - 29 combo - 6 burn ticks)",
				taken,
				tostring(healthOf(dummy))
			)
			if taken ~= 4 or not dummy then
				ctx.inconclusive("combo", detail)
			else
				ctx.check("combo", healthOf(dummy) == 65, detail)
			end
		end,
	},
	{
		id = "S18-4",
		title = "Infernal Roar pushes a dummy 4 to 7.5 studs away (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a, character, _, dummy = withDummy(ctx)
			if not dummy then
				ctx.inconclusive("knockback", "no dummy was made")
				return
			end
			local from = ctx.root(dummy).Position
			local facing = flat(ctx.root(character).CFrame.LookVector).Unit
			local accepted = ctx.invoke("ability", a.Name, { slot = 3 })
			task.wait(1.5)
			local moved = flat(ctx.root(dummy).Position - from)
			local along = moved:Dot(facing)
			local detail = string.format(
				"Infernal Roar accepted %s; dummy moved %.1f studs, %.1f of them away from the caster (expected 4 to 7.5)",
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
		id = "S18-5",
		title = "Awakened Hook Roar pulls a dummy toward the caster (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a, character, _, dummy = withDummy(ctx)
			if not dummy then
				ctx.inconclusive("pull", "no dummy was made")
				return
			end
			ctx.invoke("awakening", a.Name, AwakeningConfig.meterMax)
			local awakened = ctx.invoke("awaken", a.Name)
			task.wait(ACTIVATED + UltRules.CUTSCENE_SECONDS)
			local before = flat(ctx.root(dummy).Position - ctx.root(character).Position).Magnitude
			local accepted = ctx.invoke("ability", a.Name, { slot = 3 })
			task.wait(1.5)
			local after = flat(ctx.root(dummy).Position - ctx.root(character).Position).Magnitude
			local detail = string.format(
				"awaken accepted %s, Hook Roar accepted %s; distance to the caster %.1f before, %.1f after (expected closer by over 0.5 stud, and over 0.5 stud away)",
				tostring(awakened),
				tostring(accepted),
				before,
				after
			)
			if awakened ~= true or accepted ~= true then
				ctx.inconclusive("pull", detail)
			else
				ctx.check("pull", after < before - 0.5 and after > 0.5, detail)
			end
		end,
	},
	{
		id = "S18-6",
		title = "A held dummy block cuts a light hit to a quarter and is raised again after its 5 s limit (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local a, _, _, dummy = withDummy(ctx)
			if not dummy then
				ctx.inconclusive("block", "no dummy was made")
				return
			end
			ctx.invoke("dummyblock", "", true)
			task.wait(0.2)
			local raised = dummy:GetAttribute("CombatState")
			ctx.invoke("light", a.Name)
			task.wait(0.6)
			local health = healthOf(dummy)
			task.wait(5)
			local still = dummy:GetAttribute("CombatState")
			ctx.invoke("dummyblock", "", false)
			task.wait(0.2)
			local lowered = dummy:GetAttribute("CombatState")
			ctx.check(
				"block",
				raised == "Blocking"
					and health == 98.5
					and still == "Blocking"
					and lowered == "Idle",
				string.format(
					"state after dummyblock true %s (expected Blocking); health after a stage 1 hit %s (expected 98.5 = 100 - 6 x 0.25); state 5 s later %s (expected Blocking); after dummyblock false %s (expected Idle)",
					tostring(raised),
					tostring(health),
					tostring(still),
					tostring(lowered)
				)
			)
		end,
	},
	{
		id = "S18-7",
		title = "A defeated dummy comes back at full health at its spot after 3 s; dummyclear leaves nothing (one player)",
		players = 1,
		run = function(ctx: Fixture.Context)
			local _, _, id, dummy = withDummy(ctx)
			if not dummy then
				ctx.inconclusive("respawn", "no dummy was made")
				return
			end
			local home = ctx.root(dummy).Position
			local humanoid = dummy:FindFirstChildOfClass("Humanoid") :: Humanoid
			humanoid.Health = 0 -- a fall or a kill plane: the engine's own death, as for a player
			task.wait(0.3)
			local dead = dummy:GetAttribute("CombatState")
			task.wait(RESPAWNED)
			local again = dummyModel(id)
			local root = if again then again:FindFirstChild("HumanoidRootPart") else nil
			local distance = if root and root:IsA("BasePart")
				then flat(root.Position - home).Magnitude
				else -1
			ctx.check(
				"respawn",
				dead == "Dead"
					and again ~= nil
					and again ~= dummy
					and dummy.Parent == nil
					and healthOf(again) == 100
					and again:GetAttribute("CombatState") == "Idle"
					and distance >= 0
					and distance < 1,
				string.format(
					"state after death %s (expected Dead); new body %s, old body removed %s; health %s (expected 100), state %s (expected Idle), %.1f studs from its spot (expected under 1)",
					tostring(dead),
					tostring(again ~= nil and again ~= dummy),
					tostring(dummy.Parent == nil),
					tostring(healthOf(again)),
					tostring(if again then again:GetAttribute("CombatState") else nil),
					distance
				)
			)
			local cleared = ctx.invoke("dummyclear", "")
			ctx.check(
				"clear",
				cleared == 1
					and workspace:FindFirstChild("TrainingDummies") == nil
					and (again == nil or again.Parent == nil),
				string.format(
					"dummyclear returned %s (expected 1); folder left %s (expected false)",
					tostring(cleared),
					tostring(workspace:FindFirstChild("TrainingDummies") ~= nil)
				)
			)
		end,
	},
}

return tests
