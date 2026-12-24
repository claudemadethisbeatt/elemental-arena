--!strict
--[[
	Combat feedback in the world (docs/ARCHITECTURE.md, Client presentation): what a player SEES of a cast, a
	flying ability, a hit, a swing, a dash, a burning fighter, a reaction and a cloud. It reads two things the
	server already publishes (Shared/Presentation): the CombatHappened events and the Combat* attributes on
	characters. It never sends anything and never changes an outcome. 3D only: the 2D HUD is src/client/Hud
	(Developer 2).

	Every effect is built from parts and emitters with no asset IDs (none exist yet), lives under one local
	folder, is capped in number, and is removed with its character or on stop(). Sound is not here: it needs
	uploaded assets. The camera has no owner yet, so Feedback/CameraFeel only nudges the local Humanoid's
	CameraOffset. All of it is Provisional; nobody has seen it.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local AwakeningConfig = require(ReplicatedStorage.Shared.Config.Awakening)
local Elements = require(ReplicatedStorage.Shared.Config.Elements)
local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local LightComboConfig = require(ReplicatedStorage.Shared.Config.LightCombo)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Reactions = require(ReplicatedStorage.Shared.Config.Reactions)
local Statuses = require(ReplicatedStorage.Shared.Config.Statuses)
local Styles = require(ReplicatedStorage.Shared.Styles)

local AnimationController = require(script.Parent.Parent.Animation.AnimationController)
local CameraFeel = require(script.Parent.CameraFeel)
local ClassFx = require(script.Parent.Parent.Vfx.ClassFx)
local DummyFaces = require(script.Parent.Parent.World.DummyFaces)
local Effects = require(script.Parent.Effects)
local Fighters = require(script.Parent.Fighters)
local FlourishFx = require(script.Parent.FlourishFx)
local FxTint = require(script.Parent.Parent.Vfx.FxTint)
local GuardFx = require(script.Parent.GuardFx)
local GuardShield = require(script.Parent.GuardShield)
local HitFeedback = require(script.Parent.Parent.Vfx.HitFeedback)
local Imbue = require(script.Parent.Imbue)
local KoFx = require(script.Parent.KoFx)
local Mixer = require(script.Parent.Parent.Audio.Mixer)
local MoveFeedback = require(script.Parent.Parent.Vfx.MoveFeedback)
local PathAudio = require(script.Parent.Parent.Audio.PathAudio)
local ReactiveEnvironmentClient = require(script.Parent.Parent.World.ReactiveEnvironmentClient)
local RemoteAnimator = require(script.Parent.Parent.Animation.RemoteAnimator)
local ShockwaveFx = require(script.Parent.Parent.Vfx.ShockwaveFx)
local SlideFx = require(script.Parent.Parent.Vfx.SlideFx)
local Sounds = require(script.Parent.Sounds)
local UltModeFx = require(script.Parent.Parent.Vfx.UltModeFx)

local MAX_EFFECTS = 60 -- at once; past it new bursts are skipped, never queued
local MELEE_COLOR = Color3.fromRGB(255, 205, 130)
local BLOCK_COLOR = Color3.fromRGB(175, 215, 255)
local STEAM_COLOR = Color3.fromRGB(235, 245, 250)
local DASH_COLOR = Color3.fromRGB(230, 235, 245)
local SMOKE_COLOR = Color3.fromRGB(150, 150, 155)
-- The effects a character carries, by name, so stop() can remove exactly these.
local FLASH, WIND, FLAME, AURA, SOAK =
	"HitFlash", "CastWind", "BurnFlame", "AwakenedAura", "SoakDrops"

local FeedbackController = {}

local folder: Folder? = nil
local connections: { RBXScriptConnection } = {}
local clouds: { [number]: BasePart } = {}
local live = 0
local session = 0 -- a late removal from an earlier start() must not change this start()'s count
local burnWatchers: { [Model]: { RBXScriptConnection } } = {}
local auraWatchers: { [Model]: { RBXScriptConnection } } = {}
local soakWatchers: { [Model]: { RBXScriptConnection } } = {}

local function remember(connection: RBXScriptConnection)
	table.insert(connections, connection)
end

local function effects(): Folder
	if folder == nil or folder.Parent == nil then
		local made = Instance.new("Folder")
		made.Name = "CombatFeedback"
		made.Parent = Workspace
		folder = made
	end
	return folder :: Folder
end

-- Counts an instance against MAX_EFFECTS until it is gone, and removes it after `lifetime`.
local function track(instance: Instance, lifetime: number)
	live += 1
	local mine = session
	instance.Destroying:Once(function()
		if mine == session then
			live = math.max(0, live - 1)
		end
	end)
	Debris:AddItem(instance, lifetime)
end

local characterOf = Fighters.characterOf

-- The definition of an ability as cast: the activation cast is not in `defs`, and an Awakened caster casts the
-- awakened form (longer wind-up, wider wave), so the effect must match what the server does.
local function abilityDef(abilityId: string?, who: number?): AbilitiesConfig.AbilityDef?
	if abilityId == nil then
		return nil
	elseif abilityId == AwakeningConfig.cast.id then
		return AwakeningConfig.cast
	end
	local base = AbilitiesConfig.defs[abilityId]
	local character = if who then characterOf(who) else nil
	if base and character then
		local until_ = character:GetAttribute(Presentation.awakeningUntilAttribute())
		if FeedbackLook.statusOn(until_, Workspace:GetServerTimeNow()) then
			return AbilitiesConfig.awakened[abilityId] or base
		end
	end
	return base
end

-- What each caster's current cast was, decided when it began: the server fixes the form at the start, and
-- Awakening may run out before the effect leaves.
local castDefs: { [number]: AbilitiesConfig.AbilityDef } = {}

local function colorOf(abilityId: string?): Color3
	local def = abilityDef(abilityId, nil)
	if def then
		return Color3.fromHex(Elements[def.element].palette[1])
	end
	return MELEE_COLOR
end

-- A name is not a type: a stray child with the right name and the wrong class must not throw later.
local function rootPart(character: Model): BasePart?
	local root = character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- `glow` is how much the particles shine: 1 for fire and sparks, 0 for smoke.
local function emitter(color: Color3, speed: number, size: number, glow: number?): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Color = ColorSequence.new(color)
	made.LightEmission = glow or 1
	made.Speed = NumberRange.new(speed * 0.5, speed)
	made.Lifetime = NumberRange.new(0.25, 0.5)
	made.SpreadAngle = Vector2.new(180, 180)
	made.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	made.Rate = 0
	return made
end

-- A one-off spray of sparks at `position`.
local function burst(
	position: Vector3,
	color: Color3,
	count: number,
	speed: number,
	size: number,
	glow: number?
)
	if live >= MAX_EFFECTS then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	local sparks = emitter(color, speed, size, glow)
	sparks.Parent = anchor
	anchor.Parent = effects()
	track(anchor, 1.5)
	sparks:Emit(count)
end

-- The glow a fighter gives for a moment when hit, reused for the whole life of the character.
local flashTweens: { [Highlight]: Tween } = {}

local function flash(character: Model, color: Color3, seconds: number)
	local found = character:FindFirstChild(FLASH)
	if found and not found:IsA("Highlight") then
		return
	end
	local glow: Highlight
	if found then
		glow = found
	else
		glow = Instance.new("Highlight")
		glow.Name = FLASH
		glow.OutlineTransparency = 1
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = character
		local made = glow
		made.Destroying:Once(function()
			flashTweens[made] = nil
		end)
	end
	local running = flashTweens[glow]
	if running then
		running:Cancel()
	end
	glow.FillColor = color
	glow.FillTransparency = 0.35
	local tween = TweenService:Create(glow, TweenInfo.new(seconds), { FillTransparency = 1 })
	flashTweens[glow] = tween
	tween:Play()
end

-- A thin flat ribbon of light from `from` along the unit direction `way`, which fades as it goes: a swing's or a
-- dash's streak. It is a translucent line, not a wall, so it cannot hide the fighter in front of it.
local function streak(
	from: Vector3,
	way: Vector3,
	color: Color3,
	length: number,
	width: number,
	seconds: number
)
	if live >= MAX_EFFECTS then
		return
	end
	local ribbon = Instance.new("Part")
	ribbon.Anchored = true
	ribbon.CanCollide = false
	ribbon.CanQuery = false
	ribbon.CanTouch = false
	ribbon.Material = Enum.Material.Neon
	ribbon.Color = color
	ribbon.Transparency = 0.4
	ribbon.Size = Vector3.new(width, 0.2, length)
	ribbon.CFrame = CFrame.lookAt(from + way * (length / 2), from + way * length)
	ribbon.Parent = effects()
	track(ribbon, seconds + 0.3)
	TweenService
		:Create(ribbon, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Transparency = 1,
			Size = Vector3.new(width * 0.3, 0.2, length),
		})
		:Play()
end

-- The direction an attacker or dasher faces or moves, flat and unit; nil if it points nowhere.
local function flatUnit(vector: Vector3): Vector3?
	local flat = Vector3.new(vector.X, 0, vector.Z)
	return if flat.Magnitude > 0.1 then flat.Unit else nil
end

-- A melee stage's color: the element of the status it leaves (the flame finisher is fire), else plain.
local function stageColor(stage: LightComboConfig.Stage): Color3
	local status = if stage.status then Statuses[stage.status] else nil
	return if status then Color3.fromHex(Elements[status.element].palette[1]) else MELEE_COLOR
end

local function onSwing(event: Presentation.Event)
	local character = characterOf(event.who :: number)
	local root = character and rootPart(character)
	local way = if root then flatUnit(root.CFrame.LookVector) else nil
	if character == nil or root == nil or way == nil or ClassFx.has(character) then
		return -- a class with strokes of its own needs no plain streak under them
	end
	-- The fighter's own combo: the Vanguard's three strokes end on its finisher, not on the Brawler's fourth.
	local combo = Styles.comboOf(character:GetAttribute(Presentation.styleAttribute()))
	local stages = #combo.stages
	local look = FeedbackLook.swing(event.stage :: number, stages)
	local stage = combo.stages[math.clamp(math.floor(event.stage :: number), 1, stages)]
	local color = stageColor(stage)
	local from = root.Position + way * 1.5 + Vector3.new(0, 0.5, 0)
	streak(from, way, color, look.length, look.width, look.seconds)
	if look.sparks > 0 then
		burst(from + way * look.length, color, look.sparks, 22, 0.9)
	end
end

-- A short burst of dust behind the dasher; the trail is Vfx/EmberTrail's.
local function onDash(event: Presentation.Event)
	local character = characterOf(event.who :: number)
	local root = character and rootPart(character)
	local back = flatUnit(Vector3.new(-(event.dx :: number), 0, -(event.dz :: number)))
	if character == nil or root == nil or back == nil or ClassFx.has(character) then
		return
	end
	burst(root.Position + back * 2.5 - Vector3.new(0, 2, 0), DASH_COLOR, 10, 14, 0.8)
end

-- A cast that never left: its wind-up stops at once, and a small grey puff marks it.
local function onInterrupted(event: Presentation.Event)
	castDefs[event.who :: number] = nil -- the cast never launches: forget it
	local character = characterOf(event.who :: number)
	local root = character and rootPart(character)
	if root == nil then
		return
	end
	-- Casts overlap their lingering emitters, so every wind-up on the root stops, not just the first found.
	for _, child in root:GetChildren() do
		if child.Name == WIND and child:IsA("ParticleEmitter") then
			child.Enabled = false
		end
	end
	burst(root.Position + Vector3.new(0, 1.5, 0), SMOKE_COLOR, 8, 6, 1.4, 0)
end

local function onCast(event: Presentation.Event)
	local def = abilityDef(event.ability, event.who :: number)
	if def then
		castDefs[event.who :: number] = def
	end
	local character = characterOf(event.who :: number)
	local root = character and rootPart(character)
	if def == nil or root == nil or live >= MAX_EFFECTS then
		return
	end
	-- Particles leave the character's own root while it winds up, so they follow it through a lunge.
	local wind = emitter(colorOf(event.ability), 6, 1.2)
	wind.Name = WIND
	wind.Rate = 60
	wind.Parent = root
	track(wind, def.castSeconds + 0.6)
	task.delay(def.castSeconds, function()
		wind.Enabled = false
	end)
end

local function onLaunch(event: Presentation.Event)
	local cast = castDefs[event.who :: number]
	castDefs[event.who :: number] = nil
	local def = if cast and cast.id == event.ability
		then cast
		else abilityDef(event.ability, event.who :: number)
	if def == nil or live >= MAX_EFFECTS then
		return
	end
	local from = Vector3.new(event.x :: number, event.y :: number, event.z :: number)
	local way = Vector3.new(event.dx :: number, 0, event.dz :: number)
	local range = event.range :: number
	local caster = characterOf(event.who :: number)
	if def.shape == "Strike" then
		-- A blow erupts where it lands and sends nothing (Phase 2.6): sparks at the place. Its shape is the class's own
		-- (Vfx/ClassFx, Vfx/InfernoMoves); a ball of light the width of the blow only hid who was standing in it.
		burst(from + way * (range * 0.6), colorOf(event.ability), 22, 26, 0.8)
		return
	end
	if caster and ClassFx.has(caster) then
		return -- it has drawn the flight already, at the speed the server flies it
	end
	-- a line on the ground where the wave is now: how wide it is and how far it has come, and nothing one cannot see over
	local seconds = FeedbackLook.travelSeconds(range, def.speedStudsPerSecond :: number)
	from -= Vector3.new(0, 2.6, 0)
	local wave = Instance.new("Part")
	wave.Anchored = true
	wave.CanCollide = false
	wave.CanQuery = false
	wave.CanTouch = false
	wave.Material = Enum.Material.Neon
	wave.Color = colorOf(event.ability)
	wave.Transparency = 0.35
	wave.Size = Vector3.new(def.widthStuds, 0.2, 0.7)
	wave.CFrame = CFrame.lookAt(from, from + way)
	wave.Parent = effects()
	track(wave, seconds + 0.5)
	TweenService
		:Create(wave, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			CFrame = CFrame.lookAt(from + way * range, from + way * (range + 1)),
			Transparency = 1,
		})
		:Play()
