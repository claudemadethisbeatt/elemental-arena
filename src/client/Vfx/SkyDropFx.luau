--!strict
--[[
	The sky-drop spawn as everyone sees it. The server (SpawnDropService) publishes SpawnDropState
	("Diving" then "Landed"), SpawnDropSeq and SpawnDropHeight on the character; this module reacts on
	every client:
	  Diving  aura ribbons on hands and feet, wind streaks, afterimage ghosts, the dive pose
	          (RemotePoser for others, ProceduralAnimator for you); for you also a capped fall speed (so the
	          dive reads), speed lines and a FOV pull-back that widens with speed
	  Landed  superhero landing pose held ~0.8 s then back to CombatIdle (you cannot walk during the
	          hold), expanding ring, debris, sparks, ground scorch + cracks, camera thump
	Aura by level (SpawnDropRules.auraTier): Lv1-99 a sleek burst, Lv100-249 an ember vortex ring, Lv250+
	boss flare: light pillar, sky-flash and a wide ground fissure. All parts and emitters are destroyed by
	their own timers; the local effects are released when the state changes, the character leaves, or the
	dive time limit passes.
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local DropBlastRules = require(ReplicatedStorage.Shared.DropBlastRules)
local SpawnDropRules = require(ReplicatedStorage.Shared.SpawnDropRules)

local Afterimage = require("./Afterimage")
local CameraFx = require("./CameraFx")
local CharacterWatch = require("./CharacterWatch")
local Chunks = require("./Chunks")
local ClassFx = require("./ClassFx")
local ConserveMotion = require("../Settings/ConserveMotion")
local DropCamera = require("./DropCamera")
local FxTint = require("./FxTint")
local GroundFx = require("./GroundFx")
local OwnerLook = require("./OwnerLook")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local RemoteAnimator = require("../Animation/RemoteAnimator")
local RemotePoser = require("../Animation/RemotePoser")
local SfxController = require("../Audio/SfxController")

local SkyDropFx = {}

local MAX_DEBRIS = 10
local stopWatching: (() -> ())? = nil
local watched: { [Model]: { RBXScriptConnection } } = {}
local handled: { [Model]: number } = {} -- last SpawnDropSeq+state handled, per character
local diveFx: { [Model]: { Instance } } = {}
local localDive: { conn: RBXScriptConnection, gui: ScreenGui? }? = nil
-- The local player's touchdown is felt on the client first (it owns the physics), so the landing FX start
-- there at contact instead of waiting for the server's "Landed"; this remembers which drop already did.
local predictedLanding: { [Model]: number } = {}
local PREDICT_LEAD_SECONDS = 0.05
local fallClipOf: (Player?) -> string
local landLocally: (Player?, Model) -> () = function(_player: Player?, _character: Model) end

local function anchorPart(position: Vector3, life: number): Part
	local p = Instance.new("Part")
	p.Name = "SkyDropFx"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Position = position
	p.Parent = workspace
	Debris:AddItem(p, life)
	return p
end

local function burstEmitter(
	parent: Instance,
	color: Color3,
	count: number,
	speed: number,
	size: number,
	life: number,
	spread: number
)
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(color)
	e.Rate = 0
	e.Lifetime = NumberRange.new(life * 0.6, life)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(spread, spread)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	e.LightEmission = 0.8
	e.Acceleration = Vector3.new(0, -20, 0)
	e.Parent = parent
	e:Emit(count)
	return e
end

local function ring(
	position: Vector3,
	color: Color3,
	finalDiameter: number,
	seconds: number,
	delay: number
)
	task.delay(delay, function()
		local r = Instance.new("Part")
		r.Name = "SlamRing"
		r.Anchored, r.CanCollide, r.CanQuery, r.CanTouch, r.CastShadow =
			true, false, false, false, false
		r.Shape = Enum.PartType.Cylinder
		r.Material = Enum.Material.Neon
		r.Color = color
		r.Transparency = 0.2
		r.Size = Vector3.new(0.35, 2, 2)
		r.CFrame = CFrame.new(position + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90))
		r.Parent = workspace
		TweenService
			:Create(r, TweenInfo.new(seconds, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.1, finalDiameter, finalDiameter),
				Transparency = 1,
			})
			:Play()
		Debris:AddItem(r, seconds + 0.1)
	end)
