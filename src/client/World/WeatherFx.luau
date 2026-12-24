--!strict
--[[
	Falling and drifting weather round the camera: snow, ash, blown sand, drizzle and motes. One invisible plate follows
	the camera with one emitter per kind; each emitter's rate is the blended mood's share of that weather times the
	preset. Nothing falls under a roof: a ray straight up decides, a few times a second.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BiomeController = require("./BiomeController")
local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

type Recipe = {
	texture: string,
	color: Color3,
	size: number,
	alpha: number,
	life: number,
	speed: number,
	rate: number, -- at full strength on the High preset
	glow: number,
	gust: number, -- how far the wind carries it, studs/s^2
	falls: boolean, -- comes from the sky; otherwise it hangs around the camera
	stretch: number,
}

local RECIPES: { [string]: Recipe } = {
	snow = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(240, 246, 255),
		size = 0.24,
		alpha = 0.2,
		life = 4.2,
		speed = 8,
		rate = 230,
		glow = 0,
		gust = 4,
		falls = true,
		stretch = 0,
	},
	ash = {
		texture = "smoke_main.dds",
		color = Color3.fromRGB(118, 106, 106),
		size = 0.22,
		alpha = 0.3,
		life = 6,
		speed = 4.5,
		rate = 70,
		glow = 0,
		gust = 2.4,
		falls = true,
		stretch = 0,
	},
	drizzle = {
		texture = "smoke_main.dds",
		color = Color3.fromRGB(190, 206, 206),
		size = 0.09,
		alpha = 0.55,
		life = 0.9,
		speed = 46,
		rate = 190,
		glow = 0,
		gust = 1.5,
		falls = true,
		stretch = 4,
	},
	sand = {
		texture = "smoke_main.dds",
		color = Color3.fromRGB(224, 190, 142),
		size = 3.4,
		alpha = 0.94,
		life = 2.6,
		speed = 3,
		rate = 16,
		glow = 0,
		gust = 16,
		falls = false,
		stretch = 0,
	},
	embers = {
		texture = "fire_main.dds",
		color = Color3.fromRGB(255, 150, 74),
		size = 0.16,
		alpha = 0.1,
		life = 5,
		speed = 3,
		rate = 34,
		glow = 1,
		gust = 3,
		falls = false,
		stretch = 0,
	},
	leaves = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(214, 150, 96),
		size = 0.34,
		alpha = 0.1,
		life = 3,
		speed = 5,
		rate = 42,
		glow = 0,
		gust = 17,
		falls = false,
		stretch = 0.5,
	},
	spores = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(196, 222, 150),
		size = 0.16,
		alpha = 0.3,
		life = 9,
		speed = 0.5,
		rate = 24,
		glow = 0.7,
		gust = 0.2,
		falls = false,
		stretch = 0,
	},
	motes = {
		texture = "sparkles_main.dds",
		color = Color3.fromRGB(246, 240, 206),
		size = 0.13,
		alpha = 0.35,
		life = 6,
		speed = 0.7,
		rate = 26,
		glow = 0.5,
		gust = 0.3,
		falls = false,
		stretch = 0,
	},
}

local WIND = Vector3.new(1, 0, 0.45).Unit
local SKY_HEIGHT = 30

local WeatherFx = {}

local sky: Part? = nil
local air: Part? = nil
local emitters: { [string]: ParticleEmitter } = {}
local far: Part? = nil -- the second layer: the same drift, larger and further away, so the air has depth
local deep: { [string]: ParticleEmitter } = {}
local DEEP = { "snow", "ash", "embers", "leaves", "motes", "spores" }
local HANGS: { [string]: boolean } = { motes = true, spores = true } -- what only hangs in the air
local covered = false
local looked = math.huge
local params: RaycastParams

local function plate(parent: Instance, name: string, size: Vector3): Part
	local part = FxPool.plain(name)
	part.Transparency = 1
	part.Size = size
	part.Parent = parent
	return part
end

function WeatherFx.start(parent: Instance)
	params = RaycastParams.new()
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local above = plate(parent, "WeatherSky", Vector3.new(84, 1, 84))
	local around = plate(parent, "WeatherAir", Vector3.new(70, 18, 70))
	sky, air = above, around
	for kind, recipe in RECIPES do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = kind
		emitter.Texture = "rbxasset://textures/particles/" .. recipe.texture
		emitter.Color = ColorSequence.new(recipe.color)
		emitter.Size = NumberSequence.new(recipe.size)
		emitter.Squash = NumberSequence.new(recipe.stretch)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.14, recipe.alpha),
			NumberSequenceKeypoint.new(0.86, recipe.alpha),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(recipe.life * 0.75, recipe.life)
		emitter.Speed = NumberRange.new(recipe.speed * 0.7, recipe.speed)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.SpreadAngle = if recipe.falls then Vector2.new(9, 9) else Vector2.new(180, 180)
		emitter.Rotation = NumberRange.new(0, if recipe.stretch > 0 then 0 else 360)
		emitter.LightEmission = recipe.glow
		emitter.LightInfluence = 1 - recipe.glow * 0.6
		emitter.Rate = 0
		emitter.Enabled = false
		emitter.Parent = if recipe.falls then above else around
		emitters[kind] = emitter
	end
	local beyond = plate(parent, "WeatherFar", Vector3.new(190, 44, 190))
	far = beyond
	for _, kind in DEEP do
		local copy = emitters[kind]:Clone()
		copy.Size = NumberSequence.new(RECIPES[kind].size * 2)
		copy.Parent = beyond
		deep[kind] = copy
	end
end

function WeatherFx.step(dt: number)
	local camera = workspace.CurrentCamera
	local above, around = sky, air
	if not (camera and above and around) then
		return
	end
	local eye = camera.CFrame.Position
	above.CFrame = CFrame.new(eye + Vector3.new(0, SKY_HEIGHT, 0) - WIND * 8)
	around.CFrame = CFrame.new(eye + camera.CFrame.LookVector * 14)
	if far then
		far.CFrame = CFrame.new(eye + camera.CFrame.LookVector * 90 + Vector3.new(0, 14, 0))
	end
	looked += dt
	if looked < Ms.seconds(Timings.biomeSampleMs) then
		return
	end
	looked = 0
	covered = workspace:Raycast(eye, Vector3.new(0, 60, 0), params) ~= nil
	local mood = BiomeController.current :: any
	local budget = Quality.preset.emitterRate * Quality.extra()
	workspace.GlobalWind = WIND * mood.wind * 12 -- leaves, clouds and smoke lean with it
	for kind, recipe in RECIPES do
		local emitter = emitters[kind]
		local share = if covered and recipe.falls then 0 else mood[kind] * budget
		if HANGS[kind] and not Quality.preset.ambientParticles then
			share = 0
		end
		emitter.Rate = recipe.rate * share
		emitter.Enabled = share > 0.01
		emitter.Acceleration = WIND * recipe.gust * mood.wind
		local copy = deep[kind]
		if copy then
			copy.Rate = emitter.Rate * 0.5
			copy.Enabled = emitter.Enabled
				and Quality.preset.deepWeather
				and Quality.relief == 0
				and (Quality.preset.cinema > 0 or not HANGS[kind])
			copy.Acceleration = emitter.Acceleration
		end
	end
end

-- Is there a roof over the camera?
function WeatherFx.sheltered(): boolean
	return covered
end

return WeatherFx
