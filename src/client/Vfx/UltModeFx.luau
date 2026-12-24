--!strict
--[[
	The Awakened ways of moving (Config/UltModes) as everybody sees and hears them: ribbons of ember and shaking air under
	a flying Brawler, lanterns that lose their nerve on the Volt Herald's beat, the frost the Rime Warden leaves, the rings
	the Dawn Templar's chimes push out. The mode, when it began and whether a body is off the ground are attributes the
	server writes; the beats are worked out from its clock (Shared/UltModeRules); only the specials are events.

	One loop for every Awakened fighter. Shapes are Vfx/FxParts'. The frost is a ring of its own, because it lies there for
	seconds: MOST_FROST slabs for the whole server, the oldest taken first. Two ribbons and one looping sound for each body
	are the only instances made, and they go with the mode.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Afterimage = require("./Afterimage")
local AmbientCulling = require("../World/AmbientCulling")
local CameraFx = require("./CameraFx")
local FloorFx = require("./FloorFx")
local FoliageSway = require("../World/FoliageSway")
local FxParts = require("./FxParts")
local FxTint = require("./FxTint")
local GroundFx = require("./GroundFx")
local OwnerLook = require("./OwnerLook")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("../World/Quality")
local ReactiveEnvironmentClient = require("../World/ReactiveEnvironmentClient")
local Rig = require("../Feedback/Rig")
local Ring = require("./Ring")
local SfxController = require("../Audio/SfxController")
local UltModeConfig = require(ReplicatedStorage.Shared.Config.UltModes)
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)

type Ink = { core: Color3, glow: Color3, accent: Color3, alpha: number }
type Rider = {
	character: Model,
	root: BasePart,
	mode: UltModeConfig.Mode,
	since: number,
	ink: Ink,
	beat: number,
	nextAt: number,
	heading: number,
	last: Vector3?, -- where the last slab of frost was laid
	ribbons: { Trail },
	loop: SfxController.Loop?,
}
type Slab = { part: Part, bornAt: number, owner: Model? }

local FAR = 320 -- studs from the camera past which a fighter's mode draws nothing
local MOST_FROST = 72
local AWAY = CFrame.new(0, -960, 0)
local LOOPS: { [string]: string } =
	{ Flight = "UltFlight", Signal = "UltSignal", Skate = "UltSkate", Vigil = "HaloHum" }
local HIJACK = 260 -- studs the Volt Herald's beat reaches: the whole of an arena and its stands
local CHILL_EVERY = 0.35

local UltModeFx = {}

local riders: { [Model]: Rider } = {}
local chilled: { [Model]: number } = {}
local stepping: RBXScriptConnection? = nil
local folder: Folder? = nil

local frost = Ring.new(function()
	return Quality.count(MOST_FROST)
end, function(): Slab
	local home = folder
	if home == nil or home.Parent == nil then
		local made = Instance.new("Folder")
		made.Name = "ElementalFrost"
		made.Parent = workspace
		folder = made
		home = made
	end
	local part = Instance.new("Part")
	part.Name = "Frost"
	part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow =
		true, false, false, false, false
	part.Material = Enum.Material.Ice
	part.CFrame = AWAY
	part.Parent = home
	return { part = part, bornAt = 0, owner = nil }
end, function(slab: Slab)
	slab.part:Destroy()
end)

local function around(at: Vector3, angle: number, radius: number): Vector3
	return at + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

local function bolt(a: Vector3, b: Vector3, ink: Ink, thick: number, ms: number, wait: number?)
	local bends = math.clamp(math.floor((b - a).Magnitude / 5), 2, 7)
	local from = a
	for i = 1, bends do
		local wild = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
			* 2.4
		local to = if i == bends then b else a:Lerp(b, i / bends) + wild
		FxParts.bar(from, to, thick, ink.glow, ms, ink.alpha, wait)
		FxParts.bar(from, to, thick * 0.4, ink.core, ms, ink.alpha, wait)
		from = to
	end
end

local function ribbon(character: Model, limb: string, ink: Ink, width: number, life: number): Trail?
	local one = Rig.point(character, limb)
	local host = one and one.Parent
	if not (one and host) then
		return nil
	end
	local two = Instance.new("Attachment")
	two.Name = "UltRibbon"
	two.Position = one.Position + Vector3.new(0, width, 0)
	two.Parent = host
	local trail = Instance.new("Trail")
	trail.Name = "UltRibbon"
	trail.Attachment0, trail.Attachment1 = one, two
	trail.Color = ColorSequence.new(ink.core, ink.glow)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25 + ink.alpha * 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.1),
	})
	trail.Lifetime = life
	trail.LightEmission = 0.8
	trail.LightInfluence = 0
	trail.FaceCamera = true
	trail.Parent = two
	return trail
