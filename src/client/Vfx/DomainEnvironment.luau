--!strict
--[[
	Applies DomainModel skies to Lighting, Atmosphere and a private ColorCorrection, per client. Every class has its own
	sky, its own weather in it and, for the Volt Herald, lightning; DomainModel.readable bounds whatever is written, so no
	ult can hide the fight under it.

	Every client evaluates its own distance to each active ult's centre, so anyone inside the radius sees
	the takeover and anyone outside does not. The baseline is snapshotted once, when the first effect
	starts, and written back exactly when the last one ends (also when its caster dies or leaves), so a
	second ult never overwrites the saved baseline. World/LightingRig stops writing while an ult holds Lighting
	(LightingRig.isHeld) and picks up again when it lets go.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ConserveMotion = require("../Settings/ConserveMotion")
local DomainModel = require("./DomainModel")
local LightningFx = require("./LightningFx")
local Quality = require("../World/Quality")

export type BeginParams = {
	tier: "Local" | "Sky" | "Domain",
	class: string?, -- whose sky (Config/Classes); the Inferno Brawler's when unknown
	center: Vector3,
	radius: number,
	duration: number,
	-- true: `duration` is the time at FULL strength and the fade-out runs after it (the Domain sky stands
	-- for the whole Awakening, then dissolves); false: the fade is inside `duration`
	holdFull: boolean?,
	strength: number, -- 0..1, light ults stay small
	caster: Model?,
}

type Active = {
	profile: DomainModel.Profile,
	tier: string,
	center: Vector3,
	radius: number,
	startedAt: number,
	duration: number,
	fadeOut: number,
	strength: number,
	deathConn: RBXScriptConnection?,
	ancestryConn: RBXScriptConnection?,
}

local DomainEnvironment = {}

local active: { [number]: Active } = {}
local nextId = 0
local baseline: DomainModel.Look? = nil
local createdAtmosphere: Atmosphere? = nil
local atmosphere: Atmosphere? = nil
local colorCorrection: ColorCorrectionEffect? = nil
-- what falls or rises in the sky that holds now
local weatherPart: Part? = nil
local weatherEmitter: ParticleEmitter? = nil
local weatherOf: string? = nil
local nextBoltAt = 0
local flashLeft = 0 -- 0..1 of a flash of lightning, dying away
local steppedAt = 0
local heartbeat: RBXScriptConnection? = nil

local function rgb(c: Color3): DomainModel.Rgb
	return { c.R, c.G, c.B }
end

local function color(v: DomainModel.Rgb): Color3
	return Color3.new(math.clamp(v[1], 0, 1), math.clamp(v[2], 0, 1), math.clamp(v[3], 0, 1))
end

local function takeBaseline()
	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmo then
		atmo = Instance.new("Atmosphere")
		atmo.Name = "ElementalDomainAtmosphere"
		atmo.Density = 0
		atmo.Offset = 0
		atmo.Glare = 0
		atmo.Haze = 0
		atmo.Parent = Lighting
		createdAtmosphere = atmo
	end
	atmosphere = atmo
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "ElementalDomainColorCorrection"
	cc.Parent = Lighting
	colorCorrection = cc
	local a = atmo :: Atmosphere
	baseline = {
		atmosphereDensity = a.Density,
		atmosphereOffset = a.Offset,
		atmosphereColor = rgb(a.Color),
		atmosphereDecay = rgb(a.Decay),
		atmosphereGlare = a.Glare,
		atmosphereHaze = a.Haze,
		tint = { 1, 1, 1 },
		contrast = 0,
		saturation = 0,
		brightness = 0,
		exposure = Lighting.ExposureCompensation,
		ambient = rgb(Lighting.Ambient),
		outdoorAmbient = rgb(Lighting.OutdoorAmbient),
		diffuseScale = Lighting.EnvironmentDiffuseScale,
		shadowSoftness = Lighting.ShadowSoftness,
	}
end

local function write(look: DomainModel.Look)
	local a, cc = atmosphere, colorCorrection
	if a then
		a.Density = look.atmosphereDensity
		a.Offset = look.atmosphereOffset
		a.Color = color(look.atmosphereColor)
		a.Decay = color(look.atmosphereDecay)
		a.Glare = look.atmosphereGlare
		a.Haze = look.atmosphereHaze
	end
	if cc then
		cc.TintColor = color(look.tint)
		cc.Contrast = look.contrast
		cc.Saturation = look.saturation
		cc.Brightness = look.brightness
	end
	Lighting.ExposureCompensation = look.exposure
	Lighting.Ambient = color(look.ambient)
	Lighting.OutdoorAmbient = color(look.outdoorAmbient)
	Lighting.EnvironmentDiffuseScale = look.diffuseScale
	Lighting.ShadowSoftness = look.shadowSoftness
end

local WEATHER_WIDE, WEATHER_ABOVE, WEATHER_BELOW = 150, 46, 3 -- studs round the camera

-- One emitter that follows the camera, dressed for the sky that holds now.
local function dressWeather(profile: DomainModel.Profile): ParticleEmitter
	local emitter = weatherEmitter
	if emitter and weatherOf == profile.class then
		return emitter
	end
	if weatherPart then
		weatherPart:Destroy()
	end
	local part = Instance.new("Part")
	part.Name = "ElementalDomainWeather"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(WEATHER_WIDE, 1, WEATHER_WIDE)
	part.Parent = workspace
	local weather = profile.sky.weather
	local made = Instance.new("ParticleEmitter")
	made.Name = "DomainWeather"
	made.Color = ColorSequence.new(color(weather.from), color(weather.to))
	made.LightEmission = weather.glow
	made.LightInfluence = 1 - weather.glow
	made.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, weather.size),
		NumberSequenceKeypoint.new(1, weather.size * 0.5),
	})
	made.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.35),
		NumberSequenceKeypoint.new(0.8, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	-- long enough to cross the view, and no longer
	local life = math.clamp(WEATHER_ABOVE / weather.speed, 1.2, 5)
	made.Lifetime = NumberRange.new(life * 0.7, life)
	made.Speed = NumberRange.new(weather.speed * 0.7, weather.speed)
	made.EmissionDirection = if weather.rises then Enum.NormalId.Top else Enum.NormalId.Bottom
	made.SpreadAngle = Vector2.new(14, 14)
	made.Acceleration = Vector3.new(weather.drift, 0, weather.drift * 0.4)
	made.Rate = 0
	made.Parent = part
	weatherPart, weatherEmitter, weatherOf = part, made, profile.class
	return made
end

local function referencePosition(): Vector3?
	local cam = workspace.CurrentCamera
	local character = Players.LocalPlayer and Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	-- the menu pans a Scriptable camera over the arena: judge distance from where the player is looking
	if
		cam
		and (cam.CameraType == Enum.CameraType.Scriptable or not (root and root:IsA("BasePart")))
	then
		return cam.CFrame.Position
	end
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function disconnect(a: Active)
	if a.deathConn then
		a.deathConn:Disconnect()
	end
	if a.ancestryConn then
		a.ancestryConn:Disconnect()
	end
end

local function shutdown()
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	if baseline then
		write(baseline) -- exact restore before removing our helpers
	end
	baseline = nil
	if colorCorrection then
		colorCorrection:Destroy()
		colorCorrection = nil
	end
	if createdAtmosphere then
		createdAtmosphere:Destroy()
		createdAtmosphere = nil
	end
	atmosphere = nil
	if weatherPart then
		weatherPart:Destroy()
	end
	weatherPart, weatherEmitter, weatherOf = nil, nil, nil
	nextBoltAt, flashLeft = 0, 0
end

-- A bolt far off in the clouds of a storm sky, and the breath of light it throws.
local function thunder(profile: DomainModel.Profile, center: Vector3, weight: number, now: number)
	if nextBoltAt == 0 then
		nextBoltAt = now + 1.4 + math.random() * 1.4
	elseif now >= nextBoltAt then
		nextBoltAt = now + 1.8 + math.random() * 2.4
		flashLeft = ConserveMotion.flash(weight)
		local camera = workspace.CurrentCamera
		local origin = if camera then camera.CFrame.Position else center
		local angle = math.random() * math.pi * 2
		local far = 130 + math.random() * 90
		local top = origin + Vector3.new(math.cos(angle) * far, 140, math.sin(angle) * far)
		local aside = Vector3.new((math.random() - 0.5) * 45, 0, (math.random() - 0.5) * 45)
		local sky = profile.sky.weather
		LightningFx.bolt(
			top,
			top + aside - Vector3.new(0, 75 + math.random() * 35, 0),
			1.4,
			8,
			9,
			0.28,
			color(sky.from),
			color(sky.to)
		)
	end
end

local function cut(a: Active, now: number)
	-- caster died or left: finish gracefully in about a second instead of hanging around
	local elapsed = now - a.startedAt
	a.fadeOut = math.min(a.fadeOut, 1.2)
	a.duration = math.min(a.duration, elapsed + a.fadeOut)
end

local function step()
	local base = baseline
	if not base then
		return
	end
	local now = os.clock()
	local dt = math.clamp(now - steppedAt, 0, 0.1)
	steppedAt = now
	local pos = referencePosition()
	local weights: { { tier: string, weight: number } } = {}
	local order: { number } = {}
	for id, a in active do
		local t = now - a.startedAt
		if t >= a.duration then
			disconnect(a)
			active[id] = nil
		else
			local env = DomainModel.envelope(t, a.duration, a.profile.fadeIn, a.fadeOut)
			local prox = if pos
				then DomainModel.proximity((pos - a.center).Magnitude, a.radius)
				else 0
			table.insert(weights, { tier = a.tier, weight = env * prox * a.strength })
			table.insert(order, id)
		end
	end
	if next(active) == nil then
		shutdown()
		return
	end
	local pick = DomainModel.dominant(weights)
	local rate = 0
	if pick then
		local a = active[order[pick]]
		local w = weights[pick].weight
		if a.profile.sky.storm and a.tier == "Domain" and w > 0.35 then
			thunder(a.profile, a.center, w, now)
		end
		local look = DomainModel.target(base, a.profile, w)
		if flashLeft > 0.01 then
			look = DomainModel.flash(look, base, flashLeft)
			flashLeft *= math.exp(-10 * dt)
		else
			flashLeft = 0
		end
		write(look)
		rate = a.profile.sky.weather.rate * w * a.profile.particles
		local camera = workspace.CurrentCamera
		if rate > 0.5 and camera then
			local emitter = dressWeather(a.profile)
			local above = if a.profile.sky.weather.rises then -WEATHER_BELOW else WEATHER_ABOVE
			local part = weatherPart
			if part then
				part.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, above, 0))
			end
			emitter.Rate = rate * math.clamp(Quality.preset.emitterRate, 0.25, 1)
		end
	else
		flashLeft = 0
		write(base)
	end
	if rate <= 0.5 and weatherEmitter then
		weatherEmitter.Rate = 0
	end
