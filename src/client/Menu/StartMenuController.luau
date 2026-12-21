--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local DragonForce = require(script.Parent.Parent.Vfx.DragonForce)
local DropBlastController = require(script.Parent.Parent.Hud.DropBlastController)
local DropBlastFx = require(script.Parent.Parent.Vfx.DropBlastFx)
local HitFeedback = require(script.Parent.Parent.Vfx.HitFeedback)
local HudLayoutController = require(script.Parent.Parent.Hud.HudLayoutController)
local HudTheme = require(script.Parent.Parent.Hud.HudTheme)
local IdleAura = require(script.Parent.Parent.Vfx.IdleAura)
local InfernoMoves = require(script.Parent.Parent.Vfx.InfernoMoves)
local SfxController = require(script.Parent.Parent.Audio.SfxController)
local ShockFx = require(script.Parent.Parent.Vfx.ShockFx)
local SkyDropFx = require(script.Parent.Parent.Vfx.SkyDropFx)
local StartMenuModel = require(script.Parent.StartMenuModel)
local UltPresentation = require(script.Parent.Parent.Vfx.UltPresentation)

local StartMenuController = {}

local EMBER = HudTheme.EMBER
local GOLD = HudTheme.GOLD
local CRIMSON = HudTheme.CRIMSON
local INK = HudTheme.INK
local TEXT = HudTheme.TEXT
local MUTED = HudTheme.MUTED
local BG_PANEL = Color3.fromRGB(25, 27, 32)
local BG_ELEV = Color3.fromRGB(34, 37, 44)
local BORDER_SUBTLE = Color3.fromRGB(48, 52, 62)
local TEXT_PRIMARY = Color3.fromRGB(236, 238, 242)
local TEXT_MUTED = Color3.fromRGB(154, 160, 172)

local started = false
local activeGui: ScreenGui? = nil
local controlsGui: ScreenGui? = nil
local cameraConn: RBXScriptConnection? = nil
local selectedPlatform: StartMenuModel.Mode = "Desktop"

local function isTouchDevice(player: Player): boolean
	if player:GetAttribute("ForceMobileMenu") == true then
		return true
	end
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function styleFrame(frame: GuiObject, bg: Color3, border: Color3?, radius: number?)
	frame.BackgroundColor3 = bg
	frame.BorderSizePixel = 0
	if radius and radius > 0 then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, radius)
		corner.Parent = frame
	end
	if border then
		local stroke = Instance.new("UIStroke")
		stroke.Color = border
		stroke.Thickness = 1
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = frame
	end
end

local function getCameraAnchor(player: Player): Vector3
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position + Vector3.new(0, 14, 0)
	end
	local spawn = workspace:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		return spawn.Position + Vector3.new(0, 16, 0)
	end
	return Vector3.new(0, 18, 0)
end

local function startCameraPan(player: Player)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable

	local anchor = getCameraAnchor(player)
	local elapsed = 0
	cameraConn = RunService.RenderStepped:Connect(function(dt: number)
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		elapsed += dt
		local angle = elapsed * 0.14
		local radius = 54 + math.sin(elapsed * 0.35) * 8
		local height = 22 + math.cos(elapsed * 0.25) * 4
		local offset = Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
		local pos = anchor + offset
		cam.CFrame = CFrame.lookAt(pos, anchor - Vector3.new(0, 5, 0))
	end)
end

local function bindPlayerCamera(player: Player)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local char = player.Character or player.CharacterAdded:Wait()
	local humanoid = char:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	camera.CameraType = Enum.CameraType.Custom
	camera.CameraSubject = humanoid or camera.CameraSubject
end

local function stopCameraPan(player: Player)
	if cameraConn then
		cameraConn:Disconnect()
		cameraConn = nil
	end
	task.defer(function()
		bindPlayerCamera(player)
	end)
end

