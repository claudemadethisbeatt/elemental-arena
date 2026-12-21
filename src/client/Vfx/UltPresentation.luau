--!strict
--[[
	Presentation for ultimates: sky-piercing beam, rising spiral rings, ground crater and shockwaves,
	camera shake (felt in the menu too), the level-scaling environment, and shock-reaction poses.

	Purely visual: the server stays the authority on damage, cooldowns and who is hit. Other players'
	casts arrive as character attributes the server should publish when an ult fires:
	    UltCastSeq   number, incremented per cast (the change is the trigger)
	    UltWeight    "Light" | "Heavy"
	    CasterLevel  number (missing -> level 1)
	    ClassId      string, key of Config/Classes (missing -> InfernoBrawler)
	The local player's own cast calls castLocal() for zero-latency feedback; the matching attribute change
	from the server inside DEDUPE_SECONDS is ignored so it never plays twice.

	Heavy ults are multi-stage (charge, release, sustain, aftershock); Light ults are one short burst.
	Everything created here lives in one folder, is tracked per cast, and is destroyed on end, caster
	death or clearAll().
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local ShockWave = require(ReplicatedStorage.Shared.ShockWave)
local UltRules = require(ReplicatedStorage.Shared.UltRules)

local CameraFx = require("./CameraFx")
local DomainEnvironment = require("./DomainEnvironment")
local GroundFx = require("./GroundFx")
local LightningFx = require("./LightningFx")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local SfxController = require("../Audio/SfxController")

export type CastParams = {
	caster: Model?,
	origin: CFrame, -- ground position and facing of the caster
	weight: UltRules.Weight,
	level: number?,
	classId: string?,
	paletteId: string?,
}

type EmitterSpec = {
	name: string,
	from: Color3,
	to: Color3,
	size: number,
	glow: number,
	speed: NumberRange,
	rate: number,
}

local DEDUPE_SECONDS = 2.0
local COLOR_PALETTES: { [string]: { core: string, glow: string, accent: string } } = {
	Solar = { core = "FFF6D0", glow = "FFC933", accent = "FF7A00" },
	Voidlight = { core = "F4E9FF", glow = "A66BFF", accent = "2A0F5E" },
}

local UltPresentation = {}

type Cast = {
	container: Folder,
	tweens: { Tween },
	threads: { thread },
	caster: Model?,
	envId: number?,
}

local rootFolder: Folder? = nil
local casts: { Cast } = {}
local connections: { RBXScriptConnection } = {}
local lastLocalCastAt = -math.huge
local shockToken = 0
-- caster character -> the DomainEnvironment effect its last cast started (weak: dead characters vanish)
local envByCaster: { [Model]: { id: number, startedAt: number, seconds: number } } = setmetatable(
	{},
	{ __mode = "k" }
) :: any

local function folder(): Folder
	if rootFolder and rootFolder.Parent then
		return rootFolder
	end
	local f = Instance.new("Folder")
	f.Name = "ElementalUltFx"
	f.Parent = workspace
	rootFolder = f
	return f
end

local function destroyCast(cast: Cast)
	for _, th in cast.threads do
		pcall(task.cancel, th)
	end
	for _, tw in cast.tweens do
		pcall(function()
			tw:Cancel()
		end)
	end
	table.clear(cast.threads)
	table.clear(cast.tweens)
	if cast.envId then
		DomainEnvironment.finish(cast.envId)
		cast.envId = nil
	end
	if cast.container.Parent then
		cast.container:Destroy()
	end
	local idx = table.find(casts, cast)
	if idx then
		table.remove(casts, idx)
	end
end

local function part(
	cast: Cast,
	name: string,
	shape: Enum.PartType,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	transparency: number,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = material or Enum.Material.Neon
	p.Shape = shape
	p.Color = color
	p.Transparency = transparency
	p.Size = size
	p.CFrame = cf
	p.Parent = cast.container
	return p
end

local function tween(
	cast: Cast,
	instance: Instance,
	seconds: number,
	style: Enum.EasingStyle,
	props: { [string]: any }
)
	local tw = TweenService:Create(
		instance,
		TweenInfo.new(seconds, style, Enum.EasingDirection.Out),
		props
	)
	table.insert(cast.tweens, tw)
	tw:Play()
end

local function after(cast: Cast, seconds: number, fn: () -> ())
	table.insert(cast.threads, task.delay(seconds, fn))
end

local function palette(params: CastParams): (Color3, Color3, Color3)
	local class = Classes[params.classId or "InfernoBrawler"] or Classes.InfernoBrawler
	local colors = COLOR_PALETTES[params.paletteId or ""] or class.palette
	return Color3.fromHex(colors.core), Color3.fromHex(colors.glow), Color3.fromHex(colors.accent)
end

-- A ring lying flat on the ground (cylinder axis is local X, so rotate it onto Y).
local function flatRing(
	cast: Cast,
	name: string,
	ground: Vector3,
	diameter: number,
	color: Color3,
	transparency: number
): Part
	return part(
		cast,
		name,
		Enum.PartType.Cylinder,
		Vector3.new(0.3, diameter, diameter),
		CFrame.new(ground + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		transparency
	)
end

local function shockwave(
	cast: Cast,
	ground: Vector3,
	color: Color3,
	toDiameter: number,
	seconds: number,
	name: string
)
	local ring = flatRing(cast, name, ground, 4, color, 0.25)
	tween(
		cast,
		ring,
		seconds,
		Enum.EasingStyle.Exponential,
		{ Size = Vector3.new(0.2, toDiameter, toDiameter), Transparency = 1 }
	)
end

local function referencePosition(): Vector3?
	local cam = workspace.CurrentCamera
	local character = Players.LocalPlayer and Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		cam
		and (cam.CameraType == Enum.CameraType.Scriptable or not (root and root:IsA("BasePart")))
	then
		return cam.CFrame.Position
	end
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function localLevel(): number
	return PlayerLevel.get(Players.LocalPlayer)
end

-- While braced or sliding the fighter's feet are planted: WalkSpeed is cut so inertia does not carry them
-- out of the pose, then restored (never below what it was before the FIRST shock of an overlap).
-- WalkThrough keeps most of the speed so a Lv250+ fighter visibly power-walks through the blast.
local SHOCK_WALK_SPEED: { [string]: number } =
	{ Slide = 3, Brace = 4, Resist = 7, WalkThrough = 11 }
local walkLock: { humanoid: Humanoid, original: number, applied: number }? = nil

local function releaseWalkLock()
	local lock = walkLock
	walkLock = nil
	if lock and lock.humanoid.Parent and lock.humanoid.WalkSpeed == lock.applied then
		lock.humanoid.WalkSpeed = lock.original
	end
end

local function lockWalk(humanoid: Humanoid, kind: string)
	local original = humanoid.WalkSpeed
	if walkLock and walkLock.humanoid == humanoid then
		original = walkLock.original
	end
	local applied = math.min(original, SHOCK_WALK_SPEED[kind] or original)
	humanoid.WalkSpeed = applied
	walkLock = { humanoid = humanoid, original = original, applied = applied }
end

-- The SERVER decides who a shockwave hits and how (Shared.ShockWave / ShockReaction by level) and tells
-- the victim with ShockHit. The victim's client owns its own physics, so it applies the push (clamped
-- again here) and plays the matching foot-planted pose.
local function onShockHit(payload: unknown)
	if type(payload) ~= "table" then
		return
	end
	local data = payload :: { [string]: unknown }
	local kind = data.kind
	if kind ~= "Slide" and kind ~= "Brace" and kind ~= "Resist" and kind ~= "WalkThrough" then
		return
	end
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 then
		return
	end
	local function num(value: unknown): number
		return if type(value) == "number" then value else 0
	end
	local vx, vy, vz = ShockWave.clampVelocity(num(data.vx), num(data.vy), num(data.vz))
	if vx ~= 0 or vz ~= 0 then
		local current = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(vx, current.Y + vy, vz)
	end
	shockToken += 1
	local token = shockToken
	ProceduralAnimator.playShock(kind)
	lockWalk(humanoid, kind)
	task.delay(math.clamp(num(data.seconds), 0.3, 6), function()
		if token == shockToken then
			ProceduralAnimator.stopShock()
			releaseWalkLock()
		end
	end)
end

function UltPresentation.cast(params: CastParams)
	local weight: UltRules.Weight = params.weight
	local plan = UltRules.plan(weight, params.level)
	local level = plan.level
	local heavy = weight == "Heavy"
	local tier: UltRules.Tier = plan.tier
	local strength = plan.strength
	local core, glow, accent = palette(params)
	local origin = params.origin
	local ground = Vector3.new(origin.Position.X, origin.Position.Y - 2.9, origin.Position.Z)
	local up = Vector3.new(0, 1, 0)

	local cast: Cast = {
		container = Instance.new("Folder"),
		tweens = {},
		threads = {},
		caster = params.caster,
		envId = nil,
	}
	cast.container.Name = "UltCast"
	cast.container.Parent = folder()
	table.insert(casts, cast)

	-- the caster dying must end everything this cast made
	local caster = params.caster
	local humanoid = caster and caster:FindFirstChildOfClass("Humanoid")
	local diedConn: RBXScriptConnection? = nil
	if humanoid then
		diedConn = humanoid.Died:Connect(function()
			if diedConn then
				diedConn:Disconnect()
			end
			destroyCast(cast)
		end)
	end

	local t = (level - 1) / (UltRules.MAX_LEVEL - 1)
	local chargeTime = UltRules.chargeSeconds(weight)
	local domain = tier == "Domain"
	-- Domain: the beam is taller, fatter and lasts longer so it reads as splitting the red sky
	local height = if domain then 900 elseif heavy then 520 else 150
	local width = (if heavy then 3.2 else 1.6) * (1 + 0.6 * t) * (if domain then 1.5 else 1)
	-- A Heavy beam stands until BEAM_STOP_SECONDS after the cast (one second after the cutscene ends), then
	-- shuts off over BEAM_FADE_SECONDS; it never runs for the whole Awakening.
	local hold = UltRules.beamHoldSeconds(weight, tier)
	local beamFade = if heavy then UltRules.BEAM_FADE_SECONDS else 0.9
	local radius = plan.radius

	-- Environment first so the sky starts shifting while the charge gathers
	local env: DomainEnvironment.BeginParams = {
		tier = tier,
		center = ground,
		radius = radius,
		duration = plan.duration,
		-- the Domain sky stays fully red for the whole Awakening (plan.duration = AWAKENED_SECONDS), then fades
		holdFull = domain,
		strength = strength,
		caster = params.caster,
	}
	cast.envId = DomainEnvironment.begin(env)
	if params.caster and cast.envId then
		envByCaster[params.caster] =
			{ id = cast.envId, startedAt = os.clock(), seconds = plan.duration }
	end

	-- Stage 1: charge. Contracting rings pull in, a low shake builds.
	local rings = if heavy then 3 else 1
	for i = 1, rings do
		after(cast, (i - 1) * 0.14, function()
			local ring = flatRing(cast, "ChargeRing" .. i, ground, 30 + i * 6, glow, 0.7)
			tween(
				cast,
				ring,
				chargeTime,
				Enum.EasingStyle.Quad,
				{ Size = Vector3.new(0.2, 3, 3), Transparency = 0.1 }
			)
		end)
	end
	local pos = referencePosition()
	local distance = if pos then (pos - ground).Magnitude else 0
	local shake = UltRules.shakeIntensity(weight, level, distance)
	if shake > 0.02 then
		CameraFx.shake(shake * 0.35, chargeTime + 0.2)
	end

	-- Stage 2: release. The beam erupts upward, flash, crater, first shockwave, heavy camera hit.
	after(cast, chargeTime, function()
		-- scorch and glowing fissures where the blast detonates (auto-cleaned, capped in GroundFx)
		GroundFx.crack(ground, if heavy then 2.6 else 1.4, glow)
		if domain then
			-- Level 250+: golden-yellow lightning crackles up the blood-red beam for as long as it burns
			for k = 0, math.floor(hold / 0.18) do
				after(cast, k * 0.18, function()
					LightningFx.column(ground, math.min(height, 320), width * 2.2, 3)
				end)
			end
		end
		local mid = CFrame.new(ground + up * (height / 2)) * CFrame.Angles(0, 0, math.rad(90))
		local low = CFrame.new(ground + up * 4) * CFrame.Angles(0, 0, math.rad(90))
		local beamCore = part(
			cast,
			"BeamCore",
			Enum.PartType.Cylinder,
			Vector3.new(8, width, width),
			low,
			core,
			0
		)
		local sleeve = part(
			cast,
			"BeamSleeve",
			Enum.PartType.Cylinder,
			Vector3.new(8, width * 2.8, width * 2.8),
			low,
			glow,
			0.55
		)
		tween(
			cast,
			beamCore,
			0.22,
			Enum.EasingStyle.Exponential,
			{ Size = Vector3.new(height, width, width), CFrame = mid }
		)
		tween(
			cast,
			sleeve,
			0.3,
			Enum.EasingStyle.Exponential,
			{ Size = Vector3.new(height, width * 2.8, width * 2.8), CFrame = mid }
		)

		-- turbulent sleeve: slow counter-rotation plus pulsing width
		local outer = part(
			cast,
			"BeamTurbulence",
			Enum.PartType.Cylinder,
			Vector3.new(height, width * 4.4, width * 4.4),
			mid,
			accent,
			0.82
		)
		tween(
			cast,
			outer,
			hold,
			Enum.EasingStyle.Sine,
			{ Size = Vector3.new(height, width * 5.6, width * 5.6) }
		)

		local flash = part(
			cast,
			"ReleaseFlash",
			Enum.PartType.Ball,
			Vector3.new(4, 4, 4),
			CFrame.new(ground + up * 3),
			core,
			0.05
		)
		tween(
			cast,
			flash,
			0.35,
			Enum.EasingStyle.Exponential,
			{ Size = Vector3.new(width * 8, width * 8, width * 8), Transparency = 1 }
		)

		-- crater: dark scorched disc plus a bright rim that cools
		local crater = part(
			cast,
			"Crater",
			Enum.PartType.Cylinder,
			Vector3.new(0.1, 6, 6),
			CFrame.new(ground + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(20, 12, 10),
			0.2,
			Enum.Material.Slate
		)
		tween(
			cast,
			crater,
			0.5,
			Enum.EasingStyle.Exponential,
			{ Size = Vector3.new(0.1, width * 7, width * 7) }
		)
		local rim = flatRing(cast, "CraterRim", ground, 6, accent, 0.1)
		tween(
			cast,
			rim,
			hold,
			Enum.EasingStyle.Quad,
			{ Size = Vector3.new(0.3, width * 8, width * 8), Transparency = 0.8 }
		)

		shockwave(cast, ground, core, 60 + 90 * t + (if heavy then 40 else 0), 0.8, "Shockwave1")
		if heavy then
			after(cast, 0.12, function()
				shockwave(cast, ground, glow, 100 + 130 * t, 1.1, "Shockwave2")
			end)
		end

		-- spiral rings climbing the beam
		local spirals = if heavy then 6 else 2
		for i = 1, spirals do
			after(cast, i * 0.12, function()
				local startCF = CFrame.new(ground + up * 6) * CFrame.Angles(0, 0, math.rad(90))
				local ring = part(
					cast,
					"Spiral" .. i,
					Enum.PartType.Cylinder,
					Vector3.new(0.35, width * 3, width * 3),
					startCF,
					glow,
					0.3
				)
				local spin = CFrame.Angles(math.rad(180 + i * 30), 0, 0)
				tween(cast, ring, 1.3, Enum.EasingStyle.Quad, {
					CFrame = CFrame.new(ground + up * (height * 0.7))
						* CFrame.Angles(0, 0, math.rad(90))
						* spin,
					Size = Vector3.new(0.35, width * 6.5, width * 6.5),
					Transparency = 1,
				})
			end)
		end

		-- upward ember/ash column rising out of the crater for as long as the beam stands
		local column = part(
			cast,
			"EmberColumn",
			Enum.PartType.Block,
			Vector3.new(width * 2.5, 1, width * 2.5),
			CFrame.new(ground + Vector3.new(0, 1, 0)),
			accent,
			1
		)
		local emitters: { EmitterSpec } = {
			{
				name = "Embers",
				from = core,
				to = glow,
				size = 0.7,
				glow = 0.9,
				speed = NumberRange.new(55, 95),
				rate = if heavy then 90 else 30,
			},
			{
				name = "Ash",
				from = Color3.fromRGB(70, 60, 58),
				to = Color3.fromRGB(28, 24, 24),
				size = 1.4,
				glow = 0.15,
				speed = NumberRange.new(30, 60),
				rate = if heavy then 50 else 12,
			},
		}
		for _, spec in emitters do
			local e = Instance.new("ParticleEmitter")
			e.Name = spec.name
			e.Color = ColorSequence.new(spec.from, spec.to)
			e.Size = NumberSequence.new(spec.size, spec.size * 0.3)
			e.LightEmission = spec.glow
			e.Lifetime = NumberRange.new(2.2, 3.6)
			e.Speed = spec.speed
			e.EmissionDirection = Enum.NormalId.Top
			e.SpreadAngle = Vector2.new(9, 9)
			e.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(0.7, 0.5),
				NumberSequenceKeypoint.new(1, 1),
			})
			e.Rate = spec.rate
			e.Parent = column
			after(cast, hold, function()
				e.Rate = 0
			end)
		end

		-- camera: heavy impact kick now, then a sustained low rumble for as long as the beam stands
		if shake > 0.02 then
			CameraFx.impact(math.clamp(shake, 0.3, 1.8))
			CameraFx.shake(shake, math.max(UltRules.shakeSeconds(weight), hold + 0.6))
			for i = 1, math.floor(hold / 0.5) do
				after(cast, i * 0.5, function()
					CameraFx.shake(shake * 0.5, 0.7)
				end)
			end
		end
		SfxController.playAtPosition("UltRumble", ground)
		SfxController.playAtPosition("ImpactBass", ground)

		-- Stage 4: aftershock (heavy only), then fade
		if heavy then
			after(cast, hold * 0.45, function()
				shockwave(cast, ground, accent, 140 + 160 * t, 1.4, "Aftershock")
				if shake > 0.02 then
					CameraFx.shake(shake * 0.5, 1.2)
				end
			end)
		end
		after(cast, hold, function()
			for _, p in { beamCore, sleeve, outer } do
				if p.Parent then
					tween(cast, p, beamFade, Enum.EasingStyle.Quad, {
						Transparency = 1,
						Size = Vector3.new(height, width * 0.2, width * 0.2),
					})
				end
			end
		end)
		after(cast, hold + beamFade + 0.3, function()
			-- the environment fades on its own timeline; only the visuals are removed here
			if diedConn then
				diedConn:Disconnect()
			end
			cast.envId = nil -- already scheduled to finish by its own duration
			destroyCast(cast)
		end)
	end)
end

-- Local player's own cast: plays at once, and the server's echo is ignored for DEDUPE_SECONDS.
-- `level` lets the caller pass the level it already resolved (HUD progression); default reads
-- PlayerLevel then Level from the local player.
function UltPresentation.castLocal(
	character: Model,
	weight: UltRules.Weight,
	classId: string?,
	paletteId: string?,
	level: number?
)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	lastLocalCastAt = os.clock()
	UltPresentation.cast({
		caster = character,
		origin = root.CFrame,
		weight = weight,
		level = level or localLevel(),
		classId = classId,
		paletteId = paletteId,
	})
end

local function watchCharacter(player: Player, character: Model)
	-- the server flips UltDomainActive to false when the domain ends early (caster died or left)
	table.insert(
		connections,
		character:GetAttributeChangedSignal("UltDomainActive"):Connect(function()
			if character:GetAttribute("UltDomainActive") == false then
				local env = envByCaster[character]
				if env then
					envByCaster[character] = nil
					-- the natural end (the server's timer for the same 25 s) is left to the sky's own smooth
					-- fade; only an EARLY end (caster died or left) cuts it short
					if os.clock() - env.startedAt < env.seconds - 1.5 then
						DomainEnvironment.finish(env.id)
					end
				end
			end
		end)
	)
	local lastSeq = character:GetAttribute("UltCastSeq")
	local conn = character:GetAttributeChangedSignal("UltCastSeq"):Connect(function()
		local seq = character:GetAttribute("UltCastSeq")
		if type(seq) ~= "number" or seq == lastSeq then
			return
		end
		lastSeq = seq
		if player == Players.LocalPlayer and os.clock() - lastLocalCastAt < DEDUPE_SECONDS then
			return
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			return
		end
		local weightAttr = character:GetAttribute("UltWeight")
		UltPresentation.cast({
			caster = character,
			origin = root.CFrame,
			weight = if weightAttr == "Light" then "Light" else "Heavy",
			level = character:GetAttribute("CasterLevel") :: number?,
			classId = character:GetAttribute("ClassId") :: string?,
			paletteId = player:GetAttribute("UltPalette") :: string?,
		})
	end)
	table.insert(connections, conn)
end

function UltPresentation.start()
	if #connections > 0 then
		return
	end
	CameraFx.start()
	local function hook(player: Player)
		if player.Character then
			watchCharacter(player, player.Character)
		end
		table.insert(
			connections,
			player.CharacterAdded:Connect(function(character)
				watchCharacter(player, character)
			end)
		)
	end
	for _, player in Players:GetPlayers() do
		hook(player)
	end
	table.insert(connections, Players.PlayerAdded:Connect(hook))

	task.spawn(function()
		local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
		local event = remotes and remotes:WaitForChild("ShockHit", 10)
		if event and event:IsA("RemoteEvent") then
			table.insert(connections, event.OnClientEvent:Connect(onShockHit))
		end
	end)
end

function UltPresentation.clearAll()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for i = #casts, 1, -1 do
		destroyCast(casts[i])
	end
	DomainEnvironment.clearAll()
	shockToken += 1
	releaseWalkLock()
	if rootFolder then
		rootFolder:Destroy()
		rootFolder = nil
	end
end

return UltPresentation
