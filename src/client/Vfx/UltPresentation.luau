--!strict
--[[
	Presentation of ultimates: the frame every class's show runs in. It opens the sky (Vfx/DomainEnvironment), starts the
	class's own show (Vfx/UltShows) at the cast and at the release, shakes the camera by distance, sounds the class's voice
	(Audio/ClassVoice), and ends all of it on time.

	Purely visual: the server stays the authority on damage, cooldowns and who is hit. Other players'
	casts arrive as character attributes the server publishes when an ult fires (Server/UltBroadcast):
	    UltCastSeq   number, incremented per cast (the change is the trigger)
	    UltWeight    "Light" | "Heavy"
	    CasterLevel  number (missing -> level 1)
	    ClassId      string, key of Config/Classes (missing -> InfernoBrawler)
	The local player's own cast calls castLocal() for zero-latency feedback; the matching attribute change
	from the server inside DEDUPE_SECONDS is ignored so it never plays twice.

	Everything created here lives in one folder, is tracked per cast, and is destroyed on end, caster
	death or clearAll().
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local UltRules = require(ReplicatedStorage.Shared.UltRules)

local AwakeningVoice = require("../Audio/AwakeningVoice")
local CameraFx = require("./CameraFx")
local CharacterWatch = require("./CharacterWatch")
local DomainEnvironment = require("./DomainEnvironment")
local GroundFx = require("./GroundFx")
local Layers = require("./Layers")
local LightningFx = require("./LightningFx")
local OwnerLook = require("./OwnerLook")
local Quality = require("../World/Quality")
local SfxController = require("../Audio/SfxController")
local UltShows = require("./UltShows")

export type CastParams = {
	caster: Model?,
	origin: CFrame, -- ground position and facing of the caster
	weight: UltRules.Weight,
	level: number?,
	classId: string?,
	paletteId: string?,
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
local stopWatching: (() -> ())? = nil
local watched: { [Model]: { RBXScriptConnection } } = {}
local lastLocalCastAt = -math.huge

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
	local look = origin.LookVector * Vector3.new(1, 0, 1)
	local facing = if look.Magnitude > 0.05
		then CFrame.lookAt(origin.Position, origin.Position + look.Unit)
		else CFrame.new(origin.Position)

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

	local chargeTime = UltRules.chargeSeconds(weight)
	local domain = tier == "Domain"
	-- A Heavy show stands until BEAM_STOP_SECONDS after the cast (one second after the cutscene ends), then
	-- shuts off over BEAM_FADE_SECONDS; it never runs for the whole Awakening.
	local hold = UltRules.beamHoldSeconds(weight, tier)
	local fade = if heavy then UltRules.BEAM_FADE_SECONDS else 0.9
	local radius = plan.radius

	-- Environment first so the sky starts shifting while the charge gathers
	local env: DomainEnvironment.BeginParams = {
		tier = tier,
		class = params.classId,
		center = ground,
		radius = radius,
		duration = plan.duration,
		-- the Domain sky stands for the whole Awakening (plan.duration = AWAKENED_SECONDS), then fades
		holdFull = domain,
		strength = strength,
		caster = params.caster,
	}
	cast.envId = DomainEnvironment.begin(env)

	local stage: UltShows.Stage = {
		ground = ground,
		facing = facing,
		ink = { core = core, glow = glow, accent = accent },
		heavy = heavy,
		domain = domain,
		size = UltRules.levelFraction(level),
		chargeSeconds = chargeTime,
		hold = hold,
		fade = fade,
		part = function(name, shape, size, at, color, transparency, material)
			return part(
				cast,
				name,
				(Enum.PartType :: any)[shape],
				size,
				at,
				color,
				transparency,
				material
			)
		end,
		tween = function(target, seconds, goal, style)
			if target.Parent then
				tween(cast, target, seconds, style or Enum.EasingStyle.Quad, goal)
			end
		end,
		after = function(seconds, work)
			after(cast, seconds, work)
		end,
		bolt = function(from, to, thick, segments, wild, life)
			LightningFx.bolt(from, to, thick, segments, wild, life, core, glow)
		end,
		crack = function(at, scale)
			GroundFx.crack(at, scale, glow)
		end,
		embers = function(at, width, from, to, options)
			local bed = part(
				cast,
				"Embers",
				Enum.PartType.Block,
				Vector3.new(width, 1, width),
				CFrame.new(at),
				accent,
				1
			)
			local e = Instance.new("ParticleEmitter")
			e.Color = ColorSequence.new(from, to)
			e.Size = NumberSequence.new(options.size, options.size * 0.3)
			e.LightEmission = options.glow
			e.Lifetime = NumberRange.new(2.2, 3.6)
			e.Speed = NumberRange.new(options.from, options.to)
			e.EmissionDirection = Enum.NormalId.Top
			e.SpreadAngle = Vector2.new(options.spread, options.spread)
			e.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(0.7, 0.5),
				NumberSequenceKeypoint.new(1, 1),
			})
			e.Rate = Quality.count(options.rate)
			e.Parent = bed
			after(cast, hold, function()
				e.Rate = 0
			end)
		end,
	}
	local show = UltShows.of(params.classId)
	local voice = OwnerLook.voiceOf(params.classId)

	-- Stage 1: charge. The class gathers its power, a low shake builds.
	show.charge(stage)
	Layers.gather(stage, params.classId)
	if heavy and caster then
		AwakeningVoice.on(caster)
	end
	local pos = referencePosition()
	local distance = if pos then (pos - ground).Magnitude else 0
	local shake = UltRules.shakeIntensity(weight, level, distance)
	if shake > 0.02 then
		CameraFx.shake(shake * 0.35, chargeTime + 0.2)
	end

	-- Stage 2: release. The class's show, the first shockwave of sound, a heavy camera hit.
	after(cast, chargeTime, function()
		show.release(stage)
		Layers.release(stage, params.classId)
		-- camera: heavy impact kick now, then a sustained low rumble for as long as the show stands
		if shake > 0.02 then
			CameraFx.impact(math.clamp(shake, 0.3, 1.8))
			CameraFx.shake(shake, math.max(UltRules.shakeSeconds(weight), hold + 0.6))
			for i = 1, math.floor(hold / 0.5) do
				after(cast, i * 0.5, function()
					CameraFx.shake(shake * 0.5, 0.7)
				end)
			end
		end
		local rumble = voice("UltRumble")
		SfxController.playAtPosition(rumble, ground, { owner = caster })
		if rumble == "UltRumble" then
			SfxController.playAtPosition("ImpactBass", ground, { owner = caster }) -- the Brawler's thump under his roar
		end
		after(cast, hold + fade + 0.3, function()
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

local function unwatch(character: Model)
	local list = watched[character]
	if list then
		for _, connection in list do
			connection:Disconnect()
		end
	end
	watched[character] = nil
end

local function watchCharacter(player: Player, character: Model)
	unwatch(character)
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
	watched[character] = {
		conn,
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				unwatch(character)
			end
		end),
	}
end

function UltPresentation.start()
	if stopWatching then
		return
	end
	CameraFx.start()
	stopWatching = CharacterWatch.start(watchCharacter)
end

function UltPresentation.clearAll()
	if stopWatching then
		stopWatching()
		stopWatching = nil
	end
	for character in watched do
		unwatch(character)
	end
	for i = #casts, 1, -1 do
		destroyCast(casts[i])
	end
	DomainEnvironment.clearAll()
	if rootFolder then
		rootFolder:Destroy()
		rootFolder = nil
	end
end

return UltPresentation
