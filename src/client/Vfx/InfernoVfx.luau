--!strict
--[[
	Modular, cleanup-safe Combat & Inferno Brawler VFX builder with 8 distinct silhouettes:
	  Combat Core & Reactions:
	    1. playMeleeHit    — 4-stage combo escalation (jab slash -> cross -> hook arc -> heavy shock-star).
	    2. playBlockClang  — upright hollow hexagonal guard ward + tangential deflection sparks.
	    3. playDashBurst   — directional wind-shear chevron, twin slipstream ribbons & brief afterimage.
	    4. playSteamBurst  — expanding segmented vapor perimeter ring + high-transparency rising mist.
	    5. playHitReact    — light asymmetric flinch needles vs heavy crimson-gold stagger spikes.
	  Inferno Brawler Specials:
	    6. playEmberBurst  — close-range fist contact flare (no projectile).
	    7. playBrawlerRush — sweeping horizontal ring/arc trail with a clear readable boundary.
	    8. playFlameUpper  — grounded buildup ring -> vertical eruption column + short-linger embers.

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
local COLOR_GUARD_CYAN = Color3.fromHex(VfxConfig.PALETTE.guardCyan)
local COLOR_SLIPSTREAM = Color3.fromHex(VfxConfig.PALETTE.slipstreamSlate)
local COLOR_STEAM = Color3.fromHex(VfxConfig.PALETTE.steamMist)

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

local function attachSteamMist(parent: BasePart, rate: number): ParticleEmitter
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "SteamVaporMist"
	local smokeTex = VfxBudget.resolveAsset(tracker, "smokeTextureId")
	if smokeTex ~= "" then
		emitter.Texture = smokeTex
	end
	emitter.Color = ColorSequence.new(COLOR_STEAM, COLOR_PURE_WHITE)
	-- High transparency floor (>= 0.55) keeps upper-torso & head silhouettes readable inside Steam.
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.68),
		NumberSequenceKeypoint.new(0.35, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4),
		NumberSequenceKeypoint.new(1, 2.8),
	})
	emitter.Lifetime = NumberRange.new(0.45, 0.70)
	emitter.Rate = rate
	emitter.Speed = NumberRange.new(2.0, 4.2)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.SpreadAngle = Vector2.new(28, 28)
	emitter.LightEmission = 0.25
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

-- 1) Melee Hit (combo stages 1-4 escalation):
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

