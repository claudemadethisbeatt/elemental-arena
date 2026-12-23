--!strict
--[[
	Applies DomainModel looks to Lighting, Atmosphere and a private ColorCorrection, per client.

	Every client evaluates its own distance to each active ult's centre, so anyone inside the radius sees
	the takeover and anyone outside does not. The baseline is snapshotted once, when the first effect
	starts, and written back exactly when the last one ends (also when its caster dies or leaves), so a
	second ult never overwrites the saved baseline.

	shortcut: other scripts changing Lighting during an ult are overwritten for its duration; revisit if a
	day/night or weather system gets added (it should read the baseline from here).
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local DomainModel = require("./DomainModel")
local LightningFx = require("./LightningFx")

export type BeginParams = {
	tier: "Local" | "Sky" | "Domain",
	center: Vector3,
	radius: number,
	duration: number,
	-- true: `duration` is the time at FULL strength and the fade-out runs after it (the Domain sky stays
	-- fully red for the whole Awakening, then dissolves); false: the fade is inside `duration`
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
local weatherPart: Part? = nil
local risingPart: Part? = nil
local emberEmitter: ParticleEmitter? = nil
local ashEmitter: ParticleEmitter? = nil
local risingEmberEmitter: ParticleEmitter? = nil
local risingAshEmitter: ParticleEmitter? = nil
local nextHeatLightningAt = 0
local lightningFlashBoost = 0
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

local function makeEmitter(
	part: Part,
	name: string,
	c0: Color3,
	c1: Color3,
	size: number,
	speed: NumberRange
)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Color = ColorSequence.new(c0, c1)
	e.LightEmission = if name == "Embers" then 0.9 else 0.1
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, size * 0.4),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.8, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.Lifetime = NumberRange.new(2.5, 4)
	e.Speed = speed
	e.EmissionDirection = Enum.NormalId.Bottom
	e.SpreadAngle = Vector2.new(18, 18)
	e.Acceleration = Vector3.new(14, 0, 6) -- wind drives the firestorm sideways
	e.Rate = 0
	e.Parent = part
	return e
end

local function ensureWeather()
	if weatherPart then
		return
	end
	local part = Instance.new("Part")
	part.Name = "ElementalDomainWeather"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(170, 1, 170)
	part.Parent = workspace
	weatherPart = part
	emberEmitter = makeEmitter(
		part,
		"Embers",
		Color3.fromRGB(255, 190, 80),
		Color3.fromRGB(220, 40, 20),
		0.55,
		NumberRange.new(22, 36)
	)
	ashEmitter = makeEmitter(
		part,
		"Ash",
		Color3.fromRGB(70, 60, 58),
		Color3.fromRGB(30, 26, 26),
		0.9,
		NumberRange.new(10, 18)
	)

	-- Thicker upward-drifting ambient ash/ember snowfall rising across the arena
	local lowPart = Instance.new("Part")
	lowPart.Name = "ElementalDomainRisingAsh"
	lowPart.Anchored = true
	lowPart.CanCollide = false
	lowPart.CanQuery = false
	lowPart.CanTouch = false
	lowPart.CastShadow = false
	lowPart.Transparency = 1
	lowPart.Size = Vector3.new(180, 1, 180)
	lowPart.Parent = workspace
	risingPart = lowPart

	local rEmber = makeEmitter(
		lowPart,
		"RisingEmbers",
		Color3.fromRGB(255, 200, 90),
		Color3.fromRGB(220, 48, 22),
		0.48,
		NumberRange.new(8, 16)
	)
	rEmber.EmissionDirection = Enum.NormalId.Top
	rEmber.Acceleration = Vector3.new(8, 7, 4)
	rEmber.Lifetime = NumberRange.new(3.0, 4.8)
	risingEmberEmitter = rEmber

	local rAsh = makeEmitter(
		lowPart,
		"RisingAsh",
		Color3.fromRGB(115, 58, 48),
		Color3.fromRGB(36, 24, 24),
		0.85,
		NumberRange.new(5, 11)
	)
	rAsh.EmissionDirection = Enum.NormalId.Top
	rAsh.Acceleration = Vector3.new(10, 5, 5)
	rAsh.Lifetime = NumberRange.new(3.4, 5.2)
	risingAshEmitter = rAsh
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
		weatherPart, emberEmitter, ashEmitter = nil, nil, nil
	end
	if risingPart then
		risingPart:Destroy()
		risingPart, risingEmberEmitter, risingAshEmitter = nil, nil, nil
	end
	nextHeatLightningAt = 0
	lightningFlashBoost = 0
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
	local pos = referencePosition()
	local weights: { { tier: string, weight: number } } = {}
	local order: { number } = {}
	local particleWeight = 0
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
			local w = env * prox * a.strength
			table.insert(weights, { tier = a.tier, weight = w })
			table.insert(order, id)
			particleWeight = math.max(particleWeight, w * a.profile.particles)
		end
	end
	local pick = DomainModel.dominant(weights)
	if next(active) == nil then
		shutdown()
		return
	end
	if pick then
		local a = active[order[pick]]
		local w = weights[pick].weight
		local blended = DomainModel.target(base, a.profile, w)
		-- Periodic distant heat-lightning flashes in the crimson Domain sky (matching golden-yellow bolts)
		if a.tier == "Domain" and w > 0.35 then
			if nextHeatLightningAt == 0 then
				nextHeatLightningAt = now + 2.4 + math.random() * 1.8
			elseif now >= nextHeatLightningAt then
				nextHeatLightningAt = now + 2.8 + math.random() * 2.2
				lightningFlashBoost = 0.22 * w
				local cam = workspace.CurrentCamera
				local origin = if cam then cam.CFrame.Position else a.center
				local angle = math.random() * math.pi * 2
				local dist = 120 + math.random() * 90
				local skyBase = origin
					+ Vector3.new(math.cos(angle) * dist, 140, math.sin(angle) * dist)
				local skyTop = skyBase
					+ Vector3.new(
						(math.random() - 0.5) * 45,
						-75 - math.random() * 35,
						(math.random() - 0.5) * 45
					)
				LightningFx.bolt(skyBase, skyTop, 1.4, 8, 9.0, 0.28)
			end
		end
		if lightningFlashBoost > 0.005 then
			blended.exposure += lightningFlashBoost
			blended.atmosphereGlare += lightningFlashBoost * 4.5
			lightningFlashBoost *= math.exp(-10 * (1 / 60))
		else
			lightningFlashBoost = 0
		end
		write(blended)
	else
		lightningFlashBoost = 0
		write(base)
	end

	if particleWeight > 0.01 then
		ensureWeather()
		local part, ember, ash = weatherPart, emberEmitter, ashEmitter
		local low, rEmber, rAsh = risingPart, risingEmberEmitter, risingAshEmitter
		local cam = workspace.CurrentCamera
		if part and ember and ash and cam then
			part.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, 55, 0))
			ember.Rate = 85 * particleWeight
			ash.Rate = 55 * particleWeight
		end
		if low and rEmber and rAsh and cam then
			low.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, -4, 0))
			rEmber.Rate = 48 * particleWeight
			rAsh.Rate = 34 * particleWeight
		end
	else
		if emberEmitter and ashEmitter then
			emberEmitter.Rate, ashEmitter.Rate = 0, 0
		end
		if risingEmberEmitter and risingAshEmitter then
			risingEmberEmitter.Rate, risingAshEmitter.Rate = 0, 0
		end
	end
end

-- Start an environment effect. Returns an id for end().
function DomainEnvironment.begin(params: BeginParams): number
	if next(active) == nil then
		takeBaseline()
		heartbeat = RunService.Heartbeat:Connect(step)
	end
	nextId += 1
	local id = nextId
	local profile = DomainModel.profile(params.tier)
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
