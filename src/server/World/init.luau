--!strict
--[[
	The valley's server half. It makes sure there is a world (a copy baked into the place, or one built now), then runs one
	loop, every Timings.worldStepMs, that looks at each fighter once and hands what it saw to the services: breakable
	cover, seals, wind, shrines, chests, and the rescue of anyone who left the world.

	It writes no combat attribute and no Humanoid property. A world that is switched off (Config/Features.world) changes
	nothing in the place.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local ImpactRules = require(ReplicatedStorage.Shared.World.ImpactRules)
local Ms = require(ReplicatedStorage.Shared.Ms)
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local Builder = require(script.Builder.Main)
local CourseService = require(script.CourseService)
local DiscoveryService = require(script.DiscoveryService)
local FrostStepService = require(script.FrostStepService)
local GateService = require(script.GateService)
local HomeGround = require(script.Parent.HomeGround)
local PropService = require(script.PropService)
local Ragdoll = require(script.Parent.Ragdoll)
local ShrineService = require(script.ShrineService)
local Teleport = require(script.Parent.Teleport)
local TornadoService = require(script.TornadoService)
local TravelService = require(script.TravelService)
local TreasureService = require(script.TreasureService)
local WeatherService = require(script.WeatherService)
local WindService = require(script.WindService)

type Watch = {
	character: Model,
	root: BasePart,
	memory: ImpactRules.Memory,
	rescuedAt: number,
}

local World = {}

local ORIGIN = Vector3.zero -- the shrine's floor is the place's own zero height
local SPAWN = Vector3.new(0, 1, 26)

local ready = false
local started = false

-- What stands in the valley's place and is not the game's own goes aside for this session: an old arena, a baseplate.
-- Nothing is destroyed, and a saved place is never touched by a running server.
local function clearTheGround()
	local reach = WorldShape.EXTENT * 2
	local found: { [Instance]: boolean } = {}
	for _, part in
		workspace:GetPartBoundsInBox(
			CFrame.new(ORIGIN + Vector3.new(0, 60, 0)),
			Vector3.new(reach, 700, reach)
		)
	do
		local top: Instance = part
		while top.Parent and top.Parent ~= workspace do
			top = top.Parent
		end
		if
			not top:IsA("Terrain")
			and not top:IsA("SpawnLocation")
			and top.Name ~= "TrainingDummies"
			and top:FindFirstChildOfClass("Humanoid") == nil
		then
			found[top] = true
		end
	end
	if next(found) == nil then
		return
	end
	local aside = Instance.new("Folder")
	aside.Name = WorldConfig.ASIDE_NAME
	aside.Parent = ServerStorage
	for object in found do
		object.Parent = aside
	end
end

local function spawnPoint(world: Instance)
	for _, item in workspace:GetDescendants() do
		if item:IsA("SpawnLocation") then
			item.Enabled = false -- made for another map
		end
	end
	local made = Instance.new("SpawnLocation")
	made.Name = "ValleySpawn"
	made.Anchored = true
	made.Neutral = true
	made.Duration = 0
	made.Size = Vector3.new(14, 1, 14)
	made.Transparency = 1
	made.CanCollide = false
	made.CanQuery = false
	made.CanTouch = false
	-- its top is the floor itself: nobody begins in the air or in the paving
	local params = RaycastParams.new()
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local from = ORIGIN + SPAWN + Vector3.new(0, 4, 0)
	local floor = workspace:Raycast(from, Vector3.new(0, -12, 0), params)
	local top = if floor then floor.Position else ORIGIN + SPAWN
	made.CFrame = CFrame.new(top - Vector3.new(0, made.Size.Y / 2, 0))
	made.Parent = world
end

-- The world this place was saved with, its ground written if it is still packed; nil when there is none of this version.
local function adopt(): Instance?
	local baked = workspace:FindFirstChild(WorldConfig.WORLD_NAME)
	if not (baked and baked:GetAttribute("Version") == WorldConfig.VERSION) then
		return nil
	end
	if baked:GetAttribute("Packed") then
		local land = ServerStorage:FindFirstChild(WorldConfig.LAND_NAME)
		local began = os.clock()
		local laid = land ~= nil and Builder.lay(workspace.Terrain, ORIGIN, land)
		if land then
			land:Destroy()
		end
		if not laid then
			warn("[World] the land saved in this place cannot be read; building it anew")
			return nil
		end
		baked:SetAttribute("Packed", nil)
		print(
			string.format("[World] baked world adopted, ground laid in %.1f s", os.clock() - began)
		)
	end
	return baked
end

local function obtain(): Instance
	if workspace.StreamingEnabled then
		-- live sync cannot write this property, so a place kept in Studio may still have it on
		warn(
			"[World] Workspace.StreamingEnabled is on. The valley is made to be downloaded whole: turn it off"
		)
	end
	local adopted = adopt()
	if adopted then
		return adopted
	end
	local stale = workspace:FindFirstChild(WorldConfig.WORLD_NAME)
	if stale then
		stale:Destroy()
	end
	clearTheGround()
	local world, stats = Builder.build(workspace.Terrain, ORIGIN)
	world.Parent = workspace
	print(
		string.format(
			"[World] built in %.1f s: %d parts (%d trim), %d breakable, %d voxels. World/Bake saves it into the place, "
				.. "so that no server waits for it again",
			stats.seconds,
			stats.parts,
			stats.trim,
			stats.props,
			stats.voxels
		)
	)
	return world
end

-- Has this body left the world, below or over the side?
local function isLost(at: Vector3): boolean
	local x, z = at.X - ORIGIN.X, at.Z - ORIGIN.Z
	return at.Y < ORIGIN.Y + WorldConfig.VOID_Y
		or WorldShape.reach(x, z) > WorldShape.PLAY_RADIUS + WorldConfig.BEYOND
end

-- Told once the ground stands, with the world itself; at once when it already does.
local readyListeners: { (world: Instance) -> () } = {}
local standing: Instance? = nil
function World.onReady(listener: (world: Instance) -> ())
	table.insert(readyListeners, listener)
	if standing then
		listener(standing)
	end
end

-- Somebody who answers for a player that leaves the ring (a duel): true means no rescue is wanted.
local ringOut: ((player: Player) -> boolean)? = nil
function World.onRingOut(handler: (player: Player) -> boolean)
	ringOut = handler
end

-- Back to the nearest shrine, behind a wipe of the screen (client World/RingOutFx reads the attribute).
local function rescue(player: Player, at: Vector3)
	if ringOut and ringOut(player) then
		return
	end
	local character = player.Character
	if character then
		character:SetAttribute(
			"RingOutUntil",
			workspace:GetServerTimeNow() + Ms.seconds(Timings.ringOutWarnMs + Timings.warpHoldMs)
		)
		task.wait(Ms.seconds(Timings.ringOutWarnMs))
		if player.Character ~= character or character:GetAttribute("RagdollSeq") ~= nil then
			return -- the fall ended another way: a new body is on its way
		end
	end
	local frame = ShrineService.nearest(at) or CFrame.new(ORIGIN + SPAWN)
	Teleport.arrive(player, frame)
end

local function run()
	local watched: { [Player]: Watch } = {}
	local function forget(player: Player)
		local watch = watched[player]
		if watch then
			WindService.forget(watch.root)
			TornadoService.forget(watch.root)
			FrostStepService.release(watch.character)
			watched[player] = nil
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		forget(player)
		CourseService.forget(player)
		DiscoveryService.forget(player)
	end)

	local step = Ms.seconds(Timings.worldStepMs)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < step then
			return
		end
		waited = 0
		local now = os.clock()
		local bodies: { Vector3 } = {}
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local snapshot = if character then FighterSensor.sense(character) else nil
			local humanoid: Humanoid? = nil
			local root: BasePart? = nil
			if character then
				humanoid, root = FighterSensor.parts(character)
			end
			if not (character and snapshot and root and humanoid) then
				forget(player)
				continue
			end
			local known = watched[player]
			if known == nil or known.root ~= root then
				forget(player)
				known = {
					character = character,
					root = root,
					memory = ImpactRules.newMemory(),
					rescuedAt = 0,
				}
				watched[player] = known
			end
			local body = root.Position
			table.insert(bodies, body)
			local diving = snapshot.dropState == "Diving"
			for _, impact in ImpactRules.observe(known.memory, snapshot) do
				if impact.damage > 0 then
					PropService.impact(
						Vector3.new(impact.x, impact.y, impact.z),
						impact.radius,
						impact.damage,
						impact.dx,
						impact.dz,
						now,
						impact.kind
					)
				end
			end
			local free = not diving
				and not root.Anchored
				and character:GetAttribute("RagdollSeq") == nil
			WindService.step(root, free, now)
			TornadoService.step(player, root, humanoid, free)
			FrostStepService.step(player, character, humanoid, root)
			if not diving then
				ShrineService.visit(player, body)
				TreasureService.visit(player, body)
				CourseService.visit(player, body, now)
				DiscoveryService.step(player, character, humanoid, root, now)
				if isLost(body) and now - known.rescuedAt > Ms.seconds(Timings.recoveryGraceMs) then
					known.rescuedAt = now
					task.spawn(rescue, player, body)
				end
			end
		end
		GateService.step(bodies)
		PropService.step(now, bodies)
		TornadoService.sweep(now)
	end)
