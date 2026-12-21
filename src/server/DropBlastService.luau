--!strict
--[[
	Drop-in blast. While a player is diving in (or just landed from) the sky-drop, a click or tap asks for a
	blast. The request carries NOTHING: this service reads the player's drop from its own state, so a client
	cannot claim a drop it is not in, pick targets, or set damage.
	  validate   alive and not stunned, DropBlastRules.canFire (in the dive or the short window after landing,
	             one blast per drop, cooldown), remote rate limit in Contract
	  resolve    everything alive within DropBlastRules.radius of the dropper's SERVER position (players and
	             dummies, not other invulnerable droppers) takes damage scaled by the dropper's level
	  react      players get the Brace / Slide foot-plant their own level earns (ShockReaction through
	             UltService.applyShock), dummies are shoved; HitConfirm tells every client to play the hit
	  publish    DropBlastSeq / DropBlastRadius on the dropper's character; DropBlastFx draws the shockwave,
	             embers and camera kick for everyone
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DropBlastRules = require(ReplicatedStorage.Shared.DropBlastRules)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local ShockReaction = require(ReplicatedStorage.Shared.ShockReaction)
local ShockWave = require(ReplicatedStorage.Shared.ShockWave)

local Combat = require(script.Parent.Combat)
local DummyService = require(script.Parent.DummyService)
local Network = require(script.Parent.Network)
local UltService = require(script.Parent.UltService)

local DropBlastService = {}

local STUN_SECONDS = 0.5

local last: { [Player]: { token: number, at: number } } = {}
local blastSeq = 0
local started = false

local function livingParts(character: Model?): (Humanoid?, BasePart?)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return humanoid, root
	end
	return nil, nil
end

type Target = { model: Model, player: Player?, root: BasePart }

local function gather(blaster: Player): ({ Target }, { DropBlastRules.Candidate })
	local targets: { Target } = {}
	local candidates: { DropBlastRules.Candidate } = {}
	local function add(model: Model, player: Player?, root: BasePart)
		table.insert(targets, { model = model, player = player, root = root })
		table.insert(
			candidates,
			{ id = #targets, x = root.Position.X, y = root.Position.Y, z = root.Position.Z }
		)
	end
	for _, other in Players:GetPlayers() do
		if other ~= blaster then
			local character = other.Character
			local _, root = livingParts(character)
			local state = Combat.getState(other)
			if
				character
				and root
				and not character:GetAttribute("Invulnerable")
				and state ~= nil
				and state ~= "Dead"
			then
				add(character, other, root)
			end
		end
	end
	for _, dummy in DummyService.targets() do
		add(dummy.model, nil, dummy.root)
	end
	return targets, candidates
end

local function blast(player: Player)
	local character = player.Character
	local _, root = livingParts(character)
	local combatState = Combat.getState(player)
	if
		not (character and root)
		or combatState == nil
		or combatState == "Dead"
		or combatState == "Stunned"
	then
		return
	end
	local now = workspace:GetServerTimeNow()
	local previous = last[player]
	local ok = DropBlastRules.canFire(
		character:GetAttribute("SpawnDropState"),
		character:GetAttribute("SpawnDropSeq"),
		character:GetAttribute("SpawnDropLandedAt"),
		now,
		if previous then previous.token else nil,
		if previous then previous.at else nil
	)
	if not ok then
		return
	end
	local seq = character:GetAttribute("SpawnDropSeq") :: number
	last[player] = { token = seq, at = now }

	local level = PlayerLevel.get(player)
	local radius = DropBlastRules.radius(level)
	local damage = DropBlastRules.damage(level)
	local origin = root.Position
	local targets, candidates = gather(player)
	local hits =
		DropBlastRules.pick({ x = origin.X, y = origin.Y, z = origin.Z }, radius, candidates)

	for _, hit in hits do
		local target = targets[hit.id :: number]
		local applied, killed = 0, false
		local reaction = if target.player
			then ShockReaction.choose(PlayerLevel.get(target.player), level, "Light")
			else nil
		local vx, vy, vz =
			ShockWave.clampVelocity(hit.dirX * 40 * hit.strength, 6, hit.dirZ * 40 * hit.strength)
		if reaction then
			vx, vy, vz = ShockWave.velocity({
				id = 0,
				reaction = reaction,
				distance = hit.distance,
				dirX = hit.dirX,
				dirZ = hit.dirZ,
				strength = hit.strength,
			})
		end
		if target.player then
			applied = Combat.damage(target.player, damage)
			if applied > 0 then
				Combat.stun(target.player, STUN_SECONDS)
				if reaction then
					local seconds = if reaction.slideSeconds > 0
						then reaction.slideSeconds + 0.4
						else 1.6
					UltService.applyShock(
						target.player,
						reaction.kind,
						seconds,
						vx,
						vy,
						vz,
						hit.dirX,
						hit.dirZ,
						0
					)
				end
			end
			killed = Combat.getState(target.player) == "Dead"
		else
			applied, killed = DummyService.damage(target.model, damage)
			if applied > 0 then
				DummyService.push(target.model, vx, vz)
			end
		end
		if applied > 0 then
			Network.event("HitConfirm"):FireAllClients({
				stage = 4,
				ability = nil,
				attacker = character,
				target = target.model,
				damage = applied,
				vx = if reaction then 0 else vx,
				vz = if reaction then 0 else vz,
				killed = killed,
			})
		end
	end

	blastSeq += 1
	character:SetAttribute("DropBlastRadius", radius)
	character:SetAttribute("DropBlastLevel", level)
	character:SetAttribute("DropBlastSeq", blastSeq)
end

function DropBlastService.start()
	assert(not started, "DropBlastService.start was already called")
	started = true
	Network.handle("DropBlast", function(player)
		blast(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
end

return DropBlastService