end

local function onHit(event: Presentation.Event)
	local character = characterOf(event.who :: number)
	local root = character and rootPart(character)
	if character == nil or root == nil then
		return
	end
	local blocked = event.blocked :: boolean
	local look = FeedbackLook.hit(event.amount :: number, blocked)
	local striker = if event.by then characterOf(event.by) else nil
	local color = if blocked
		then BLOCK_COLOR
		elseif event.ability == nil and striker and ClassFx.has(striker) then FxTint.forCharacter(
			striker
		).glow
		else colorOf(event.ability)
	flash(character, color, look.flashSeconds)
	burst(root.Position, color, look.sparks, 18, 0.7)
	-- A push is a hit of an ability that has one and was not blocked: add a heavier burst so it reads as a shove.
	local def = if event.ability then AbilitiesConfig.defs[event.ability] else nil
	if def and def.knockbackStuds and not blocked then
		burst(root.Position, color, 24, 40, 1.2)
	end
end

local function onReaction(event: Presentation.Event)
	burst(
		Vector3.new(event.x :: number, event.y :: number, event.z :: number),
		STEAM_COLOR,
		30,
		14,
		2
	)
end

local function onCloudStart(event: Presentation.Event)
	local id = event.id :: number
	if clouds[id] then
		return
	end
	local radius = Reactions.Steam.radiusStuds
	local cloud = Instance.new("Part")
	cloud.Shape = Enum.PartType.Ball
	cloud.Anchored = true
	cloud.CanCollide = false
	cloud.CanQuery = false
	cloud.CanTouch = false
	cloud.Material = Enum.Material.SmoothPlastic
	cloud.Color = STEAM_COLOR
	cloud.Transparency = 0.75
	cloud.Size = Vector3.one * radius * 2
	cloud.Position = Vector3.new(event.x :: number, event.y :: number, event.z :: number)
	cloud.Parent = effects()
	clouds[id] = cloud
	-- The server ends a cloud with CloudEnd (also when its owner leaves); stop() clears any left.
	cloud.Destroying:Once(function()
		clouds[id] = nil
	end)