local function showDesktopControlsStrip(playerGui: PlayerGui)
	if controlsGui then
		controlsGui:Destroy()
		controlsGui = nil
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ControlsHintStrip"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	controlsGui = gui

	local bar = Instance.new("CanvasGroup")
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -18)
	bar.Size = UDim2.fromOffset(540, 36)
	bar.GroupTransparency = 0
	styleFrame(bar, BG_PANEL, BORDER_SUBTLE, 4)
	bar.Parent = gui

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(12, 0)
	label.Size = UDim2.new(1, -92, 1, 0)
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 12
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = TEXT_PRIMARY
	label.Text =
		"M1 Light  ·  F Block  ·  Q Dash  ·  Space Jump  ·  1-3 Skills  ·  G Awaken  ·  Click on drop = Blast"
	label.Parent = bar

	local dismiss = Instance.new("TextButton")
	dismiss.AnchorPoint = Vector2.new(1, 0.5)
	dismiss.Position = UDim2.new(1, -8, 0.5, 0)
	dismiss.Size = UDim2.fromOffset(68, 22)
	dismiss.Font = Enum.Font.GothamBold
	dismiss.TextSize = 10
	dismiss.TextColor3 = TEXT_MUTED
	dismiss.Text = "HIDE"
	styleFrame(dismiss, BG_ELEV, BORDER_SUBTLE, 3)
	dismiss.Parent = bar

	dismiss.MouseButton1Click:Connect(function()
		SfxController.play("UiToggle")
		if controlsGui then
			controlsGui:Destroy()
			controlsGui = nil
		end
	end)

	task.delay(14, function()
		if controlsGui == gui and gui.Parent then
			if not bar:IsA("CanvasGroup") then
				gui:Destroy()
				controlsGui = nil
				return
			end
			local tween = TweenService:Create(bar, TweenInfo.new(0.35), { GroupTransparency = 1 })
			local ok = pcall(function()
				tween:Play()
			end)
			if not ok then
				gui:Destroy()
				controlsGui = nil
				return
			end
			tween.Completed:Once(function()
				if controlsGui == gui then
					gui:Destroy()
					controlsGui = nil
				end
			end)
		end
	end)
end

-- ---- menu teardown: every connection, tween and instance the menu made is released here ----
local menuConnections: { RBXScriptConnection } = {}
local menuTweens: { Tween } = {}

local function teardownMenu()
	for _, conn in menuConnections do
		conn:Disconnect()
	end
	table.clear(menuConnections)
	for _, tween in menuTweens do
		tween:Cancel()
	end
	table.clear(menuTweens)
	if activeGui then
		activeGui:Destroy()
		activeGui = nil
	end
end

local function track(conn: RBXScriptConnection)
	table.insert(menuConnections, conn)
end

-- A looping tween (ember drift, glow pulse, scan line), cancelled by teardownMenu
local function loop(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	reverses: boolean,
	delay: number?
)
	local tween = TweenService:Create(
		instance,
		TweenInfo.new(
			seconds,
			Enum.EasingStyle.Sine,
			Enum.EasingDirection.InOut,
			-1,
			reverses,
			delay or 0
		),
		goal
	)
	table.insert(menuTweens, tween)
	tween:Play()
end