end

-- Start an environment effect. Returns an id for end().
function DomainEnvironment.begin(params: BeginParams): number
	if next(active) == nil then
		takeBaseline()
		steppedAt = os.clock()
		heartbeat = RunService.Heartbeat:Connect(step)
	end
	nextId += 1
	local id = nextId
	local profile = DomainModel.profile(params.tier, params.class)
	local a: Active = {
		profile = profile,
		tier = params.tier,
		center = params.center,
		radius = params.radius,
		startedAt = os.clock(),
		duration = math.max(0.5, params.duration)
			+ (if params.holdFull then profile.fadeOut else 0),
		fadeOut = profile.fadeOut,
		strength = math.clamp(params.strength, 0, 1),
		deathConn = nil,
		ancestryConn = nil,
	}
	local caster = params.caster
	if caster then
		local humanoid = caster:FindFirstChildOfClass("Humanoid")
		if humanoid then
			a.deathConn = humanoid.Died:Connect(function()
				cut(a, os.clock())
			end)
		end
		a.ancestryConn = caster.AncestryChanged:Connect(function()
			if not caster:IsDescendantOf(game) then
				cut(a, os.clock())
			end
		end)
	end
	active[id] = a
	return id
end

function DomainEnvironment.finish(id: number)
	local a = active[id]
	if a then
		cut(a, os.clock())
	end
end

function DomainEnvironment.isActive(): boolean
	return next(active) ~= nil
end

-- Immediate, exact restore (character reset, script teardown).
function DomainEnvironment.clearAll()
	for id, a in active do
		disconnect(a)
		active[id] = nil
	end
	if baseline or heartbeat then
		shutdown()
	end
end

return DomainEnvironment