end

local function onCloudEnd(event: Presentation.Event)
	local cloud: BasePart? = clouds[event.id :: number]
	if cloud == nil then
		return
	end
	clouds[event.id :: number] = nil
	TweenService:Create(cloud, TweenInfo.new(0.4), { Transparency = 1 }):Play()
	Debris:AddItem(cloud, 0.5)
end

-- The activation ring: a big one-off burst so every player in the arena sees it happen. The aura that stays is
-- watchTimed's.
local function onAwakened(event: Presentation.Event)
	local character = characterOf(event.who :: number)
	local root = character and rootPart(character)
	if character and root then
		burst(
			root.Position + Vector3.new(0, 1.5, 0),
			FxTint.forCharacter(character).glow,
			46,
			28,
			1.4
		)
	end
end

local handlers: { [string]: (Presentation.Event) -> () } = {
	Cast = onCast,
	Interrupted = onInterrupted,
	Swing = onSwing,
	Dash = onDash,
	Launch = onLaunch,
	Hit = onHit,
	Reaction = onReaction,
	CloudStart = onCloudStart,
	CloudEnd = onCloudEnd,
	Awakened = onAwakened,
}

-- A fighter carries an emitter named `name` for as long as the server says `attribute` lasts (a status: Burning,
-- Awakened). `build` makes it on first use. `watchers` holds the connection until the character is destroyed.
local function watchTimed(
	character: Model,
	attribute: string,
	name: string,
	build: () -> ParticleEmitter,
	watchers: { [Model]: { RBXScriptConnection } }
)
	local token = 0
	local retries = 8 -- looks for a root that has not replicated yet (the attribute can arrive first)
	local function refresh()
		local root = rootPart(character)
		local found = if root then root:FindFirstChild(name) else nil
		local flame: ParticleEmitter? = if found and found:IsA("ParticleEmitter")
			then found
			else nil
		local untilTime = character:GetAttribute(attribute)
		local seconds = if FeedbackLook.statusOn(untilTime, Workspace:GetServerTimeNow())
			then (untilTime :: number) - Workspace:GetServerTimeNow()
			else 0
		token += 1
		if seconds <= 0 then
			if flame then
				flame.Enabled = false
			end
			return
		end
		if flame == nil and root then
			local made = build()
			made.Name = name
			made.Parent = root
			flame = made
		elseif root == nil and retries > 0 then
			retries -= 1
			local waiting = token
			task.delay(0.3, function()
				if token == waiting and character.Parent and watchers[character] ~= nil then
					refresh()
				end
			end)
		end
		if flame then
			flame.Enabled = true
		end
		local mine = token
		task.delay(seconds, function()
			if token == mine and flame and flame.Parent then
				flame.Enabled = false
			end
		end)
	end
	local watcher = character:GetAttributeChangedSignal(attribute):Connect(refresh)
	-- A root that replicates later than the retries look still gets the status it should show.
	local rootLate = character.ChildAdded:Connect(function(child)
		if child.Name == "HumanoidRootPart" then
			refresh()
		end
	end)
	local gone = character.Destroying:Once(function()
		watcher:Disconnect()
		rootLate:Disconnect()
		watchers[character] = nil
	end)
	watchers[character] = { watcher, rootLate, gone }
	refresh()