end

local function debris(position: Vector3, count: number)
	for i = 1, math.min(count, MAX_DEBRIS) do
		local chunk = Instance.new("Part")
		chunk.Name = "SlamDebris"
		chunk.Material = Enum.Material.Slate
		chunk.Color = Color3.fromRGB(70, 62, 58)
		chunk.Size = Vector3.new(
			0.4 + math.random() * 0.5,
			0.3 + math.random() * 0.4,
			0.4 + math.random() * 0.5
		)
		chunk.CanCollide, chunk.CanQuery, chunk.CanTouch = false, false, false
		local angle = (i / count) * math.pi * 2 + math.random() * 0.5
		chunk.CFrame =
			CFrame.new(position + Vector3.new(math.cos(angle), 0.6, math.sin(angle)) * 1.5)
		chunk.Parent = workspace
		Chunks.fling(
			chunk,
			Vector3.new(
				math.cos(angle) * (14 + math.random() * 10),
				22 + math.random() * 14,
				math.sin(angle) * (14 + math.random() * 10)
			),
			Vector3.new(math.random() * 8 - 4, math.random() * 8 - 4, math.random() * 8 - 4),
			position.Y
		)
		Debris:AddItem(chunk, 2.2)
	end
end

local function skyFlash()
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "SkyDropFlash"
	cc.Brightness = ConserveMotion.flash(0.3)
	cc.Contrast = ConserveMotion.flash(0.2)
	cc.Parent = Lighting
	TweenService:Create(cc, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Brightness = 0,
		Contrast = 0,
	}):Play()
	Debris:AddItem(cc, 0.8)
end

-- Landing effects, by aura tier
local function slam(position: Vector3, tint: FxTint.Tint, nearViewer: boolean)
	local tier = tint.tier
	local anchor = anchorPart(position, 4)
	local attachment = Instance.new("Attachment")
	attachment.Parent = anchor
	ring(position, tint.glow, if tier == "Burst" then 24 else 38, 0.5, 0)
	burstEmitter(attachment, tint.core, if tier == "Burst" then 26 else 44, 30, 0.7, 0.8, 55)
	burstEmitter(attachment, Color3.fromRGB(150, 130, 110), 18, 12, 2.2, 1.1, 80) -- dust
	debris(position, if tier == "Burst" then 6 else 10)
	GroundFx.crack(
		position,
		if tier == "Burst" then 0.9 elseif tier == "Vortex" then 1.4 else 2.4,
		tint.glow
	)

	if tier ~= "Burst" then
		ring(position, tint.accent, 54, 0.7, 0.03)
		-- ember vortex: embers flung out along the ground that curl up
		local e = Instance.new("ParticleEmitter")
		e.Color = ColorSequence.new(tint.glow, tint.accent)
		e.Rate = 70
		e.Lifetime = NumberRange.new(0.7, 1.3)
		e.Speed = NumberRange.new(14, 24)
		e.SpreadAngle = Vector2.new(180, 0)
		e.Shape = Enum.ParticleEmitterShape.Disc
		e.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		e.Acceleration = Vector3.new(0, 16, 0)
		e.RotSpeed = NumberRange.new(-180, 180)
		e.LightEmission = 1
		e.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(1, 0),
		})
		e.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		e.Parent = attachment
		task.delay(0.6, function()
			e.Enabled = false
		end)
	end

	if tier == "Boss" then
		ring(position, tint.core, 80, 0.9, 0.06)
		local pillar = Instance.new("Part")
		pillar.Name = "SlamPillar"
		pillar.Anchored, pillar.CanCollide, pillar.CanQuery, pillar.CanTouch, pillar.CastShadow =
			true, false, false, false, false
		pillar.Shape = Enum.PartType.Cylinder
		pillar.Material = Enum.Material.Neon
		pillar.Color = tint.glow
		pillar.Transparency = 0.35
		pillar.Size = Vector3.new(110, 7, 7)
		pillar.CFrame = CFrame.new(position + Vector3.new(0, 55, 0))
			* CFrame.Angles(0, 0, math.rad(90))
		pillar.Parent = workspace
		TweenService
			:Create(pillar, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Transparency = 1,
				Size = Vector3.new(110, 1.5, 1.5),
			})
			:Play()
		Debris:AddItem(pillar, 1.1)
		if nearViewer then
			skyFlash()
		end
	end
