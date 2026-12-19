--!strict
--[[
	Server combat core: one Fighter (Shared.Fighter) per living character, and the lifecycle around it.
	The server decides health, state and cooldowns. Clients only read the result, from attributes on
	their character: CombatState, CombatHealth, CombatMaxHealth. Nothing here trusts a client.

	Lifecycle. A character appearing creates a fresh Fighter, so nothing from a previous life
	survives. Humanoid.Died (a hit, a fall, a kill plane) kills the Fighter. Roblox then respawns the
	player on its own, with its default respawn time. The Fighter is dropped when its character is
	removed and when the player leaves, together with its connections and its timer.

	Timers are events, not a per-frame loop: one task.delay per fighter, armed for the next time its
	state ends, cancelled whenever it is re-armed or the fighter is dropped.

	Humanoid.Health is NOT the health of record. The stock Roblox health bar and its regeneration do not
	follow CombatHealth; the HUD (T1.8) reads CombatHealth. -- shortcut: no spawn protection yet.

	damage and startAction are the entry points later tasks call (T1.3 and on). Nothing registers an
	ActionRequest handler yet: that is T1.2, so the network pipeline is unchanged (S6 still holds).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local Fighter = require(ReplicatedStorage.Shared.Fighter)

type Entry = {
	fighter: Fighter.Fighter,
	character: Model,
	humanoid: Humanoid,
	connections: { RBXScriptConnection },
	timer: thread?,
}

local Combat = {}

local entries: { [Player]: Entry } = {}
local playerConnections: { [Player]: { RBXScriptConnection } } = {}
local started = false

local function publish(entry: Entry)
	local fighter = entry.fighter
	entry.character:SetAttribute("CombatState", fighter.state)
	entry.character:SetAttribute("CombatHealth", fighter.health)
	entry.character:SetAttribute("CombatMaxHealth", fighter.maxHealth)
end

local settle: (player: Player, entry: Entry) -> ()

-- Arm one timer for the moment the fighter's current state ends.
local function schedule(player: Player, entry: Entry)
	if entry.timer then
		task.cancel(entry.timer)
		entry.timer = nil
	end
	local endsAt = entry.fighter.stateEndsAt
	if endsAt == nil then
		return
	end
	entry.timer = task.delay(math.max(0, endsAt - os.clock()), function()
		entry.timer = nil
		settle(player, entry)
	end)
end

function settle(player: Player, entry: Entry)
	if entries[player] ~= entry then
		return -- this life is over
	end
	Fighter.update(entry.fighter, os.clock())
	publish(entry)
	schedule(player, entry)
end

local function remove(player: Player)
	local entry = entries[player]
	if not entry then
		return
	end
	entries[player] = nil
	for _, connection in entry.connections do
		connection:Disconnect()
	end
	if entry.timer then
		task.cancel(entry.timer)
		entry.timer = nil
	end
end

local function die(player: Player, entry: Entry)
	Fighter.kill(entry.fighter)
	publish(entry)
	schedule(player, entry)
end

local function onCharacter(player: Player, character: Model)
	remove(player) -- belt and braces: CharacterRemoving normally did this already
	local humanoid = character:WaitForChild("Humanoid", 5)
	-- The wait yields: the player may have left, or respawned again, or another call may have won.
	if
		humanoid == nil
		or not humanoid:IsA("Humanoid")
		or playerConnections[player] == nil
		or player.Character ~= character
		or entries[player] ~= nil
	then
		return
	end

	local entry: Entry = {
		fighter = Fighter.new(CombatConfig.maxHealth),
		character = character,
		humanoid = humanoid,
		connections = {},
		timer = nil,
	}
	entries[player] = entry
	table.insert(
		entry.connections,
		humanoid.Died:Connect(function()
			die(player, entry)
		end)
	)
	if humanoid.Health <= 0 then
		die(player, entry) -- already dead before we connected
	else
		publish(entry)
	end
end

local function onPlayer(player: Player)
	if playerConnections[player] then
		return
	end
	local connections: { RBXScriptConnection } = {}
	playerConnections[player] = connections
	table.insert(
		connections,
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
	)
	table.insert(
		connections,
		player.CharacterRemoving:Connect(function()
			remove(player)
		end)
	)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	remove(player)
	local connections = playerConnections[player]
	if connections then
		playerConnections[player] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
	end
end

-- Remove health from a player's fighter. Returns the health actually removed: 0 for the dead and
-- for a player with no living character. A lethal hit kills the character.
function Combat.damage(player: Player, amount: number): number
	local entry = entries[player]
	if not entry then
		return 0
	end
	local applied, died = Fighter.damage(entry.fighter, amount)
	if died then
		entry.humanoid.Health = 0 -- Humanoid.Died then runs die() again: harmless
	end
	publish(entry)
	schedule(player, entry)
	return applied
end

-- Start a timed action if the fighter may. Returns whether it started.
function Combat.startAction(player: Player, spec: Fighter.ActionSpec): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	local began = Fighter.start(entry.fighter, spec, os.clock())
	publish(entry)
	schedule(player, entry)
	return began
end

function Combat.start()
	assert(not started, "Combat.start was already called")
	started = true
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end

	-- Studio only: lets a human drive the server from the Command Bar (docs/STUDIO_TEST_PLAN.md S7).
	-- Not created on live servers.
	if RunService:IsStudio() then
		local hook = Instance.new("BindableFunction")
		hook.Name = "CombatDebug"
		hook.OnInvoke = function(command: string, playerName: string, argument: any): any
			local player = Players:FindFirstChild(playerName)
			if not player or not player:IsA("Player") then
				return "no such player"
			elseif command == "damage" then
				return Combat.damage(player, argument)
			elseif command == "act" then
				return Combat.startAction(player, argument)
			end
			return "unknown command"
		end
		hook.Parent = ServerStorage
	end
end

return Combat
