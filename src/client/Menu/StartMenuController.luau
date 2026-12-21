--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local DragonForce = require(script.Parent.Parent.Vfx.DragonForce)
local HitFeedback = require(script.Parent.Parent.Vfx.HitFeedback)
local HudLayoutController = require(script.Parent.Parent.Hud.HudLayoutController)
local IdleAura = require(script.Parent.Parent.Vfx.IdleAura)
local InfernoMoves = require(script.Parent.Parent.Vfx.InfernoMoves)
local SfxController = require(script.Parent.Parent.Audio.SfxController)
local ShockFx = require(script.Parent.Parent.Vfx.ShockFx)
local SkyDropFx = require(script.Parent.Parent.Vfx.SkyDropFx)
local UltPresentation = require(script.Parent.Parent.Vfx.UltPresentation)

local StartMenuController = {}

local BG_BASE = Color3.fromRGB(17, 18, 21)
local BG_PANEL = Color3.fromRGB(25, 27, 32)
local BG_ELEV = Color3.fromRGB(34, 37, 44)
local BORDER_SUBTLE = Color3.fromRGB(48, 52, 62)
local ACCENT_EMBER = Color3.fromRGB(217, 107, 39)
local TEXT_PRIMARY = Color3.fromRGB(236, 238, 242)
local TEXT_MUTED = Color3.fromRGB(154, 160, 172)

