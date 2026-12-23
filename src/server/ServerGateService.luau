--!strict
--[[
	Enforces the level brackets in Shared.Config.ServerTiers on this server.

	Which tier is this server?
	  live:   the tier whose placeId equals game.PlaceId. No match (all placeIds are 0 until a human
	          publishes the places) means the gate is OFF: one log line, nobody is touched.
	  Studio: the `ServerTier` workspace attribute if set (the /servertier debug command sets it),
	          else Novice. Studio NEVER kicks or teleports: it logs one "[ServerGate] would ..." line
	          when a player's verdict changes, so Play Solo and multi-client tests are not interrupted.

	The verdict itself is Shared.ServerGate (pure, tested). A player's level is read through
	Shared.PlayerLevel after waiting briefly for it to be published (the progression loader sets it).
	The current tier is published as workspace attributes ServerTier and ServerTierName for the HUD.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local ServerGate = require(ReplicatedStorage.Shared.ServerGate)

local IS_STUDIO = RunService:IsStudio()
local LEVEL_WAIT_SECONDS = 3

local ServerGateService = {}

local currentTier: ServerGate.Tier? = nil
local started = false
-- Studio log de-duplication: the last verdict logged per player ("ok" or the target tier id)
local lastLogged: { [Player]: string } = {}
-- Live: a player already being moved or kicked is not handled twice
local removing: { [Player]: boolean } = {}
local connections: { [Player]: RBXScriptConnection } = {}

local function log(message: string)
	print("[ServerGate] " .. message)
end

local function publishTier()
	local tier = currentTier
	workspace:SetAttribute("ServerTier", if tier then tier.id else nil)
	workspace:SetAttribute("ServerTierName", if tier then tier.name else nil)
end

local function resolveTier(): ServerGate.Tier?
	if IS_STUDIO then
		return ServerGate.tierById(workspace:GetAttribute("ServerTier"))
			or ServerGate.tierById("Novice")
	end
	return ServerGate.tierForPlaceId(game.PlaceId)
end

local function waitForLevel(player: Player)
	local deadline = os.clock() + LEVEL_WAIT_SECONDS
	while player.Parent and not PlayerLevel.isPublished(player) and os.clock() < deadline do
		task.wait(0.1)
	end
end

local function moveOrKick(player: Player, reason: string, targetId: string)
	if removing[player] then
		return
	end
	removing[player] = true
	local target = ServerGate.tierById(targetId)
	if target and target.placeId > 0 then
		log(("sending %s to the %s server: %s"):format(player.Name, target.name, reason))
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(target.placeId, { player })
		end)
		if ok then
			return
		end
		log(("teleport failed for %s (%s); kicking"):format(player.Name, tostring(err)))
	end
	player:Kick(reason)
end

-- Decide for one player. `force` re-logs in Studio even if the verdict did not change.
local function evaluate(player: Player, force: boolean?)
	local tier = currentTier
	if tier == nil or player.Parent ~= Players then
		return
	end
	local level = PlayerLevel.get(player)
	local allowed, reason, targetId = ServerGate.canJoinServer(level, tier.id)
	local verdict = if allowed then "ok" else targetId
	if IS_STUDIO then
		if force or lastLogged[player] ~= verdict then
			lastLogged[player] = verdict
			if allowed then
				log(
					("Studio: %s (level %d) fits the %s server"):format(
						player.Name,
						level,
						tier.name
					)
				)
			else
				local target = ServerGate.tierById(targetId)
				log(
					("Studio: would move %s to the %s server (%s). Studio never kicks or teleports."):format(
						player.Name,
						if target then target.name else targetId,
						reason
					)
				)
			end
		end
		return
	end
	if not allowed then
		moveOrKick(player, reason, targetId)
	end
end

local function onPlayer(player: Player)
	task.spawn(function()
		waitForLevel(player)
		evaluate(player, true)
		if player.Parent == Players and not connections[player] then
			-- leveling past this server's bracket mid-session means moving up (a re-check, not a loop)
			connections[player] = player:GetAttributeChangedSignal("PlayerLevel"):Connect(function()
				evaluate(player)
			end)
		end
	end)
end

function ServerGateService.currentTierId(): string?
	return if currentTier then currentTier.id else nil
end

-- Studio only: pretend this server is another tier and re-run the gate for everyone.
function ServerGateService.setStudioTier(id: string): boolean
	if not IS_STUDIO then
		return false
	end
	local tier = ServerGate.tierById(id)
	if tier == nil then
		log("Studio: unknown tier " .. tostring(id))
		return false
	end
	currentTier = tier
	publishTier()
	log(
		("Studio: this server is now the %s tier (%d-%d)"):format(
			tier.name,
			tier.minLevel,
			tier.maxLevel
		)
	)
	for _, player in Players:GetPlayers() do
		evaluate(player, true)
	end
	return true
end

-- Re-run the gate for one player (debug level changes)
function ServerGateService.recheck(player: Player)
	evaluate(player)
end

function ServerGateService.start()
	assert(not started, "ServerGateService.start was already called")
	started = true
	currentTier = resolveTier()
	if currentTier == nil then
		log(
			"gate OFF: no tier is configured for PlaceId "
				.. tostring(game.PlaceId)
				.. " (set placeId in Shared/Config/ServerTiers.luau)"
		)
		publishTier()
		return
	end
	publishTier()
	log(
		("this server is the %s tier (%d-%d)"):format(
			currentTier.name,
			currentTier.minLevel,
			currentTier.maxLevel
		)
	)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastLogged[player] = nil
		removing[player] = nil
		local connection = connections[player]
		if connection then
			connections[player] = nil
			connection:Disconnect()
		end
	end)
end

return ServerGateService
