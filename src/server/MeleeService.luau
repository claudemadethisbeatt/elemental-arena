--!strict
--[[
	Server-authoritative melee. The client says "I swung" (ActionRequest { action = "LightAttack", seq });
	everything else is decided here:
	  swing    Combat.startAction("Attacking"): refused while stunned, dead, blocking or dashing. The combo
	           stage comes from the SERVER clock (MeleeRules.nextStage), never from the client.
	  impact   after the stage's impactDelay (the clip's fist-lands frame) the hit test runs against the
	           attacker's CURRENT server position and facing: MeleeRules.pickTargets (range, wide arc,
	           height). A swing that gets stunned before impact never lands.
	  damage   players through Combat.damage (+ a short flinch stun), dummies through DummyService. The
	           invulnerable (spawn drop, landing pose) are skipped.
	  confirm  HitConfirm to every client: impact VFX and damage number for all, hit-stop and camera for the
	           attacker, flinch and the clamped push for the victim. The attacker also earns ult charge.

	Debugging: each player gets a MeleeLastResult attribute ("hit stage 2: TrainingDummy -5", "miss: nearest
	target 12.4 studs, reach 9", "dropped: stunned"...), visible in the Explorer in Studio, never printed
	per swing. One "[Melee] first swing" line per player confirms the pipeline is alive.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AbilityRules = require(ReplicatedStorage.Shared.AbilityRules)
local DropBlastRules = require(ReplicatedStorage.Shared.DropBlastRules)
local MeleeRules = require(ReplicatedStorage.Shared.MeleeRules)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local ShockReaction = require(ReplicatedStorage.Shared.ShockReaction)
local ShockWave = require(ReplicatedStorage.Shared.ShockWave)

local Combat = require(script.Parent.Combat)
local DummyService = require(script.Parent.DummyService)
local Network = require(script.Parent.Network)
local UltService = require(script.Parent.UltService)

type Record = { lastSeq: number, lastStage: number?, lastSwingAt: number, announced: boolean }

local MeleeService = {}

local records: { [Player]: Record } = {}
local started = false
local abilitySeq = 0
local MELEE_ULT_CHARGE = 6 -- meter points per landed hit (same as the HUD's local gain), scaled by level

local function record(player: Player): Record
	local r = records[player]
	if r == nil then
		r = { lastSeq = -1, lastStage = nil, lastSwingAt = -math.huge, announced = false }
		records[player] = r
	end
	return r :: Record
end

local function note(player: Player, text: string)
	if RunService:IsStudio() then
		player:SetAttribute("MeleeLastResult", text)
	end
end

local function livingParts(character: Model?): (Humanoid?, BasePart?)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 then
		return nil, nil
	end
	return humanoid, root
end

type Target = { id: any, x: number, y: number, z: number, model: Model, player: Player? }

local function gatherTargets(attacker: Player): { Target }
	local out: { Target } = {}
	for _, other in Players:GetPlayers() do
		if other ~= attacker then
			local character = other.Character
			local _, root = livingParts(character)
			if character and root and not character:GetAttribute("Invulnerable") then
				local state = Combat.getState(other)
				if state ~= nil and state ~= "Dead" then
					table.insert(out, {
						id = other.UserId,
						x = root.Position.X,
						y = root.Position.Y,
						z = root.Position.Z,
						model = character,
						player = other,
					})
				end
			end
		end
	end
	for _, dummy in DummyService.targets() do
		table.insert(out, {
			id = dummy.model,
			x = dummy.root.Position.X,
			y = dummy.root.Position.Y,
			z = dummy.root.Position.Z,
			model = dummy.model,
			player = nil,
		})
	end
	return out
end

-- One resolved strike: the combo's M1-M4 and the three abilities share the same hit pipeline.
type Strike = {
	stage: number, -- 1-4, what HitConfirm tells clients (abilities report 4: a heavy hit)
	ability: number?, -- 1-3 for Ignition Fist / Crimson Rush / Infernal Roar
	reach: number, -- to the target's centre
	halfArc: number,
	maxTargets: number,
	damage: number,
	stun: number,
	knockback: number,
	shocks: boolean,
}

local function isAwakened(character: Model): boolean
	local until_ = character:GetAttribute("AwakenedUntil")
	return type(until_) == "number" and until_ > workspace:GetServerTimeNow()
end

local function resolveStrike(attacker: Player, strike: Strike)
	local character = attacker.Character
	local _, root = livingParts(character)
	local state = Combat.getState(attacker)
	if not (character and root) or state == "Stunned" or state == "Dead" or state == nil then
		note(attacker, "swing interrupted before impact")
		return
	end
	local targets = gatherTargets(attacker)
	local byId: { [any]: Target } = {}
	local candidates: { MeleeRules.Candidate } = {}
	for _, t in targets do
		byId[t.id] = t
		table.insert(candidates, { id = t.id, x = t.x, y = t.y, z = t.z })
	end
	local look = root.CFrame.LookVector
	local hits = MeleeRules.pickCone(
		{ x = root.Position.X, y = root.Position.Y, z = root.Position.Z },
		look.X,
		look.Z,
		strike.reach,
		strike.halfArc,
		strike.maxTargets,
		candidates
	)
	if #hits == 0 then
		local nearest = math.huge
		for _, t in targets do
			nearest = math.min(
				nearest,
				(Vector3.new(t.x, root.Position.Y, t.z) - root.Position).Magnitude
			)
		end
		note(
			attacker,
			if nearest == math.huge
				then ("miss: no targets in the world (stage %d)"):format(strike.stage)
				else ("miss: nearest target %.1f studs, reach %.1f, facing matters"):format(
					nearest,
					strike.reach
				)
		)
		return
	end

	local casterLevel = PlayerLevel.get(attacker)
	local landed = 0
	for _, hit in hits do
		local target = byId[hit.id]
		local applied, killed = 0, false
		local vx, _, vz =
			ShockWave.clampVelocity(hit.dirX * strike.knockback, 0, hit.dirZ * strike.knockback)
		-- Infernal Roar: the torrent pushes the victim into a Brace/Slide foot-plant by THEIR level
		local reaction = if strike.shocks and target.player
			then ShockReaction.choose(PlayerLevel.get(target.player), casterLevel, "Light")
			else nil
		local shockVx, shockVy, shockVz = 0, 0, 0
		if strike.shocks then
			local kind = reaction or ShockReaction.choose(1, casterLevel, "Light")
			shockVx, shockVy, shockVz = ShockWave.velocity({
				id = 0,
				reaction = kind,
				distance = hit.distance,
				dirX = hit.dirX,
				dirZ = hit.dirZ,
				strength = 1,
			})
			vx, vz = shockVx, shockVz
		end
		if target.player then
			applied = Combat.damage(target.player, strike.damage)
			if applied > 0 then
				if strike.stun > 0 then
					Combat.stun(target.player, strike.stun)
				end
				if reaction then
					local seconds = if reaction.slideSeconds > 0
						then reaction.slideSeconds + 0.4
						else 1.6
					UltService.applyShock(
						target.player,
						reaction.kind,
						seconds,
						shockVx,
						shockVy,
						shockVz,
						hit.dirX,
						hit.dirZ,
						0
					)
				end
			end
			killed = Combat.getState(target.player) == "Dead"
		else
			applied, killed = DummyService.damage(target.model, strike.damage)
			if applied > 0 then
				DummyService.push(target.model, vx, vz)
			end
		end
		if applied > 0 then
			landed += 1
			Network.event("HitConfirm"):FireAllClients({
				stage = strike.stage,
				ability = strike.ability,
				attacker = character,
				target = target.model,
				damage = applied,
				vx = if reaction then 0 else vx, -- the shock pose carries a pushed player's velocity
				vz = if reaction then 0 else vz,
				killed = killed,
			})
			note(
				attacker,
				("hit %s: %s -%d"):format(
					if strike.ability
						then AbilityRules.SPECS[strike.ability].name
						else "stage " .. strike.stage,
					target.model.Name,
					applied
				)
			)
		end
	end
	if landed > 0 then
		UltService.grantCharge(attacker, MELEE_ULT_CHARGE * (if strike.ability then 1.5 else 1))
	end
end

local function resolveImpact(attacker: Player, stageIndex: number)
	local stage = MeleeRules.stage(stageIndex)
	resolveStrike(attacker, {
		stage = stageIndex,
		ability = nil,
		reach = stage.range + MeleeRules.REACH_SLACK + MeleeRules.TARGET_RADIUS,
		halfArc = MeleeRules.ARC_HALF_DEGREES,
		maxTargets = stage.maxTargets,
		damage = stage.damage,
		stun = stage.stunSeconds,
		knockback = stage.knockback,
		shocks = false,
	})
end

-- An ability cast: the Fighter enters Casting for the spec's time, the strike resolves at its contact frame
local function castAbility(player: Player, slot: number)
	local spec = AbilityRules.spec(slot)
	local character = player.Character
	if not (spec and character) then
		return
	end
	local showcase = AbilityRules.isShowcase(PlayerLevel.get(player), isAwakened(character))
	local began = Combat.startAction(player, {
		state = "Casting",
		activeSeconds = spec.activeSeconds,
		recoverySeconds = spec.recoverySeconds,
		-- Studio testing resets cooldowns freely (/cd), so only live servers enforce the floor
		cooldownKey = if RunService:IsStudio() then nil else "Ability" .. slot,
		cooldownSeconds = if RunService:IsStudio() then nil else spec.cooldownSeconds,
	})
	if not began then
		note(player, "dropped: cannot cast " .. spec.name .. " right now")
		return
	end
	-- every other client plays the same wind-up (InfernoMoves watches these two attributes)
	abilitySeq += 1
	character:SetAttribute("AbilitySlot", slot)
	character:SetAttribute("AbilitySeq", abilitySeq)
	local level = PlayerLevel.get(player)
	local strike: Strike = {
		stage = 4,
		ability = slot,
		reach = AbilityRules.reach(spec, showcase)
			+ MeleeRules.TARGET_RADIUS
			+ MeleeRules.REACH_SLACK,
		halfArc = spec.halfArcDegrees,
		maxTargets = spec.maxTargets,
		damage = AbilityRules.damage(spec, level, showcase),
		stun = spec.stunSeconds,
		knockback = spec.knockback,
		shocks = spec.shocks,
	}
	task.delay(spec.impactDelay, function()
		if records[player] ~= nil and player.Character == character then
			resolveStrike(player, strike)
		end
	end)
end

local function onAction(player: Player, payload: any)
	if payload.action ~= "LightAttack" and payload.action ~= "Ability" then
		return -- the other actions have no server handler yet
	end
	local r = record(player)
	if payload.seq <= r.lastSeq then
		return
	end
	r.lastSeq = payload.seq
	if payload.action == "Ability" then
		if payload.slot ~= nil then
			castAbility(player, payload.slot)
		end
		return
	end
	local swinger = player.Character
	if
		swinger
		and DropBlastRules.inWindow(
			swinger:GetAttribute("SpawnDropState"),
			swinger:GetAttribute("SpawnDropLandedAt"),
			workspace:GetServerTimeNow()
		)
	then
		note(player, "dropped: the click belongs to the drop-in blast")
		return
	end
	local now = os.clock()
	if now - r.lastSwingAt < MeleeRules.MIN_SWING_INTERVAL then
		note(player, "dropped: swinging faster than the combo allows")
		return
	end
	local stageIndex = MeleeRules.nextStage(r.lastStage, now - r.lastSwingAt)
	local stage = MeleeRules.stage(stageIndex)
	local began = Combat.startAction(player, {
		state = "Attacking",
		activeSeconds = stage.activeSeconds,
		recoverySeconds = stage.recoverySeconds,
	})
	if not began then
		note(
			player,
			"dropped: cannot attack right now (" .. tostring(Combat.getState(player)) .. ")"
		)
		return
	end
	r.lastStage, r.lastSwingAt = stageIndex, now
	if not r.announced then
		r.announced = true
		print(("[Melee] first swing registered for %s (stage %d)"):format(player.Name, stageIndex))
	end
	task.delay(stage.impactDelay, function()
		if records[player] == r then
			resolveImpact(player, stageIndex)
		end
	end)
end

function MeleeService.start()
	assert(not started, "MeleeService.start was already called")
	started = true
	Network.handle("ActionRequest", onAction)
	Players.PlayerRemoving:Connect(function(player)
		records[player] = nil
	end)
end

return MeleeService