end

local function buildFlame(): ParticleEmitter
	local made = emitter(colorOf("IgnitionFist"), 5, 1)
	made.Rate = 25
	made.Speed = NumberRange.new(2, 5)
	made.SpreadAngle = Vector2.new(25, 25)
	return made
end

-- Soaked is a different shape too: drops that fall from the body, not flames that rise.
local function buildSoak(): ParticleEmitter
	local made = emitter(colorOf("TidalLance"), 2, 0.3, 0.4)
	made.Rate = 18
	made.Lifetime = NumberRange.new(0.5, 0.9)
	made.Acceleration = Vector3.new(0, -14, 0)
	made.SpreadAngle = Vector2.new(35, 35)
	return made
end
-- Awakened is a different SHAPE from Burning, not only a different colour: embers that rise, wider and
-- brighter, so it still reads in a crowd and for a player who cannot tell the colours apart.
local function buildAura(color: Color3): ParticleEmitter
	local made = emitter(color, 7, 0.9)
	made.Rate = 26
	made.Lifetime = NumberRange.new(0.8, 1.3)
	made.Speed = NumberRange.new(3, 7)
	made.Acceleration = Vector3.new(0, 8, 0)
	made.SpreadAngle = Vector2.new(60, 60)
	return made
end

local function watchCharacter(character: Model)
	watchTimed(character, Presentation.statusAttribute("Burning"), FLAME, buildFlame, burnWatchers)
	watchTimed(character, Presentation.statusAttribute("Soaked"), SOAK, buildSoak, soakWatchers)
	watchTimed(character, Presentation.awakeningUntilAttribute(), AURA, function()
		return buildAura(FxTint.forCharacter(character).glow)
	end, auraWatchers)
	Imbue.attach(character)
	GuardShield.watch(character)
	KoFx.watch(character)