-- 2) Block Clang: upright hollow 6-bar hexagonal guard shield + tangential deflection sparks (7 parts).
function InfernoVfx.playBlockClang(guardCFrame: CFrame, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.BlockClang
	local entry, allowLight =
		registerEffect("BlockClang", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)
	local info =
		TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local hexRadius = 1.75
	for i = 0, 5 do
		local angle = math.rad(i * 60)
		local rimCF = guardCFrame
			* CFrame.new(math.cos(angle) * hexRadius, math.sin(angle) * hexRadius, 0)
			* CFrame.Angles(0, 0, angle + math.rad(90))
		local bar = makeFxPart(
			entry,
			"HexWard_" .. (i + 1),
			Vector3.new(1.95, 0.22, 0.22),
			rimCF,
			if i % 2 == 0 then COLOR_GUARD_CYAN else COLOR_PURE_WHITE,
			0.10
		)
		if bar then
			local outCF = guardCFrame
				* CFrame.new(
					math.cos(angle) * (hexRadius + 0.55),
					math.sin(angle) * (hexRadius + 0.55),
					-0.15
				)
				* CFrame.Angles(0, 0, angle + math.rad(90))
			trackTween(
				entry,
				bar,
				info,
				{ CFrame = outCF, Size = Vector3.new(2.3, 0.08, 0.08), Transparency = 1 }
			)
		end
	end

	local sparkNode = makeFxPart(
		entry,
		"GuardDeflectPoint",
		Vector3.new(0.75, 0.75, 0.35),
		guardCFrame * CFrame.Angles(0, 0, math.rad(45)),
		COLOR_PURE_WHITE,
		0.08
	)
	if sparkNode then
		if allowLight then
			addBoundedLight(sparkNode, spec.lightRange, spec.lightBrightness, COLOR_GUARD_CYAN)
		end
		local sp = attachSparks(
			sparkNode,
			0,
			NumberRange.new(0.14, 0.26),
			NumberRange.new(8, 16),
			COLOR_PURE_WHITE,
			COLOR_AMBER
		)
		sp.SpreadAngle = Vector2.new(80, 80)
		sp:Emit(14)
		trackTween(entry, sparkNode, info, { Size = Vector3.new(1.4, 1.4, 0.12), Transparency = 1 })
	end

	playCue(entry, spec.sfxCast, guardCFrame.Position)
end

-- 3) Dash Burst: directional wind-shear chevron, twin slipstream ribbons & faint afterimage (6 parts).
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
		COLOR_PURE_WHITE,
		0.32,
		Enum.PartType.Cylinder
	)
	if windRing then
		trackTween(entry, windRing, info, {
			Size = Vector3.new(0.08, 5.4, 5.4),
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
			COLOR_PURE_WHITE,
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

-- 4) Steam Burst: expanding vapor shock-ring + 6-bar perimeter zone + rising readable mist (8 parts).
function InfernoVfx.playSteamBurst(centerCFrame: CFrame, radius: number?, owner: Instance?)
	local spec = VfxConfig.SILHOUETTES.SteamBurst
	local zoneRadius = VfxBudget.clampRadius(radius, 8.0)
	local entry =
		registerEffect("SteamBurst", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)

	local expandInfo = TweenInfo.new(0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local fadeInfo =
		TweenInfo.new(spec.lifetimeSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	-- Pressurized inner flash disc + ground vapor shockwave ring
	local flashDisc = makeFxPart(
		entry,
		"VaporCoreDisc",
		Vector3.new(0.20, 2.6, 2.6),
		centerCFrame * CFrame.new(0, 0.18, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_PURE_WHITE,
		0.25,
		Enum.PartType.Cylinder
	)
	if flashDisc then
		local mist = attachSteamMist(flashDisc, spec.emitterRate)
		mist:Emit(16)
		trackTween(entry, flashDisc, expandInfo, {
			Size = Vector3.new(0.14, zoneRadius * 1.45, zoneRadius * 1.45),
			Transparency = 0.72,
		})
		trackTween(entry, flashDisc, fadeInfo, { Transparency = 1 })
	end

	local vaporWave = makeFxPart(
		entry,
		"VaporShockRing",
		Vector3.new(0.24, 3.2, 3.2),
		centerCFrame * CFrame.new(0, 0.14, 0) * CFrame.Angles(0, 0, math.rad(90)),
		COLOR_STEAM,
		0.32,
		Enum.PartType.Cylinder
	)
	if vaporWave then
		trackTween(entry, vaporWave, fadeInfo, {
			Size = Vector3.new(0.10, zoneRadius * 2.05, zoneRadius * 2.05),
			Transparency = 1,
		})
	end

	-- 6 alternating long/short ground perimeter bars marking the readable Steam boundary
	for seg = 0, 5 do
		local angle = math.rad(seg * 60)
		local isLong = seg % 2 == 0
		local startR = zoneRadius * 0.45
		local targetR = zoneRadius * 0.96
		local startCF = centerCFrame
			* CFrame.new(math.cos(angle) * startR, 0.16, math.sin(angle) * startR)
			* CFrame.Angles(0, -angle + math.rad(90), 0)
		local targetCF = centerCFrame
			* CFrame.new(math.cos(angle) * targetR, 0.16, math.sin(angle) * targetR)
			* CFrame.Angles(0, -angle + math.rad(90), 0)

		local bar = makeFxPart(
			entry,
			"SteamRim_" .. (seg + 1),
			Vector3.new(if isLong then 3.8 else 1.6, 0.18, 0.32),
			startCF,
			if isLong then COLOR_STEAM else COLOR_PURE_WHITE,
			0.22
		)
		if bar then
			trackTween(entry, bar, expandInfo, { CFrame = targetCF })
			trackTween(entry, bar, fadeInfo, { Transparency = 1 })
		end
	end

	playCue(entry, spec.sfxCast, centerCFrame.Position)
end

-- 5) Hit React: light asymmetric flinch needles (4 parts) vs heavy stagger spikes + ring (6 parts).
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

-- 6) Fire 1 (Ignition Fist / Lv50+ Solar Fist): close-range contact flare, NO projectile (3 parts <= 4).
--    The wind-up and the radial contact eruption live in InfernoMoves; this is only the static flare that
--    marks the fist's contact point, so nothing here ever travels away from the fighter.
function InfernoVfx.playEmberBurst(
	origin: CFrame,
	_range: number?,
	owner: Instance?,
	evolved: boolean?
)
	local isEvolved = evolved == true
	local spec = VfxConfig.SILHOUETTES.EmberBurst
	local entry, allowLight =
		registerEffect("EmberBurst", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)

	local scaleMult = if isEvolved then 1.32 else 1.0
	local coreColor = if isEvolved then COLOR_PURE_WHITE else COLOR_WHITE_HOT
	local sheathColor = if isEvolved then COLOR_CRIMSON else COLOR_CORE
	local tipColor = if isEvolved then COLOR_WHITE_HOT else COLOR_GOLD
	local contact = origin * CFrame.new(0, 0, -3)

	local flare = makeFxPart(
		entry,
		"ContactFlare",
		Vector3.new(1.6 * scaleMult, 1.6 * scaleMult, 1.6 * scaleMult),
		contact,
		coreColor,
		0.05,
		Enum.PartType.Ball
	)
	local shell = makeFxPart(
		entry,
		"ContactShell",
		Vector3.new(2.6 * scaleMult, 2.6 * scaleMult, 2.6 * scaleMult),
		contact,
		sheathColor,
		0.35,
		Enum.PartType.Ball
	)
	local rim = makeFxPart(
		entry,
		"ContactRim",
		Vector3.new(0.14, 2.2 * scaleMult, 2.2 * scaleMult),
		contact * CFrame.Angles(0, math.rad(90), 0),
		tipColor,
		0.2,
		Enum.PartType.Cylinder
	)
	local info = TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if flare then
		attachSparks(
			flare,
			spec.emitterRate,
			NumberRange.new(0.18, 0.30),
			NumberRange.new(3, if isEvolved then 10 else 7),
			coreColor,
			sheathColor
		)
		if allowLight then
			addBoundedLight(
				flare,
				if isEvolved then spec.lightRange + 4 else spec.lightRange,
				if isEvolved then spec.lightBrightness + 0.5 else spec.lightBrightness,
				sheathColor
			)
		end
		trackTween(entry, flare, info, {
			Size = Vector3.new(3.4 * scaleMult, 3.4 * scaleMult, 3.4 * scaleMult),
			Transparency = 1,
		})
	end
	if shell then
		trackTween(entry, shell, info, {
			Size = Vector3.new(5.2 * scaleMult, 5.2 * scaleMult, 5.2 * scaleMult),
			Transparency = 1,
		})
	end
	if rim then
		trackTween(entry, rim, info, {
			Size = Vector3.new(0.08, 7 * scaleMult, 7 * scaleMult),
			Transparency = 1,
		})
	end

	local castCue = if isEvolved then "EvolvedFireCast" else spec.sfxCast
	playCue(entry, castCue, origin.Position)
	local impactCue = if isEvolved then "EvolvedFireImpact" else spec.sfxImpact
	if impactCue then
		playCue(entry, impactCue, contact.Position)
	end
end

-- 7) Fire 2 (Brawler Rush / Lv50+ Cataclysm Stride): sweeping horizontal arc/ring trail (7 parts <= 7).
function InfernoVfx.playBrawlerRush(
	rootCFrame: CFrame,
	radius: number?,
	owner: Instance?,
	evolved: boolean?
)
	local isEvolved = evolved == true
	local spec = VfxConfig.SILHOUETTES.BrawlerRush
	local sweepRadius = VfxBudget.clampRadius(radius, if isEvolved then 9.2 else 7.5)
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
		local segColor = if isEvolved
			then (if i % 2 == 0 then COLOR_CRIMSON else COLOR_WHITE_HOT)
			else (if i % 2 == 0 then COLOR_CORE else COLOR_CRIMSON)
		local seg = makeFxPart(
			entry,
			"SweepArc_" .. (i + 1),
			Vector3.new(if isEvolved then 3.9 else 3.2, if isEvolved then 0.45 else 0.35, 0.75),
			rootCFrame * localOffset,
			segColor,
			0.16
		)
		if seg then
			if i == 2 then
				attachSparks(
					seg,
					spec.emitterRate,
					NumberRange.new(0.20, 0.32),
					NumberRange.new(2, if isEvolved then 9 else 6),
					COLOR_WHITE_HOT,
					if isEvolved then COLOR_CRIMSON else COLOR_CORE
				)
				if allowLight then
					addBoundedLight(
						seg,
						if isEvolved then spec.lightRange + 3 else spec.lightRange,
						if isEvolved then spec.lightBrightness + 0.4 else spec.lightBrightness,
						if isEvolved then COLOR_CRIMSON else COLOR_CORE
					)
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
				{ CFrame = expanded, Transparency = 1, Size = Vector3.new(4.2, 0.15, 0.35) }
			)
		end
	end

	-- Inner gold/white-hot crest ring to sharpen readable outer boundary
	local crest = makeFxPart(
		entry,
		"BoundaryCrest",
		Vector3.new(0.16, sweepRadius * 1.65, sweepRadius * 1.65),
		rootCFrame * CFrame.new(0, -1.35, 0) * CFrame.Angles(0, 0, math.rad(90)),
		if isEvolved then COLOR_WHITE_HOT else COLOR_GOLD,
		0.55,
		Enum.PartType.Cylinder
	)
	if crest then
		trackTween(
			entry,
			crest,
			info,
			{ Size = Vector3.new(0.12, sweepRadius * 2.25, sweepRadius * 2.25), Transparency = 1 }
		)
	end

	playCue(entry, if isEvolved then "EvolvedRushCast" else spec.sfxCast, rootCFrame.Position)
