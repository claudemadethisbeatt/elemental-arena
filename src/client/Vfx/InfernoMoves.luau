--!strict
--[[
	Presentation of the Inferno Brawler's Phase 2.6 kit. Names and slots are Developer 1's and unchanged:
	  1 Ignition Fist   close-range explosive punch. NO projectile: flames gather tightly round the attacking
	                    arm, the fist lands with the hips, and the radial flame eruption appears ONLY where
	                    the server confirmed contact (HitFeedback -> contactEruption)
	  2 Crimson Rush    flames gather BEHIND a low stance, a flame-propelled shoulder-first charge with a
	                    directional trail, a concentrated burst at the end
	  3 Infernal Roar   energy gathered into a scream (cheek and mouth embers, camera creeping in), then a
	                    layered torrent from the mouth over a telegraphed cone, with arcs of ember running out along
	                    the ground, the air shimmering in front of them, and a rim of light on the one who roars.
	                    All of it stays inside the cone: whoever stands beside it, or behind it, sees the fight
	  MeleeHit4         spiral ember burst and a short rising spark pillar on contact (Crimson Lotus homage)
	Showcase flair at Lv 250+ or while awakened: ember arcs off both arms on the fist, golden-yellow lightning
	threaded through the rush trail and burst, a wider torrent full of golden sparks, a gold-rimmed eruption.
	Also here: the "eat the fire" block pulse, flame-imbued dashes, jumps and swings, and the two emotes.

	Everything is parts, trails and emitters with no asset ids, parented to the characters or to short-lived
	anchors, destroyed by timers. A live-effect budget skips the heaviest extras when the screen is busy.
	Vfx/MoveFeedback plays other fighters' wind-ups from the server's events; only YOUR character gets the camera
	moves.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local DashConfig = require(ReplicatedStorage.Shared.Config.Dash)
local PlayerLevel = require(ReplicatedStorage.Shared.PlayerLevel)
local UltRules = require(ReplicatedStorage.Shared.UltRules)

local Afterimage = require("./Afterimage")
local CameraFx = require("./CameraFx")
local EmberTrail = require("./EmberTrail")
local FxParts = require("./FxParts")
local GroundFx = require("./GroundFx")
local InfernoAscension = require("./InfernoAscension")
local LightningFx = require("./LightningFx")
local OwnerLook = require("./OwnerLook")

local InfernoMoves = {}

local ORANGE = Color3.fromRGB(255, 122, 30)
local GOLD = Color3.fromRGB(255, 205, 80)
local CRIMSON = Color3.fromRGB(196, 28, 34)
local WHITE_HOT = Color3.fromRGB(255, 244, 214)
local SMOKE = Color3.fromRGB(46, 20, 18)

local MAX_ACTIVE = 14
local active = 0

-- Whose move is being drawn right now: its colours and opacity. Every public function sets it; what it schedules for
-- later (`later`, and loops that wait) carries it along, since another fighter's move may have begun meanwhile.
local look: OwnerLook.Look = OwnerLook.PLAIN

local function later(seconds: number, work: () -> ())
	local mine = look
	task.delay(seconds, function()
		local before = look
		look = mine
		work()
		look = before
	end)
end

type EmitterOpts = {
	c0: Color3,
	c1: Color3,
	rate: number,
	life0: number,
	life1: number,
	speed0: number,
	speed1: number,
	size0: number,
	size1: number,
	spread: number,
	dir: Enum.NormalId?,
	accel: Vector3?,
	alpha: number?,
	glow: number?, -- LightEmission; 0.9 when left out. Thick flame uses little: it adds up to a white-out
}

local function emitter(parent: Instance, o: EmitterOpts): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Color = ColorSequence.new(look.tint(o.c0), look.tint(o.c1))
	e.Rate = o.rate
	e.Lifetime = NumberRange.new(o.life0, o.life1)
	e.Speed = NumberRange.new(o.speed0, o.speed1)
	e.SpreadAngle = Vector2.new(o.spread, o.spread)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, o.size0),
		NumberSequenceKeypoint.new(1, o.size1),
	})
	e.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, OwnerLook.fade(look, o.alpha or 0.15)),
		NumberSequenceKeypoint.new(1, 1),
	})
	e.LightEmission = o.glow or 0.9
	e.LightInfluence = 0
	e.EmissionDirection = o.dir or Enum.NormalId.Top
	if o.accel then
		e.Acceleration = o.accel
	end
	e.Parent = parent
	return e
end

local function limb(character: Model, name: string): BasePart?
	local part = character:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