local function label(
	parent: Instance,
	text: string,
	font: Enum.Font,
	size: number,
	color: Color3,
	position: UDim2,
	boxSize: UDim2,
	align: Enum.TextXAlignment?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = position
	l.Size = boxSize
	l.Font = font
	l.TextSize = size
	l.TextColor3 = color
	l.TextXAlignment = align or Enum.TextXAlignment.Center
	l.TextStrokeTransparency = 0.15
	l.TextStrokeColor3 = INK
	l.Text = text
	l.Parent = parent
	return l
end

local function edgeShade(
	parent: Instance,
	position: UDim2,
	size: UDim2,
	rotation: number,
	strength: number
)
	local f = Instance.new("Frame")
	f.Name = "Vignette"
	f.Position = position
	f.Size = size
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BorderSizePixel = 0
	f.Parent = parent
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new(1 - strength, 1)
	g.Parent = f
end

-- Dark edges, a pulsing crimson glow along the bottom, drifting embers and a slow gold scan line.
local function buildAtmosphere(gui: ScreenGui)
	local dim = Instance.new("Frame")
	dim.Name = "Dim"
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.fromHex("#0A0405")
	dim.BackgroundTransparency = 0.5
	dim.BorderSizePixel = 0
	dim.Parent = gui
	edgeShade(gui, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.3), 90, 0.9)
	edgeShade(gui, UDim2.fromScale(0, 0.7), UDim2.fromScale(1, 0.3), 270, 0.9)
	edgeShade(gui, UDim2.fromScale(0, 0), UDim2.fromScale(0.22, 1), 0, 0.85)
	edgeShade(gui, UDim2.fromScale(0.78, 0), UDim2.fromScale(0.22, 1), 180, 0.85)

	local glow = Instance.new("Frame")
	glow.Name = "EmberGlow"
	glow.Position = UDim2.fromScale(0, 0.5)
	glow.Size = UDim2.fromScale(1, 0.5)
	glow.BackgroundColor3 = Color3.fromHex("#D7263D")
	glow.BackgroundTransparency = 0.1
	glow.BorderSizePixel = 0
	glow.Parent = gui
	local glowFade = Instance.new("UIGradient")
	glowFade.Rotation = 90
	glowFade.Transparency = NumberSequence.new(1, 0.45)
	glowFade.Parent = glow
	loop(glow, 2.2, { BackgroundTransparency = 0.45 }, true)

	local rng = Random.new(11)
	for i = 1, 18 do
		local ember = Instance.new("Frame")
		ember.Name = "Ember"
		local px = 3 + rng:NextInteger(0, 4)
		ember.Size = UDim2.fromOffset(px, px)
		ember.Rotation = 45
		ember.BackgroundColor3 = if i % 3 == 0 then GOLD else EMBER
		ember.BackgroundTransparency = 0.15
		ember.BorderSizePixel = 0
		ember.Position = UDim2.fromScale(rng:NextNumber(0.03, 0.97), 1.05)
		ember.Parent = gui
		local rise = rng:NextNumber(5, 9)
		local tween = TweenService:Create(
			ember,
			TweenInfo.new(
				rise,
				Enum.EasingStyle.Linear,
				Enum.EasingDirection.In,
				-1,
				false,
				rng:NextNumber(0, 6)
			),
			{
				Position = UDim2.fromScale(rng:NextNumber(0.03, 0.97), -0.08),
				BackgroundTransparency = 1,
			}
		)
		table.insert(menuTweens, tween)
		tween:Play()
	end

	local scan = Instance.new("Frame")
	scan.Name = "ScanLine"
	scan.Size = UDim2.new(1, 0, 0, 2)
	scan.Position = UDim2.fromScale(0, 0)
	scan.BackgroundColor3 = GOLD
	scan.BackgroundTransparency = 0.8
	scan.BorderSizePixel = 0
	scan.Parent = gui
	local scanTween = TweenService:Create(
		scan,
		TweenInfo.new(5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1, false, 0),
		{ Position = UDim2.fromScale(0, 1) }
	)
	table.insert(menuTweens, scanTween)
	scanTween:Play()
end

-- ELEMENTAL / ARENA stacked lockup with slanted slabs and the Inferno tag
local function buildTitle(parent: Instance)
	local lockup = Instance.new("Frame")
	lockup.Name = "TitleLockup"
	lockup.BackgroundTransparency = 1
	lockup.Size = UDim2.fromOffset(520, 140)
	lockup.Parent = parent

	for _, spec in
		{
			{ x = 6, color = CRIMSON, length = 120 },
			{ x = 22, color = GOLD, length = 90 },
		}
	do
		local slab = Instance.new("Frame")
		slab.Name = "TitleSlab"
		slab.Position = UDim2.fromOffset(spec.x, 52)
		slab.Size = UDim2.fromOffset(5, spec.length)
		slab.Rotation = 20
		slab.BackgroundColor3 = spec.color
		slab.BorderSizePixel = 0
		slab.Parent = lockup
	end

	label(
		lockup,
		"ELEMENTAL",
		Enum.Font.GothamBlack,
		36,
		TEXT,
		UDim2.fromOffset(0, 0),
		UDim2.fromOffset(520, 40)
	)
	local arena = label(
		lockup,
		"ARENA",
		Enum.Font.GothamBlack,
		72,
		Color3.new(1, 1, 1),
		UDim2.fromOffset(0, 30),
		UDim2.fromOffset(520, 76)
	)
	arena.TextStrokeTransparency = 0
	local fire = Instance.new("UIGradient")
	fire.Color = HudTheme.FIRE
	fire.Rotation = 90
	fire.Parent = arena

	local tag = Instance.new("Frame")
	tag.Name = "StatusTag"
	tag.AnchorPoint = Vector2.new(0.5, 0)
	tag.Position = UDim2.new(0.5, 0, 0, 112)
	tag.Size = UDim2.fromOffset(250, 20)
	tag.BackgroundColor3 = INK
	tag.BackgroundTransparency = 0.1
	tag.BorderSizePixel = 0
	tag.Parent = lockup
	local tagCorner = Instance.new("UICorner")
	tagCorner.CornerRadius = UDim.new(0, 3)
	tagCorner.Parent = tag
	local tagStroke = Instance.new("UIStroke")
	tagStroke.Color = GOLD
	tagStroke.Thickness = 1.5
	tagStroke.Parent = tag
	label(
		tag,
		"INFERNO  //  DRAGON FORCE",
		Enum.Font.GothamBlack,
		11,
		GOLD,
		UDim2.fromScale(0, 0),
		UDim2.fromScale(1, 1)
	)
