--!strict
--[[
	Sky-drop spawn. A character that enters the arena is lifted to ~160 studs (clear sky only), dives, and
	lands in a superhero pose:
	  start    the first drop waits for the start menu's PLAY (RequestSkyDrop); every later respawn drops
	           by itself. The spawn point is wherever the engine placed the character.
	  height   SpawnDropRules.dropHeight: an upward raycast finds a ceiling; under a roof the drop is
	           shortened or skipped (the player just does the landing flourish, never stuck inside geometry)
	  dive     attributes SpawnDropState = "Diving", SpawnDropSeq, SpawnDropHeight replicate to everyone, so
	           every client draws the aura, trails and dive pose. Invulnerable for the whole dive.
	  landing  a downward raycast every 0.05 s; ground contact (or the 9 s timeout, which also snaps the
	           player to the ground) flips the state to "Landed" and grants landing invulnerability.
	Fall damage does not exist in this game; the invulnerability is for being attacked mid-air or while
	posing. A kill switch: workspace attribute SkyDropEnabled = false.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SpawnDropRules = require(ReplicatedStorage.Shared.SpawnDropRules)

local Combat = require(script.Parent.Combat)
local Network = require(script.Parent.Network)

local SpawnDropService = {}

local CLEARANCE_PROBE = 220
local entered: { [Player]: boolean } = {}
local seq = 0
local requests = 0
local started = false

local function parts(character: Model): (Humanoid?, BasePart?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	return humanoid, if root and root:IsA("BasePart") then root else nil
end

local function raycastParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	return params
end

-- Free sky above a point in studs (math.huge when open)
local function clearance(position: Vector3): number
	local hit = workspace:Raycast(position, Vector3.new(0, CLEARANCE_PROBE, 0), raycastParams())
	return if hit then hit.Distance else math.huge
end

-- Studs from the root down to the ground, nil if there is none in 600 studs
local function heightAboveGround(position: Vector3): (number?, Vector3?)
	local hit = workspace:Raycast(position, Vector3.new(0, -600, 0), raycastParams())
	if hit then
		return position.Y - hit.Position.Y, hit.Position
	end
	return nil, nil
end

local function land(player: Player, character: Model, token: number)
	if character:GetAttribute("SpawnDropSeq") ~= token then
		return
	end
	character:SetAttribute("SpawnDropState", "Landed")
	Combat.setInvulnerable(
		player,
		SpawnDropRules.LANDING_HOLD_SECONDS + SpawnDropRules.INVULNERABLE_AFTER_LANDING
	)
end

local function drop(player: Player, character: Model, spawnPosition: Vector3)
	local humanoid, root = parts(character)
	if
		not (humanoid and root)
		or humanoid.Health <= 0
		or workspace:GetAttribute("SkyDropEnabled") == false
	then
		return
	end
	-- the Combat entry is created on the same CharacterAdded; give it a moment
	for _ = 1, 20 do
		if Combat.getState(player) ~= nil then
			break
		end
		task.wait(0.05)
	end

	local height = SpawnDropRules.dropHeight(clearance(spawnPosition + Vector3.new(0, 3, 0)))
	seq += 1
	local token = seq
	character:SetAttribute("SpawnDropSeq", token)
	character:SetAttribute("SpawnDropHeight", height or 0)
	if not height then
		-- no room to fall: a short landing flourish at the spawn point
		land(player, character, token)
		return
	end

	Combat.setInvulnerable(player, SpawnDropRules.INVULNERABLE_DIVE_SECONDS)
	character:PivotTo(character:GetPivot() + Vector3.new(0, height, 0))
	root.AssemblyLinearVelocity = Vector3.zero
	character:SetAttribute("SpawnDropState", "Diving")

	-- ground contact, with a hard timeout that snaps the player down so nobody is ever stuck in the sky
	local deadline = os.clock() + SpawnDropRules.DIVE_TIMEOUT_SECONDS
	while
		character.Parent
		and humanoid.Health > 0
		and character:GetAttribute("SpawnDropSeq") == token
	do
		local above, groundPoint = heightAboveGround(root.Position)
		if SpawnDropRules.hasLanded(above) then
			break
		end
		if os.clock() >= deadline then
			if groundPoint then
				character:PivotTo(CFrame.new(groundPoint + Vector3.new(0, 3.2, 0)))
			else
				character:PivotTo(CFrame.new(spawnPosition)) -- no ground found: back to the spawn point
			end
			root.AssemblyLinearVelocity = Vector3.zero
			break
		end
		task.wait(0.05)
	end
	if character.Parent and humanoid.Health > 0 then
		land(player, character, token)
	end
end

local function onCharacter(player: Player, character: Model)
	local _, root = parts(character)
	if not root then
		root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	end
	if not root then
		return
	end
	local spawnPosition = root.Position
	-- the first life waits for PLAY; every respawn after that drops immediately
	if entered[player] then
		task.spawn(drop, player, character, spawnPosition)
	else
		local conn: RBXScriptConnection?
		conn = player:GetAttributeChangedSignal("SkyDropRequested"):Connect(function()
			if conn then
				conn:Disconnect()
			end
			if character.Parent and character:GetAttribute("SpawnDropSeq") == nil then
				task.spawn(drop, player, character, spawnPosition)
			end
		end)
		character.AncestryChanged:Once(function()
			if conn then
				conn:Disconnect()
			end
		end)
	end
end

function SpawnDropService.start()
	assert(not started, "SpawnDropService.start was already called")
	started = true
	Network.handle("RequestSkyDrop", function(player)
		entered[player] = true
		requests += 1
		player:SetAttribute("SkyDropRequested", requests)
	end)
	local function hook(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		hook(player)
	end
	Players.PlayerAdded:Connect(hook)
	Players.PlayerRemoving:Connect(function(player)
		entered[player] = nil
	end)
end

return SpawnDropService
