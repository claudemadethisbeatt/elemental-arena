--!strict
--[[
	Combat feedback in the world (docs/ARCHITECTURE.md, Client presentation): what a player SEES of a cast, a
	flying ability, a hit, a burning fighter, a reaction and a cloud. It reads two things the server already
	publishes (Shared/Presentation): the CombatHappened events and the Combat* attributes on characters. It
	never sends anything and never changes an outcome. 3D only: the 2D HUD is src/client/Hud (Developer 2).

	Every effect is built from parts and emitters with no asset IDs (none exist yet), lives under one local
	folder, is capped in number, and is removed with its character or on stop(). Sound and camera shake are not
	here: sound needs uploaded assets, the camera has its own owner. All of it is Provisional; nobody has seen it.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AbilitiesConfig = require(ReplicatedStorage.Shared.Config.Abilities)
local Elements = require(ReplicatedStorage.Shared.Config.Elements)
local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Reactions = require(ReplicatedStorage.Shared.Config.Reactions)

local MAX_EFFECTS = 60 -- at once; past it new bursts are skipped, never queued
local MELEE_COLOR = Color3.fromRGB(255, 205, 130)
local BLOCK_COLOR = Color3.fromRGB(175, 215, 255)
local STEAM_COLOR = Color3.fromRGB(235, 245, 250)
-- The effects a character carries, by name, so stop() can remove exactly these.
local FLASH, WIND, FLAME = "HitFlash", "CastWind", "BurnFlame"

local FeedbackController = {}

local folder: Folder? = nil
local connections: { RBXScriptConnection } = {}
local clouds: { [number]: BasePart } = {}
local live = 0
local session = 0 -- a late removal from an earlier start() must not change this start()'s count
local burnWatchers: { [Model]: RBXScriptConnection } = {}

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

local function colorOf(abilityId: string?): Color3
	local def = if abilityId then AbilitiesConfig.defs[abilityId] else nil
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

local function characterOf(userId: number): Model?
	local player = Players:GetPlayerByUserId(userId)
	return player and player.Character
end

local function emitter(color: Color3, speed: number, size: number): ParticleEmitter
	local made = Instance.new("ParticleEmitter")
	made.Color = ColorSequence.new(color)
	made.LightEmission = 1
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
local function burst(position: Vector3, color: Color3, count: number, speed: number, size: number)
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
	local sparks = emitter(color, speed, size)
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

local function onCast(event: Presentation.Event)
	local def = AbilitiesConfig.defs[event.ability :: string]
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
	local def = AbilitiesConfig.defs[event.ability :: string]
	if def == nil or live >= MAX_EFFECTS then
		return
	end
	local from = Vector3.new(event.x :: number, event.y :: number, event.z :: number)
	local way = Vector3.new(event.dx :: number, 0, event.dz :: number)
	local range = event.range :: number
	local seconds = FeedbackLook.travelSeconds(range, def.speedStudsPerSecond)
	local wave = Instance.new("Part")
	wave.Anchored = true
	wave.CanCollide = false
	wave.CanQuery = false
	wave.CanTouch = false
	wave.Material = Enum.Material.Neon
	wave.Color = colorOf(event.ability)
	wave.Transparency = 0.3
	wave.Size = Vector3.new(def.widthStuds, 1, 2)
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
	local color = if blocked then BLOCK_COLOR else colorOf(event.ability)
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

local handlers: { [string]: (Presentation.Event) -> () } = {
	Cast = onCast,
	Launch = onLaunch,
	Hit = onHit,
	Reaction = onReaction,
	CloudStart = onCloudStart,
	CloudEnd = onCloudEnd,
}

-- A burning fighter carries a flame for as long as the server says Burning lasts.
local function watchBurning(character: Model)
	local attribute = Presentation.statusAttribute("Burning")
	local token = 0
	local function refresh()
		local root = rootPart(character)
		local found = if root then root:FindFirstChild(FLAME) else nil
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
			local made = emitter(colorOf("IgnitionFist"), 5, 1)
			made.Name = FLAME
			made.Rate = 25
			made.Speed = NumberRange.new(2, 5)
			made.SpreadAngle = Vector2.new(25, 25)
			made.Parent = root
			flame = made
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
	burnWatchers[character] = watcher
	character.Destroying:Once(function()
		watcher:Disconnect()
		burnWatchers[character] = nil
	end)
	refresh()
end

local function watchPlayer(player: Player)
	remember(player.CharacterAdded:Connect(watchBurning))
	if player.Character then
		watchBurning(player.Character)
	end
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
	end))
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	remember(Players.PlayerAdded:Connect(watchPlayer))
end

function FeedbackController.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	for _, watcher in burnWatchers do
		watcher:Disconnect()
	end
	table.clear(burnWatchers)
	session += 1
	-- What a character carries is not under the folder: remove it by name.
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and rootPart(character)
		for _, holder in { character, root } do
			for _, child in holder:GetChildren() do
				local ours = (child.Name == FLASH and child:IsA("Highlight"))
					or (
						(child.Name == WIND or child.Name == FLAME) and child:IsA("ParticleEmitter")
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