end

local function numberAttr(character: Model, name: string, default: number): number
	local v = character:GetAttribute(name)
	return if type(v) == "number" then v else default
end

--------------------------------------------------------------------------------
-- Diving
--------------------------------------------------------------------------------

local function ribbonTrail(part: BasePart, tint: FxTint.Tint): { Instance }
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position, a1.Position = Vector3.new(0, 0.5, 0), Vector3.new(0, -0.5, 0)
	a0.Parent, a1.Parent = part, part
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = a0, a1
	t.Color = ColorSequence.new(tint.core, tint.glow)
	t.LightEmission = 1
	t.Lifetime = if tint.tier == "Burst" then 0.45 elseif tint.tier == "Vortex" then 0.65 else 0.9
	t.WidthScale =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	t.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	t.Parent = part
	return { a0, a1, t }
end

local function endDive(character: Model)
	local made = diveFx[character]
	if made then
		for _, inst in made do
			inst:Destroy()
		end
	end
	diveFx[character] = nil
	Afterimage.stop(character)
end

local function stopLocalDive(handoff: boolean?)
	local dive = localDive
	localDive = nil
	if dive then
		dive.conn:Disconnect()
		if dive.gui then
			dive.gui:Destroy()
		end
	end
	CameraFx.setFovBias(0)
	SfxController.stopCue("DiveWind", 0.2) -- the wind ends with the dive, however the dive ends
	for _, fall in Cosmetics.list("fall") do
		if fall.clip then
			ProceduralAnimator.stopClip(fall.clip)
		end
	end
	-- touchdown blends the drop camera back into gameplay; every other end (death, reset, leaving) cuts clean
	if handoff then
		DropCamera.release()
	else
		DropCamera.clearAll()
	end
end

local function speedLines(): ScreenGui?
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "SkyDiveSpeedLines"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.Parent = playerGui
	for i = 1, 18 do
		local line = Instance.new("Frame")
		line.Name = "Line" .. i
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Size = UDim2.fromOffset(3, 150)
		line.BackgroundColor3 = Color3.new(1, 1, 1)
		line.BackgroundTransparency = 0.6
		line.BorderSizePixel = 0
		line.Rotation = (i / 18) * 360
		line.Parent = gui
	end
	return gui
end