local function attach(part: BasePart, offset: CFrame?, life: number): Attachment
	local a = Instance.new("Attachment")
	if offset then
		a.CFrame = offset
	end
	a.Parent = part
	Debris:AddItem(a, life)
	return a
end

-- A short-lived anchored point in the world to hang world-space emitters on
local function anchorAt(position: Vector3, life: number): (Part, Attachment)
	local p = Instance.new("Part")
	p.Name = "InfernoFx"
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
		true, false, false, false, false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Position = position
	p.Parent = workspace
	Debris:AddItem(p, life)
	local a = Instance.new("Attachment")
	a.Parent = p
	return p, a
end

local function stopAfter(e: ParticleEmitter, seconds: number)
	task.delay(seconds, function()
		if e.Parent then
			e.Enabled = false
		end
	end)
end

local function rampRate(e: ParticleEmitter, to: number, seconds: number)
	TweenService:Create(e, TweenInfo.new(seconds, Enum.EasingStyle.Quad), { Rate = to }):Play()
end

local function busy(): boolean
	return active >= MAX_ACTIVE
end

local function track(seconds: number)
	active += 1
	task.delay(seconds, function()
		active = math.max(0, active - 1)
	end)
end

local function flatLook(root: BasePart): Vector3
	local ahead = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	return if ahead.Magnitude < 0.01 then Vector3.new(0, 0, -1) else ahead.Unit
end

local function isLocal(character: Model): boolean
	return character == Players.LocalPlayer.Character
end

-- Lv 250+ or awakened: the showcase version. Looks only: the reach and damage are the server's and never change.
function InfernoMoves.showcase(character: Model): boolean
	return InfernoAscension.isAwakened(character)
		or PlayerLevel.get(Players:GetPlayerFromCharacter(character)) >= UltRules.DOMAIN_LEVEL
end

-- Ribbon between two offsets on a part. `spread` is the ribbon's half width in studs.
local function ribbon(
	part: BasePart,
	spread: number,
	life: number,
	lifetime: number,
	c0: Color3,
	c1: Color3
): Trail
	local a0 = attach(part, CFrame.new(0, spread, 0), life + lifetime)
	local a1 = attach(part, CFrame.new(0, -spread, 0), life + lifetime)
	local t = Instance.new("Trail")
	t.Attachment0, t.Attachment1 = a0, a1
	t.Color = ColorSequence.new(look.tint(c0), look.tint(c1))
	t.LightEmission = 1
	t.Lifetime = lifetime
	t.WidthScale =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 0) })
	t.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, OwnerLook.fade(look, 0.1)),
		NumberSequenceKeypoint.new(1, 1),
	})
	t.Parent = part
	Debris:AddItem(t, life + lifetime)
	task.delay(life, function()
		if t.Parent then
			t.Enabled = false
		end
	end)
	return t
end

--------------------------------------------------------------------------------
-- Contact effects (played where the server confirmed a hit)
--------------------------------------------------------------------------------

-- Radial flame eruption at a contact point: a flat ring of flames, a sphere of embers, a flash.
-- Showcase adds a larger golden rim.
-- `owner` is whoever struck: the fire is theirs.
function InfernoMoves.contactEruption(
	position: Vector3,
	showcase: boolean,
	big: boolean?,
	owner: Model?
)
	look = OwnerLook.of(owner)
	if busy() then
		return
	end
	track(2)
	local scale = (if showcase then 1.5 else 1) * (if big then 1.2 else 1)
	local anchor, a = anchorAt(position, 2.4)
	local ring = emitter(a, {
		c0 = WHITE_HOT,
		c1 = ORANGE,
		rate = 0,
		life0 = 0.35,
		life1 = 0.6,
		speed0 = 16 * scale,
		speed1 = 26 * scale,
		size0 = 2.2,
		size1 = 0.4,
		spread = 4,
	})
	ring.Shape = Enum.ParticleEmitterShape.Disc
	ring.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	ring:Emit(math.floor(34 * scale))
	local sphere = emitter(a, {
		c0 = GOLD,
		c1 = CRIMSON,
		rate = 0,
		life0 = 0.4,
		life1 = 0.8,
		speed0 = 8,
		speed1 = 22 * scale,
		size0 = 1.4,
		size1 = 0,
		spread = 180,
		accel = Vector3.new(0, 8, 0),
	})
	sphere:Emit(math.floor(40 * scale))
	local flash = Instance.new("PointLight")
	flash.Color = look.tint(ORANGE)
	flash.Range = 14 * scale
	flash.Brightness = 4
	flash.Shadows = false
	flash.Parent = anchor
	TweenService:Create(flash, TweenInfo.new(0.35), { Brightness = 0 }):Play()
	if showcase then
		-- gold-rimmed: a second, golden ring outruns the first
		local rim = emitter(a, {
			c0 = GOLD,
			c1 = GOLD,
			rate = 0,
			life0 = 0.3,
			life1 = 0.5,
			speed0 = 28,
			speed1 = 36,
			size0 = 0.8,
			size1 = 0.2,
			spread = 2,
			alpha = 0,
		})
		rim.Shape = Enum.ParticleEmitterShape.Disc
		rim.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		rim:Emit(48)
		LightningFx.burst(position, 6, 4, 0.2)
	end
