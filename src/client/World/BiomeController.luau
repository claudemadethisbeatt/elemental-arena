--!strict
--[[
	Which biome the camera is in, and the walk of light, weather and wind from one to the next. It looks a few times a
	second, blends over Timings.biomeBlendMs and writes only while something is changing. While a combat domain holds the
	sky it waits, and picks up from where it was. How far the light goes toward a biome's rich mood is the preset's `cinema`.

	Two things move all the time: the far horizon comes back into focus the moment this player fights, runs or is in a
	cutscene, and with a rich sky the clouds pass in front of the sun.

	`onEnter` tells the HUD and the ambience which biome was entered; `current` is the blended mood, for the weather.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage.Shared.World.Biomes)
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local LightingRig = require("./LightingRig")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)
local WeatherCycle = require(ReplicatedStorage.Shared.World.WeatherCycle)
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local STORM_MS = 3500 -- a storm that was called does not take its time

local BiomeController = {}

BiomeController.name = "Shrine"
BiomeController.current = Biomes.BASE :: Biomes.Mood

local origin = Vector3.zero
local followed: BasePart? = nil
local from: Biomes.Mood = Biomes.BASE
local base: Biomes.Mood = Biomes.BASE -- the biome's own mood, before the weather
local fromRich: Biomes.Mood = Biomes.get("Shrine").rich
local rich: Biomes.Mood = fromRich -- the same of its rich one
local calm = true -- this player is at peace, and looks through their own camera
local weather: string = WeatherCycle.DEFAULT
local weatherBefore: string = weather
local weatherProgress = 1
local progress = 1 -- of the blend now running; 1 is arrived
local sampled = math.huge -- seconds since the last look
local written = false -- the mood in Lighting is the current one
local writtenPreset: any = nil
local listeners: { (name: string, title: string) -> () } = {}

-- The biome of a place in the world.
function BiomeController.at(place: Vector3): string
	local own = place - origin
	return WorldShape.biome(own.X, own.Y, own.Z)
end

-- While a camera is on a way of its own, the land is the one this body is in, and not every one it flies over. nil: the
-- camera's again.
function BiomeController.follow(body: BasePart?)
	followed = body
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
	from, fromRich = base, rich
	progress = 0
	local title = Biomes.get(name).title
	for _, listener in listeners do
		listener(name, title)
	end
end

-- A mood under the weather as far as it has come.
local function weathered(mood: Biomes.Mood): Biomes.Mood
	local now = WeatherCycle.apply(mood, weather)
	if weatherProgress >= 1 then
		return now
	end
	return Biomes.blend(WeatherCycle.apply(mood, weatherBefore), now, Biomes.ease(weatherProgress))
end

local function compose(): Biomes.Mood
	local share = Quality.preset.cinema
	return if share > 0
		then Biomes.blend(weathered(base), weathered(rich), share)
		else weathered(base)
end

-- Nobody fights a blurred horizon: a blow, a dash, an Awakening or a cutscene, and it is sharp.
local function atPeace(camera: Camera): boolean
	local character = Players.LocalPlayer.Character
	return camera.CameraType ~= Enum.CameraType.Scriptable
		and (
			character == nil
			or CombatLock.reason(CombatLock.read(character, true, workspace:GetServerTimeNow()))
				== nil
		)
end

function BiomeController.weather(): string
	return weather
end

local function setWeather(kind: unknown)
	if WeatherCycle.isKind(kind) and kind ~= weather then
		weatherBefore, weather, weatherProgress = weather, kind :: string, 0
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
		calm = atPeace(camera)
		local body = followed
		local eye = if body and body.Parent then body.Position else camera.CFrame.Position
		local name = BiomeController.at(eye)
		if name ~= BiomeController.name then
			enter(name)
		end
	end
	if progress < 1 then
		progress = math.min(1, progress + dt / Ms.seconds(Timings.biomeBlendMs))
		local entry, eased = Biomes.get(BiomeController.name), Biomes.ease(progress)
		base = Biomes.blend(from, entry.mood, eased)
		rich = Biomes.blend(fromRich, entry.rich, eased)
		written = false
	end
	if weatherProgress < 1 then
		local ms = if weather == "Storm" then STORM_MS else Timings.weatherBlendMs
		weatherProgress = math.min(1, weatherProgress + dt / Ms.seconds(ms))
		written = false
	end
	if not written or writtenPreset ~= Quality.preset then
		BiomeController.current = compose()
	end
	LightingRig.focus(dt, Quality.preset, calm)
	if written and not LightingRig.isHeld() then
		LightingRig.pass(BiomeController.current, Quality.preset)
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
	base, rich = Biomes.get(name).mood, Biomes.get(name).rich
	local kind = workspace:GetAttribute("Weather")
	weather = if WeatherCycle.isKind(kind) then kind :: string else WeatherCycle.DEFAULT
	weatherProgress = 1
	BiomeController.current = compose()
	progress, written = 1, false
	workspace:GetAttributeChangedSignal("Weather"):Connect(function()
		setWeather(workspace:GetAttribute("Weather"))
	end)
end

return BiomeController