local started = false
local activeGui: ScreenGui? = nil
local controlsGui: ScreenGui? = nil
local cameraConn: RBXScriptConnection? = nil
local selectedPlatform: "Desktop" | "Mobile" = "Desktop"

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
		"M1 Light   ·   F Block   ·   Q Dash   ·   Space Jump   ·   1-3 Skills   ·   G Awaken"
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
	IdleAura.start()
	DragonForce.start()
	InfernoMoves.start()

	started = true
	local touchOnly = isTouchDevice(player)
	selectedPlatform = if touchOnly then "Mobile" else "Desktop"

	startCameraPan(player)

	local gui = Instance.new("ScreenGui")
	gui.Name = "ElementalStartMenu"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.Parent = playerGui
	activeGui = gui

	local backdrop = Instance.new("Frame")
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = BG_BASE
	backdrop.BackgroundTransparency = 0.58
	backdrop.BorderSizePixel = 0
	backdrop.Parent = gui

	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(380, 232)
	styleFrame(card, BG_PANEL, BORDER_SUBTLE, 6)
	card.Parent = gui

	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(24, 22)
	title.Size = UDim2.new(1, -48, 0, 30)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 22
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = TEXT_PRIMARY
	title.Text = "ELEMENTAL ARENA"
	title.Parent = card

	local subtitle = Instance.new("TextLabel")
	subtitle.BackgroundTransparency = 1
	subtitle.Position = UDim2.fromOffset(24, 52)
	subtitle.Size = UDim2.new(1, -48, 0, 18)
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextSize = 12
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextColor3 = TEXT_MUTED
	subtitle.Text = if touchOnly then "Touch mode locked" else "Select input layout"
	subtitle.Parent = card

	local pickerRow = Instance.new("Frame")
	pickerRow.Position = UDim2.fromOffset(24, 88)
	pickerRow.Size = UDim2.new(1, -48, 0, 40)
	pickerRow.BackgroundTransparency = 1
	pickerRow.Parent = card

	local desktopBtn: TextButton? = nil
	local mobileBtn: TextButton

	local function syncPickerVisuals()
		if desktopBtn then
			local active = selectedPlatform == "Desktop"
			desktopBtn.BackgroundColor3 = if active then BG_ELEV else BG_PANEL
			desktopBtn.TextColor3 = if active then TEXT_PRIMARY else TEXT_MUTED
			local stroke = desktopBtn:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = if active then ACCENT_EMBER else BORDER_SUBTLE
			end
		end
		local mobileActive = selectedPlatform == "Mobile"
		mobileBtn.BackgroundColor3 = if mobileActive then BG_ELEV else BG_PANEL
		mobileBtn.TextColor3 = if mobileActive then TEXT_PRIMARY else TEXT_MUTED
		local mStroke = mobileBtn:FindFirstChildOfClass("UIStroke")
		if mStroke then
			mStroke.Color = if mobileActive then ACCENT_EMBER else BORDER_SUBTLE
		end
	end

	if not touchOnly then
		local dBtn = Instance.new("TextButton")
		dBtn.Position = UDim2.fromScale(0, 0)
		dBtn.Size = UDim2.fromScale(0.48, 1)
		dBtn.Font = Enum.Font.GothamBold
		dBtn.TextSize = 12
		dBtn.Text = "DESKTOP"
		styleFrame(dBtn, BG_ELEV, ACCENT_EMBER, 4)
		dBtn.Parent = pickerRow
		desktopBtn = dBtn

		dBtn.MouseButton1Click:Connect(function()
			SfxController.play("UiClick")
			selectedPlatform = "Desktop"
			syncPickerVisuals()
		end)

		local mBtn = Instance.new("TextButton")
		mBtn.Position = UDim2.fromScale(0.52, 0)
		mBtn.Size = UDim2.fromScale(0.48, 1)
		mBtn.Font = Enum.Font.GothamBold
		mBtn.TextSize = 12
		mBtn.Text = "MOBILE"
		styleFrame(mBtn, BG_PANEL, BORDER_SUBTLE, 4)
		mBtn.Parent = pickerRow
		mobileBtn = mBtn

		mBtn.MouseButton1Click:Connect(function()
			SfxController.play("UiClick")
			selectedPlatform = "Mobile"
			syncPickerVisuals()
		end)
	else
		local mBtn = Instance.new("TextButton")
		mBtn.Size = UDim2.fromScale(1, 1)
		mBtn.Font = Enum.Font.GothamBold
		mBtn.TextSize = 12
		mBtn.Text = "MOBILE"
		styleFrame(mBtn, BG_ELEV, ACCENT_EMBER, 4)
		mBtn.Parent = pickerRow
		mobileBtn = mBtn
	end

	syncPickerVisuals()

	local playBtn = Instance.new("TextButton")
	playBtn.Position = UDim2.fromOffset(24, 148)
	playBtn.Size = UDim2.new(1, -48, 0, 48)
	playBtn.Font = Enum.Font.GothamBold
	playBtn.TextSize = 14
	playBtn.TextColor3 = TEXT_PRIMARY
	playBtn.Text = "PLAY"
	styleFrame(playBtn, ACCENT_EMBER, nil, 4)
	playBtn.Parent = card

	playBtn.MouseButton1Click:Connect(function()
		SfxController.play("UiToggle")
		stopCameraPan(player)
		if activeGui then
			activeGui:Destroy()
			activeGui = nil
		end

		HudLayoutController.start()
		-- the first sky-drop begins when the player enters the arena (respawns drop by themselves)
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local dropEvent = remotes and remotes:FindFirstChild("RequestSkyDrop")
		if dropEvent and dropEvent:IsA("RemoteEvent") then
			dropEvent:FireServer({})
		end
		if selectedPlatform == "Desktop" and not touchOnly then
			HudLayoutController.applyPreset("Desktop")
			HudLayoutController.setTouchControlsEnabled(false)
			HudLayoutController.setEditMode(false)
			showDesktopControlsStrip(playerGui)
		else
			HudLayoutController.applyPreset("Standard")
			HudLayoutController.setTouchControlsEnabled(true)
			HudLayoutController.setEditMode(false)
		end
	end)

	return true
end

function StartMenuController.stop()
	started = false
	stopCameraPan(Players.LocalPlayer)
	if activeGui then
		activeGui:Destroy()
		activeGui = nil
	end
	if controlsGui then
		controlsGui:Destroy()
		controlsGui = nil
	end
end

return StartMenuController