end

-- MeleeHit4 finisher: a spiral of embers winding up out of the contact point and a short rising spark pillar
function InfernoMoves.meleeFinisher(position: Vector3, showcase: boolean, owner: Model?)
	look = OwnerLook.of(owner)
	if busy() then
		return
	end
	track(1.2)
	local count = if showcase then 18 else 12
	local folder = Instance.new("Folder")
	folder.Name = "CrimsonLotus"
	folder.Parent = workspace
	Debris:AddItem(folder, 1.1)
	local embers: { Part } = {}
	for i = 1, count do
		local p = Instance.new("Part")
		p.Name = "LotusEmber"
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow =
			true, false, false, false, false
		p.Shape = Enum.PartType.Ball
		p.Material = Enum.Material.Neon
		p.Color = look.tint(if i % 3 == 0 then GOLD elseif i % 3 == 1 then ORANGE else CRIMSON)
		p.Size = Vector3.one * (0.3 + (i % 3) * 0.1)
		p.Parent = folder
		embers[i] = p
	end
	local pillar = Instance.new("Part")
	pillar.Name = "SparkPillar"
	pillar.Anchored, pillar.CanCollide, pillar.CanQuery, pillar.CanTouch, pillar.CastShadow =
		true, false, false, false, false
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Material = Enum.Material.Neon
	pillar.Color = look.tint(GOLD)
	pillar.Transparency = 0.5
	pillar.Size = Vector3.new(11, 1.5, 1.5)
	pillar.CFrame = CFrame.new(position + Vector3.new(0, 5.5, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	pillar.Parent = folder
	TweenService
		:Create(pillar, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			Transparency = 1,
			Size = Vector3.new(14, 0.3, 0.3),
		})
		:Play()
	local _, a = anchorAt(position, 1.2)
	local sparks = emitter(a, {
		c0 = WHITE_HOT,
		c1 = GOLD,
		rate = 90,
		life0 = 0.4,
		life1 = 0.8,
		speed0 = 14,
		speed1 = 26,
		size0 = 0.4,
		size1 = 0,
		spread = 10,
		accel = Vector3.new(0, 10, 0),
	})
	stopAfter(sparks, 0.35)

	local start = os.clock()
	local mine = look
	task.spawn(function()
		while folder.Parent do
			local t = (os.clock() - start) / 0.7
			if t >= 1 then
				break
			end
			for i, p in embers do
				-- two interleaved arms winding outward and upward
				local arm = (i % 2) * math.pi
				local angle = arm + (i / count) * 2.2 + t * 11
				local radius = 0.5 + t * (if showcase then 5.5 else 4)
				local height = t * 7 * (0.6 + (i / count) * 0.6)
				p.Position = position
					+ Vector3.new(math.cos(angle) * radius, 0.4 + height, math.sin(angle) * radius)
				p.Transparency = t * t
			end
			task.wait()
			look = mine
		end
		folder:Destroy()
	end)
	if showcase then
		GroundFx.crack(position, 1, look.tint(ORANGE))
	end
end

-- "Eat the fire": an awakened fighter blocking a hit pulls flame inward and glows
function InfernoMoves.absorbPulse(character: Model)
	look = OwnerLook.of(character)
	local root = limb(character, "HumanoidRootPart")
	if not root or busy() then
		return
	end
	track(1)
	local a = attach(root, nil, 1.4)
	local inward = emitter(a, {
		c0 = GOLD,
		c1 = CRIMSON,
		rate = 0,
		life0 = 0.3,
		life1 = 0.45,
		speed0 = 12,
		speed1 = 18,
		size0 = 0.9,
		size1 = 0.1,
		spread = 0,
	})
	inward.Shape = Enum.ParticleEmitterShape.Sphere
	inward.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	inward.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	inward.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	inward:Emit(46)
	local glow = Instance.new("PointLight")
	glow.Color = look.tint(GOLD)
	glow.Range = 12
	glow.Brightness = 3
	glow.Shadows = false
	glow.Parent = root
	TweenService:Create(glow, TweenInfo.new(0.5), { Brightness = 0 }):Play()
	Debris:AddItem(glow, 0.6)
end

--------------------------------------------------------------------------------
-- Ability 1: Ignition Fist
--------------------------------------------------------------------------------

local function ignitionFist(character: Model)
	local showcase = InfernoMoves.showcase(character)
	local arm = {
		limb(character, "RightUpperArm"),
		limb(character, "RightLowerArm"),
		limb(character, "RightHand"),
	}
	local rates = { 20, 34, 56 }
	-- wind-up: flames gathering tightly round the whole attacking arm (small, slow, hugging the limb)
	for i = 1, 3 do
		local part = arm[i]
		if part then
			local a = attach(part, nil, 1.2)
			local e = emitter(a, {
				c0 = GOLD,
				c1 = ORANGE,
				rate = 6,
				life0 = 0.25,
				life1 = 0.45,
				speed0 = 0.5,
				speed1 = 2,
				size0 = 0.7,
				size1 = 0.1,
				spread = 180,
			})
			rampRate(e, rates[i], 0.26)
			stopAfter(e, 0.3)
		end
	end
	local hand = arm[3]
	if hand then
		local glow = Instance.new("PointLight")
		glow.Color = look.tint(ORANGE)
		glow.Range = 10
		glow.Brightness = 0
		glow.Shadows = false
		glow.Parent = hand
		TweenService:Create(glow, TweenInfo.new(0.28), { Brightness = 3.5 }):Play()
		Debris:AddItem(glow, 0.75)
		later(0.3, function()
			if glow.Parent then
				TweenService:Create(glow, TweenInfo.new(0.4), { Brightness = 0 }):Play()
				-- the fist lands: a tight flare at the hand (the eruption itself waits for confirmed contact)
				local a = attach(hand, nil, 0.8)
				emitter(a, {
					c0 = WHITE_HOT,
					c1 = ORANGE,
					rate = 0,
					life0 = 0.2,
					life1 = 0.4,
					speed0 = 6,
					speed1 = 14,
					size0 = 0.9,
					size1 = 0,
					spread = 180,
				}):Emit(16)
			end
		end)
	end
	-- follow-through: an ember streak off the fist; the showcase also arcs off both arms and shoulders
	later(0.26, function()
		if hand then
			ribbon(hand, if showcase then 0.9 else 0.45, 0.4, 0.45, GOLD, CRIMSON)
		end
		if showcase then
			for _, name in { "LeftHand", "LeftUpperArm", "RightUpperArm" } do
				local part = limb(character, name)
				if part then
					ribbon(part, 1.5, 0.45, 0.6, ORANGE, SMOKE)
				end
			end
			InfernoAscension.flare(character, 0.9)
		end
	end)
	if isLocal(character) then
		later(0.3, function()
			CameraFx.strikePunch(3, "R", 1.5)
		end)
	end
end

--------------------------------------------------------------------------------
-- Ability 2: Crimson Rush
--------------------------------------------------------------------------------

local RUSH_PREP = 0.24
local RUSH_SECONDS = 0.3

local function crimsonRush(character: Model)
	local root = limb(character, "HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not (root and humanoid) then
		return
	end
	local showcase = InfernoMoves.showcase(character)
	local dir = flatLook(root)
	local local_ = isLocal(character)
	track(1.2)

	-- preparation: low stance, flames gathering BEHIND the fighter and building
	local back = attach(root, CFrame.new(0, -0.7, 2.2), 1.6)
	local jets = emitter(back, {
		c0 = GOLD,
		c1 = CRIMSON,
		rate = 12,
		life0 = 0.3,
		life1 = 0.6,
		speed0 = 3,
		speed1 = 9,
		size0 = 1.3,
		size1 = 0.2,
		spread = 22,
		dir = Enum.NormalId.Back,
	})
	rampRate(jets, 90, RUSH_PREP)
	if local_ then
		CameraFx.setFovBias(-3)
	end

	later(RUSH_PREP, function()
		if not root.Parent or humanoid.Health <= 0 then
			return
		end
		-- the lunge itself is the server's (Combat.ability); this draws the flame trail behind it
		if local_ then
			CameraFx.setFovBias(7)
		end
		rampRate(jets, 160, 0.05)
		ribbon(root, 1.8, RUSH_SECONDS + 0.12, 0.7, GOLD, CRIMSON)
		Afterimage.trail(character, look.tint(ORANGE), RUSH_SECONDS, 0.05)
		InfernoAscension.dash(character, 0.9)
		if showcase then
			-- Lightning-Fire: jagged golden arcs crackling through the trail
			local mine = look
			task.spawn(function()
				local until_ = os.clock() + RUSH_SECONDS + 0.1
				while os.clock() < until_ and root.Parent do
					local p = root.Position
					local behind = p - dir * (2 + math.random() * 6)
					local off = Vector3.new(
						math.random() - 0.5,
						math.random() - 0.3,
						math.random() - 0.5
					) * 5
					LightningFx.bolt(
						p + Vector3.new(0, 0.5, 0) - dir,
						behind + off,
						0.24,
						5,
						1.4,
						0.16
					)
					task.wait(0.045)
					look = mine
				end
			end)
		end
	end)

	-- shoulder-first impact: a concentrated burst at the lead shoulder, back to idle
	later(RUSH_PREP + RUSH_SECONDS, function()
		stopAfter(jets, 0)
		if local_ then
			CameraFx.setFovBias(0) -- also when the body is gone by now: the lens is the player's, not the body's
		end
		if not root.Parent then
			return
		end
		local shoulder = root.Position + dir * 1.6 + Vector3.new(0, 1, 0)
		local _, a = anchorAt(shoulder, 1.5)
		emitter(a, {
			c0 = WHITE_HOT,
			c1 = ORANGE,
			rate = 0,
			life0 = 0.25,
			life1 = 0.5,
			speed0 = 10,
			speed1 = 26,
			size0 = 1.6,
			size1 = 0,
			spread = 55,
			accel = Vector3.new(0, 4, 0),
		}):Emit(if showcase then 56 else 36)
		if showcase then
			LightningFx.burst(shoulder, 7.5, 7, 0.3)
		end
		if local_ then
			CameraFx.impact(1.4)
			CameraFx.shake(0.5, 0.3)
		end
	end)
end

--------------------------------------------------------------------------------
-- Ability 3: Infernal Roar
--------------------------------------------------------------------------------

local ROAR_PREP = 0.3
local ROAR_SECONDS = 0.75

local function roarTelegraph(root: BasePart, reach: number, halfArc: number)
	local ground = GroundFx.groundPoint(root.Position)
	local f = flatLook(root)
	for side = -1, 1, 2 do
		local edge = (CFrame.Angles(0, math.rad(halfArc * side), 0) * f)
		local line = Instance.new("Part")
		line.Name = "RoarTelegraph"
		line.Anchored, line.CanCollide, line.CanQuery, line.CanTouch, line.CastShadow =
			true, false, false, false, false
		line.Material = Enum.Material.Neon
		line.Color = look.tint(ORANGE)
		line.Transparency = 0.35
		line.Size = Vector3.new(0.18, 0.05, reach)
		line.CFrame = CFrame.lookAt(
			ground + edge * (reach / 2) + Vector3.new(0, 0.1, 0),
			ground + edge * reach + Vector3.new(0, 0.1, 0)
		)
		line.Parent = workspace
		TweenService
			:Create(
				line,
				TweenInfo.new(ROAR_PREP + 0.35, Enum.EasingStyle.Quad),
				{ Transparency = 1 }
			)
			:Play()
		Debris:AddItem(line, ROAR_PREP + 0.45)
	end
end

-- What runs out along the ground with the wave the server resolves: arcs of ember at its speed and width, and behind each
-- a pane of hot air that only bends what is seen through it.
local function roarWave(root: BasePart, roar: AbilitiesConfig.AbilityDef)
	local ground = GroundFx.groundPoint(root.Position) + Vector3.new(0, 0.25, 0)
	local ahead = CFrame.lookAt(ground, ground + flatLook(root))
	local seconds = roar.rangeStuds / (roar.speedStudsPerSecond or 55)
	local half = math.atan2(roar.widthStuds / 2 + 1.5, roar.rangeStuds)
	local arcs = 4
	for i = 1, arcs do
		local out = roar.rangeStuds * i / arcs
		local waitMs = seconds * 1000 * (i - 0.5) / arcs
		local last: Vector3? = nil
		for k = 0, 6 do
			local angle = half * (k / 3 - 1)
			local at = (ahead * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -out)).Position
			if last then
				FxParts.bar(
					last,
					at,
					0.34,
					look.tint(if (k + i) % 2 == 0 then GOLD else ORANGE),
					360,
					OwnerLook.fade(look, 0.15),
					waitMs + math.abs(k - 3) * 12
				)
			end
			last = at
		end
		FxParts.show({
			shape = "Cylinder",
			color = Color3.new(1, 1, 1),
			from = ahead * CFrame.new(0, 1.6, -out * 0.8) * CFrame.Angles(0, math.pi / 2, 0),
			to = ahead * CFrame.new(0, 1.9, -out) * CFrame.Angles(0, math.pi / 2, 0),
			size = Vector3.new(0.1, 3, 3),
			grow = Vector3.new(0.05, 4 + i, 4 + i),
			alpha = 0.93,
			ms = 380,
			waitMs = waitMs,
			material = Enum.Material.Glass,
		})
	end
end

-- The edge of a body lit for a moment, never its face.
local function rimLight(character: Model, color: Color3, seconds: number)
	local rim = Instance.new("Highlight")
	rim.Name = "RoarRim"
	rim.FillTransparency = 1
	rim.OutlineColor = color
	rim.OutlineTransparency = OwnerLook.fade(look, 0.1)
	rim.DepthMode = Enum.HighlightDepthMode.Occluded
	rim.Parent = character
	TweenService:Create(rim, TweenInfo.new(seconds, Enum.EasingStyle.Quad), {
		OutlineTransparency = 1,
	}):Play()
	Debris:AddItem(rim, seconds + 0.1)
end

local function infernalRoar(character: Model)
	local head = limb(character, "Head")
	local root = limb(character, "HumanoidRootPart")
	if not (head and root) then
		return
	end
	local showcase = InfernoMoves.showcase(character)
	local local_ = isLocal(character)
	track(ROAR_PREP + ROAR_SECONDS + 0.8)
	-- the ground marks show the wave the server resolves: its real length and width
	local roar = if InfernoAscension.isAwakened(character)
		then AbilitiesConfig.awakened.InfernalRoar
		else AbilitiesConfig.defs.InfernalRoar
	roarTelegraph(root, roar.rangeStuds, math.deg(math.atan2(roar.widthStuds / 2, roar.rangeStuds)))

	-- gather: chest-swell embers around the cheeks and mouth, a glow building in the head
	for _, offset in
		{ CFrame.new(-0.5, -0.1, -0.35), CFrame.new(0.5, -0.1, -0.35), CFrame.new(0, -0.3, -0.6) }
	do
		local a = attach(head, offset, 1.2)
		local e = emitter(a, {
			c0 = GOLD,
			c1 = CRIMSON,
			rate = 8,
			life0 = 0.3,
			life1 = 0.55,
			speed0 = 0.5,
			speed1 = 3,
			size0 = 0.4,
			size1 = 0,
			spread = 80,
			dir = Enum.NormalId.Front,
		})
		rampRate(e, 70, ROAR_PREP)
		stopAfter(e, ROAR_PREP + 0.05)
	end
	local glow = Instance.new("PointLight")
	glow.Color = look.tint(ORANGE)
	glow.Range = 9
	glow.Brightness = 0
	glow.Shadows = false
	glow.Parent = head
	TweenService:Create(glow, TweenInfo.new(ROAR_PREP), { Brightness = 1.8 }):Play()
	Debris:AddItem(glow, ROAR_PREP + ROAR_SECONDS + 0.4)
	if local_ then
		CameraFx.setFovBias(-8) -- the camera creeps in over the shoulder as the breath is drawn
	end

	later(ROAR_PREP, function()
		if local_ then
			CameraFx.setFovBias(0)
		end
		if not head.Parent then
			return
		end
		local mouth = attach(head, CFrame.new(0, -0.28, -0.62), ROAR_SECONDS + 1.4)
		local widen = if showcase then 1.2 else 1
		local speedUp = if showcase then 1.1 else 1
		roarWave(root, roar)
		rimLight(character, look.tint(GOLD), ROAR_SECONDS)
		-- layered torrent: white-hot core, orange body, and a sheath that is smoke, not light. It lives as long as it
		-- takes to cross the cone, so it ends where the blow does
		local core = emitter(mouth, {
			c0 = WHITE_HOT,
			c1 = GOLD,
			rate = 90,
			life0 = 0.3,
			life1 = 0.42,
			speed0 = 58 * speedUp,
			speed1 = 74 * speedUp,
			size0 = 1,
			size1 = 0.4,
			spread = 5 * widen,
			dir = Enum.NormalId.Front,
			alpha = 0.15,
		})
		local body = emitter(mouth, {
			c0 = GOLD,
			c1 = ORANGE,
			rate = 64,
			life0 = 0.35,
			life1 = 0.5,
			speed0 = 40 * speedUp,
			speed1 = 52 * speedUp,
			size0 = 1.4,
			size1 = 0.6,
			spread = 11 * widen,
			dir = Enum.NormalId.Front,
			alpha = 0.35,
			glow = 0.6,
		})
		local sheath = emitter(mouth, {
			c0 = ORANGE,
			c1 = SMOKE,
			rate = 26,
			life0 = 0.45,
			life1 = 0.65,
			speed0 = 26 * speedUp,
			speed1 = 38 * speedUp,
			size0 = 1.6,
			size1 = 1.1,
			spread = 16 * widen,
			dir = Enum.NormalId.Front,
			alpha = 0.7,
			glow = 0.15,
			accel = Vector3.new(0, 3, 0),
		})
		local all = { core, body, sheath }
		if showcase then
			local sparks = emitter(mouth, {
				c0 = LightningFx.WHITE_GOLD,
				c1 = GOLD,
				rate = 50,
				life0 = 0.35,
				life1 = 0.6,
				speed0 = 70,
				speed1 = 95,
				size0 = 0.3,
				size1 = 0,
				spread = 20,
				dir = Enum.NormalId.Front,
				alpha = 0,
			})
			table.insert(all, sparks)
			local mine = look
			task.spawn(function()
				local until_ = os.clock() + ROAR_SECONDS
				while os.clock() < until_ and head.Parent do
					local from = head.Position
					local f = flatLook(root)
					local edge = CFrame.Angles(0, math.rad((math.random() - 0.5) * 50), 0) * f
					LightningFx.bolt(
						from,
						from
							+ edge * (10 + math.random() * 10)
							+ Vector3.new(0, (math.random() - 0.5) * 3, 0),
						0.22,
						6,
						1.5,
						0.16
					)
					task.wait(0.09)
					look = mine
				end
			end)
		end
		for _, e in all do
			stopAfter(e, ROAR_SECONDS)
		end
		if local_ then
			CameraFx.impact(2.4) -- and a violent snap back on release
			CameraFx.shake(0.9, 0.55)
		end
		if showcase then
			GroundFx.crack(root.Position + flatLook(root) * 6, 0.9, look.tint(GOLD))
		end
	end)
end

--------------------------------------------------------------------------------
-- Heavier imbuement while awakened, and the emotes
--------------------------------------------------------------------------------

-- Basic attack: an awakened fighter's fists burn
function InfernoMoves.swing(character: Model, stage: number)
	look = OwnerLook.of(character)
	if not InfernoAscension.isAwakened(character) then
		return
	end
	for _, name in { "RightHand", "LeftHand" } do
		local hand = limb(character, name)
		if hand then
			local a = attach(hand, nil, 0.8)
			stopAfter(
				emitter(a, {
					c0 = GOLD,
					c1 = CRIMSON,
					rate = 50,
					life0 = 0.25,
					life1 = 0.45,
					speed0 = 1,
					speed1 = 4,
					size0 = 0.7,
					size1 = 0,
					spread = 70,
				}),
				0.3
			)
		end
	end
	if stage >= 4 then
		InfernoAscension.flare(character, 1.4)
	end
end

-- Dash: the orange trail (Vfx/EmberTrail) along `way`; awakened, flame behind both feet and a wing flare as well
function InfernoMoves.dash(character: Model, way: Vector3)
	look = OwnerLook.of(character)
	EmberTrail.run(character, way, DashConfig.durationSeconds)
	if not InfernoAscension.isAwakened(character) then
		return
	end
	for _, name in { "LeftFoot", "RightFoot" } do
		local foot = limb(character, name)
		if foot then
			ribbon(foot, 0.4, 0.3, 0.6, GOLD, CRIMSON)
		end
	end
	InfernoAscension.dash(character, 0.8)
end

-- Jump: a ring of flame at the feet
function InfernoMoves.jump(character: Model)
	look = OwnerLook.of(character)
	local root = limb(character, "HumanoidRootPart")
	if not root or busy() then
		return
	end
	local awakened = InfernoAscension.isAwakened(character)
	track(1)
	local _, a = anchorAt(root.Position - Vector3.new(0, 2.8, 0), 1.4)
	local ring = emitter(a, {
		c0 = GOLD,
		c1 = ORANGE,
		rate = 0,
		life0 = 0.25,
		life1 = 0.45,
		speed0 = 10,
		speed1 = 18,
		size0 = 1.4,
		size1 = 0,
		spread = 5,
	})
	ring.Shape = Enum.ParticleEmitterShape.Disc
	ring.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	ring:Emit(if awakened then 36 else 20)
	if awakened then
		InfernoAscension.flare(character, 1.1)
	end
end

local function emoteIgnite(character: Model)
	local root = limb(character, "HumanoidRootPart")
	if not root then
		return
	end
	track(2.2)
	-- after the arms spread, both fists smack together in front of the chest at ~0.38 s
	later(0.38, function()
		if not root.Parent then
			return
		end
		local point = root.Position + flatLook(root) * 1.6 + Vector3.new(0, 0.7, 0)
		local _, a = anchorAt(point, 2)
		emitter(a, {
			c0 = WHITE_HOT,
			c1 = ORANGE,
			rate = 0,
			life0 = 0.3,
			life1 = 0.6,
			speed0 = 6,
			speed1 = 18,
			size0 = 1.4,
			size1 = 0,
			spread = 180,
		}):Emit(40)
		emitter(a, {
			c0 = LightningFx.WHITE_GOLD,
			c1 = GOLD,
			rate = 0,
			life0 = 0.5,
			life1 = 0.9,
			speed0 = 8,
			speed1 = 22,
			size0 = 0.3,
			size1 = 0,
			spread = 180,
			alpha = 0,
		}):Emit(36)
		local spiral = emitter(a, {
			c0 = GOLD,
			c1 = CRIMSON,
			rate = 40,
			life0 = 0.6,
			life1 = 0.9,
			speed0 = 2,
			speed1 = 5,
			size0 = 0.8,
			size1 = 0,
			spread = 18,
			accel = Vector3.new(0, 7, 0),
		})
		spiral.Rotation = NumberRange.new(0, 360)
		spiral.RotSpeed = NumberRange.new(240, 360)
		stopAfter(spiral, 1.1)
		-- the fire keeps spiralling up round the fists
		for _, name in { "LeftHand", "RightHand" } do
			local hand = limb(character, name)
			if hand then
				local h = attach(hand, nil, 1.6)
				stopAfter(
					emitter(h, {
						c0 = GOLD,
						c1 = ORANGE,
						rate = 45,
						life0 = 0.4,
						life1 = 0.7,
						speed0 = 1,
						speed1 = 3,
						size0 = 0.7,
						size1 = 0,
						spread = 40,
						accel = Vector3.new(0, 6, 0),
					}),
					1.2
				)
			end
		end
		if isLocal(character) then
			CameraFx.impact(0.7) -- a subtle nod
		end
	end)
end

local function emoteRoar(character: Model)
	local root = limb(character, "HumanoidRootPart")
	if not root then
		return
	end
	track(2.6)
	-- the roar flex shows off the wing: make sure the Inferno Ascension overlay is up for the pose
	InfernoAscension.activate(character, 3.2)
	InfernoAscension.flare(character, 1.5)
	later(0.42, function()
		if not root.Parent then
			return
		end
		LightningFx.aroundCharacter(character, 5)
		local _, a = anchorAt(root.Position - Vector3.new(0, 2.8, 0), 2.2)
		local ring = emitter(a, {
			c0 = GOLD,
			c1 = CRIMSON,
			rate = 0,
			life0 = 0.5,
			life1 = 0.8,
			speed0 = 14,
			speed1 = 24,
			size0 = 1.6,
			size1 = 0,
			spread = 4,
		})
		ring.Shape = Enum.ParticleEmitterShape.Disc
		ring.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
		ring:Emit(48)
		if isLocal(character) then
			CameraFx.impact(1.2)
			CameraFx.shake(0.5, 0.4)
		end
	end)
	local mine = look
	task.spawn(function()
		local until_ = os.clock() + 1.6
		while os.clock() < until_ and root.Parent do
			LightningFx.aroundCharacter(character, 2)
			task.wait(0.22)
			look = mine
		end
	end)
end

--------------------------------------------------------------------------------
-- Entry points
--------------------------------------------------------------------------------

local PLAYERS: { [number]: (Model) -> () } = { ignitionFist, crimsonRush, infernalRoar }

-- Wind-up and release of ability `slot` (1-3) on `character`. Local presentation only.
function InfernoMoves.play(character: Model, slot: number)
	look = OwnerLook.of(character)
	local fn = PLAYERS[slot]
	if fn and character.Parent then
		fn(character)
	end
end

local emotes: { [string]: (Model) -> () } = { ignite = emoteIgnite, roar = emoteRoar }

-- Clip name for an emote id, nil when unknown
InfernoMoves.EMOTE_CLIPS = table.freeze({ ignite = "EmoteIgnite", roar = "EmoteRoar" })

function InfernoMoves.emote(character: Model, id: string): boolean
	look = OwnerLook.of(character)
	local fn = emotes[id]
	if fn and character.Parent then
		fn(character)
		return true
	end
	return false
end

return InfernoMoves