end

-- Yields until the ground can be stood on. Returns at once when the world is switched off.
function World.whenReady()
	while started and not ready do
		task.wait()
	end
end

-- Builds or adopts the world and starts it. Does not yield; `whenReady` does.
function World.start()
	assert(not started, "World.start was already called")
	started = true
	TravelService.start()
	task.spawn(function()
		local ok, failure = xpcall(function()
			local world = obtain()
			spawnPoint(world)
			PropService.start(world)
			GateService.start(world)
			ShrineService.start(world)
			TreasureService.start(world)
			WindService.start(world)
			DiscoveryService.start(world)
			FrostStepService.start(world, { Ragdoll.GROUP })
			HomeGround.start(world)
			WeatherService.start()
			standing = world
			for _, listener in readyListeners do
				listener(world)
			end
			run()
		end, function(reason: any)
			return debug.traceback(tostring(reason))
		end)
		if not ok then
			-- a server without its valley is still a server: fighters get the ground the place itself has
			warn("[World] could not be made: " .. tostring(failure))
			local aside = ServerStorage:FindFirstChild(WorldConfig.ASIDE_NAME)
			if aside then
				for _, object in aside:GetChildren() do
					object.Parent = workspace
				end
			end
		end
		ready = true
		workspace:SetAttribute("WorldReady", ok)
	end)
end

return World