end

function FeedbackController.start(remote: RemoteEvent)
	assert(#connections == 0, "FeedbackController is already started")
	remember(remote.OnClientEvent:Connect(function(event: unknown)
		if not Presentation.check(event) then
			return
		end
		local handle = handlers[(event :: Presentation.Event).kind]
		if handle then
			handle(event :: Presentation.Event)
		end
		AnimationController.onEvent(event :: Presentation.Event)
		Sounds.onEvent(event :: Presentation.Event)
		Effects.onEvent(event :: Presentation.Event)
		CameraFeel.onEvent(event :: Presentation.Event)
		HitFeedback.onEvent(event :: Presentation.Event, characterOf)
		GuardFx.onEvent(event :: Presentation.Event, characterOf)
		Mixer.onEvent(event :: Presentation.Event)
		MoveFeedback.onEvent(event :: Presentation.Event, characterOf)
		ShockwaveFx.onEvent(event :: Presentation.Event, characterOf)
		DummyFaces.onEvent(event :: Presentation.Event, characterOf)
		if (event :: Presentation.Event).kind == "Launch" then
			local caster = characterOf((event :: Presentation.Event).who :: number)
			local e = event :: any
			if caster then
				ReactiveEnvironmentClient.sweep(
					caster,
					Vector3.new(e.x, e.y, e.z),
					Vector3.new(e.dx, 0, e.dz),
					e.range
				)
			end
		end
		if (event :: Presentation.Event).kind == "Swing" then
			local swinger = characterOf((event :: Presentation.Event).who :: number)
			if swinger then
				ReactiveEnvironmentClient.swing(swinger)
			end
		end
		FlourishFx.onEvent(event :: Presentation.Event, characterOf)
		PathAudio.onEvent(event :: Presentation.Event, characterOf)
		RemoteAnimator.onEvent(event :: Presentation.Event, characterOf)
		UltModeFx.onEvent(event :: Presentation.Event, characterOf)
		-- Last: it builds and destroys instances, so a fault in it must not take the sound, the animation and
		-- the camera of this event down with it.
		Imbue.onEvent(event :: Presentation.Event)
	end))
	Fighters.watch(watchCharacter)
	AnimationController.start(Fighters.characterOf)
	RemoteAnimator.start()
	UltModeFx.start()
	CameraFeel.start()
end

function FeedbackController.stop()
	HitFeedback.clearAll()
	GuardFx.clearAll()
	KoFx.clearAll()
	CameraFeel.stop()
	AnimationController.stop()
	RemoteAnimator.stop()
	UltModeFx.clearAll()
	SlideFx.clearAll()
	Fighters.stop()
	Imbue.stop()
	Sounds.stop()
	Effects.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, held in burnWatchers do
		for _, watcher in held do
			watcher:Disconnect()
		end
	end
	table.clear(burnWatchers)
	for _, held in auraWatchers do
		for _, watcher in held do
			watcher:Disconnect()
		end
	end
	table.clear(auraWatchers)
	for _, held in soakWatchers do
		for _, watcher in held do
			watcher:Disconnect()
		end
	end
	table.clear(soakWatchers)
	table.clear(castDefs)
	session += 1
	-- What a character carries is not under the folder: remove it by name.
	for _, character in Fighters.all() do
		local holders: { Instance } = { character }
		local root = rootPart(character)
		if root then
			table.insert(holders, root)
		end
		for _, holder in holders do
			for _, child in holder:GetChildren() do
				local ours = (child.Name == FLASH and child:IsA("Highlight"))
					or (
						(
							child.Name == WIND
							or child.Name == FLAME
							or child.Name == AURA
							or child.Name == SOAK
						) and child:IsA("ParticleEmitter")
					)
				if ours then
					child:Destroy()
				end
			end
		end
	end
	table.clear(clouds)
	if folder then
		folder:Destroy()
		folder = nil
	end
	live = 0
end

return FeedbackController
