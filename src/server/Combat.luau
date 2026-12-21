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
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local UltBroadcast = require(script.Parent.UltBroadcast)

type Entry = {
	fighter: Fighter.Fighter,
	character: Model,
	humanoid: Humanoid,
	connections: { RBXScriptConnection },
	timer: thread?,
	invulnerableUntil: number,
}

local Combat = {}

local entries: { [Player]: Entry } = {}
-- A character whose Humanoid has not arrived yet: the listener that waits for it.
local waiting: { [Player]: RBXScriptConnection } = {}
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

local function stopWaiting(player: Player)
	local connection = waiting[player]
	if connection then
		waiting[player] = nil
		connection:Disconnect()
	end
end

local function remove(player: Player)
	stopWaiting(player)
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

-- Humanoid.Died can be delivered after the Health write that caused it (deferred events), so an
-- entry point must not trust the Fighter alone: a dead Humanoid means a dead Fighter.
local function reconcile(player: Player, entry: Entry)
	if entry.humanoid.Health <= 0 then
		die(player, entry)
	end
end

local function adopt(player: Player, character: Model, humanoid: Humanoid)
	local entry: Entry = {
		fighter = Fighter.new(CombatConfig.maxHealth),
		character = character,
		humanoid = humanoid,
		connections = {},
		timer = nil,
		invulnerableUntil = 0,
	}
	entries[player] = entry
	table.insert(
		entry.connections,
		humanoid.Died:Connect(function()
			die(player, entry)
		end)
	)
	reconcile(player, entry) -- already dead before we connected
	publish(entry)
end

local function onCharacter(player: Player, character: Model)
	remove(player) -- belt and braces: CharacterRemoving normally did this already
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		adopt(player, character, humanoid)
		return
	end
	-- The Humanoid can arrive after the character. Wait for it with a listener that remove() ends
	-- when the character goes away or the player leaves.
	waiting[player] = character.ChildAdded:Connect(function()
		-- Look the Humanoid up now rather than trusting the child that fired the event: with deferred
		-- events it may already have been replaced.
		local found = character:FindFirstChildOfClass("Humanoid")
		if found and player.Character == character then
			stopWaiting(player)
			adopt(player, character, found)
		end
	end)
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
	reconcile(player, entry)
	if os.clock() < entry.invulnerableUntil then
		return 0 -- spawn drop, landing pose: nothing can hurt the fighter
	end
	local applied, died = Fighter.damage(entry.fighter, amount)
	if died then
		entry.humanoid.Health = 0 -- Humanoid.Died then runs die() again: harmless
	end
	publish(entry)
	schedule(player, entry)
	return applied
end

-- The fighter's combat state ("Idle", "Attacking", "Stunned", "Dead"...), nil without a living entry.
function Combat.getState(player: Player): string?
	local entry = entries[player]
	if not entry then
		return nil
	end
	reconcile(player, entry)
	Fighter.update(entry.fighter, os.clock())
	return entry.fighter.state
end

-- Flinch: interrupts the current action for `seconds` (refused for a dodge and for the dead).
function Combat.stun(player: Player, seconds: number): boolean
	local entry = entries[player]
	if not entry or os.clock() < entry.invulnerableUntil then
		return false
	end
	reconcile(player, entry)
	local stunned = Fighter.stun(entry.fighter, seconds, os.clock())
	publish(entry)
	schedule(player, entry)
	return stunned
end

-- Nothing can damage or stun the fighter for `seconds` (0 clears it). Published as Invulnerable.
function Combat.setInvulnerable(player: Player, seconds: number)
	local entry = entries[player]
	if not entry then
		return
	end
	local until_ = os.clock() + math.max(0, seconds)
	entry.invulnerableUntil = until_
	entry.character:SetAttribute("Invulnerable", seconds > 0)
	if seconds > 0 then
		task.delay(seconds, function()
			if entries[player] == entry and entry.invulnerableUntil == until_ then
				entry.character:SetAttribute("Invulnerable", false)
			end
		end)
	end
end

-- Start a timed action if the fighter may. Returns whether it started.
function Combat.startAction(player: Player, spec: Fighter.ActionSpec): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	reconcile(player, entry)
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
			elseif command == "ult" then
				-- publish a cast so every client plays it: argument is "Light", "Heavy" or nil
				return UltBroadcast.publish(player, argument)
			elseif command == "level" then
				-- sets PlayerLevel and Level on the player so the server publishes the right CasterLevel
				return PlayerLevel.set(player, argument)
			end
			return "unknown command"
		end
		hook.Parent = ServerStorage
	end
end

return Combat
