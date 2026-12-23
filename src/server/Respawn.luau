--!strict
--[[
	Who gets a new body, and when. Roblox's own automatic respawn is off (RigLock), because it runs on its own clock: a
	knockout, a duel round and the death screen's button all need one answer. Everything that wants a body asks here.

	`hold` hands a player's respawns to somebody else (a duel between rounds); `release` takes them back. A player left
	without a body for any other reason (a script destroyed it) is given one after Timings.respawnWatchMs.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local Respawn = {}

local due: { [Player]: thread } = {}
local held: { [Player]: boolean } = {}
local watching: { [Player]: RBXScriptConnection } = {}
local loading: { [Player]: number } = {} -- bodies the engine is still building for this player
local open = false -- nobody spawns before the world and the body are ready (RigLock.start)

local function cancel(player: Player)
	local waiting = due[player]
	if waiting then
		due[player] = nil
		task.cancel(waiting)
	end
end

-- A new body now. Yields while Roblox builds it.
function Respawn.now(player: Player)
	if due[player] == coroutine.running() then
		due[player] = nil
	end
	cancel(player)
	if not open or player.Parent == nil then
		return
	end
	local before: number = loading[player] or 0
	loading[player] = before + 1
	local ok, reason = pcall(function()
		player:LoadCharacterAsync()
	end)
	local left: number = (loading[player] or 1) - 1
	if left > 0 then
		loading[player] = left
	else
		loading[player] = nil
	end
	if not ok and player.Parent then
		warn("[Respawn] a player could not be spawned: " .. tostring(reason))
	end
end

-- A new body in `ms`, unless somebody holds this player's respawns. Replaces an earlier wait.
function Respawn.after(player: Player, ms: number)
	cancel(player)
	if not held[player] then
		due[player] = task.delay(Ms.seconds(ms), Respawn.now, player)
	end
end

function Respawn.isWaiting(player: Player): boolean
	return due[player] ~= nil
end

-- Yields until this new body stands in the world where it spawns. Roblox fires CharacterAdded before that: the body has
-- no parent yet and is moved to its spawn last, so whoever wants to move it must wait here first. False if the body went
-- away meanwhile, or did not arrive within Timings.bodyArrivesMs.
function Respawn.arrived(player: Player, character: Model): boolean
	local deadline = os.clock() + Ms.seconds(Timings.bodyArrivesMs)
	while loading[player] ~= nil or not character:IsDescendantOf(workspace) do
		if player.Character ~= character or player.Parent == nil or os.clock() > deadline then
			return false
		end
		task.wait()
	end
	return player.Character == character
end

function Respawn.hold(player: Player)
	held[player] = true
	cancel(player)
end

function Respawn.release(player: Player)
	held[player] = nil
end

local function watch(player: Player)
	if watching[player] then
		return
	end
	watching[player] = player.CharacterRemoving:Connect(function()
		task.delay(Ms.seconds(Timings.respawnWatchMs), function()
			if
				player.Parent
				and player.Character == nil
				and not held[player]
				and not due[player]
			then
				Respawn.now(player)
			end
		end)
	end)
	if open and player.Character == nil then
		task.spawn(Respawn.now, player)
	end
end

-- From now on players may have bodies: everyone here gets one unless `hasBody` says theirs will do.
function Respawn.allow(hasBody: (Player) -> boolean)
	open = true
	for _, player in Players:GetPlayers() do
		if not hasBody(player) then
			task.spawn(Respawn.now, player)
		end
	end
end

function Respawn.start()
	Players.CharacterAutoLoads = false
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		cancel(player)
		held[player] = nil
		loading[player] = nil
		local connection = watching[player]
		if connection then
			connection:Disconnect()
			watching[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return Respawn
