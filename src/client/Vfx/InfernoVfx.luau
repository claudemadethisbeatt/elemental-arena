--!strict
--[[
	Modular, cleanup-safe Inferno Brawler VFX builder with 3 unmistakable Fire silhouettes:
	  1. playEmberBurst  — tight focused directional projectile/lance.
	  2. playBrawlerRush — sweeping horizontal ring/arc trail with a clear readable boundary.
	  3. playFlameUpper  — grounded buildup ring -> vertical eruption column + short-linger embers.

	Enforces VfxConfig.MAX_ACTIVE_EFFECTS, MAX_ACTIVE_LIGHTS, Debris safety nets, and instant
	per-owner / global teardown so zero orphan Instances survive death or reset.
	Presentation-only: zero collision, zero queries, zero gameplay authority.
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local SfxController = require("../Audio/SfxController")
local VfxConfig = require("./VfxConfig")

type ActiveEffect = {
	container: Model,
	owner: Instance?,
	hasLight: boolean,
	threads: { thread },
	tweens: { Tween },
}

local InfernoVfx = {}

local activeEffects: { ActiveEffect } = {}
local activeLightCount = 0
local rootFolder: Folder? = nil

local COLOR_CORE = Color3.fromHex(VfxConfig.PALETTE.coreOrange)
local COLOR_GOLD = Color3.fromHex(VfxConfig.PALETTE.emberGold)
local COLOR_CRIMSON = Color3.fromHex(VfxConfig.PALETTE.crimson)
local COLOR_WHITE_HOT = Color3.fromHex(VfxConfig.PALETTE.whiteHot)
local COLOR_SMOKE = Color3.fromHex(VfxConfig.PALETTE.charSmoke)

local function getRootFolder(): Folder
	local existing = rootFolder
	if existing and existing.Parent then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "InfernoVfxRuntime"
	folder.Parent = workspace
	rootFolder = folder
	return folder
end

local function makeFxPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = size
	part.CFrame = cframe
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

local function attachEmbers(
	parent: BasePart,
	rate: number,
	lifetime: NumberRange,
	speed: NumberRange
)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "EmberSparks"
	if VfxConfig.ASSETS.sparkTextureId ~= "" then
		emitter.Texture = VfxConfig.ASSETS.sparkTextureId
	end
	emitter.Color = ColorSequence.new(COLOR_WHITE_HOT, COLOR_CORE)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.6, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	emitter.Lifetime = lifetime
	emitter.Rate = rate
	emitter.Speed = speed
	emitter.SpreadAngle = Vector2.new(35, 35)
	emitter.LightEmission = 0.85
	emitter.Parent = parent
	return emitter
end

local function destroyEffect(entry: ActiveEffect)
	for _, handle in entry.threads do
		if coroutine.running() ~= handle and coroutine.status(handle) == "suspended" then
			pcall(task.cancel, handle)
		end
	end
	table.clear(entry.threads)
	for _, tween in entry.tweens do
		pcall(function()
			tween:Cancel()
		end)
	end
	table.clear(entry.tweens)
	if entry.hasLight then
		activeLightCount = math.max(0, activeLightCount - 1)
		entry.hasLight = false
	end
	local idx = table.find(activeEffects, entry)
	if idx then
		table.remove(activeEffects, idx)
	end
	if entry.container.Parent then
		entry.container:Destroy()
	end
end

local function registerEffect(
	name: string,
	owner: Instance?,
	lifetimeSeconds: number,
	wantsLight: boolean
): (ActiveEffect, boolean)
	while #activeEffects >= VfxConfig.MAX_ACTIVE_EFFECTS do
		destroyEffect(activeEffects[1])
	end

	local container = Instance.new("Model")
	container.Name = name
	container.Parent = getRootFolder()

	local allowLight = wantsLight and activeLightCount < VfxConfig.MAX_ACTIVE_LIGHTS
	if allowLight then
		activeLightCount += 1
	end

	local entry: ActiveEffect = {
		container = container,
		owner = owner,
		hasLight = allowLight,
		threads = {},
		tweens = {},
	}
	table.insert(activeEffects, entry)

	-- Hard Debris safety net ensures no orphan container can outlive its budget.
	Debris:AddItem(container, lifetimeSeconds + 0.5)
	table.insert(
		entry.threads,
		task.delay(lifetimeSeconds, function()
			destroyEffect(entry)
		end)
	)
	return entry, allowLight
end

local function addBoundedLight(parent: BasePart, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = COLOR_CORE
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

local function trackTween(
	entry: ActiveEffect,
	instance: Instance,
	info: TweenInfo,
	goal: { [string]: any }
)
	local tween = TweenService:Create(instance, info, goal)
	table.insert(entry.tweens, tween)
	tween:Play()
	return tween
end

-- Fire 1 (Ember Burst): tight focused directional projectile/lance.
function InfernoVfx.playEmberBurst(origin: CFrame, range: number?, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.EmberBurst
	local travelDist = range or 40
	local entry, allowLight =
		registerEffect("Vfx_EmberBurst", owner, spec.lifetimeSeconds, spec.usesLight)
	local model = entry.container

	local lanceCore =
		makeFxPart(model, "LanceCore", Vector3.new(0.55, 0.55, 4.2), origin, COLOR_WHITE_HOT, 0.05)
	local outerSheath = makeFxPart(
		model,
		"LanceSheath",
		Vector3.new(1.05, 1.05, 3.0),
		origin * CFrame.new(0, 0, 0.5),
		COLOR_CORE,
		0.28
	)
	local tip = makeFxPart(
		model,
		"LanceTip",
		Vector3.new(0.85, 0.85, 1.4),
		origin * CFrame.new(0, 0, -2.1) * CFrame.Angles(0, 0, math.rad(45)),
		COLOR_GOLD,
		0.1
	)
	attachEmbers(lanceCore, spec.emitterRate, NumberRange.new(0.18, 0.30), NumberRange.new(3, 7))
	if allowLight then
		addBoundedLight(lanceCore, spec.lightRange, spec.lightBrightness)
	end

	local flightInfo = TweenInfo.new(0.45, Enum.EasingStyle.Linear)
	local endCF = origin * CFrame.new(0, 0, -travelDist)
	trackTween(entry, lanceCore, flightInfo, { CFrame = endCF, Transparency = 0.85 })
	trackTween(
		entry,
		outerSheath,
		flightInfo,
		{ CFrame = endCF * CFrame.new(0, 0, 0.6), Transparency = 1 }
	)
	trackTween(entry, tip, flightInfo, {
		CFrame = endCF * CFrame.new(0, 0, -2.1) * CFrame.Angles(0, 0, math.rad(45)),
		Transparency = 1,
	})

	SfxController.play(spec.sfxCast, lanceCore)
	if spec.sfxImpact then
		local impactKey = spec.sfxImpact
		table.insert(
			entry.threads,
			task.delay(0.45, function()
				if model.Parent then
					SfxController.play(impactKey, lanceCore)
				end
			end)
		)
	end
end

-- Fire 2 (Brawler Rush): sweeping horizontal arc/ring trail with clear readable boundary.
function InfernoVfx.playBrawlerRush(rootCFrame: CFrame, radius: number?, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.BrawlerRush
	local sweepRadius = radius or 7.5
	local entry, allowLight =
		registerEffect("Vfx_BrawlerRush", owner, spec.lifetimeSeconds, spec.usesLight)
	local model = entry.container

	local info =
		TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local segmentCount = 6 -- 6 curved rim slats forming a distinct sweeping arc boundary
	local anchorPart: Part? = nil
	for i = 0, segmentCount - 1 do
		local angle = math.rad(-95 + (i * 38))
		local localOffset = CFrame.new(
			math.sin(angle) * sweepRadius,
			-1.2,
			-math.cos(angle) * sweepRadius
		) * CFrame.Angles(0, -angle, 0)
		local seg = makeFxPart(
			model,
			"SweepArc_" .. (i + 1),
			Vector3.new(3.2, 0.35, 0.75),
			rootCFrame * localOffset,
			if i % 2 == 0 then COLOR_CORE else COLOR_CRIMSON,
			0.18
		)
		if i == 2 then
			anchorPart = seg
			attachEmbers(seg, spec.emitterRate, NumberRange.new(0.20, 0.32), NumberRange.new(2, 6))
			if allowLight then
				addBoundedLight(seg, spec.lightRange, spec.lightBrightness)
			end
		end
		local expanded = rootCFrame
			* CFrame.new(
				math.sin(angle) * (sweepRadius + 1.8),
				-1.0,
				-math.cos(angle) * (sweepRadius + 1.8)
			)
			* CFrame.Angles(0, -angle, 0)
		trackTween(
			entry,
			seg,
			info,
			{ CFrame = expanded, Transparency = 1, Size = Vector3.new(3.8, 0.15, 0.35) }
		)
	end

	-- Inner gold crest ring to sharpen readable outer boundary
	local crest = makeFxPart(
		model,
		"BoundaryCrest",
		Vector3.new(0.16, sweepRadius * 1.65, sweepRadius * 1.65),
		rootCFrame * CFrame.new(0, -1.35, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_GOLD,
		0.65,
		Enum.PartType.Cylinder
	)
	trackTween(
		entry,
		crest,
		info,
		{ Size = Vector3.new(0.12, sweepRadius * 2.15, sweepRadius * 2.15), Transparency = 1 }
	)

	SfxController.play(spec.sfxCast, anchorPart or crest)
end

-- Fire 3 (Flame Upper): grounded buildup ring -> vertical eruption column + short-linger embers.
function InfernoVfx.playFlameUpper(groundCFrame: CFrame, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.FlameUpper
	local entry, allowLight =
		registerEffect("Vfx_FlameUpper", owner, spec.lifetimeSeconds, spec.usesLight)
	local model = entry.container

	-- Phase 1: Grounded buildup ring (telegraphs the eruption clearly before peak)
	local telegraphRing = makeFxPart(
		model,
		"BuildupRing",
		Vector3.new(0.18, 4.0, 4.0),
		groundCFrame * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_CRIMSON,
		0.35,
		Enum.PartType.Cylinder
	)
	trackTween(
		entry,
		telegraphRing,
		TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.18, 9.5, 9.5), Color = COLOR_GOLD, Transparency = 0.25 }
	)

	-- Phase 2: Vertical eruption column + rising ember crown
	local column = makeFxPart(
		model,
		"EruptionColumn",
		Vector3.new(1.2, 2.2, 2.2),
		groundCFrame * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_CORE,
		1,
		Enum.PartType.Cylinder
	)
	local innerCore = makeFxPart(
		model,
		"EruptionCore",
		Vector3.new(0.8, 1.4, 1.4),
		groundCFrame * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_WHITE_HOT,
		1,
		Enum.PartType.Cylinder
	)
	local smokeRing = makeFxPart(
		model,
		"CharRing",
		Vector3.new(0.25, 5.0, 5.0),
		groundCFrame * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_SMOKE,
		1,
		Enum.PartType.Cylinder
	)
	smokeRing.Material = Enum.Material.SmoothPlastic

	if allowLight then
		addBoundedLight(column, spec.lightRange, spec.lightBrightness)
	end
	SfxController.play(spec.sfxCast, telegraphRing)

	table.insert(
		entry.threads,
		task.delay(0.20, function()
			if not model.Parent then
				return
			end
			column.Transparency = 0.22
			innerCore.Transparency = 0.08
			smokeRing.Transparency = 0.55

			local rise = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			local fade = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			trackTween(entry, column, rise, {
				Size = Vector3.new(16.0, 4.6, 4.6),
				CFrame = groundCFrame * CFrame.new(0, 8.0, 0) * CFrame.Angles(0, 0, math.rad(90)),
			})
			trackTween(entry, innerCore, rise, {
				Size = Vector3.new(13.5, 2.2, 2.2),
				CFrame = groundCFrame * CFrame.new(0, 6.75, 0) * CFrame.Angles(0, 0, math.rad(90)),
			})
			trackTween(entry, column, fade, { Transparency = 1 })
			trackTween(entry, innerCore, fade, { Transparency = 1 })
			trackTween(entry, telegraphRing, fade, { Transparency = 1 })
			trackTween(
				entry,
				smokeRing,
				fade,
				{ Size = Vector3.new(0.25, 11.5, 11.5), Transparency = 1 }
			)

			local embers = attachEmbers(
				innerCore,
				spec.emitterRate,
				NumberRange.new(0.30, 0.50),
				NumberRange.new(6, 13)
			)
			embers:Emit(14)
			if spec.sfxImpact then
				SfxController.play(spec.sfxImpact, column)
			end
		end)
	)
end

-- Immediately clear all active VFX belonging to a character/owner (e.g. death or reset).
function InfernoVfx.clearOwner(owner: Instance)
	for i = #activeEffects, 1, -1 do
		if activeEffects[i].owner == owner then
			destroyEffect(activeEffects[i])
		end
	end
end

-- Immediately clear all active VFX instances and reset counters.
function InfernoVfx.clearAll()
	while #activeEffects > 0 do
		destroyEffect(activeEffects[#activeEffects])
	end
	if rootFolder then
		rootFolder:Destroy()
		rootFolder = nil
	end
end

function InfernoVfx.getActiveCounts(): (number, number)
	return #activeEffects, activeLightCount
end

return InfernoVfx
