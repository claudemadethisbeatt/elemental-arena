--!strict
--[[
	What the Inferno Brawler's blows, dash and Awakening throw off:
	  playMeleeHit        four strokes, each larger than the last
	  playDashBurst       a chevron of torn air, two ribbons, a brief afterimage
	  playHitReact        needles for a light blow, spikes and a ring for a heavy one
	  playEmberBurst      a flare where a fist (or a landing) meets the ground
	  playAwakeningBurst  rings running out and a pillar of light
	  playImpactKick      flash, ring and dust under a heavy hit
	  playChargeWisp      wisps while the meter fills

	Enforces VfxBudget (MAX_ACTIVE_EFFECTS, MAX_ACTIVE_LIGHTS, per-effect part caps), tracked
	cancellable timers (zero Debris queue retention / leaks), 3D positional audio via
	SfxController.playAtPosition (so VFX destruction never clips sound tails), and instant
	per-owner / global teardown so zero orphan Instances survive death or reset.
	Presentation-only: zero collision, zero spatial queries, zero gameplay authority, zero remotes.
]]

local TweenService = game:GetService("TweenService")

local OwnerLook = require("./OwnerLook")
local SfxController = require("../Audio/SfxController")
local VfxBudget = require("./VfxBudget")
local VfxConfig = require("./VfxConfig")

type LiveEffect = {
	id: number,
	slot: VfxBudget.EffectSlot,
	container: Model,
	threads: { thread },
	tweens: { Tween },
	look: OwnerLook.Look, -- the owner's colours and opacity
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
local COLOR_PURE_WHITE = Color3.fromHex(VfxConfig.PALETTE.pureWhite)
local COLOR_AMBER = Color3.fromHex(VfxConfig.PALETTE.impactAmber)
local COLOR_SLIPSTREAM = Color3.fromHex(VfxConfig.PALETTE.slipstreamSlate)

local function isFiniteVec3(v: Vector3): boolean
	return v.X == v.X
		and v.Y == v.Y
		and v.Z == v.Z
		and math.abs(v.X) ~= math.huge
		and math.abs(v.Y) ~= math.huge
		and math.abs(v.Z) ~= math.huge
end

local function alignToDirection(origin: CFrame, direction: Vector3?): CFrame
	if
		typeof(direction) == "Vector3"
		and isFiniteVec3(direction)
		and direction.Magnitude > 1e-4
	then
		local unitDir = direction.Unit
		local up = if math.abs(unitDir:Dot(Vector3.yAxis)) > 0.98
			then Vector3.zAxis
			else Vector3.yAxis
		return CFrame.lookAt(origin.Position, origin.Position + unitDir, up)
	end
	return origin
end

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
	shape: Enum.PartType?,
	material: Enum.Material?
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
	part.Material = material or Enum.Material.Neon
	part.Color = entry.look.tint(color)
	part.Transparency = OwnerLook.fade(entry.look, transparency)
	part.Size = size
	part.CFrame = cframe
	if shape then
		part.Shape = shape
	end
	part.Parent = entry.container
	return part
end

-- The look of the effect a part belongs to, for what is hung on that part.
local looks: { [Instance]: OwnerLook.Look } = setmetatable({}, { __mode = "k" }) :: any

-- A sound of the effect, in its owner's voice.
local function playCue(entry: { look: OwnerLook.Look }, cue: string, at: Vector3)
	SfxController.playAtPosition(entry.look.cue(cue), at)
end

local function lookOf(part: Instance): OwnerLook.Look
	local container = part:FindFirstAncestorOfClass("Model")
	return (if container then looks[container] else nil) or OwnerLook.PLAIN
end

local function attachSparks(
	parent: BasePart,
	rate: number,
	lifetime: NumberRange,
	speed: NumberRange,
	colorStart: Color3?,
	colorEnd: Color3?
): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "EmberSparks"
	local sparkTex = VfxBudget.resolveAsset(tracker, "sparkTextureId")
	if sparkTex ~= "" then
		emitter.Texture = sparkTex
	end
	local look = lookOf(parent)
	emitter.Color = ColorSequence.new(
		look.tint(colorStart or COLOR_WHITE_HOT),
		look.tint(colorEnd or COLOR_CORE)
	)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, OwnerLook.fade(look, 0.1)),
		NumberSequenceKeypoint.new(0.6, OwnerLook.fade(look, 0.4)),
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
		look = OwnerLook.of(owner),
	}
	looks[container] = entry.look
	liveEffects[slot.id] = entry

	local effectId = slot.id
	table.insert(
		entry.threads,
		task.delay(lifetimeSeconds, function()
			destroyLiveEffect(effectId)
		end)
	)
	return entry, slot.hasLight
