--!strict
--[[
	The valley's client half. One Heartbeat drives every module here; none of them has a loop of its own. What is only to be
	looked at slows down while the window is in the background (Quality.paced); what is played does not.
	Everything it creates lives in one client-only folder inside the world, so it goes when the world goes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AdminCommands = require(script.AdminCommands)
local Affinities = require(script.Affinities)
local AmbientCulling = require(script.AmbientCulling)
local Arrivals = require(script.Arrivals)
local BiomeController = require(script.BiomeController)
local ClashFx = require(script.Parent.Feedback.ClashFx)
local CrowdFx = require(script.CrowdFx)
local DebrisPool = require(script.DebrisPool)
local DoubleJumpController = require(script.DoubleJumpController)
local DummyFaces = require(script.DummyFaces)
local FoliageSway = require(script.FoliageSway)
local FrostPads = require(script.FrostPads)
local FxPool = require(script.FxPool)
local Glimpses = require(script.Glimpses)
local Glow = require(script.Glow)
local GroundCover = require(script.GroundCover)
local GroundScars = require(script.GroundScars)
local HorizonFx = require(script.HorizonFx)
local HubLife = require(script.HubLife)
local InteractFx = require(script.InteractFx)
local LeafDressing = require(script.LeafDressing)
local MicroWeather = require(script.MicroWeather)
local Nooks = require(script.Nooks)
local Quality = require(script.Quality)
local ReactiveEnvironmentClient = require(script.ReactiveEnvironmentClient)
local Resonance = require(script.Resonance)
local Ridges = require(script.Ridges)
local RingFx = require(script.Parent.Duel.RingFx)
local RingOutFx = require(script.RingOutFx)
local Synergy = require(script.Synergy)
local TornadoFx = require(script.TornadoFx)
local TreasureFx = require(script.TreasureFx)
local WaterLife = require(script.WaterLife)
local WayFx = require(script.WayFx)
local WeatherFx = require(script.WeatherFx)
local Wetness = require(script.Wetness)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)
local ZoneReactions = require(script.ZoneReactions)
local ZoneStinger = require(script.Parent.Audio.ZoneStinger)

local Cleanup = require(ReplicatedStorage.Shared.Cleanup)

local World = {}

local lifetime = Cleanup.new() -- everything that must end with the world

World.BiomeController = BiomeController

local waiting: { claimed: { string }, fresh: string? }? = nil
local running = false

local function begin(world: Instance)
	running = true
	local effects = FxPool.start(world)
	DebrisPool.start(effects)
	GroundScars.start(effects)
	InteractFx.start(effects)
	DummyFaces.start(effects)
	WeatherFx.start(effects)
	Wetness.start()
	TornadoFx.start(effects)
	Synergy.start(effects)
	Glow.start(world, effects)
	HorizonFx.start(effects)
	Ridges.start(effects, world)
	Nooks.start(effects, world)
	FrostPads.start(effects, world)
	Glimpses.start(world)
	Arrivals.start(world)
	AdminCommands.start()
	RingOutFx.start()
	TreasureFx.start()
	FoliageSway.start()
	GroundCover.start(effects, world)
	LeafDressing.start(effects)
	WaterLife.start(effects, world)
	AmbientCulling.start()
	BiomeController.start(world)
	ReactiveEnvironmentClient.start()
	if waiting then
		TreasureFx.setClaimed(waiting.claimed, waiting.fresh)
		waiting = nil
	end
	CrowdFx.start(world)
	HubLife.start(world)
	MicroWeather.start(effects)
	WayFx.start(world)
	local origin = world:GetAttribute("Origin")
	ZoneReactions.start(if typeof(origin) == "Vector3" then origin else Vector3.zero)
	lifetime.add(function()
		running = false
		CrowdFx.clearAll()
		Wetness.clearAll()
		HorizonFx.clearAll()
		Ridges.clearAll()
		Nooks.clearAll()
		FrostPads.clearAll()
		Affinities.clearAll()
		Arrivals.clearAll()
		DummyFaces.clearAll()
		ZoneStinger.stop()
		GroundCover.clearAll()
		LeafDressing.clearAll()
		WaterLife.clearAll()
	end)
	lifetime.add(world.Destroying:Once(function()
		task.defer(World.stop)
	end))
	lifetime.add(RunService.Heartbeat:Connect(function(dt)
		RingFx.step(dt)
		ClashFx.step(dt)
		DoubleJumpController.step()
		Arrivals.step(dt) -- a step, a key or a blow ends it now, background or not
	end))
	lifetime.add(RunService.Heartbeat:Connect(Quality.paced(function(dt)
		CrowdFx.step(dt)
		HubLife.step(dt)
		BiomeController.step(dt)
		ZoneStinger.step()
		HorizonFx.step(dt)
		Ridges.step(dt)
		Nooks.step(dt)
		FrostPads.step(dt)
		Affinities.step(dt)
		Glimpses.step(dt)
		WeatherFx.step(dt)
		MicroWeather.step(dt)
		WayFx.step(dt)
		Wetness.step(dt, WeatherFx.sheltered())
		TornadoFx.step(dt)
		Synergy.step(dt)
		Glow.step(dt)
		Resonance.step(dt)
		ReactiveEnvironmentClient.step(dt)
		LeafDressing.step(dt) -- before the crowns are moved, so that new leaves move with them
		FoliageSway.step(dt)
		GroundCover.step(dt)
		WaterLife.step(dt)
		AmbientCulling.step(dt)
		InteractFx.step(dt)
		DummyFaces.step(dt) -- after the figures have been rocked
		TreasureFx.step(dt)
		GroundScars.step(dt)
		DebrisPool.step(dt)
		FxPool.step(dt)
	end)))
end

-- End the loop and everything it kept. Runs by itself when the world is destroyed.
function World.stop()
	lifetime.clean()
end

-- What the server says this player has claimed, and what was found just now (ProfileChanged).
function World.setProfile(treasures: { string }, event: { [string]: any }?)
	local kind = event and event.kind
	local fresh = if event and kind == "treasure" then event.id :: string else nil
	if not running then
		waiting = { claimed = treasures, fresh = nil }
		return
	end
	TreasureFx.setClaimed(treasures, fresh)
	if event and kind == "shrine" then
		InteractFx.shrineFound(event.id)
	end
end

-- Does not yield. Nothing happens here until the server says its world stands and all of it has arrived: the word can
-- come first, because the valley is downloaded whole.
function World.start()
	task.spawn(function()
		while workspace:GetAttribute("WorldReady") == nil do
			workspace:GetAttributeChangedSignal("WorldReady"):Wait()
		end
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
		local world = workspace:FindFirstChild(WorldConfig.WORLD_NAME)
		if world then
			begin(world)
		end
	end)
end

return World