end

local function part(rider: Rider)
	for _, trail in rider.ribbons do
		if trail.Parent then
			trail.Parent:Destroy()
		end
	end
	if rider.loop then
		rider.loop.stop(0.4)
	end
	riders[rider.character] = nil
end

local function join(
	character: Model,
	root: BasePart,
	mode: UltModeConfig.Mode,
	since: number
): Rider
	local tint = FxTint.forCharacter(character)
	local ink: Ink = {
		core = tint.core,
		glow = tint.glow,
		accent = tint.accent,
		alpha = math.clamp(1 - OwnerLook.of(character).opacity, 0, 0.8),
	}
	local rider: Rider = {
		character = character,
		root = root,
		mode = mode,
		since = since,
		ink = ink,
		beat = 0,
		nextAt = 0,
		heading = 0,
		last = nil,
		ribbons = {},
		loop = SfxController.loop(character, "Root", LOOPS[mode.id]),
	}
	if mode.id == "Flight" then
		for _, limb in { "LeftFoot", "RightFoot" } do
			local made = ribbon(character, limb, ink, 0.7, 0.7)
			if made then
				table.insert(rider.ribbons, made)
			end
		end
	elseif mode.id == "Skate" then
		local made = ribbon(character, "RightHand", ink, 0.3, 0.45)
		if made then
			table.insert(rider.ribbons, made)
		end
	end
	riders[character] = rider
	return rider
end

--------------------------------------------------------------------------------
-- What each mode leaves behind as it goes; returns the seconds until the next look
--------------------------------------------------------------------------------