end

local function addBoundedLight(
	parent: BasePart,
	range: number,
	brightness: number,
	color: Color3?
): PointLight
	local light = Instance.new("PointLight")
	local look = lookOf(parent)
	light.Color = look.tint(color or COLOR_CORE)
	light.Range = range
	light.Brightness = brightness * look.opacity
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
	if typeof(goal.Color) == "Color3" then
		goal.Color = entry.look.tint(goal.Color)
	end
	local tween = TweenService:Create(instance, info, goal)
	table.insert(entry.tweens, tween)
	tween:Play()
	return tween
end

-- Melee Hit (combo stages 1-4 escalation):
--    Stage 1: crisp jab diagonal slash (3 parts)
--    Stage 2: wider mirrored cross slash + amber ray (4 parts)
--    Stage 3: horizontal 120-deg martial hook crescent + ember star (5 parts)
--    Stage 4: heavy finisher radial shock-ring + 3-axis star spikes + bounded light (6 parts)
function InfernoVfx.playMeleeHit(hitCFrame: CFrame, comboStage: number?, owner: Instance?)
	local stage = VfxBudget.clampComboStage(comboStage)
	local silhouetteKey = "MeleeHit" .. tostring(stage)
	local spec = VfxConfig.SILHOUETTES[silhouetteKey]
	local entry, allowLight =
		registerEffect(silhouetteKey, owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)
	local info =
		TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	if stage == 1 then
		for i = -1, 0 do
			local cf = hitCFrame
				* CFrame.new(i * 0.45 + 0.22, -i * 0.32 - 0.16, 0)
				* CFrame.Angles(0, 0, math.rad(34))
			local blade = makeFxPart(
				entry,
				"JabSlash_" .. (i + 2),
				Vector3.new(2.2, 0.14, 0.32),
				cf,
				if i == 0 then COLOR_PURE_WHITE else COLOR_AMBER,
				0.10
			)
			if blade then
				trackTween(entry, blade, info, {
					Size = Vector3.new(2.9, 0.06, 0.12),
					CFrame = cf * CFrame.new(0, 0, -0.55),
					Transparency = 1,
				})
			end
		end
		local core = makeFxPart(
			entry,
			"JabSnapCore",
			Vector3.new(0.65, 0.65, 0.65),
			hitCFrame * CFrame.Angles(math.rad(45), math.rad(45), 0),
			COLOR_PURE_WHITE,
			0.05
		)
		if core then
			local sp = attachSparks(
				core,
				0,
				NumberRange.new(0.12, 0.20),
				NumberRange.new(4, 9),
				COLOR_PURE_WHITE,
				COLOR_AMBER
			)
			sp:Emit(5)
			trackTween(
				entry,
				core,
				info,
				{ Size = Vector3.new(1.15, 1.15, 1.15), Transparency = 1 }
			)
		end
	elseif stage == 2 then
		for i = -1, 1 do
			local cf = hitCFrame
				* CFrame.new(i * 0.65, i * 0.35, -math.abs(i) * 0.15)
				* CFrame.Angles(0, math.rad(-i * 14), math.rad(-38))
			local blade = makeFxPart(
				entry,
				"CrossSlash_" .. (i + 2),
				Vector3.new(2.5, 0.16, 0.38),
				cf,
				if i == 0 then COLOR_WHITE_HOT else COLOR_GOLD,
				0.08
			)
			if blade then
				trackTween(entry, blade, info, {
					Size = Vector3.new(3.3, 0.07, 0.14),
					CFrame = cf * CFrame.new(0, 0, -0.75),
					Transparency = 1,
				})
			end
		end
		local ray = makeFxPart(
			entry,
			"CrossSparkRay",
			Vector3.new(2.8, 0.18, 0.18),
			hitCFrame * CFrame.Angles(0, 0, math.rad(52)),
			COLOR_PURE_WHITE,
			0.05
		)
		if ray then
			local sp = attachSparks(
				ray,
				0,
				NumberRange.new(0.14, 0.24),
				NumberRange.new(5, 11),
				COLOR_WHITE_HOT,
				COLOR_GOLD
			)
			sp:Emit(7)
			trackTween(entry, ray, info, { Size = Vector3.new(3.8, 0.06, 0.06), Transparency = 1 })
		end
	elseif stage == 3 then
		for i = 0, 3 do
			local angle = math.rad(-54 + i * 36)
			local radius = 2.1
			local cf = hitCFrame
				* CFrame.new(
					math.sin(angle) * radius,
					0.1 * (i - 1.5),
					-math.cos(angle) * radius + 1.6
				)
				* CFrame.Angles(0, -angle, math.rad(8))
			local arc = makeFxPart(
				entry,
				"HookArc_" .. (i + 1),
				Vector3.new(1.85, 0.22, 0.48),
				cf,
				if i % 2 == 0 then COLOR_CORE else COLOR_GOLD,
				0.10
			)
			if arc then
				trackTween(entry, arc, info, {
					CFrame = cf * CFrame.new(0, 0, -0.9),
					Size = Vector3.new(2.3, 0.08, 0.18),
					Transparency = 1,
				})
			end
		end
		local star = makeFxPart(
			entry,
			"HookImpactStar",
			Vector3.new(3.2, 0.20, 0.20),
			hitCFrame * CFrame.Angles(math.rad(12), math.rad(25), math.rad(-18)),
			COLOR_WHITE_HOT,
			0.04
		)
		if star then
			local sp = attachSparks(
				star,
				0,
				NumberRange.new(0.16, 0.28),
				NumberRange.new(6, 13),
				COLOR_WHITE_HOT,
				COLOR_CORE
			)
			sp:Emit(10)
			trackTween(entry, star, info, { Size = Vector3.new(4.4, 0.06, 0.06), Transparency = 1 })
		end
	else
		local ringCF = hitCFrame * CFrame.Angles(0, math.rad(90), 0)
		local shockRing = makeFxPart(
			entry,
			"FinisherShockRing",
			Vector3.new(0.22, 2.4, 2.4),
			ringCF,
			COLOR_GOLD,
			0.12,
			Enum.PartType.Cylinder
		)
		local outerRing = makeFxPart(
			entry,
			"FinisherPressureRing",
			Vector3.new(0.14, 3.2, 3.2),
			ringCF,
			COLOR_CRIMSON,
			0.25,
			Enum.PartType.Cylinder
		)
		if shockRing then
			trackTween(
				entry,
				shockRing,
				info,
				{ Size = Vector3.new(0.10, 7.2, 7.2), Transparency = 1 }
			)
		end
		if outerRing then
			trackTween(
				entry,
				outerRing,
				info,
				{ Size = Vector3.new(0.08, 8.6, 8.6), Transparency = 1 }
			)
		end

		for r = 0, 2 do
			local spike = makeFxPart(
				entry,
				"FinisherStar_" .. (r + 1),
				Vector3.new(4.2, 0.26, 0.26),
				hitCFrame * CFrame.Angles(math.rad(18 * r), math.rad(r * 60), math.rad(35 + r * 55)),
				if r == 0 then COLOR_WHITE_HOT else COLOR_CORE,
				0.04
			)
			if spike then
				trackTween(
					entry,
					spike,
					info,
					{ Size = Vector3.new(6.2, 0.08, 0.08), Transparency = 1 }
				)
			end
		end

		local core = makeFxPart(
			entry,
			"FinisherCore",
			Vector3.new(1.1, 1.1, 1.1),
			hitCFrame,
			COLOR_WHITE_HOT,
			0.02,
			Enum.PartType.Ball
		)
		if core then
			if allowLight then
				addBoundedLight(core, spec.lightRange, spec.lightBrightness, COLOR_CORE)
			end
			local sp = attachSparks(
				core,
				0,
				NumberRange.new(0.20, 0.36),
				NumberRange.new(8, 17),
				COLOR_WHITE_HOT,
				COLOR_CRIMSON
			)
			sp:Emit(18)
			trackTween(entry, core, info, { Size = Vector3.new(2.8, 2.8, 2.8), Transparency = 1 })
		end
	end

	playCue(entry, spec.sfxCast, hitCFrame.Position)
	if spec.sfxImpact then
		playCue(entry, spec.sfxImpact, hitCFrame.Position)
	end
