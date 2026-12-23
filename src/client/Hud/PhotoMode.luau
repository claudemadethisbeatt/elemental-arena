--!strict
--[[
	Photo mode: the interface goes away and the camera flies free, near the fighter, who stands still. The hour, the
	focus and the lens are this screen's alone. It opens only out of combat (Shared/CombatLock) and closes by itself on a
	blow, a stun, a defeat or the key pressed again; it gives nobody a view they could fight with, since it cannot leave
	LEASH studs. Not offered on touch.

	The camera belongs to Feedback/CameraFeel; this asks it for a shot and supplies the frames.
]]

local ContextActionService = game:GetService("ContextActionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local BiomeController = require("../World/BiomeController")
local CameraFeel = require("../Feedback/CameraFeel")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local HudKit = require("./HudKit")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Palette = require("./Palette")
local SfxController = require("../Audio/SfxController")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

local LEASH = 60
local SPEED, FAST = 14, 42 -- studs per second
local LOOK = 0.0042 -- radians per pixel of mouse
local FOV_MIN, FOV_MAX = 12, 95
local HOUR_STEP, FOCUS_STEP = 0.5, 4
local SINK = "PhotoModeSink"

local MOVES: { [Enum.KeyCode]: Vector3 } = {
	[Enum.KeyCode.W] = Vector3.new(0, 0, -1),
	[Enum.KeyCode.S] = Vector3.new(0, 0, 1),
	[Enum.KeyCode.A] = Vector3.new(-1, 0, 0),
	[Enum.KeyCode.D] = Vector3.new(1, 0, 0),
	[Enum.KeyCode.E] = Vector3.new(0, 1, 0),
	[Enum.KeyCode.Q] = Vector3.new(0, -1, 0),
}

local PhotoMode = {}

local endShot: (() -> ())? = nil
local strip: Frame? = nil
local onChange: ((open: boolean) -> ())? = nil

local at = Vector3.zero
local yaw, pitch, fov = 0, 0, 60
local hour: number? = nil
local focus = 0 -- studs; 0 is off
local lens: DepthOfFieldEffect? = nil

function PhotoMode.isOpen(): boolean
	return endShot ~= nil
end

-- Why it cannot open now, or nil.
function PhotoMode.blocked(): string?
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "Photo mode needs a keyboard"
	end
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not (character and humanoid) then
		return "You are down"
	end
	return CombatLock.reason(
		CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
	)
end

local function closed()
	endShot = nil
	ContextActionService:UnbindAction(SINK)
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	BiomeController.setHour(nil)
	if lens then
		lens:Destroy()
		lens = nil
	end
	if strip then
		strip:Destroy()
		strip = nil
	end
	if onChange then
		onChange(false)
	end
end

function PhotoMode.close()
	local finish = endShot
	if finish then
		finish() -- CameraFeel calls `closed` through the shot's onEnd
	end
end

local function focusLens()
	if focus <= 0 then
		if lens then
			lens:Destroy()
			lens = nil
		end
		return
	end
	local effect = lens or Instance.new("DepthOfFieldEffect")
	if lens == nil then
		effect.Name = "PhotoFocus"
		effect.Parent = Lighting
		lens = effect
	end
	effect.FocusDistance = focus
	effect.InFocusRadius = math.max(2, focus * 0.25)
	effect.FarIntensity = 0.75
	effect.NearIntensity = 0.5
end

-- Everything but the photo's own keys is swallowed, so the fighter neither walks nor strikes meanwhile.
local function sink(
	_: string,
	state: Enum.UserInputState,
	input: InputObject
): Enum.ContextActionResult
	if state == Enum.UserInputState.Begin then
		if
			input.KeyCode == Enum.KeyCode.LeftBracket
			or input.KeyCode == Enum.KeyCode.RightBracket
		then
			local by = if input.KeyCode == Enum.KeyCode.RightBracket then HOUR_STEP else -HOUR_STEP
			hour = ((hour or Lighting.ClockTime) + by) % 24
			BiomeController.setHour(hour)
		elseif input.KeyCode == Enum.KeyCode.Z or input.KeyCode == Enum.KeyCode.X then
			focus = math.clamp(
				focus + (if input.KeyCode == Enum.KeyCode.X then FOCUS_STEP else -FOCUS_STEP),
				0,
				200
			)
			focusLens()
		elseif input.KeyCode == Enum.KeyCode.H and strip then
			strip.Visible = not strip.Visible
		end
	end
	return Enum.ContextActionResult.Sink
end

local function frame(_elapsed: number, dt: number): (CFrame?, number?)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if PhotoMode.blocked() ~= nil or not (root and root:IsA("BasePart")) then
		return nil, nil
	end
	local turning = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
	UserInputService.MouseBehavior = if turning
		then Enum.MouseBehavior.LockCurrentPosition
		else Enum.MouseBehavior.Default
	if turning then
		local moved = UserInputService:GetMouseDelta()
		yaw -= moved.X * LOOK
		pitch = math.clamp(pitch - moved.Y * LOOK, -1.5, 1.5)
	end
	local look = CFrame.fromOrientation(pitch, yaw, 0)
	local push = Vector3.zero
	for key, way in MOVES do
		if UserInputService:IsKeyDown(key) then
			push += way
		end
	end
	if push.Magnitude > 0 then
		local speed = if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then FAST else SPEED
		at += look:VectorToWorldSpace(push.Unit) * speed * dt
	end
	local offset = at - root.Position
	if offset.Magnitude > LEASH then
		at = root.Position + offset.Unit * LEASH
	end
	return look + at, fov
end

function PhotoMode.open(screen: ScreenGui): boolean
	if PhotoMode.isOpen() or PhotoMode.blocked() ~= nil then
		return false
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return false
	end
	at = camera.CFrame.Position
	pitch, yaw = camera.CFrame:ToOrientation()
	fov = camera.FieldOfView
	hour, focus = nil, 0
	local finish = CameraFeel.play({
		frame = frame,
		blendSeconds = Ms.seconds(Timings.photoBlendMs),
		onEnd = closed,
	})
	if not finish then
		return false
	end
	endShot = finish
	ContextActionService:BindActionAtPriority(
		SINK,
		sink,
		false,
		Enum.ContextActionPriority.High.Value + 50,
		Enum.KeyCode.W,
		Enum.KeyCode.A,
		Enum.KeyCode.S,
		Enum.KeyCode.D,
		Enum.KeyCode.Q,
		Enum.KeyCode.E,
		Enum.KeyCode.Space,
		Enum.KeyCode.LeftShift,
		Enum.KeyCode.LeftBracket,
		Enum.KeyCode.RightBracket,
		Enum.KeyCode.Z,
		Enum.KeyCode.X,
		Enum.KeyCode.H
	)
	local plate =
		HudKit.plate(screen, "PhotoStrip", UDim2.new(0.5, -330, 1, -48), UDim2.fromOffset(660, 30))
	HudKit.label(
		plate,
		"Keys",
		"WASD QE move   Shift fast   right mouse turns   wheel lens   [ ] hour   Z X focus   H hides this   P leaves",
		12,
		Palette.MUTED,
		UDim2.new(),
		UDim2.fromScale(1, 1),
		Enum.TextXAlignment.Center
	)
	strip = plate
	SfxController.play("UiToggle")
	if onChange then
		onChange(true)
	end
	return true
end

-- `changed` is told when it opens and closes, so the HUD can step aside.
function PhotoMode.start(changed: (open: boolean) -> ()): RBXScriptConnection
	onChange = changed
	return UserInputService.InputChanged:Connect(function(input: InputObject)
		if PhotoMode.isOpen() and input.UserInputType == Enum.UserInputType.MouseWheel then
			fov = math.clamp(fov - input.Position.Z * 3, FOV_MIN, FOV_MAX)
		end
	end)
end

return PhotoMode