end

type ModePlate = {
	container: Frame,
	panelStroke: UIStroke,
	glow: Frame,
	status: TextLabel,
	scale: UIScale,
}

-- One tactile input-mode plate: keycap cue, title, caption, status tag, hover/press feedback.
local function buildModePlate(
	parent: Instance,
	position: UDim2,
	title: string,
	caption: string,
	cue: string,
	locked: boolean,
	onPick: () -> ()
): ModePlate
	local container = Instance.new("Frame")
	container.Name = "Mode_" .. title
	container.Position = position
	container.Size = UDim2.fromOffset(250, 88)
	container.BackgroundTransparency = 1
	container.Parent = parent
	local scale = Instance.new("UIScale")
	scale.Parent = container

	local glow = Instance.new("Frame")
	glow.Name = "Glow"
	glow.AnchorPoint = Vector2.new(0.5, 0.5)
	glow.Position = UDim2.fromScale(0.5, 0.5)
	glow.Size = UDim2.new(1, 14, 1, 14)
	glow.BackgroundColor3 = GOLD
	glow.BackgroundTransparency = 1
	glow.BorderSizePixel = 0
	glow.Parent = container
	local glowCorner = Instance.new("UICorner")
	glowCorner.CornerRadius = UDim.new(0, 10)
	glowCorner.Parent = glow

	local panel, panelStroke =
		HudTheme.panel(container, { name = "ModePanel", transparency = 0.06 })

	local cap = HudTheme.keycap(panel, cue, 46)
	cap.AnchorPoint = Vector2.new(0, 0.5)
	cap.Position = UDim2.new(0, 16, 0.5, 0)
	cap.Rotation = -6
	cap.BackgroundColor3 = if locked then Color3.fromHex("#6A6A70") else EMBER
	cap.TextSize = 14

	label(
		panel,
		title,
		Enum.Font.GothamBlack,
		22,
		TEXT,
		UDim2.fromOffset(74, 16),
		UDim2.fromOffset(160, 28),
		Enum.TextXAlignment.Left
	)
	label(
		panel,
		caption,
		Enum.Font.GothamMedium,
		12,
		MUTED,
		UDim2.fromOffset(74, 46),
		UDim2.fromOffset(160, 16),
		Enum.TextXAlignment.Left
	)
	local status = label(
		panel,
		"",
		Enum.Font.GothamBlack,
		10,
		GOLD,
		UDim2.fromOffset(74, 64),
		UDim2.fromOffset(160, 14),
		Enum.TextXAlignment.Left
	)

	local button = Instance.new("TextButton")
	button.Name = "PickButton"
	button.Size = UDim2.fromScale(1, 1)
	button.BackgroundTransparency = 1
	button.Text = ""
	button.AutoButtonColor = false
	button.Active = not locked
	button.ZIndex = 10
	button.Parent = container
	local function toScale(target: number, seconds: number)
		TweenService
			:Create(scale, TweenInfo.new(seconds, Enum.EasingStyle.Quad), { Scale = target })
			:Play()
	end
	track(button.MouseEnter:Connect(function()
		if not locked then
			toScale(1.04, 0.1)
		end
	end))
	track(button.MouseLeave:Connect(function()
		toScale(1, 0.12)
	end))
	track(button.MouseButton1Down:Connect(function()
		if not locked then
			toScale(0.95, 0.06)
		end
	end))
	track(button.MouseButton1Up:Connect(function()
		toScale(1.04, 0.08)
	end))
	track(button.MouseButton1Click:Connect(function()
		if not locked then
			onPick()
		end
	end))
	return {
		container = container,
		panelStroke = panelStroke,
		glow = glow,
		status = status,
		scale = scale,
	}
end