local function startLocalDive(character: Model)
	stopLocalDive()
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) then
		return
	end
	ProceduralAnimator.play(fallClipOf(Players.LocalPlayer))
	SfxController.play("DiveWind")
	DropCamera.start(character)
	local gui = speedLines()
	local startedAt = os.clock()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	local conn = RunService.PreSimulation:Connect(function()
		local v = root.AssemblyLinearVelocity
		-- how far above the ground we are, for the final acceleration and for contact prediction
		local hit = if v.Y < -10
			then workspace:Raycast(root.Position, Vector3.new(0, -200, 0), params)
			else nil
		local above = if hit then root.Position.Y - hit.Position.Y else nil
		-- the speed itself is the server's (SpawnDropService drives the dive); this only reads it to draw
		local fall = math.max(0, -v.Y)
		CameraFx.setFovBias(SpawnDropRules.fovPullback(fall))
		-- contact prediction: a hair before the feet reach the ground, start the landing now
		if
			predictedLanding[character] == nil
			and humanoid.Health > 0
			and character:GetAttribute("RagdollSeq") == nil
			and above ~= nil
			and above - fall * PREDICT_LEAD_SECONDS <= SpawnDropRules.GROUND_CONTACT_HEIGHT
		then
			predictedLanding[character] = numberAttr(character, "SpawnDropSeq", 0)
			landLocally(Players.LocalPlayer, character)
			return
		end
		if gui then
			local t = os.clock() - startedAt
			local strength = math.clamp(fall / 70, 0, 1)
			local push = SpawnDropRules.slamAmount(fall)
			for i, line in gui:GetChildren() do
				if line:IsA("Frame") then
					-- the faster the fall, the longer, thicker and faster the streaks race outward
					local r = 0.34 + ((t * (1.6 + 3 * push) + i * 0.37) % 1) * (0.3 + 0.12 * push)
					local angle = math.rad(line.Rotation)
					line.Size = UDim2.fromOffset(3 + 3 * push, 150 + 150 * push)
					line.Position =
						UDim2.fromScale(0.5 + math.sin(angle) * r, 0.5 - math.cos(angle) * r)
					line.BackgroundTransparency = 1 - (0.45 + 0.3 * push) * strength
				end
			end
		end
		-- never stay in dive mode past the server's own limit
		if
			os.clock() - startedAt > SpawnDropRules.DIVE_TIMEOUT_SECONDS + 2
			or humanoid.Health <= 0
		then
			stopLocalDive()
		end
	end)
	localDive = { conn = conn, gui = gui }
end

-- The fall this player wears (Config/Cosmetics `FALLS`), as a clip.
local function fallClip(player: Player?): string
	local id = if player then player:GetAttribute("Fall") else nil
	local fall = if type(id) == "string" then Cosmetics.item("fall", id) else nil
	return if fall and fall.clip then fall.clip else "SkyDive"
end

fallClipOf = fallClip

local function onDiving(player: Player?, character: Model)
	local tint = FxTint.forDrop(player)
	endDive(character)
	local made: { Instance } = {}
	for _, name in { "LeftHand", "RightHand", "LeftFoot", "RightFoot" } do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			for _, inst in ribbonTrail(part, tint) do
				table.insert(made, inst)
			end
		end
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local a = Instance.new("Attachment")
		a.Name = "DiveWind"
		a.Parent = root
		local streaks = Instance.new("ParticleEmitter")
		streaks.Color = ColorSequence.new(Color3.new(1, 1, 1), tint.glow)
		streaks.Rate = if tint.tier == "Boss" then 70 else 45
		streaks.Lifetime = NumberRange.new(0.3, 0.5)
		streaks.Speed = NumberRange.new(70, 100)
		streaks.EmissionDirection = Enum.NormalId.Top
		streaks.SpreadAngle = Vector2.new(12, 12)
		streaks.Orientation = Enum.ParticleOrientation.VelocityParallel
		streaks.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.4),
			NumberSequenceKeypoint.new(1, 0.2),
		})
		streaks.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		streaks.LightEmission = 0.9
		streaks.Parent = a
		table.insert(made, a)
		if tint.tier ~= "Burst" then
			local embers = Instance.new("ParticleEmitter")
			embers.Color = ColorSequence.new(tint.glow, tint.accent)
			embers.Rate = 35
			embers.Lifetime = NumberRange.new(0.5, 0.9)
			embers.Speed = NumberRange.new(30, 50)
			embers.EmissionDirection = Enum.NormalId.Top
			embers.SpreadAngle = Vector2.new(35, 35)
			embers.LightEmission = 1
			embers.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.7),
				NumberSequenceKeypoint.new(1, 0),
			})
			embers.Parent = a
		end
	end
	diveFx[character] = made
	Afterimage.trail(character, tint.glow, SpawnDropRules.DIVE_TIMEOUT_SECONDS, 0.09)
	if player == Players.LocalPlayer then
		startLocalDive(character)
	else
		RemotePoser.play(character, fallClip(player), SpawnDropRules.DIVE_TIMEOUT_SECONDS)
	end
	-- safety: remove the effects even if "Landed" never arrives
	task.delay(SpawnDropRules.DIVE_TIMEOUT_SECONDS + 2, function()
		if diveFx[character] == made then
			endDive(character)
		end
	end)