end

-- Dash Burst: directional wind-shear chevron, twin slipstream ribbons & faint afterimage (6 parts).
function InfernoVfx.playDashBurst(originCFrame: CFrame, direction: Vector3?, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.DashBurst
	local dashCF = alignToDirection(originCFrame, direction)
	local entry =
		registerEffect("DashBurst", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)
	local info =
		TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	-- Entry wind-shear ring perpendicular to dash axis
	local windRing = makeFxPart(
		entry,
		"WindShearRing",
		Vector3.new(0.16, 3.2, 3.2),
		dashCF * CFrame.Angles(0, math.rad(90), 0),
		COLOR_SLIPSTREAM,
		0.55,
		Enum.PartType.Cylinder
	)
	if windRing then
		trackTween(entry, windRing, info, {
			Size = Vector3.new(0.08, 4.2, 4.2),
			CFrame = dashCF * CFrame.new(0, 0, 1.6) * CFrame.Angles(0, math.rad(90), 0),
			Transparency = 1,
		})
	end

	-- Swept-back directional chevron wings
	for _, side in { -1, 1 } do
		local wingCF = dashCF
			* CFrame.new(side * 1.05, -0.4, -0.6)
			* CFrame.Angles(0, math.rad(-side * 28), 0)
		local wing = makeFxPart(
			entry,
			if side < 0 then "ChevronWingL" else "ChevronWingR",
			Vector3.new(0.28, 0.16, 3.0),
			wingCF,
			COLOR_CORE,
			0.22
		)
		if wing then
			trackTween(entry, wing, info, {
				CFrame = wingCF * CFrame.new(side * 0.4, 0, 2.4),
				Size = Vector3.new(0.10, 0.08, 4.2),
				Transparency = 1,
			})
		end
	end

	-- Twin longitudinal slipstream speed-ribbons
	for _, side in { -1, 1 } do
		local streamCF = dashCF * CFrame.new(side * 1.45, 0.35, 1.2)
		local stream = makeFxPart(
			entry,
			if side < 0 then "SlipstreamL" else "SlipstreamR",
			Vector3.new(0.14, 0.14, 4.4),
			streamCF,
			COLOR_SLIPSTREAM,
			0.35
		)
		if stream then
			trackTween(entry, stream, info, {
				CFrame = streamCF * CFrame.new(0, 0, 3.2),
				Size = Vector3.new(0.06, 0.06, 6.4),
				Transparency = 1,
			})
		end
	end

	-- Brief translucent torso afterimage silhouette
	local ghost = makeFxPart(
		entry,
		"DashAfterimage",
		Vector3.new(1.9, 2.4, 0.95),
		dashCF * CFrame.new(0, 0.1, 0.4),
		COLOR_SLIPSTREAM,
		0.58,
		nil,
		Enum.Material.SmoothPlastic
	)
	if ghost then
		local sp = attachSparks(
			ghost,
			0,
			NumberRange.new(0.16, 0.28),
			NumberRange.new(4, 9),
			COLOR_PURE_WHITE,
			COLOR_SLIPSTREAM
		)
		sp:Emit(8)
		trackTween(entry, ghost, info, {
			CFrame = dashCF * CFrame.new(0, 0.1, 1.8),
			Transparency = 1,
		})
	end

	playCue(entry, spec.sfxCast, dashCF.Position)
end

-- Hit React: light asymmetric flinch needles (4 parts) vs heavy stagger spikes + ring (6 parts).
function InfernoVfx.playHitReact(targetCFrame: CFrame, isHeavy: boolean?, owner: Instance?)
	local heavy = isHeavy == true
	local silhouetteKey = if heavy then "HitReactHeavy" else "HitReactLight"
	local spec = VfxConfig.SILHOUETTES[silhouetteKey]
	local entry, allowLight =
		registerEffect(silhouetteKey, owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)
	local info =
		TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	if not heavy then
		for i = 1, 3 do
			local angle = math.rad(-35 + (i - 1) * 52)
			local needleCF = targetCFrame * CFrame.Angles(math.rad(12 * i), 0, angle)
			local needle = makeFxPart(
				entry,
				"FlinchNeedle_" .. i,
				Vector3.new(2.4, 0.14, 0.14),
				needleCF,
				if i == 2 then COLOR_PURE_WHITE else COLOR_AMBER,
				0.08
			)
			if needle then
				trackTween(
					entry,
					needle,
					info,
					{ Size = Vector3.new(3.4, 0.05, 0.05), Transparency = 1 }
				)
			end
		end
		local ring = makeFxPart(
			entry,
			"FlinchRing",
			Vector3.new(0.14, 1.4, 1.4),
			targetCFrame * CFrame.Angles(0, math.rad(90), 0),
			COLOR_PURE_WHITE,
			0.20,
			Enum.PartType.Cylinder
		)
		if ring then
			local sp = attachSparks(
				ring,
				0,
				NumberRange.new(0.10, 0.18),
				NumberRange.new(5, 10),
				COLOR_PURE_WHITE,
				COLOR_AMBER
			)
			sp:Emit(6)
			trackTween(entry, ring, info, { Size = Vector3.new(0.06, 3.2, 3.2), Transparency = 1 })
		end
	else
		for i = 1, 4 do
			local angle = math.rad(45 + (i - 1) * 90)
			local spikeCF = targetCFrame
				* CFrame.Angles(math.rad(if i % 2 == 0 then 22 else -22), 0, angle)
			local spike = makeFxPart(
				entry,
				"StaggerSpike_" .. i,
				Vector3.new(3.6, 0.24, 0.24),
				spikeCF,
				if i % 2 == 0 then COLOR_CRIMSON else COLOR_GOLD,
				0.05
			)
			if spike then
				trackTween(
					entry,
					spike,
					info,
					{ Size = Vector3.new(5.6, 0.08, 0.08), Transparency = 1 }
				)
			end
		end
		local ring = makeFxPart(
			entry,
			"StaggerShockRing",
			Vector3.new(0.20, 2.2, 2.2),
			targetCFrame * CFrame.Angles(math.rad(24), math.rad(90), 0),
			COLOR_CRIMSON,
			0.18,
			Enum.PartType.Cylinder
		)
		if ring then
			trackTween(entry, ring, info, { Size = Vector3.new(0.08, 6.4, 6.4), Transparency = 1 })
		end
		local core = makeFxPart(
			entry,
			"StaggerCore",
			Vector3.new(0.95, 0.95, 0.95),
			targetCFrame,
			COLOR_WHITE_HOT,
			0.04,
			Enum.PartType.Ball
		)
		if core then
			if allowLight then
				addBoundedLight(core, spec.lightRange, spec.lightBrightness, COLOR_CRIMSON)
			end
			local sp = attachSparks(
				core,
				0,
				NumberRange.new(0.18, 0.32),
				NumberRange.new(7, 15),
				COLOR_WHITE_HOT,
				COLOR_CRIMSON
			)
			sp:Emit(14)
			trackTween(entry, core, info, { Size = Vector3.new(2.3, 2.3, 2.3), Transparency = 1 })
		end
	end

	playCue(entry, spec.sfxCast, targetCFrame.Position)
end

-- The flare where something hot meets the ground (Vfx/DropBlastFx): it stands still, 3 parts of at most 4.
function InfernoVfx.playEmberBurst(origin: CFrame, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.EmberBurst
	local entry, allowLight =
		registerEffect("EmberBurst", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)

	local contact = origin * CFrame.new(0, 0, -3)

	local flare = makeFxPart(
		entry,
		"ContactFlare",
		Vector3.new(1.6, 1.6, 1.6),
		contact,
		COLOR_WHITE_HOT,
		0.05,
		Enum.PartType.Ball
	)
	local shell = makeFxPart(
		entry,
		"ContactShell",
		Vector3.new(2.6, 2.6, 2.6),
		contact,
		COLOR_CORE,
		0.35,
		Enum.PartType.Ball
	)
	local rim = makeFxPart(
		entry,
		"ContactRim",
		Vector3.new(0.14, 2.2, 2.2),
		contact * CFrame.Angles(0, math.rad(90), 0),
		COLOR_GOLD,
		0.2,
		Enum.PartType.Cylinder
	)
	local info = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if flare then
		attachSparks(
			flare,
			spec.emitterRate,
			NumberRange.new(0.18, 0.30),
			NumberRange.new(3, 7),
			COLOR_WHITE_HOT,
			COLOR_CORE
		)
		if allowLight then
			addBoundedLight(flare, spec.lightRange, spec.lightBrightness, COLOR_CORE)
		end
		trackTween(entry, flare, info, {
			Size = Vector3.new(3.4, 3.4, 3.4),
			Transparency = 1,
		})
	end
	if shell then
		trackTween(entry, shell, info, {
			Size = Vector3.new(5.2, 5.2, 5.2),
			Transparency = 1,
		})
	end
	if rim then
		trackTween(entry, rim, info, {
			Size = Vector3.new(0.08, 7, 7),
			Transparency = 1,
		})
	end

	playCue(entry, spec.sfxCast, origin.Position)
	if spec.sfxImpact then
		playCue(entry, spec.sfxImpact, contact.Position)
	end
end

-- Awakening Burst [G]: multi-ring expanding shockwaves + glowing aura pillar (8 parts <= 8).
function InfernoVfx.playAwakeningBurst(centerCFrame: CFrame, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.AwakeningBurst
	local entry, allowLight =
		registerEffect("AwakeningBurst", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)

	local expand = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local fade = TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	-- 3 concentric expanding shockwave rings at staggered heights (softened glare so HUD stays crisp)
	for i = 0, 2 do
		local ring = makeFxPart(
			entry,
			"AwakeningRing_" .. (i + 1),
			Vector3.new(0.24, 3.0 + i * 1.4, 3.0 + i * 1.4),
			centerCFrame * CFrame.new(0, 0.2 + i * 1.3, 0) * CFrame.Angles(0, 0, math.rad(90)),
			if i == 1 then COLOR_GOLD elseif i == 0 then COLOR_CORE else COLOR_CRIMSON,
			0.38,
			Enum.PartType.Cylinder
		)
		if ring then
			local targetSize = 16.0 + i * 4.5
			trackTween(entry, ring, expand, {
				Size = Vector3.new(0.14, targetSize, targetSize),
				CFrame = centerCFrame
					* CFrame.new(0, 0.4 + i * 2.2, 0)
					* CFrame.Angles(0, 0, math.rad(90)),
			})
			trackTween(entry, ring, fade, { Transparency = 1 })
		end
	end

	-- Central skyward transformation aura pillar
	local pillar = makeFxPart(
		entry,
		"AwakeningPillar",
		Vector3.new(2.0, 2.2, 2.2),
		centerCFrame * CFrame.new(0, 1.0, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_GOLD,
		0.34,
		Enum.PartType.Cylinder
	)
	if pillar then
		if allowLight then
			addBoundedLight(pillar, spec.lightRange, spec.lightBrightness, COLOR_GOLD)
		end
		attachSparks(
			pillar,
			spec.emitterRate,
			NumberRange.new(0.4, 0.75),
			NumberRange.new(8, 16),
			COLOR_PURE_WHITE,
			COLOR_CRIMSON
		):Emit(22)
		trackTween(entry, pillar, expand, {
			Size = Vector3.new(24.0, 5.2, 5.2),
			CFrame = centerCFrame * CFrame.new(0, 12.0, 0) * CFrame.Angles(0, 0, math.rad(90)),
		})
		trackTween(entry, pillar, fade, { Transparency = 1 })
	end

	-- 4 orbiting ember columns rising sharply around the fighter
	for k = 0, 3 do
		local a = math.rad(k * 90 + 45)
		local colCF = centerCFrame * CFrame.new(math.cos(a) * 4.2, 0.5, math.sin(a) * 4.2)
		local col = makeFxPart(
			entry,
			"EmberColumn_" .. (k + 1),
			Vector3.new(0.55, 1.5, 0.55),
			colCF,
			if k % 2 == 0 then COLOR_CORE else COLOR_GOLD,
			0.34
		)
		if col then
			trackTween(entry, col, expand, {
				Size = Vector3.new(0.35, 11.5, 0.35),
				CFrame = colCF * CFrame.new(0, 6.2, 0),
			})
			trackTween(entry, col, fade, { Transparency = 1 })
		end
	end
end

-- Heavy hit-confirm layer ("bass"): layered ON TOP of playMeleeHit / hit reacts, never instead of them.
-- White-hot core flash, sharp expanding ring facing the hit, ground dust ring and 4 debris chunks.
-- weight ~0.6 (light) .. 1.6 (finisher / low-health haymaker). 8 parts <= 8.
function InfernoVfx.playImpactKick(hitCFrame: CFrame, weight: number?, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.ImpactKick
	local w = math.clamp(weight or 1, 0.4, 1.8)
	local entry =
		registerEffect("ImpactKick", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)
	local quick = TweenInfo.new(0.16, Enum.EasingStyle.Exponential, Enum.EasingDirection.Out)
	local fade = TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local origin = hitCFrame.Position
	local ground = Vector3.new(origin.X, origin.Y - 2.8, origin.Z)

	local core = makeFxPart(
		entry,
		"KickCore",
		Vector3.new(0.6, 0.6, 0.6),
		CFrame.new(origin),
		COLOR_WHITE_HOT,
		0.05,
		Enum.PartType.Ball
	)
	if core then
		trackTween(entry, core, quick, { Size = Vector3.new(3.8, 3.8, 3.8) * w, Transparency = 1 })
	end

	-- ring faces along the hit direction (cylinder axis is local X, so turn it to local Z)
	local ringCF = hitCFrame.Rotation + origin
	local ring = makeFxPart(
		entry,
		"KickRing",
		Vector3.new(0.12, 1.6, 1.6),
		ringCF * CFrame.Angles(0, math.rad(90), 0),
		COLOR_CORE,
		0.15,
		Enum.PartType.Cylinder
	)
	if ring then
		trackTween(entry, ring, quick, { Size = Vector3.new(0.06, 9 * w, 9 * w) })
		trackTween(entry, ring, fade, { Transparency = 1 })
	end

	local dust = makeFxPart(
		entry,
		"KickDust",
		Vector3.new(0.2, 3, 3),
		CFrame.new(ground) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_SMOKE,
		0.5,
		Enum.PartType.Cylinder,
		Enum.Material.SmoothPlastic
	)
	if dust then
		trackTween(
			entry,
			dust,
			TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Size = Vector3.new(0.1, 13 * w, 13 * w),
			}
		)
		trackTween(entry, dust, fade, { Transparency = 1 })
	end

	for i = 1, 4 do
		local a = math.rad(i * 90 + 20 + (hitCFrame.Position.X * 13) % 40)
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local size = (0.25 + 0.12 * (i % 2)) * w
		local startCF = CFrame.new(ground + Vector3.new(0, 0.3, 0))
		local chunk = makeFxPart(
			entry,
			"KickDebris_" .. i,
			Vector3.new(size, size, size),
			startCF,
			if i % 2 == 0 then COLOR_CORE else COLOR_SMOKE,
			0.1,
			nil,
			Enum.Material.Slate
		)
		if chunk then
			local apex = startCF + dir * (2.4 * w) + Vector3.new(0, 1.6 * w, 0)
			trackTween(
				entry,
				chunk,
				TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					CFrame = apex * CFrame.Angles(i, i * 2, 0),
				}
			)
			table.insert(
				entry.threads,
				task.delay(0.14, function()
					if chunk.Parent then
						trackTween(
							entry,
							chunk,
							TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
							{
								CFrame = apex + dir * (1.2 * w) - Vector3.new(0, 2.0 * w, 0),
								Transparency = 1,
							}
						)
					end
				end)
			)
		end
	end
	playCue(entry, spec.sfxCast, origin)
end

-- 10) Charge Wisp: subtle ambient ember wisp while AwakeningMeter builds (silent, <= 2 parts).
function InfernoVfx.playChargeWisp(rootCFrame: CFrame, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.ChargeWisp
	local entry =
		registerEffect("ChargeWisp", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)
	local info =
		TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local angle = math.random() * math.pi * 2
	local wispCF = rootCFrame * CFrame.new(math.cos(angle) * 2.1, -1.0, math.sin(angle) * 2.1)
	local wisp = makeFxPart(
		entry,
		"HeatWisp",
		Vector3.new(0.28, 0.28, 0.28),
		wispCF,
		COLOR_GOLD,
		0.35,
		Enum.PartType.Ball
	)
	if wisp then
		trackTween(entry, wisp, info, {
			CFrame = wispCF * CFrame.new(0, 3.2, 0),
			Size = Vector3.new(0.08, 0.08, 0.08),
			Transparency = 1,
		})
	end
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

function InfernoVfx.applyManifest(manifest: { [string]: unknown }): (number, { string })
	return VfxBudget.applyManifest(tracker, manifest)
end

return InfernoVfx