-- PLAY: a skewed, layered launch plate with a fire fill and a press squash
local function buildPlayButton(parent: Instance, position: UDim2): TextButton
	local holder = Instance.new("Frame")
	holder.Name = "PlayHolder"
	holder.Position = position
	holder.Size = UDim2.fromOffset(520, 70)
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.Position = UDim2.fromOffset(6, 8)
	shadow.Size = UDim2.fromOffset(520, 64)
	shadow.BackgroundColor3 = Color3.new(0, 0, 0)
	shadow.BackgroundTransparency = 0.45
	shadow.BorderSizePixel = 0
	shadow.Parent = holder
	local slab = Instance.new("Frame")
	slab.Name = "GoldSlab"
	slab.AnchorPoint = Vector2.new(0.5, 0.5)
	slab.Position = UDim2.new(0.5, 0, 0.5, -2)
	slab.Size = UDim2.fromOffset(532, 68)
	slab.Rotation = -1.6
	slab.BackgroundColor3 = GOLD
	slab.BorderSizePixel = 0
	slab.Parent = holder

	local play = Instance.new("TextButton")
	play.Name = "PlayButton"
	play.AnchorPoint = Vector2.new(0.5, 0.5)
	play.Position = UDim2.fromScale(0.5, 0.5)
	play.Size = UDim2.fromOffset(520, 64)
	play.BackgroundColor3 = Color3.new(1, 1, 1)
	play.BorderSizePixel = 0
	play.AutoButtonColor = false
	play.Font = Enum.Font.GothamBlack
	play.TextSize = 34
	play.TextColor3 = Color3.new(1, 1, 1)
	play.TextStrokeTransparency = 0
	play.TextStrokeColor3 = INK
	play.Text = "PLAY"
	play.Rotation = -1.6
	play.Parent = holder
	local fill = Instance.new("UIGradient")
	fill.Color = HudTheme.FIRE
	fill.Rotation = 0
	fill.Parent = play
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = play
	local outline = Instance.new("UIStroke")
	outline.Color = INK
	outline.Thickness = 3
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Parent = play
	local gloss = Instance.new("Frame")
	gloss.Name = "Gloss"
	gloss.Size = UDim2.fromScale(1, 0.42)
	gloss.BackgroundColor3 = Color3.new(1, 1, 1)
	gloss.BackgroundTransparency = 0.75
	gloss.BorderSizePixel = 0
	gloss.Parent = play
	for i = 0, 2 do
		local chevron = Instance.new("Frame")
		chevron.Name = "Chevron"
		chevron.AnchorPoint = Vector2.new(1, 0.5)
		chevron.Position = UDim2.new(1, -22 - i * 14, 0.5, 0)
		chevron.Size = UDim2.fromOffset(6, 34)
		chevron.Rotation = 25
		chevron.BackgroundColor3 = INK
		chevron.BackgroundTransparency = 0.45 + 0.15 * i
		chevron.BorderSizePixel = 0
		chevron.Parent = play
	end

	local function squash(width: number, height: number, seconds: number)
		TweenService:Create(
			play,
			TweenInfo.new(seconds, Enum.EasingStyle.Quad),
			{ Size = UDim2.fromOffset(width, height) }
		):Play()
	end
	track(play.MouseEnter:Connect(function()
		squash(528, 66, 0.1)
	end))
	track(play.MouseLeave:Connect(function()
		squash(520, 64, 0.12)
	end))
	track(play.MouseButton1Down:Connect(function()
		squash(534, 54, 0.05)
	end))
	track(play.MouseButton1Up:Connect(function()
		squash(528, 66, 0.08)
	end))
	return play
end

