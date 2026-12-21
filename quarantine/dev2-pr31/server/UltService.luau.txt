--!strict
--[[
	Server-authoritative ults. A client only says "I pressed the ult" (RequestUltCast {seq}); everything
	else is decided here:
	  validate   alive, not stunned, class and weight from the SERVER's ClassId, level from PlayerLevel,
	             charge and cooldown from Shared.UltState (rules in Shared.UltRules)
	  publish    UltBroadcast.publish -> CasterLevel/ClassId/UltWeight/UltCastSeq on the caster's
	             character, so every client plays the beam, rumble, menu shake and level tier
	  domain     Sky/Domain casts are tracked in Shared.DomainRegistry until their time is up, the caster
	             dies, or the caster leaves; the character attribute UltDomainActive flips to false then,
	             so no client stays under a red sky
	  shockwave  every other living player in UltRules.shockRadius is resolved by Shared.ShockWave
	             (ShockReaction by level) and told via the ShockHit remote, plus ShockKind/ShockSeq
	             attributes on their character for observers

	Studio only: StudioDebugRequest lets the debug tools set level/class/charge on the SERVER's player and
	force a cast, so multi-client Studio tests show other players getting hit. On a live server that
	handler is never registered, so the remote is dropped as Unhandled.

	shortcut: nothing grants ult charge yet; see UltState.STARTING_METER. Call
	UltService.grantCharge from combat once hits exist.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local DomainRegistry = require(ReplicatedStorage.Shared.DomainRegistry)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local ShockReaction = require(ReplicatedStorage.Shared.ShockReaction)
local ShockWave = require(ReplicatedStorage.Shared.ShockWave)
local UltRules = require(ReplicatedStorage.Shared.UltRules)
local UltState = require(ReplicatedStorage.Shared.UltState)

local Network = require(script.Parent.Network)
local ServerGateService = require(script.Parent.ServerGateService)
local UltBroadcast = require(script.Parent.UltBroadcast)

type Record = {
	state: UltState.State,
	lastSeq: number,
	diedConn: RBXScriptConnection?,
	domainTimer: thread?,
}

local UltService = {}

local records: { [Player]: Record } = {}
local registry = DomainRegistry.new()
local started = false
local shockSeq = 0

local function record(player: Player): Record
	local r = records[player]
	if r == nil then
		r = { state = UltState.new(), lastSeq = -1, diedConn = nil, domainTimer = nil }
		records[player] = r
	end
	return r :: Record
end

local function aliveParts(player: Player): (Model?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 then
		return nil, nil
	end
	local state = character:GetAttribute("CombatState")
	if state == "Dead" or state == "Stunned" then
		return nil, nil
	end
	return character, root
end

-- End a caster's domain for any reason (time up, death, leaving, a replacing cast).
local function endDomain(player: Player)
	DomainRegistry.removeCaster(registry, player.UserId)
	local r = records[player]
	if r then
		if r.domainTimer then
			task.cancel(r.domainTimer)
			r.domainTimer = nil
		end
		if r.diedConn then
			r.diedConn:Disconnect()
			r.diedConn = nil
		end
	end
	local character = player.Character
	if character then
		character:SetAttribute("UltDomainActive", false)
	end
end

local function startDomain(player: Player, character: Model, origin: Vector3, plan: UltRules.Plan)
	if plan.tier == "Local" then
		return
	end
	endDomain(player) -- a new cast replaces the old domain
	local r = record(player)
	DomainRegistry.add(
		registry,
		player.UserId,
		{ x = origin.X, y = origin.Y, z = origin.Z },
		plan.radius,
		plan.tier,
		os.clock() + plan.duration
	)
	character:SetAttribute("UltDomainActive", true)
	r.domainTimer = task.delay(plan.duration, function()
		r.domainTimer = nil
		for _, ended in DomainRegistry.expire(registry, os.clock()) do
			local owner = Players:GetPlayerByUserId(ended.casterId)
			if owner then
				endDomain(owner)
			end
		end
	end)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		r.diedConn = humanoid.Died:Connect(function()
			endDomain(player)
		end)
	end
end

-- Put one player into a shock reaction after `delay` seconds: attributes for every client's FX, ShockHit
-- (push + pose) for the victim. Shared by the ult wave and by Infernal Roar.
function UltService.applyShock(
	player: Player,
	kind: string,
	seconds: number,
	vx: number,
	vy: number,
	vz: number,
	dirX: number,
	dirZ: number,
	delay: number
)
	task.delay(delay, function()
		local character, _ = aliveParts(player)
		if not character then
			return
		end
		shockSeq += 1
		local seq = shockSeq
		-- attributes replicate to EVERY client: observers plant the victim's feet and spray dust too
		character:SetAttribute("ShockSeconds", seconds)
		character:SetAttribute("ShockDirX", dirX)
		character:SetAttribute("ShockDirZ", dirZ)
		character:SetAttribute("ShockKind", kind)
		character:SetAttribute("ShockSeq", seq)
		Network.event("ShockHit")
			:FireClient(player, { kind = kind, seconds = seconds, vx = vx, vy = vy, vz = vz })
		task.delay(seconds, function()
			if character:GetAttribute("ShockSeq") == seq then
				character:SetAttribute("ShockKind", "")
			end
		end)
	end)
end

local function shockwave(caster: Player, origin: Vector3, weight: UltRules.Weight, level: number)
	local candidates: { ShockWave.Candidate } = {}
	for _, other in Players:GetPlayers() do
		if other ~= caster then
			local _, root = aliveParts(other)
			if root then
				table.insert(candidates, {
					id = other.UserId,
					x = root.Position.X,
					y = root.Position.Y,
					z = root.Position.Z,
					level = PlayerLevel.get(other),
				})
			end
		end
	end
	local hits = ShockWave.resolve(
		{ x = origin.X, y = origin.Y, z = origin.Z },
		caster.UserId,
		level,
		weight,
		candidates
	)
	-- The wave leaves when the beam is released and travels outward, so each victim reacts when it
	-- actually reaches them (UltRules.shockDelay), not the instant the cast is requested.

	for _, hit in hits do
		local victim = Players:GetPlayerByUserId(hit.id)
		if victim then
			local vx, vy, vz = ShockWave.velocity(hit)
			local reaction = hit.reaction
			local seconds = if reaction.slideSeconds > 0 then reaction.slideSeconds + 0.8 else 2.4
			UltService.applyShock(
				victim,
				reaction.kind,
				seconds,
				vx,
				vy,
				vz,
				hit.dirX,
				hit.dirZ,
				UltRules.shockDelay(weight, hit.distance)
			)
		end
	end

	-- The caster stands in their own blast too: they get the reaction their level earns against it
	-- (at 250 vs 250 a Heavy wave is Resist/WalkThrough), with no push.
	local own = ShockReaction.choose(level, level, weight)
	local ownSeconds = if own.slideSeconds > 0 then own.slideSeconds + 0.8 else 2.4
	UltService.applyShock(
		caster,
		own.kind,
		ownSeconds,
		0,
		0,
		0,
		0,
		1,
		UltRules.chargeSeconds(weight)
	)
end

-- Validated cast. `forced` (Studio debug only) skips charge and cooldown but not the alive check.
local function cast(player: Player, forced: boolean): boolean
	local r = record(player)
	local character, root = aliveParts(player)
	if not (character and root) then
		return false
	end
	local classId = player:GetAttribute("ClassId")
	local now = os.clock()
	local allowed = UltState.check(r.state, true, now)
	if not allowed and not forced then
		return false
	end
	local weight: UltRules.Weight = UltState.weightFor(classId)
	local level = PlayerLevel.get(player)
	UltState.commit(r.state, weight, level, now)
	if not UltBroadcast.publish(player, weight) then
		return false
	end
	local plan = UltRules.plan(weight, level)
	local origin = root.Position - Vector3.new(0, 2.9, 0)
	startDomain(player, character, origin, plan)
	if classId == "InfernoBrawler" or classId == nil then
		-- Dragon Force overlays on every client (server clock, so observers agree on when it ends)
		character:SetAttribute(
			"AwakenedUntil",
			workspace:GetServerTimeNow() + UltRules.AWAKENED_SECONDS
		)
	end
	shockwave(player, root.Position, weight, plan.level)
	return true
end

function UltService.grantCharge(player: Player, points: number)
	local r = records[player]
	if r then
		local weight: UltRules.Weight = UltState.weightFor(player:GetAttribute("ClassId"))
		UltState.grant(r.state, points, weight, PlayerLevel.get(player))
	end
end

local function onUltRequest(player: Player, payload: any)
	local r = record(player)
	if payload.seq <= r.lastSeq then
		return -- duplicate or reordered request
	end
	r.lastSeq = payload.seq
	cast(player, false)
end

-- Studio only. Mutates the SERVER's copy of the player so the world matches what the debug tools showed.
local function onDebugRequest(player: Player, payload: any)
	if not RunService:IsStudio() then
		return
	end
	local character = player.Character
	if payload.level then
		PlayerLevel.set(player, payload.level)
		if character then
			PlayerLevel.set(character, payload.level)
		end
	end
	if type(payload.classId) == "string" and Classes[payload.classId] then
		player:SetAttribute("ClassId", payload.classId)
		if character then
			character:SetAttribute("ClassId", payload.classId)
		end
	end
	if payload.resetUlt then
		UltState.reset(record(player).state)
	end
	if type(payload.serverTier) == "string" then
		ServerGateService.setStudioTier(payload.serverTier)
	end
	if payload.level then
		ServerGateService.recheck(player)
	end
	if payload.fireUlt then
		print(
			("[StudioDebug] server ult for %s: %s"):format(
				player.Name,
				if cast(player, true) then "published" else "not fired"
			)
		)
	end
end

function UltService.start()
	assert(not started, "UltService.start was already called")
	started = true
	Network.handle("RequestUltCast", onUltRequest)
	if RunService:IsStudio() then
		Network.handle("StudioDebugRequest", onDebugRequest)
	end

	local function onPlayer(player: Player)
		record(player)
		player.CharacterAdded:Connect(function()
			-- a new life: the meter restarts, the cooldown does not (no dying to reset it)
			record(player).state.meter = UltState.STARTING_METER
			endDomain(player)
		end)
		player.CharacterRemoving:Connect(function()
			endDomain(player)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		endDomain(player)
		records[player] = nil
	end)
end

return UltService