end

--------------------------------------------------------------------------------
-- Landing
--------------------------------------------------------------------------------

local function onLanded(player: Player?, character: Model)
	local tint = FxTint.forDrop(player)
	endDive(character)
	RemotePoser.stop(character)
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		return
	end
	local ground = GroundFx.groundPoint(root.Position)
	SfxController.at(character, nil, "SkyDropImpact")
	local cam = workspace.CurrentCamera
	local near = cam == nil or (cam.CFrame.Position - ground).Magnitude < 260
	slam(ground, tint, near)
	if ClassFx.landing(character, ground) then
		SfxController.at(character, "RightFoot", OwnerLook.of(character).cue("ClassLanding"))
	end

	if player == Players.LocalPlayer then
		stopLocalDive(true)
		ProceduralAnimator.play("SuperheroLanding")
		CameraFx.impact(if tint.tier == "Boss" then 2 else 1.4)
		CameraFx.shake(if tint.tier == "Boss" then 0.7 else 0.4, 0.45)
		-- a brief exposure snap on contact, as hard as the level's impact is (skipped if a cutscene owns the view)
		DropCamera.flash(
			DropBlastRules.impactProfile(tint.level).shakeIntensity
				/ 1.25
				* (if tint.tier == "Boss" then 0.5 else 1) -- the boss slam already flashes the sky
		)
		-- the planted landing hold (no walking, no jumping) is the server's: SpawnDropService
	else
		RemoteAnimator.play(
			character,
			"SuperheroLanding",
			SpawnDropRules.LANDING_HOLD_SECONDS + 0.5
		)
	end
end

landLocally = onLanded

--------------------------------------------------------------------------------
-- Watching characters
--------------------------------------------------------------------------------

local function react(player: Player?, character: Model)
	local state = character:GetAttribute("SpawnDropState")
	local seq = numberAttr(character, "SpawnDropSeq", 0)
	local key = seq * 2 + (if state == "Landed" then 1 else 0)
	if state == nil and handled[character] ~= nil then
		-- the server called the drop off (the diver was defeated): nothing of it may land later
		predictedLanding[character] = nil
		endDive(character)
		RemotePoser.stop(character)
		if player == Players.LocalPlayer then
			stopLocalDive()
		end
		return
	end
	if (state ~= "Diving" and state ~= "Landed") or handled[character] == key then
		return
	end
	handled[character] = key
	if state == "Landed" and predictedLanding[character] == seq then
		predictedLanding[character] = nil -- the landing already played the moment the feet hit
		return
	end
	if state == "Diving" then
		onDiving(player, character)
	else
		onLanded(player, character)
	end
end

local function unwatch(character: Model)
	local list = watched[character]
	if list then
		for _, c in list do
			c:Disconnect()
		end
	end
	watched[character] = nil
	handled[character] = nil
	predictedLanding[character] = nil
	endDive(character)
	RemotePoser.stop(character)
	if character == Players.LocalPlayer.Character then
		stopLocalDive()
	end
end

local function watch(player: Player?, character: Model)
	unwatch(character)
	watched[character] = {
		character:GetAttributeChangedSignal("SpawnDropState"):Connect(function()
			react(player, character)
		end),
		character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				unwatch(character)
			end
		end),
	}
	react(player, character) -- joined mid-dive
end

function SkyDropFx.start()
	if stopWatching == nil then
		stopWatching = CharacterWatch.start(watch)
	end
end

function SkyDropFx.clearAll()
	if stopWatching then
		stopWatching()
		stopWatching = nil
	end
	for character in watched do
		unwatch(character)
	end
	stopLocalDive()
end

return SkyDropFx
