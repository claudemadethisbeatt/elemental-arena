--!strict
--[[
	Which biome the camera is in, and the walk of light, weather and wind from one to the next. It looks a few times a
	second, blends over Timings.biomeBlendMs and writes only while something is changing. While a combat domain holds the
	sky it waits, and picks up from where it was.

	`onEnter` tells the HUD and the ambience which biome was entered; `current` is the blended mood, for the weather.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage.Shared.World.Biomes)
local LightingRig = require("./LightingRig")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local BiomeController = {}

BiomeController.name = "Shrine"
BiomeController.current = Biomes.BASE :: Biomes.Mood

local origin = Vector3.zero
local from: Biomes.Mood = Biomes.BASE
local progress = 1 -- of the blend now running; 1 is arrived
local sampled = math.huge -- seconds since the last look
local written = false -- the mood in Lighting is the current one
local writtenPreset: any = nil
local listeners: { (name: string, title: string) -> () } = {}

-- The biome of a place in the world.
function BiomeController.at(place: Vector3): string
	local own = place - origin
	if WorldShape.inCave(own.X, own.Y, own.Z) then
		return "Cavern"
	end
	return WorldShape.realm(own.X, own.Z)
end

function BiomeController.onEnter(listener: (name: string, title: string) -> ())
	table.insert(listeners, listener)
end

-- Photo mode may ask for another hour; nil gives the biome's own back.
local hour: number? = nil
function BiomeController.setHour(value: number?)
	hour = value
	written = false
end

local function enter(name: string)
	BiomeController.name = name
	from = BiomeController.current
	progress = 0
	local title = Biomes.get(name).title
	for _, listener in listeners do
		listener(name, title)
	end
end

function BiomeController.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	sampled += dt
	if sampled >= Ms.seconds(Timings.biomeSampleMs) then
		sampled = 0
		local name = BiomeController.at(camera.CFrame.Position)
		if name ~= BiomeController.name then
			enter(name)
		end
	end
	if progress < 1 then
		progress = math.min(1, progress + dt / Ms.seconds(Timings.biomeBlendMs))
		BiomeController.current =
			Biomes.blend(from, Biomes.get(BiomeController.name).mood, Biomes.ease(progress))
		written = false
	end
	if (written and writtenPreset == Quality.preset) or LightingRig.isHeld() then
		written = written and not LightingRig.isHeld() -- the domain writes over us: write again after it
		return
	end
	local mood = BiomeController.current
	if hour then
		mood = table.clone(mood)
		mood.clock = hour
	end
	LightingRig.apply(mood, Quality.preset)
	written = true
	writtenPreset = Quality.preset
end

function BiomeController.start(world: Instance)
	local at = world:GetAttribute("Origin")
	if typeof(at) == "Vector3" then
		origin = at
	end
	local camera = workspace.CurrentCamera
	local name = if camera then BiomeController.at(camera.CFrame.Position) else "Shrine"
	BiomeController.name = name
	BiomeController.current = Biomes.get(name).mood
	progress, written = 1, false
end

return BiomeController
