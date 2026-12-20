--!strict
--[[
	Modular, cleanup-safe Inferno Brawler VFX builder with 3 unmistakable martial Fire silhouettes:
	  1. playEmberBurst  — tight focused directional projectile/lance.
	  2. playBrawlerRush — sweeping horizontal ring/arc trail with a clear readable boundary.
	  3. playFlameUpper  — grounded buildup ring -> vertical eruption column + short-linger embers.

	Enforces VfxBudget (MAX_ACTIVE_EFFECTS, MAX_ACTIVE_LIGHTS, per-effect part caps), Debris safety
	nets, 3D positional audio via SfxController.playAtPosition (so VFX destruction never chops off
	sound tails), and instant per-owner / global teardown so zero orphan Instances survive death.
	Presentation-only: zero collision, zero queries, zero gameplay authority.
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local SfxController = require("../Audio/SfxController")
local VfxBudget = require("./VfxBudget")
local VfxConfig = require("./VfxConfig")

type LiveEffect = {
	id: number,
	slot: VfxBudget.EffectSlot,
	container: Model,
	threads: { thread },
	tweens: { Tween },
}

local InfernoVfx = {}

local tracker = VfxBudget.new()
local liveEffects: { [number]: LiveEffect } = {}
local lifecycleConns: { RBXScriptConnection } = {}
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

local function destroyLiveEffect(id: number)
	local entry = liveEffects[id]
	VfxBudget.release(tracker, id)
	if not entry then
		return
	end
	liveEffects[id] = nil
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
	if entry.container.Parent then
		entry.container:Destroy()
	end
end

local function makeFxPart(
	entry: LiveEffect,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number,
	shape: Enum.PartType?
): Part?
	if not VfxBudget.tryClaimPart(entry.slot) then
		return nil
	end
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
	part.Parent = entry.container
	return part
end

local function attachEmbers(
	parent: BasePart,
	rate: number,
	lifetime: NumberRange,
	speed: NumberRange
): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "EmberSparks"
	local sparkTex = VfxBudget.resolveAsset(tracker, "sparkTextureId")
	if sparkTex ~= "" then
		emitter.Texture = sparkTex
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

local function registerEffect(
	silhouette: string,
	owner: Instance?,
	lifetimeSeconds: number,
	wantsLight: boolean,
	maxParts: number
): (LiveEffect, boolean)
	local acquired = VfxBudget.acquire(tracker, silhouette, owner, wantsLight, maxParts)
	if acquired.evictedId ~= nil then
		destroyLiveEffect(acquired.evictedId)
	end

	local slot = acquired.slot
	local container = Instance.new("Model")
	container.Name = "Vfx_" .. silhouette
	container.Parent = getRootFolder()

	local entry: LiveEffect = {
		id = slot.id,
		slot = slot,
		container = container,
		threads = {},
		tweens = {},
	}
	liveEffects[slot.id] = entry

	-- Hard Debris safety net ensures no orphan container can outlive its budget.
	Debris:AddItem(container, lifetimeSeconds + 0.5)
	local effectId = slot.id
	table.insert(
		entry.threads,
		task.delay(lifetimeSeconds, function()
			destroyLiveEffect(effectId)
		end)
	)
	return entry, slot.hasLight
end

local function addBoundedLight(parent: BasePart, range: number, brightness: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = COLOR_CORE
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
	return light
end

local function trackTween(
	entry: LiveEffect,
	instance: Instance,
	info: TweenInfo,
	goal: { [string]: any }
): Tween
	local tween = TweenService:Create(instance, info, goal)
	table.insert(entry.tweens, tween)
	tween:Play()
	return tween
end

-- Fire 1 (Ember Burst): tight focused directional projectile/lance (3 parts <= 4 maxParts).
function InfernoVfx.playEmberBurst(origin: CFrame, range: number?, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.EmberBurst
	local travelDist = VfxBudget.clampRange(range, 40)
	local entry, allowLight =
		registerEffect("EmberBurst", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)

	local lanceCore =
		makeFxPart(entry, "LanceCore", Vector3.new(0.55, 0.55, 4.2), origin, COLOR_WHITE_HOT, 0.05)
	local outerSheath = makeFxPart(
		entry,
		"LanceSheath",
		Vector3.new(1.05, 1.05, 3.0),
		origin * CFrame.new(0, 0, 0.5),
		COLOR_CORE,
		0.28
	)
	local tip = makeFxPart(
		entry,
		"LanceTip",
		Vector3.new(0.85, 0.85, 1.4),
		origin * CFrame.new(0, 0, -2.1) * CFrame.Angles(0, 0, math.rad(45)),
		COLOR_GOLD,
		0.1
	)
	if lanceCore then
		attachEmbers(
			lanceCore,
			spec.emitterRate,
			NumberRange.new(0.18, 0.30),
			NumberRange.new(3, 7)
		)
		if allowLight then
			addBoundedLight(lanceCore, spec.lightRange, spec.lightBrightness)
		end
	end

	local flightInfo = TweenInfo.new(0.45, Enum.EasingStyle.Linear)
	local endCF = origin * CFrame.new(0, 0, -travelDist)
	if lanceCore then
		trackTween(entry, lanceCore, flightInfo, { CFrame = endCF, Transparency = 0.85 })
	end
	if outerSheath then
		trackTween(
			entry,
			outerSheath,
			flightInfo,
			{ CFrame = endCF * CFrame.new(0, 0, 0.6), Transparency = 1 }
		)
	end
	if tip then
		trackTween(entry, tip, flightInfo, {
			CFrame = endCF * CFrame.new(0, 0, -2.1) * CFrame.Angles(0, 0, math.rad(45)),
			Transparency = 1,
		})
	end

	SfxController.playAtPosition(spec.sfxCast, origin.Position)
	if spec.sfxImpact then
		local impactKey = spec.sfxImpact
		local impactPos = endCF.Position
		table.insert(
			entry.threads,
			task.delay(0.45, function()
				if entry.container.Parent then
					SfxController.playAtPosition(impactKey, impactPos)
				end
			end)
		)
	end
end

-- Fire 2 (Brawler Rush): sweeping horizontal arc/ring trail with readable boundary (7 parts <= 7).
function InfernoVfx.playBrawlerRush(rootCFrame: CFrame, radius: number?, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.BrawlerRush
	local sweepRadius = VfxBudget.clampRadius(radius, 7.5)
	local entry, allowLight =
		registerEffect("BrawlerRush", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)

	local info =
		TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local segmentCount = 6
	for i = 0, segmentCount - 1 do
		local angle = math.rad(-95 + (i * 38))
		local localOffset = CFrame.new(
			math.sin(angle) * sweepRadius,
			-1.2,
			-math.cos(angle) * sweepRadius
		) * CFrame.Angles(0, -angle, 0)
		local seg = makeFxPart(
			entry,
			"SweepArc_" .. (i + 1),
			Vector3.new(3.2, 0.35, 0.75),
			rootCFrame * localOffset,
			if i % 2 == 0 then COLOR_CORE else COLOR_CRIMSON,
			0.18
		)
		if seg then
			if i == 2 then
				attachEmbers(
					seg,
					spec.emitterRate,
					NumberRange.new(0.20, 0.32),
					NumberRange.new(2, 6)
				)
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
	end

	-- Inner gold crest ring to sharpen readable outer boundary
	local crest = makeFxPart(
		entry,
		"BoundaryCrest",
		Vector3.new(0.16, sweepRadius * 1.65, sweepRadius * 1.65),
		rootCFrame * CFrame.new(0, -1.35, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_GOLD,
		0.65,
		Enum.PartType.Cylinder
	)
	if crest then
		trackTween(
			entry,
			crest,
			info,
			{ Size = Vector3.new(0.12, sweepRadius * 2.15, sweepRadius * 2.15), Transparency = 1 }
		)
	end

	SfxController.playAtPosition(spec.sfxCast, rootCFrame.Position)
end

-- Fire 3 (Flame Upper): grounded buildup ring -> vertical eruption column + embers (4 parts <= 8).
function InfernoVfx.playFlameUpper(groundCFrame: CFrame, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.FlameUpper
	local entry, allowLight =
		registerEffect("FlameUpper", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)

	-- Phase 1: Grounded buildup ring (telegraphs the eruption clearly before peak)
	local telegraphRing = makeFxPart(
		entry,
		"BuildupRing",
		Vector3.new(0.18, 4.0, 4.0),
		groundCFrame * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_CRIMSON,
		0.35,
		Enum.PartType.Cylinder
	)
	if telegraphRing then
		trackTween(
			entry,
			telegraphRing,
			TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.18, 9.5, 9.5), Color = COLOR_GOLD, Transparency = 0.25 }
		)
	end

	-- Phase 2: Vertical eruption column + rising ember crown
	local column = makeFxPart(
		entry,
		"EruptionColumn",
		Vector3.new(1.2, 2.2, 2.2),
		groundCFrame * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_CORE,
		1,
		Enum.PartType.Cylinder
	)
	local innerCore = makeFxPart(
		entry,
		"EruptionCore",
		Vector3.new(0.8, 1.4, 1.4),
		groundCFrame * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_WHITE_HOT,
		1,
		Enum.PartType.Cylinder
	)
	local smokeRing = makeFxPart(
		entry,
		"CharRing",
		Vector3.new(0.25, 5.0, 5.0),
		groundCFrame * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_SMOKE,
		1,
		Enum.PartType.Cylinder
	)
	if smokeRing then
		smokeRing.Material = Enum.Material.SmoothPlastic
	end

	if allowLight and column then
		addBoundedLight(column, spec.lightRange, spec.lightBrightness)
	end
	SfxController.playAtPosition(spec.sfxCast, groundCFrame.Position)

	table.insert(
		entry.threads,
		task.delay(0.20, function()
			if not entry.container.Parent then
				return
			end
			local rise = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			local fade = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			if column then
				column.Transparency = 0.22
				trackTween(entry, column, rise, {
					Size = Vector3.new(16.0, 4.6, 4.6),
					CFrame = groundCFrame
						* CFrame.new(0, 8.0, 0)
						* CFrame.Angles(0, 0, math.rad(90)),
				})
				trackTween(entry, column, fade, { Transparency = 1 })
			end
			if innerCore then
				innerCore.Transparency = 0.08
				trackTween(entry, innerCore, rise, {
					Size = Vector3.new(13.5, 2.2, 2.2),
					CFrame = groundCFrame
						* CFrame.new(0, 6.75, 0)
						* CFrame.Angles(0, 0, math.rad(90)),
				})
				trackTween(entry, innerCore, fade, { Transparency = 1 })
				local embers = attachEmbers(
					innerCore,
					spec.emitterRate,
					NumberRange.new(0.30, 0.50),
					NumberRange.new(6, 13)
				)
				embers:Emit(14)
			end
			if telegraphRing then
				trackTween(entry, telegraphRing, fade, { Transparency = 1 })
			end
			if smokeRing then
				smokeRing.Transparency = 0.55
				trackTween(
					entry,
					smokeRing,
					fade,
					{ Size = Vector3.new(0.25, 11.5, 11.5), Transparency = 1 }
				)
			end
			if spec.sfxImpact then
				SfxController.playAtPosition(spec.sfxImpact, groundCFrame.Position)
			end
		end)
	)
end

-- Auto-clears any active VFX owned by `character` when that character dies or leaves the DataModel.
function InfernoVfx.bindCharacterLifecycle(character: Model)
	local charConns: { RBXScriptConnection } = {}
	local function cleanup()
		for _, c in charConns do
			c:Disconnect()
			local idx = table.find(lifecycleConns, c)
			if idx then
				table.remove(lifecycleConns, idx)
			end
		end
		table.clear(charConns)
		InfernoVfx.clearOwner(character)
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local diedConn = humanoid.Died:Connect(cleanup)
		table.insert(charConns, diedConn)
		table.insert(lifecycleConns, diedConn)
	end
	local ancConn = character.AncestryChanged:Connect(function()
		if not character:IsDescendantOf(game) then
			cleanup()
		end
	end)
	table.insert(charConns, ancConn)
	table.insert(lifecycleConns, ancConn)
end

-- Immediately clear all active VFX belonging to a character/owner (e.g. death or reset).
function InfernoVfx.clearOwner(owner: Instance)
	local evictedIds = VfxBudget.clearOwner(tracker, owner)
	for _, id in evictedIds do
		destroyLiveEffect(id)
	end
end

-- Immediately clear all active VFX instances, lifecycle listeners, and reset counters.
function InfernoVfx.clearAll()
	for _, c in lifecycleConns do
		c:Disconnect()
	end
	table.clear(lifecycleConns)
	local allIds = VfxBudget.clearAll(tracker)
	for _, id in allIds do
		destroyLiveEffect(id)
	end
	for id in liveEffects do
		destroyLiveEffect(id)
	end
	if rootFolder then
		rootFolder:Destroy()
		rootFolder = nil
	end
end

function InfernoVfx.getActiveCounts(): (number, number)
	return VfxBudget.counts(tracker)
end

function InfernoVfx.applyManifest(manifest: { [string]: unknown }): (number, { string })
	return VfxBudget.applyManifest(tracker, manifest)
end

return InfernoVfx