local GOING: { [string]: (rider: Rider, now: number, speed: number) -> number } = {
	Flight = function(rider, _, speed)
		local aloft = rider.character:GetAttribute(UltModeRules.ALOFT) == true
		for _, trail in rider.ribbons do
			trail.Enabled = aloft
		end
		if not aloft then
			return 0.1
		end
		local ink = rider.ink
		for _, side in { "LeftFoot", "RightFoot" } do
			local point = Rig.point(rider.character, side)
			local at = if point then point.WorldPosition else rider.root.Position
			local down = Vector3.new(math.random() - 0.5, -2.2 - math.random(), math.random() - 0.5)
			FxParts.show({
				shape = "Block",
				color = if math.random() < 0.35 then ink.core else ink.glow,
				from = CFrame.new(at) * CFrame.Angles(math.random() * 3, math.random() * 3, 0),
				to = CFrame.new(at + down) * CFrame.Angles(math.random() * 6, 0, math.random() * 6),
				size = Vector3.one * 0.42,
				grow = Vector3.one * 0.06,
				alpha = 0.1 + ink.alpha,
				ms = 420,
			})
		end
		if math.random() < 0.4 then
			-- the air over a fire: a clear lens that slides off behind him
			FxParts.show({
				shape = "Ball",
				color = ink.core,
				from = CFrame.new(rider.root.Position - Vector3.new(0, 2.4, 0)),
				to = CFrame.new(rider.root.Position - Vector3.new(0, 5.5, 0)),
				size = Vector3.one * 1.6,
				grow = Vector3.one * 3.6,
				alpha = 0.93,
				ms = 480,
				material = Enum.Material.Glass,
			})
		end
		return if speed > 60 then 0.05 else 0.09
	end,
	Signal = function(rider, _, speed)
		if speed > 8 and math.random() < 0.6 then
			local at = rider.root.Position
			bolt(
				at - Vector3.new(0, 2.4, 0),
				around(at - Vector3.new(0, 2.8, 0), math.random() * 6.28, 2.6),
				rider.ink,
				0.12,
				110
			)
		end
		return 0.12 + math.random() * 0.16
	end,
	Skate = function(rider, now, speed)
		local at = rider.root.Position
		local last = rider.last
		if last and (at - last).Magnitude > 14 then
			last = nil -- carried or thrown: no streak through the air
		end
		if last == nil then
			rider.last = at
			return 0.03
		end
		local gap = (at - last) * Vector3.new(1, 0, 1)
		if gap.Magnitude < 2.6 then
			return 0.03
		end
		rider.last = at
		local ground = GroundFx.groundPoint(at)
		if at.Y - ground.Y > 5 then
			return 0.05
		end
		local slab = frost.take()
		local middle = Vector3.new((at.X + last.X) / 2, ground.Y + 0.07, (at.Z + last.Z) / 2)
		slab.part.Color = rider.ink.glow:Lerp(Color3.new(1, 1, 1), 0.45)
		slab.part.Size = Vector3.new(2.2 + math.random() * 1.2, 0.1, gap.Magnitude + 0.7)
		slab.part.CFrame = CFrame.lookAt(middle, middle + gap)
		slab.part.Transparency = 0.4 + rider.ink.alpha * 0.4
		slab.bornAt, slab.owner = now, rider.character
		-- a hard bend throws ice off the outside edge
		local heading = math.atan2(gap.X, gap.Z)
		local bend = (heading - rider.heading + math.pi) % (2 * math.pi) - math.pi
		rider.heading = heading
		if math.abs(bend) > 0.28 and speed > 24 then
			local out = CFrame.lookAt(Vector3.zero, gap).RightVector * (if bend > 0 then 1 else -1)
			for i = 1, 4 do
				FxParts.show({
					shape = "Wedge",
					color = rider.ink.core,
					from = CFrame.new(ground) * CFrame.Angles(i, i * 2, 0),
					to = CFrame.new(ground + out * (2 + i) + Vector3.new(0, 1.6 + i * 0.3, 0))
						* CFrame.Angles(i * 3, i, 1),
					size = Vector3.one * 0.45,
					grow = Vector3.one * 0.08,
					alpha = 0.25 + rider.ink.alpha * 0.6,
					ms = 420,
					material = Enum.Material.Glass,
				})
			end
		end
		return 0.03
	end,
	Vigil = function(rider)
		local feet = rider.root.Position - Vector3.new(0, 3.4, 0)
		FxParts.show({
			shape = "Cylinder",
			color = rider.ink.glow,
			from = CFrame.new(feet) * CFrame.Angles(0, 0, math.pi / 2),
			to = CFrame.new(feet - Vector3.new(0, 1.4, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			size = Vector3.new(0.12, 3.4, 3.4),
			grow = Vector3.new(0.04, 1, 1),
			alpha = 0.55 + rider.ink.alpha * 0.4,
			ms = 700,
		})
		return 0.32
	end,
}

-- On the beat of a class that has one.
local function beat(rider: Rider, count: number)
	local at = rider.root.Position
	local ground = GroundFx.groundPoint(at) + Vector3.new(0, 0.15, 0)
	local ink = rider.ink
	if rider.mode.id == "Signal" then
		SfxController.at(
			rider.character,
			"Chest",
			"UltBeat",
			{ pitch = if count % 4 == 0 then 0.75 else 1 }
		)
		FloorFx.fork(ground, 16, ink.glow, 420, 0.6 + ink.alpha * 0.3)
		AmbientCulling.falter(at, HIJACK, if count % 4 == 0 then 0.5 else 0.22)
		Afterimage.glitch(rider.character, ink.glow, ink.core)
	elseif rider.mode.id == "Vigil" then
		local radius = UltModeConfig.aura.radius
		SfxController.at(rider.character, "Chest", "UltChime", { pitch = 1 + (count % 3) * 0.12 })
		FloorFx.rosette(ground, radius, ink.glow, 520, 0.5 + ink.alpha * 0.4)
		FloorFx.rosette(ground, radius * 0.75, ink.core, 420, 0.55 + ink.alpha * 0.4, 70)
		for i = 1, 6 do
			local from = around(at, i / 6 * math.pi * 2, 2)
			FxParts.bar(
				from,
				around(at, i / 6 * math.pi * 2, 5),
				0.16,
				ink.core,
				260,
				0.1 + ink.alpha
			)
		end
		FoliageSway.shock(at, radius * 1.6, 0.5, 0, 0)
	end
end

--------------------------------------------------------------------------------
-- Specials (UltMove events)
--------------------------------------------------------------------------------

local function mine(character: Model): boolean
	return character == Players.LocalPlayer.Character
end

local MOVES: { [string]: (character: Model, ink: Ink, at: Vector3, to: Vector3, seconds: number) -> () } =
	{
		Mark = function(character, ink, at, _, seconds)
			-- where he will come down: two rings that close on it for as long as he hangs there
			local ms = (seconds + 0.25) * 1000
			for i, radius in { UltModeConfig.dive.radius, UltModeConfig.dive.radius * 0.55 } do
				FxParts.show({
					shape = "Cylinder",
					color = if i == 1 then ink.glow else ink.core,
					from = CFrame.new(at + Vector3.new(0, 0.2, 0))
						* CFrame.Angles(0, 0, math.pi / 2),
					size = Vector3.new(0.08, radius * 2, radius * 2),
					grow = Vector3.new(0.08, 3, 3),
					alpha = 0.6, -- a warning: never fainter for being somebody else's
					ms = ms,
					ease = "in",
					material = Enum.Material.ForceField,
				})
			end
			SfxController.at(character, "Chest", "UltDive")
		end,
		Slam = function(character, ink, at)
			local up = Vector3.new(0, 0.2, 0)
			ReactiveEnvironmentClient.blow(character, at, 24, 9)
			FloorFx.flame(at + up, UltModeConfig.dive.radius * 1.1, ink.glow, 460, 0.45)
			FloorFx.flame(at + up, UltModeConfig.dive.radius * 0.7, ink.core, 340, 0.4, 60)
			for i = 1, 12 do
				local angle = i / 12 * math.pi * 2
				FxParts.show({
					shape = "Wedge",
					color = if i % 3 == 0 then ink.core else ink.accent,
					from = CFrame.new(at) * CFrame.Angles(i, i, 0),
					to = CFrame.new(
						around(at, angle, 7 + i % 4) + Vector3.new(0, 4 + i % 3 * 2, 0)
					) * CFrame.Angles(i * 3, i * 2, 0),
					size = Vector3.one * 1.1,
					grow = Vector3.one * 0.15,
					alpha = ink.alpha,
					ms = 620,
					material = Enum.Material.Basalt,
				})
			end
			SfxController.playAtPosition("SkyDropImpact", at, { owner = character, volume = 0.8 })
			SfxController.playAtPosition("ImpactBass", at, { owner = character })
		end,
		Boost = function(character, ink, at)
			FloorFx.flame(at, 4, ink.core, 260, 0.4 + ink.alpha * 0.4)
			Afterimage.trail(character, ink.glow, 0.4, 0.07)
			SfxController.at(character, "Root", "DashBurst")
			if mine(character) then
				CameraFx.kick(6)
			end
		end,
		Zip = function(character, ink, at, to)
			bolt(at, to, ink, 0.5, 220)
			bolt(at, to, ink, 0.25, 260, 50)
			Afterimage.glitch(character, ink.glow, ink.core)
			Afterimage.trail(character, ink.glow, 0.25, 0.05)
			SfxController.at(character, "Root", "VoltRush")
			if mine(character) then
				CameraFx.kick(5)
			end
		end,
		Arc = function(character, ink, at, to)
			bolt(at, to, ink, 0.32, 200)
			FloorFx.fork(to - Vector3.new(0, 2.6, 0), 3.4, ink.glow, 260, 0.5)
			SfxController.playAtPosition("VoltHit", to, { owner = character })
		end,
		Shatter = function(character, ink, at)
			for i = 1, 5 do
				local angle = i / 5 * math.pi * 2 + at.X
				local foot = around(at, angle, 0.8 + i % 2 * 1.4)
				local top = foot
					+ Vector3.new(math.cos(angle) * 1.6, 3.4 + i % 3, math.sin(angle) * 1.6)
				FxParts.show({
					shape = "Block",
					color = if i % 2 == 0 then ink.core else ink.glow,
					from = CFrame.lookAt(foot, top) * CFrame.Angles(0, 0, 0.7),
					to = CFrame.lookAt(foot:Lerp(top, 0.6), top) * CFrame.Angles(0, 0, 0.7),
					size = Vector3.new(0.7, 0.7, 1),
					grow = Vector3.new(0.4, 0.4, 4.4),
					alpha = 0.2 + ink.alpha * 0.6,
					ms = 560,
					waitMs = i * 18,
					material = Enum.Material.Glass,
				})
			end
			frost.each(function(slab: Slab)
				if slab.owner == character and (slab.part.Position - at).Magnitude < 8 then
					slab.bornAt = 0
				end
			end)
			SfxController.playAtPosition("RimeImpact", at, { owner = character, volume = 0.6 })
		end,
		Vesper = function(character, ink, at)
			local ground = GroundFx.groundPoint(at) + Vector3.new(0, 0.2, 0)
			local radius = UltModeConfig.aura.vesperRadius
			FxParts.pillar(ground, 16, 5, ink.core, 460, 0.45 + ink.alpha * 0.4)
			for i = 1, 3 do
				FloorFx.rosette(
					ground,
					radius * i / 3,
					if i == 2 then ink.core else ink.glow,
					520,
					0.45,
					i * 60
				)
			end
			ReactiveEnvironmentClient.blow(character, ground, radius, 7)
			SfxController.at(character, "Chest", "DawnImpact")
		end,
	}

function UltModeFx.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	if event.kind ~= "UltMove" then
		return
	end
	local character = characterOf(event.who :: number)
	local show = MOVES[event.move :: string]
	if not character or not show then
		return
	end
	local at = Vector3.new(event.x :: number, event.y :: number, event.z :: number)
	local camera = workspace.CurrentCamera
	if camera and (camera.CFrame.Position - at).Magnitude > FAR then
		return
	end
	local rider = riders[character]
	local ink = if rider then rider.ink else nil
	if ink == nil then
		local tint = FxTint.forCharacter(character)
		ink = { core = tint.core, glow = tint.glow, accent = tint.accent, alpha = 0 }
	end
	local to = if event.tx
		then Vector3.new(event.tx, event.ty :: number, event.tz :: number)
		else at
	show(character, ink :: Ink, at, to, event.seconds or 0)
end

--------------------------------------------------------------------------------

-- A fighter somebody's frost has slowed: flakes at the feet for as long as it lasts.
local function chill(character: Model, root: BasePart, now: number, serverNow: number)
	local untilTime = character:GetAttribute(UltModeRules.SLOWED)
	if type(untilTime) ~= "number" or untilTime <= serverNow then
		chilled[character] = nil
		return
	end
	if now < (chilled[character] or 0) then
		return
	end
	chilled[character] = now + CHILL_EVERY
	for i = 1, 2 do
		local at = around(root.Position - Vector3.new(0, 2.6, 0), now * 5 + i * 3, 1.3)
		FxParts.show({
			shape = "Wedge",
			color = Color3.fromRGB(206, 240, 255),
			from = CFrame.new(at),
			to = CFrame.new(at + Vector3.new(0, 1.3, 0)) * CFrame.Angles(2, 2, 0),
			size = Vector3.one * 0.32,
			grow = Vector3.one * 0.06,
			alpha = 0.3,
			ms = 600,
			material = Enum.Material.Glass,
		})
	end
end

local function step()
	local now, serverNow = os.clock(), workspace:GetServerTimeNow()
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not (character and root and root:IsA("BasePart")) then
			continue
		end
		chill(character, root, now, serverNow)
		local id = character:GetAttribute(UltModeRules.MODE)
		local since = character:GetAttribute(UltModeRules.SINCE)
		local rider: Rider? = riders[character]
		if rider and rider.mode.id ~= id then
			part(rider)
			rider = nil
		end
		if id == nil or type(since) ~= "number" then
			continue
		end
		if rider == nil then
			local mode = UltModeRules.modeOf(OwnerLook.classOf(character))
			if mode.id ~= id then
				continue -- the class has not arrived yet
			end
			rider = join(character, root, mode, since)
		end
		local one = rider :: Rider
		if (root.Position - eye).Magnitude > FAR then
			continue
		end
		if now >= one.nextAt then
			local velocity = root.AssemblyLinearVelocity
			local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			one.nextAt = now + GOING[one.mode.id](one, now, speed)
		end
		local count = UltModeRules.beats(one.mode, one.since, serverNow)
		if count and count ~= one.beat then
			one.beat = count
			beat(one, count)
		end
	end
	for character, rider in riders do
		if not character.Parent then
			part(rider)
		end
	end
	for character in chilled do
		if not character.Parent then
			chilled[character] = nil
		end
	end
	local life = UltModeConfig.frost.seconds
	frost.each(function(slab: Slab)
		if slab.owner then
			local age = now - slab.bornAt
			if age >= life then
				slab.owner = nil
				slab.part.CFrame = AWAY
			elseif age > life * 0.6 then
				slab.part.Transparency = 0.4 + 0.6 * (age / life - 0.6) / 0.4
			end
		end
	end)
end

function UltModeFx.start()
	if stepping == nil then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

function UltModeFx.count(): number
	local count = 0
	for _ in riders do
		count += 1
	end
	return count
end

function UltModeFx.clearAll()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	for _, rider in riders do
		part(rider)
	end
	table.clear(chilled)
	frost.clear()
	if folder then
		folder:Destroy()
		folder = nil
	end
end

return UltModeFx
