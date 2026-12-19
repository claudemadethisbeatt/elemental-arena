--!strict
--[[
	Server combat core: one Fighter (Shared.Fighter) per living character, the lifecycle around it,
	and the actions that act on fighters. The server decides health, state, cooldowns and hits.
	Clients only read the result, from attributes on their character: CombatState, CombatHealth,
	CombatMaxHealth. Nothing here trusts a client.

	Lifecycle. A character appearing creates a fresh Fighter and a fresh combo Memory, so nothing from
	a previous life survives. Humanoid.Died (a hit, a fall, a kill plane) kills the Fighter. Roblox
	then respawns the player on its own, with its default respawn time. The Fighter is dropped when its
	character is removed and when the player leaves, together with its connections and its timer.

	Timers are events, not a per-frame loop: one task.delay per fighter, armed for the next moment
	anything about it is due (a state ending, a hit landing, a held attack starting), and cancelled
	whenever it is re-armed or the fighter is dropped. Every entry point first runs sync, which brings
	the fighter up to date and resolves the hits that landed, so nothing acts on stale state.

	Humanoid.Health is NOT the health of record. The stock Roblox health bar and its regeneration do not
	follow CombatHealth; the HUD (T1.8) reads CombatHealth. -- shortcut: no spawn protection yet.

	Hits. When a combo stage's hit lands, the attacker's root position and facing and the other living
	fighters' root positions go to Shared.Hit, which picks who is reached; each of them takes the stage's
	damage and, for a stunning stage, a stun. Hit volumes can be drawn in Studio (HitDebug): drawing
	changes nothing. A hit between two fighters resolving at the same moment is resolved in the order
	their timers fire; neither is spared. -- shortcut: no hit reaction or knockback yet.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local Fighter = require(ReplicatedStorage.Shared.Fighter)
local Hit = require(ReplicatedStorage.Shared.Hit)
local HitDebug = require(script.Parent.HitDebug)
local LightCombo = require(ReplicatedStorage.Shared.LightCombo)
local LightComboConfig = require(ReplicatedStorage.Shared.Config.LightCombo)

type Entry = {
	fighter: Fighter.Fighter,
	combo: LightCombo.Memory,
	character: Model,
	humanoid: Humanoid,
	connections: { RBXScriptConnection },
	timer: thread?,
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

local sync: (player: Player, entry: Entry) -> ()

-- Arm one timer for the next moment anything about this fighter is due.
local function schedule(player: Player, entry: Entry)
	if entry.timer then
		task.cancel(entry.timer)
		entry.timer = nil
	end
	local dueAt = LightCombo.nextEventAt(entry.fighter, entry.combo)
	if dueAt == nil then
		return
	end
	entry.timer = task.delay(math.max(0, dueAt - os.clock()), function()
		entry.timer = nil
		if entries[player] ~= entry then
			return -- this life is over
		end
		sync(player, entry)
		publish(entry)
		schedule(player, entry)
	end)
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
	LightCombo.interrupt(entry.combo)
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

local function toVec(vector: Vector3): Hit.Vec
	return { x = vector.X, y = vector.Y, z = vector.Z }
end

local function rootOf(entry: Entry): BasePart?
	local root = entry.character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

-- Remove health and, for a stunning hit, stun. Returns the health removed. A lethal hit kills the
-- character: Humanoid.Died then runs die() again, which is harmless.
local function hurt(player: Player, entry: Entry, amount: number, stunSeconds: number): number
	sync(player, entry)
	local applied, died = Fighter.damage(entry.fighter, amount)
	if died then
		LightCombo.interrupt(entry.combo)
		entry.humanoid.Health = 0
	elseif stunSeconds > 0 and Fighter.stun(entry.fighter, stunSeconds, os.clock()) then
		LightCombo.interrupt(entry.combo)
	end
	publish(entry)
	schedule(player, entry)
	return applied
end

-- A combo stage's hit landed: pick who it reaches and hurt them.
local function resolveHit(player: Player, entry: Entry, event: LightCombo.Event)
	if entry.fighter.state == "Dead" then
		return
	end
	local stage = LightComboConfig.stages[event.stage]
	local root = rootOf(entry)
	if not root then
		return
	end

	local targets: { Hit.Target } = {}
	local players: { [number]: Player } = {}
	for other, otherEntry in entries do
		local otherRoot = rootOf(otherEntry)
		if other ~= player and otherRoot then
			table.insert(targets, {
				id = other.UserId,
				position = toVec(otherRoot.Position),
				alive = otherEntry.fighter.state ~= "Dead",
			})
			players[other.UserId] = other
		end
	end

	local origin, look = root.Position, root.CFrame.LookVector
	local ids = Hit.select(
		toVec(origin),
		toVec(look),
		targets,
		stage,
		LightComboConfig.maxTargets,
		player.UserId
	)
	HitDebug.draw(origin, look, stage.range, stage.halfAngleDegrees)
	for _, id in ids do
		local victim = players[id]
		local victimEntry = victim and entries[victim]
		if victim and victimEntry then
			hurt(victim, victimEntry, stage.damage, stage.stunSeconds)
		end
	end
end

-- Bring one fighter up to date: a dead Humanoid means a dead Fighter, every timed event that is due
-- has run, and the hits that landed are resolved.
function sync(player: Player, entry: Entry)
	reconcile(player, entry)
	local events = LightCombo.advance(entry.fighter, entry.combo, LightComboConfig, os.clock())
	for _, event in events do
		if entries[player] ~= entry then
			return
		end
		resolveHit(player, entry, event)
	end
end

local function adopt(player: Player, character: Model, humanoid: Humanoid)
	local entry: Entry = {
		fighter = Fighter.new(CombatConfig.maxHealth),
		combo = LightCombo.new(),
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
	return hurt(player, entry, amount, 0)
end

-- Stun a player's fighter. Returns whether it was stunned (a dodge, and the dead, cannot be).
function Combat.stun(player: Player, seconds: number): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	sync(player, entry)
	local stunned = Fighter.stun(entry.fighter, seconds, os.clock())
	if stunned then
		LightCombo.interrupt(entry.combo)
	end
	publish(entry)
	schedule(player, entry)
	return stunned
end

-- Start a timed action if the fighter may. Returns whether it started.
function Combat.startAction(player: Player, spec: Fighter.ActionSpec): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	sync(player, entry)
	local began = Fighter.start(entry.fighter, spec, os.clock())
	publish(entry)
	schedule(player, entry)
	return began
end

-- A LightAttack request: start the next stage of the combo, or hold it for the end of the swing.
-- Returns whether the request was taken (started or held), not whether it will hit anyone.
function Combat.lightAttack(player: Player): boolean
	local entry = entries[player]
	if not entry then
		return false
	end
	sync(player, entry)
	local outcome = LightCombo.request(entry.fighter, entry.combo, LightComboConfig, os.clock())
	publish(entry)
	schedule(player, entry)
	return outcome ~= "refused"
end

function Combat.start()
	assert(not started, "Combat.start was already called")
	started = true
	LightCombo.check(LightComboConfig)
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end

	-- Studio only: lets a human drive the server from the Command Bar (docs/STUDIO_TEST_PLAN.md S7, S9).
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
			elseif command == "light" then
				return Combat.lightAttack(player)
			elseif command == "stun" then
				return Combat.stun(player, argument)
			end
			return "unknown command"
		end
		hook.Parent = ServerStorage
	end
end

return Combat
