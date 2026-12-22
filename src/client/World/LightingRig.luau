--!strict
--[[
	Writes one mood (Shared/World/Biomes), scaled by one graphics preset, to Lighting and to this module's own effects.
	The only writer of scene lighting outside a combat domain. It uses the place's own Atmosphere and Bloom when there
	are any, so two never stack; everything it had to add is named with WorldConfig.EFFECT_PREFIX.

	It writes only when called. The biome controller stops calling while a combat domain holds Lighting.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage.Shared.World.Biomes)
local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)
local WorldConfig = require(ReplicatedStorage.Shared.World.WorldConfig)

local PREFIX = WorldConfig.EFFECT_PREFIX
local DOMAIN_MARK = "ElementalDomainColorCorrection"
local FAR_BLUR = 0.08
local FOCUS_DISTANCE, FOCUS_RADIUS = 80, 340

local LightingRig = {}

local made: { [string]: Instance } = {}

local function color(value: Biomes.Rgb): Color3
	return Color3.fromRGB(math.round(value[1]), math.round(value[2]), math.round(value[3]))
end

-- This rig's effect of a class: the place's own if it may be `shared`, else one made and kept here.
local function effect(className: string, parent: Instance, shared: boolean): any
	local known = made[className]
	if known and known.Parent == parent then
		return known
	end
	local name = PREFIX .. className
	local found = parent:FindFirstChild(name)
		or (if shared then parent:FindFirstChildOfClass(className) else nil)
	if not found then
		local new = Instance.new(className :: any) :: Instance
		new.Name = name
		new.Parent = parent
		found = new
	end
	made[className] = found :: Instance
	return found
end

-- Is a combat domain painting the sky right now? Then nobody else may.
function LightingRig.isHeld(): boolean
	return Lighting:FindFirstChild(DOMAIN_MARK) ~= nil
end

function LightingRig.apply(mood: Biomes.Mood, preset: QualityPresets.Preset)
	Lighting.ClockTime = mood.clock
	Lighting.Brightness = mood.brightness
	Lighting.ExposureCompensation = mood.exposure
	Lighting.Ambient = color(mood.ambient)
	Lighting.OutdoorAmbient = color(mood.outdoor)
	Lighting.ColorShift_Top = color(mood.shiftTop):Lerp(Color3.new(0, 0, 0), 0.8)
	Lighting.EnvironmentDiffuseScale = mood.diffuse
	Lighting.EnvironmentSpecularScale = mood.specular
	Lighting.GlobalShadows = preset.globalShadows
	Lighting.ShadowSoftness = preset.shadowSoftness

	local air: Atmosphere = effect("Atmosphere", Lighting, true)
	-- fog hides the edge of what is streamed in, so a low preset thins the haze and never the density
	air.Density = mood.density
	air.Offset = mood.offset
	air.Haze = mood.haze * preset.atmosphere
	air.Glare = mood.glare * preset.atmosphere
	air.Color = color(mood.air)
	air.Decay = color(mood.decay)

	local bloom: BloomEffect = effect("BloomEffect", Lighting, true)
	bloom.Enabled = preset.bloom > 0
	bloom.Intensity = math.min(Biomes.LIMITS.bloomMost, mood.bloom * preset.bloom)
	bloom.Size = mood.bloomSize
	bloom.Threshold = mood.bloomThreshold

	local rays: SunRaysEffect = effect("SunRaysEffect", Lighting, true)
	rays.Enabled = preset.sunRays > 0 and mood.rays > 0
	rays.Intensity = mood.rays * preset.sunRays

	local grade: ColorCorrectionEffect = effect("ColorCorrectionEffect", Lighting, false)
	grade.Contrast = mood.contrast
	grade.Saturation = mood.saturation
	grade.TintColor = color(mood.tint)

	local focus: DepthOfFieldEffect = effect("DepthOfFieldEffect", Lighting, false)
	focus.Enabled = preset.depthOfField > 0
	focus.FarIntensity = FAR_BLUR * preset.depthOfField
	focus.NearIntensity = 0 -- a fighter close to the camera is never blurred
	focus.FocusDistance = FOCUS_DISTANCE
	focus.InFocusRadius = FOCUS_RADIUS

	-- the sky lies on the water as far as the preset lets it, and the wind roughens it
	local terrain = workspace.Terrain
	terrain.WaterReflectance = 0.1 + 0.75 * preset.water
	terrain.WaterTransparency = 0.45 + 0.3 * preset.water
	terrain.WaterWaveSize = math.clamp(0.04 + mood.wind * 0.1, 0.04, 0.24)
	terrain.WaterWaveSpeed = 6 + 8 * math.clamp(mood.wind, 0, 2)

	local clouds: Clouds = effect("Clouds", workspace.Terrain, true)
	clouds.Cover = mood.cloudCover * (0.5 + 0.5 * preset.cloudCover / 0.65)
	clouds.Density = mood.cloudDensity
	clouds.Color = color(mood.cloudColor)
end

return LightingRig