end

-- 8) Fire 3 (Infernal Roar / Lv50+ Supernova Roar): buildup ring -> vertical eruption column (4 parts <= 8).
function InfernoVfx.playFlameUpper(groundCFrame: CFrame, owner: Instance?, evolved: boolean?)
	local isEvolved = evolved == true
	local spec = VfxConfig.SILHOUETTES.FlameUpper
	local entry, allowLight =
		registerEffect("FlameUpper", owner, spec.lifetimeSeconds, spec.usesLight, spec.maxParts)

	-- Phase 1: Grounded buildup ring (telegraphs the roar/eruption clearly before peak)
	local telegraphRing = makeFxPart(
		entry,
		"BuildupRing",
		Vector3.new(0.18, 4.0, 4.0),
		groundCFrame * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)),
		if isEvolved then COLOR_GOLD else COLOR_CRIMSON,
		0.32,
		Enum.PartType.Cylinder
	)
	if telegraphRing then
		trackTween(
			entry,
			telegraphRing,
			TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				Size = Vector3.new(
					0.20,
					if isEvolved then 13.0 else 9.5,
					if isEvolved then 13.0 else 9.5
				),
				Color = if isEvolved then COLOR_WHITE_HOT else COLOR_GOLD,
				Transparency = 0.22,
			}
		)
	end

	-- Phase 2: Vertical eruption column + rising ember crown
	local column = makeFxPart(
		entry,
		"EruptionColumn",
		Vector3.new(1.2, 2.2, 2.2),
		groundCFrame * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
		if isEvolved then COLOR_CRIMSON else COLOR_CORE,
		1,
		Enum.PartType.Cylinder
	)
	local innerCore = makeFxPart(
		entry,
		"EruptionCore",
		Vector3.new(0.8, 1.4, 1.4),
		groundCFrame * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.rad(90)),
		if isEvolved then COLOR_PURE_WHITE else COLOR_WHITE_HOT,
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
		Enum.PartType.Cylinder,
		Enum.Material.SmoothPlastic
	)

	if allowLight and column then
		addBoundedLight(
			column,
			if isEvolved then spec.lightRange + 4 else spec.lightRange,
			if isEvolved then spec.lightBrightness + 0.5 else spec.lightBrightness,
			if isEvolved then COLOR_CRIMSON else COLOR_CORE
		)
	end
	local castCue = if isEvolved then "EvolvedRoarCast" else spec.sfxCast
	local impactCue = if isEvolved then "EvolvedRoarImpact" else spec.sfxImpact
	playCue(entry, castCue, groundCFrame.Position)

	table.insert(
		entry.threads,
		task.delay(0.20, function()
			if not entry.container.Parent then
				return
			end
			local rise = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
			local fade = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			if column then
				column.Transparency = 0.20
				trackTween(entry, column, rise, {
					Size = Vector3.new(
						if isEvolved then 20.0 else 16.0,
						if isEvolved then 5.8 else 4.6,
						if isEvolved then 5.8 else 4.6
					),
					CFrame = groundCFrame
						* CFrame.new(0, if isEvolved then 10.0 else 8.0, 0)
						* CFrame.Angles(0, 0, math.rad(90)),
				})
				trackTween(entry, column, fade, { Transparency = 1 })
			end
			if innerCore then
				innerCore.Transparency = 0.06
				trackTween(entry, innerCore, rise, {
					Size = Vector3.new(
						if isEvolved then 17.5 else 13.5,
						if isEvolved then 2.8 else 2.2,
						if isEvolved then 2.8 else 2.2
					),
					CFrame = groundCFrame
						* CFrame.new(0, if isEvolved then 8.75 else 6.75, 0)
						* CFrame.Angles(0, 0, math.rad(90)),
				})
				trackTween(entry, innerCore, fade, { Transparency = 1 })
				local embers = attachSparks(
					innerCore,
					spec.emitterRate,
					NumberRange.new(0.30, 0.50),
					NumberRange.new(6, if isEvolved then 17 else 13),
					COLOR_WHITE_HOT,
					if isEvolved then COLOR_CRIMSON else COLOR_CORE
				)
				embers:Emit(if isEvolved then 18 else 14)
			end
			if telegraphRing then
				trackTween(entry, telegraphRing, fade, { Transparency = 1 })
			end
			if smokeRing then
				smokeRing.Transparency = 0.52
				trackTween(entry, smokeRing, fade, {
					Size = Vector3.new(
						0.25,
						if isEvolved then 15.0 else 11.5,
						if isEvolved then 15.0 else 11.5
					),
					Transparency = 1,
				})
			end
			if impactCue then
				playCue(entry, impactCue, groundCFrame.Position)
			end
		end)
	)
end

-- 9) Awakening Burst [G]: multi-ring expanding shockwaves + glowing aura pillar (8 parts <= 8).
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

function InfernoVfx.getActiveCounts(): (number, number)
	return VfxBudget.counts(tracker)
end

function InfernoVfx.applyManifest(manifest: { [string]: unknown }): (number, { string })
	return VfxBudget.applyManifest(tracker, manifest)
end

return InfernoVfx
