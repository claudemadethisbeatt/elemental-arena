--!strict
--[[
	Sky-drop spawn. A character that enters the arena is lifted to ~160 studs (clear sky only), dives, and
	lands in a superhero pose:
	  start    the first drop waits for the start menu's PLAY: the SkyDropRequest handler starts the dive of
	           the waiting character over its spawn point; every later respawn drops by itself. Until PLAY that
	           character cannot be attacked, so cannot act either (only with Features.startMenu).
	  height   SpawnDropRules.dropHeight: an upward raycast (it ignores non-collidable and near-invisible
	           parts such as cloud layers) finds a ceiling; under a roof the drop is
	           shortened or skipped (the player just does the landing flourish, never stuck inside geometry)
	  dive     attributes SpawnDropState = "Diving", SpawnDropSeq, SpawnDropHeight replicate to everyone, so
	           every client draws the aura, trails and dive pose. Invulnerable for the whole dive.
	  landing  a downward raycast every 0.05 s; ground contact (or the 9 s timeout, which also snaps the
	           player to the ground) flips the state to "Landed" and grants landing invulnerability.
	Fall damage does not exist in this game; the invulnerability is for being attacked mid-air or while
	posing. A kill switch: workspace attribute SkyDropEnabled = false, which also ends the menu shelter.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Features = require(ReplicatedStorage.Shared.Config.Features)
local SpawnDropRules = require(ReplicatedStorage.Shared.SpawnDropRules)
local StudioPreviewRules = require(ReplicatedStorage.Shared.StudioPreviewRules)

local Combat = require(script.Parent.Combat)
local Invulnerable = require(script.Parent.Invulnerable)
local Network = require(script.Parent.Network)
local ProfileService = require(script.Parent.ProfileService)
local Respawn = require(script.Parent.Respawn)
local Teleport = require(script.Parent.Teleport)

local SpawnDropService = {}

local CLEARANCE_PROBE = 220
local SHELTER_SECONDS = 1 -- how long the menu shelter lasts without a refresh
local DIVE_ACCELERATION = 450 -- studs/s^2 the dive may push with: gravity (196) plus a fast ramp to speed
local entered: { [Player]: boolean } = {}
local pending: { [Player]: Model } = {} -- the first-life character waiting for PLAY
local skipping: { [Player]: boolean } = {} -- the next life arrives without a drop (a duel round)
local spawnedAt: { [Player]: Vector3 } = {} -- where that character stands once Roblox has placed it
local sheltered: { [Model]: boolean } = {}
local seq = 0
local started = false

local function parts(character: Model): (Humanoid?, BasePart?)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	return humanoid, if root and root:IsA("BasePart") then root else nil
end

local function raycastParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	-- ignore parts that cannot be stood on or hit (cloud layers, weather volumes, trigger zones)
	params.RespectCanCollide = true
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	return params
end

-- Free sky above a point in studs (math.huge when open), and what blocks it. Invisible parts (cloud layers and
-- weather volumes that are collidable or not) are looked through, so only real ceilings shorten the drop.
local function clearance(position: Vector3): (number, Instance?)
	local params = raycastParams()
	for _ = 1, 8 do
		local hit = workspace:Raycast(position, Vector3.new(0, CLEARANCE_PROBE, 0), params)
		if not hit then
			return math.huge, nil
		end
		local part = hit.Instance
		if part:IsA("BasePart") and part.Transparency >= 0.9 and part ~= workspace.Terrain then
			local ignore = params.FilterDescendantsInstances
			table.insert(ignore, part)
			params.FilterDescendantsInstances = ignore
		else
			return hit.Distance, part
		end
	end
	return math.huge, nil
end

-- Studs from the root down to the ground, nil if there is none in 600 studs
local function heightAboveGround(position: Vector3): (number?, Vector3?)
	local hit = workspace:Raycast(position, Vector3.new(0, -600, 0), raycastParams())
	if hit then
		return position.Y - hit.Position.Y, hit.Position
	end
	return nil, nil
end

-- Studio playtests only (StudioPreviewRules): PLAY can enter at the level cap so that everything there is
-- to wear and the full earthquake show without typing /lvl 1000. A live server never passes IsStudio, so this never runs there.
local function applyStudioPreview(player: Player)
	local level = StudioPreviewRules.level(
		RunService:IsStudio(),
		StudioPreviewRules.ENABLED_BY_DEFAULT,
		workspace:GetAttribute(StudioPreviewRules.ATTRIBUTE)
	)
	if level == nil then
		return
	end
	ProfileService.previewLevel(player, level)
	warn(("[StudioPreview] %s enters at Lv %d (Studio only)"):format(player.Name, level))
end

local function land(character: Model, token: number)
	if character:GetAttribute("SpawnDropSeq") ~= token then
		return
	end
	character:SetAttribute("SpawnDropLandedAt", workspace:GetServerTimeNow())
	character:SetAttribute("SpawnDropState", "Landed")
	Invulnerable.set(
		character,
		SpawnDropRules.LANDING_HOLD_SECONDS + SpawnDropRules.INVULNERABLE_AFTER_LANDING
	)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		Invulnerable.holdStill(humanoid, SpawnDropRules.LANDING_HOLD_SECONDS) -- the planted crouch
	end
end

-- The dive's speed is the server's: a LinearVelocity along the fall line, ramped by SpawnDropRules.fallCap
-- (steady dive speed high up, a hard acceleration into the ground). The client only draws it.
local function diveConstraint(root: BasePart): (LinearVelocity, Attachment)
	local attachment = Instance.new("Attachment")
	attachment.Name = "SkyDropAttachment"
	attachment.Parent = root
	local drive = Instance.new("LinearVelocity")
	drive.Name = "SkyDropDive"
	drive.Attachment0 = attachment
	drive.RelativeTo = Enum.ActuatorRelativeTo.World
	drive.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	drive.LineDirection = Vector3.new(0, -1, 0)
	drive.LineVelocity = 0
	drive.MaxForce = root.AssemblyMass * DIVE_ACCELERATION
	drive.Parent = root
	return drive, attachment
end

local function unshelter(character: Model)
	if sheltered[character] then
		sheltered[character] = nil
		Invulnerable.set(character, 0)
	end
end

-- A player still in the start menu cannot be attacked, so cannot act either.
local function shelter(character: Model)
	if
		not SpawnDropRules.sheltersWaiting(
			Features.startMenu,
			workspace:GetAttribute("SkyDropEnabled")
		)
	then
		unshelter(character)
		return
	end
	sheltered[character] = true
	Invulnerable.set(character, SHELTER_SECONDS)
end

local function stopWaiting(player: Player)
	local character = pending[player]
	pending[player] = nil
	if character then
		unshelter(character)
	end
end

-- One thread per waiting character keeps it sheltered and ends with the wait.
local function waitForPlay(player: Player, character: Model, root: BasePart)
	pending[player] = character
	spawnedAt[player] = nil
	shelter(character)
	task.spawn(function()
		-- at once, not at the next refresh: a self-test attacks as soon as it has set the switch
		local killSwitch = workspace:GetAttributeChangedSignal("SkyDropEnabled"):Connect(function()
			if pending[player] == character then
				shelter(character)
			end
		end)
		-- CharacterAdded can run before the character is moved to its spawn; read the spawn point a moment later
		task.wait(0.2)
		-- not `character.Parent`: a slow-loading character is parented late and must stay sheltered
		while pending[player] == character and player.Character == character do
			if character.Parent then
				spawnedAt[player] = spawnedAt[player] or root.Position
			end
			shelter(character)
			task.wait(0.25)
		end
		killSwitch:Disconnect()
		sheltered[character] = nil -- a character that left mid-wait; its window lapses by itself
		if pending[player] == character then
			pending[player] = nil
			spawnedAt[player] = nil
		end
	end)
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

	local free, blocker = clearance(spawnPosition + Vector3.new(0, 3, 0))
	local height = SpawnDropRules.dropHeight(free)
	seq += 1
	local token = seq
	character:SetAttribute("SpawnDropSeq", token)
	character:SetAttribute("SpawnDropHeight", height or 0)
	if not height then
		-- no room to fall: a short landing flourish at the spawn point. Say why, so a ceiling or an
		-- overhead model that blocks the dive is easy to find in the Output window.
		character:SetAttribute("SpawnDropSkipReason", ("clear sky %.0f studs"):format(free))
		warn(
			("[SpawnDrop] no dive for %s: only %.0f studs of sky above the spawn, blocked by %s"):format(
				player.Name,
				free,
				if blocker then blocker:GetFullName() else "nothing"
			)
		)
		land(character, token)
		return
	end

	Invulnerable.set(character, SpawnDropRules.INVULNERABLE_DIVE_SECONDS)
	character:PivotTo(character:GetPivot() + Vector3.new(0, height, 0))
	root.AssemblyLinearVelocity = Vector3.zero
	local drive, attachment = diveConstraint(root)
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
		drive.LineVelocity = SpawnDropRules.fallCap(above)
		if os.clock() >= deadline then
			if groundPoint then
				character:PivotTo(
					CFrame.new(groundPoint + Vector3.new(0, Teleport.feet(character), 0))
				)
			else
				character:PivotTo(CFrame.new(spawnPosition)) -- no ground found: back to the spawn point
			end
			root.AssemblyLinearVelocity = Vector3.zero
			break
		end
		RunService.Heartbeat:Wait()
	end
	drive:Destroy()
	attachment:Destroy()
	if character.Parent and humanoid.Health > 0 then
		land(character, token)
	elseif character.Parent then
		character:SetAttribute("SpawnDropState", nil) -- died on the way down: there is no landing to come
	end
end

-- A later life drops by itself, once its body stands on its spawn. Until then nobody can touch it.
local function dropOnArrival(player: Player, character: Model)
	Invulnerable.set(character, SpawnDropRules.INVULNERABLE_DIVE_SECONDS)
	local _, root = parts(character)
	if not (Respawn.arrived(player, character) and root) then
		if character.Parent then
			Invulnerable.set(character, 0) -- it came too late to drop: an ordinary body
		end
		return
	end
	if workspace:GetAttribute("SkyDropEnabled") == false then
		Invulnerable.set(character, 0)
		return
	end
	drop(player, character, root.Position)
end

local function onCharacter(player: Player, character: Model)
	local _, root = parts(character)
	if not root then
		root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	end
	if not root or player.Parent == nil then
		return
	end
	if skipping[player] then
		skipping[player] = nil
		return
	end
	-- the first life waits for PLAY; every respawn after that drops immediately
	if entered[player] then
		task.spawn(dropOnArrival, player, character)
	else
		waitForPlay(player, character, root)
	end
end

-- The next body of this player is put somewhere by somebody else: no drop for it.
function SpawnDropService.skipNext(player: Player)
	skipping[player] = true
end

function SpawnDropService.start()
	assert(not started, "SpawnDropService.start was already called")
	started = true
	Network.handle("SkyDropRequest", function(player)
		entered[player] = true
		applyStudioPreview(player)
		-- PLAY starts the dive of the character that is waiting
		local character = pending[player]
		-- blows due before this PLAY land first, on a fighter who is still sheltered
		Combat.getState(player)
		-- only a sheltered fighter has not joined in; any other request gets no drop and is not moved
		local wasSheltered = if character then sheltered[character] else false
		stopWaiting(player)
		if
			wasSheltered
			and character
			and character.Parent
			and character:GetAttribute("SpawnDropSeq") == nil
		then
			local _, root = parts(character)
			if root then
				-- however far they walked or were shoved behind the menu, the drop is over their spawn
				local origin = spawnedAt[player] or root.Position
				-- the server moves them, so the movement watch (MotionGuard) must not put them back
				character:SetAttribute(Teleport.ATTRIBUTE, workspace:GetServerTimeNow())
				character:PivotTo(character:GetPivot() + (origin - root.Position))
				task.spawn(drop, player, character, origin)
			end
		end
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
		skipping[player] = nil
		pending[player] = nil
		spawnedAt[player] = nil
	end)
end

return SpawnDropService