function StartMenuController.start(): boolean
	if started then
		return true
	end
	local player = Players.LocalPlayer
	local playerGui = player and player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end
	-- Listen for other players' ults from the very first frame so the menu camera feels them too
	UltPresentation.start()
	HitFeedback.start()
	ShockFx.start()
	SkyDropFx.start()
	DropBlastFx.start()
	IdleAura.start()
	DragonForce.start()
	InfernoMoves.start()

	started = true
	local touchOnly = isTouchDevice(player)
	selectedPlatform = StartMenuModel.initialMode(touchOnly, player:GetAttribute("InputMode"))
	player:SetAttribute("InputMode", selectedPlatform)
	local launch = StartMenuModel.newLaunch()

	startCameraPan(player)

	local gui = Instance.new("ScreenGui")
	gui.Name = "ElementalStartMenu"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	activeGui = gui

	buildAtmosphere(gui)

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.AnchorPoint = Vector2.new(0.5, 0.5)
	content.Position = UDim2.fromScale(0.5, 0.5)
	content.Size = UDim2.fromOffset(520, 420)
	content.BackgroundTransparency = 1
	content.Parent = gui
	local contentScale = Instance.new("UIScale")
	contentScale.Parent = content
	local function fitScale()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else Vector2.new(1280, 720)
		contentScale.Scale = StartMenuModel.viewScale(size.X, size.Y)
	end
	fitScale()
	local camera = workspace.CurrentCamera
	if camera then
		track(camera:GetPropertyChangedSignal("ViewportSize"):Connect(fitScale))
	end

	buildTitle(content)
	label(
		content,
		if touchOnly then "TOUCH CONTROLS LOCKED IN" else "CHOOSE YOUR INPUT",
		Enum.Font.GothamBlack,
		12,
		MUTED,
		UDim2.fromOffset(0, 144),
		UDim2.fromOffset(520, 16)
	)

	local plates: { [string]: ModePlate } = {}
	local function syncPlates()
		for mode, plate in plates do
			local active = mode == selectedPlatform
			plate.panelStroke.Color = if active then GOLD else Color3.fromHex("#7A4A40")
			plate.panelStroke.Thickness = if active then 3.5 else 2
			plate.glow.BackgroundTransparency = if active then 0.8 else 1
			plate.status.Text = if active
				then "SELECTED"
				elseif mode == "Desktop" and touchOnly then "NO KEYBOARD"
				else ""
		end
	end
	local function pick(mode: StartMenuModel.Mode)
		if not StartMenuModel.canPick(touchOnly, mode) or selectedPlatform == mode then
			return
		end
		SfxController.play("UiClick")
		selectedPlatform = mode
		player:SetAttribute("InputMode", mode)
		syncPlates()
	end
	plates.Desktop = buildModePlate(
		content,
		UDim2.fromOffset(0, 168),
		"DESKTOP",
		"Mouse + keyboard",
		"LMB",
		touchOnly,
		function()
			pick("Desktop")
		end
	)
	plates.Mobile = buildModePlate(
		content,
		UDim2.fromOffset(270, 168),
		"MOBILE",
		"Touch controls",
		"TAP",
		false,
		function()
			pick("Mobile")
		end
	)
	syncPlates()
	-- the selected plate's glow breathes
	local pulse = Instance.new("NumberValue")
	pulse.Parent = gui
	track(pulse.Changed:Connect(function(value: number)
		local plate = plates[selectedPlatform]
		if plate then
			plate.glow.BackgroundTransparency = 0.88 - 0.2 * value
		end
	end))
	loop(pulse, 0.9, { Value = 1 }, true)

	local playBtn = buildPlayButton(content, UDim2.fromOffset(0, 274))
	label(
		content,
		"DROP IN  //  CLICK OR TAP DURING THE DIVE TO BLAST",
		Enum.Font.GothamBold,
		12,
		GOLD,
		UDim2.fromOffset(0, 360),
		UDim2.fromOffset(520, 18)
	)

	track(playBtn.MouseButton1Click:Connect(function()
		-- the first press launches; a double click or tap-and-click cannot launch twice
		if not StartMenuModel.claim(launch) then
			return
		end
		playBtn.Active = false
		SfxController.play("UiToggle")
		local mode = selectedPlatform
		teardownMenu() -- disconnects every connection and tween, destroys the whole menu
		stopCameraPan(player)

		-- The first sky-drop begins now (respawns drop by themselves). It is requested BEFORE the HUD is built so
		-- nothing in the HUD setup can stop the dive; the server checks it and answers with SpawnDropState.
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local dropEvent = remotes and remotes:FindFirstChild("RequestSkyDrop")
		if dropEvent and dropEvent:IsA("RemoteEvent") then
			dropEvent:FireServer({})
		else
			warn("[StartMenu] RequestSkyDrop remote not found; no sky-drop will start")
		end
		HudLayoutController.start()
		DropBlastController.start()
		if mode == "Desktop" and not touchOnly then
			HudLayoutController.applyPreset("Desktop")
			HudLayoutController.setTouchControlsEnabled(false)
			HudLayoutController.setEditMode(false)
			showDesktopControlsStrip(playerGui)
		else
			HudLayoutController.applyPreset("Standard")
			HudLayoutController.setTouchControlsEnabled(true)
			HudLayoutController.setEditMode(false)
		end
	end))

	return true
end

function StartMenuController.stop()
	started = false
	stopCameraPan(Players.LocalPlayer)
	teardownMenu()
	DropBlastController.stop()
	DropBlastFx.clearAll()
	if controlsGui then
		controlsGui:Destroy()
		controlsGui = nil
	end
end

return StartMenuController
