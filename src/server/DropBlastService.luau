--!strict
--[[
	Drop-in blast. While a player is diving in (or just landed from) the sky-drop, a click or tap asks for a
	blast. The request carries NOTHING: this service reads the player's drop from its own state, so a client
	cannot claim a drop it is not in, pick targets, or set damage.
	  validate   alive and not stunned, DropBlastRules.canFire (in the dive or the short window after landing,
	             one blast per drop, cooldown), remote rate limit in Contract
	  resolve    everything alive within DropBlastRules.radius of the dropper's SERVER position (players and
	             training dummies; an Invulnerable fighter takes nothing) is hurt through Combat.areaHit, the same
	             hit path as every other blow, scaled by the dropper's level; Combat announces each hit on
	             CombatHappened, so the damage numbers and hit effects are the combat feedback everyone already has
	  publish    DropBlastSeq / DropBlastRadius / DropBlastLevel on the dropper's character; DropBlastFx draws
	             the shockwave, pillar, embers and camera kick for everyone

	shortcut: no knockback. The shove the old runtime gave through a client velocity write is gone with it
	(ClientBoundaries); a server-driven shove belongs in Server/Movement, when it is designed.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DropBlastRules = require(ReplicatedStorage.Shared.DropBlastRules)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)

local Combat = require(script.Parent.Combat)
local Network = require(script.Parent.Network)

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

	local fighters = Combat.fightersExcept(player)
	local candidates: { DropBlastRules.Candidate } = {}
	for index, fighter in fighters do
		local at = fighter.root.Position
		table.insert(candidates, { id = index, x = at.X, y = at.Y, z = at.Z })
	end
	local hits =
		DropBlastRules.pick({ x = origin.X, y = origin.Y, z = origin.Z }, radius, candidates)
	for _, hit in hits do
		local fighter = fighters[hit.id :: number]
		Combat.areaHit(player, fighter.id, origin, damage, STUN_SECONDS)
	end

	blastSeq += 1
	character:SetAttribute("DropBlastRadius", radius)
	character:SetAttribute("DropBlastLevel", level)
	character:SetAttribute("DropBlastSeq", blastSeq)
end

function DropBlastService.start()
	assert(not started, "DropBlastService.start was already called")
	started = true
	Network.handle("DropBlastRequest", function(player)
		blast(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		last[player] = nil
	end)
end

return DropBlastService
