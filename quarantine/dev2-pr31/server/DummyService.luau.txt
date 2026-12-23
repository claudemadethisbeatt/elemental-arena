--!strict
--[[
	Training dummies for the HUD's DUMMY button (SpawnDummy remote). Each dummy is a real R15 rig with a
	Fighter of its own, so melee hits damage it exactly like a player: CombatHealth / CombatMaxHealth /
	CombatState attributes, a death (the rig topples), and an automatic reset a moment later. Dummies never
	attack. At most MAX_PER_PLAYER alive per player; the oldest is removed first.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.Shared.Config.Combat)
local Fighter = require(ReplicatedStorage.Shared.Fighter)

local Network = require(script.Parent.Network)

type Dummy = {
	model: Model,
	root: BasePart,
	fighter: Fighter.Fighter,
	ownerId: number,
	resetting: boolean,
}

local DummyService = {}

DummyService.TAG = "TrainingDummy"
local MAX_PER_PLAYER = 3
local SPAWN_DISTANCE = 9
local RESET_SECONDS = 2.2
local DUMMY_COLOR = Color3.fromRGB(214, 140, 70)

local dummies: { [Model]: Dummy } = {}
local order: { Model } = {} -- oldest first
local started = false

local function publish(d: Dummy)
	d.model:SetAttribute("CombatHealth", d.fighter.health)
	d.model:SetAttribute("CombatMaxHealth", d.fighter.maxHealth)
	d.model:SetAttribute("CombatState", d.fighter.state)
end

local function remove(model: Model)
	dummies[model] = nil
	local idx = table.find(order, model)
	if idx then
		table.remove(order, idx)
	end
	if model.Parent then
		model:Destroy()
	end
end

local function build(): Model?
	local ok, model = pcall(function()
		return Players:CreateHumanoidModelFromDescription(
			Instance.new("HumanoidDescription"),
			Enum.HumanoidRigType.R15
		)
	end)
	if not ok or not model then
		return nil
	end
	return model
end

local function spawnFor(player: Player)
	local character = player.Character
	local playerRoot = character and character:FindFirstChild("HumanoidRootPart")
	if not (playerRoot and playerRoot:IsA("BasePart")) then
		return
	end
	-- cap: remove this player's oldest dummies
	local owned = {}
	for _, model in order do
		if dummies[model].ownerId == player.UserId then
			table.insert(owned, model)
		end
	end
	while #owned >= MAX_PER_PLAYER do
		remove(table.remove(owned, 1) :: Model)
	end

	local model = build()
	if not model then
		warn("[Dummy] could not build a rig")
		return
	end
	model.Name = "TrainingDummy"
	local root = model:FindFirstChild("HumanoidRootPart")
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not (root and root:IsA("BasePart") and humanoid) then
		model:Destroy()
		return
	end
	humanoid.DisplayName = "Dummy"
	humanoid.MaxHealth = 1e6 -- the Fighter is the health of record, Roblox health never runs out
	humanoid.Health = 1e6
	humanoid.BreakJointsOnDeath = false
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			part.Color = DUMMY_COLOR
		end
	end

	local forward = playerRoot.CFrame.LookVector * Vector3.new(1, 0, 1)
	if forward.Magnitude < 0.01 then
		forward = Vector3.new(0, 0, -1)
	end
	forward = forward.Unit
	local position = playerRoot.Position + forward * SPAWN_DISTANCE
	model:PivotTo(
		CFrame.lookAt(
			position,
			playerRoot.Position * Vector3.new(1, 0, 1) + Vector3.new(0, position.Y, 0)
		)
	)
	model.Parent = workspace
	CollectionService:AddTag(model, DummyService.TAG)

	local d: Dummy = {
		model = model,
		root = root,
		fighter = Fighter.new(CombatConfig.maxHealth * 3),
		ownerId = player.UserId,
		resetting = false,
	}
	dummies[model] = d
	table.insert(order, model)
	publish(d)
end

-- Living dummies as hit candidates
function DummyService.targets(): { { model: Model, root: BasePart } }
	local out = {}
	for model, d in dummies do
		if d.model.Parent and d.root.Parent and d.fighter.state ~= "Dead" and not d.resetting then
			table.insert(out, { model = model, root = d.root })
		end
	end
	return out
end

function DummyService.isDummy(model: Instance): boolean
	return dummies[model :: Model] ~= nil
end

-- Returns (damage applied, killed)
function DummyService.damage(model: Model, amount: number): (number, boolean)
	local d = dummies[model]
	if not d or d.resetting then
		return 0, false
	end
	local applied, killed = Fighter.damage(d.fighter, amount)
	publish(d)
	if killed then
		d.resetting = true
		task.delay(RESET_SECONDS, function()
			if dummies[model] ~= d then
				return
			end
			d.fighter = Fighter.new(CombatConfig.maxHealth * 3)
			d.resetting = false
			publish(d)
		end)
	end
	return applied, killed
end

-- Dummies are server-owned physics, so the server pushes them directly
function DummyService.push(model: Model, vx: number, vz: number)
	local d = dummies[model]
	if d and d.root.Parent then
		d.root.AssemblyLinearVelocity = Vector3.new(vx, 6, vz)
	end
end

function DummyService.start()
	assert(not started, "DummyService.start was already called")
	started = true
	Network.handle("SpawnDummy", function(player)
		task.spawn(spawnFor, player) -- building the rig yields
	end)
	Players.PlayerRemoving:Connect(function(player)
		for i = #order, 1, -1 do
			local model = order[i]
			if dummies[model] and dummies[model].ownerId == player.UserId then
				remove(model)
			end
		end
	end)
end

return DummyService
