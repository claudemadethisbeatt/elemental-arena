--!strict
--[[
	Seeing through the fighter's own eyes. CameraFeel owns the camera and does the switching; this decides when, and what is
	drawn of the body meanwhile: the head and everything worn on it go, the arms and what is on them stay, so the guard and
	every strike are seen at the lower edge of the view exactly as the animator poses them.

	Whoever needs the whole body in the picture (a duel's opening, a victory, a fall, a cutscene) suspends it by name and
	lets it come back by itself. The body's transparency on other screens is never touched.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CameraFeel = require("./CameraFeel")
local CameraFx = require("../Vfx/CameraFx")
local ConserveMotion = require("../Settings/ConserveMotion")
local MovementConfig = require(ReplicatedStorage.Shared.Config.Movement)

local FirstPerson = {}

local BIND = "ElementalFirstPerson"
local ARMS: { [string]: boolean } = {
	LeftUpperArm = false, -- the shoulder would fill the corner of the view
	RightUpperArm = false,
	LeftLowerArm = true,
	RightLowerArm = true,
	LeftHand = true,
	RightHand = true,
}
-- A step: studs of bob at a walk, how fast it goes with the feet.
local BOB, BOB_ROLL, STRIDE = 0.055, 0.35, 0.36

local wanted = false
local suspended: { [string]: true? } = {}
local shown = false
local travelled = 0
local listeners: { (on: boolean) -> () } = {}
local connections: { RBXScriptConnection } = {}

function FirstPerson.onChanged(listener: (on: boolean) -> ())
	table.insert(listeners, listener)
end

-- Whether the view is through the fighter's eyes right now.
function FirstPerson.isActive(): boolean
	return shown and not CameraFeel.isPlaying()
end

function FirstPerson.isWanted(): boolean
	return wanted
end

local function setParts(character: Model, hide: boolean)
	for _, item in character:GetDescendants() do
		if item:IsA("BasePart") then
			local limb = item:GetAttribute("Limb")
			local name = if type(limb) == "string" then limb else item.Name
			item.LocalTransparencyModifier = if hide and ARMS[name] ~= true then 1 else 0
		end
	end
end

local function apply()
	local on = wanted and next(suspended) == nil
	if on == shown then
		return
	end
	shown = on
	CameraFeel.setFirstPerson(on)
	if not on then
		CameraFx.setBob(0, 0, 0)
		local character = Players.LocalPlayer.Character
		if character then
			setParts(character, false)
		end
	end
	for _, listener in listeners do
		listener(on)
	end
end

function FirstPerson.toggle()
	wanted = not wanted
	apply()
end

function FirstPerson.set(on: boolean)
	wanted = on
	apply()
end

-- Ask for the outside view while something lasts. Each name is its own request; the last one to go gives the eyes back.
function FirstPerson.suspend(name: string, on: boolean)
	suspended[name] = if on then true else nil
	apply()
end

local function step(dt: number)
	if not shown then
		return
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (character and root and root:IsA("BasePart")) then
		return
	end
	-- every frame: the engine's own script hides the whole body each frame while the camera is inside it
	setParts(character, not CameraFeel.isPlaying())
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	if speed > 2 and math.abs(velocity.Y) < 6 then
		travelled += speed * dt
		local size = ConserveMotion.scale(math.min(speed / MovementConfig.walk, 1.4))
		local phase = travelled * STRIDE
		CameraFx.setBob(
			math.sin(phase) * BOB * size,
			-math.abs(math.cos(phase)) * BOB * 1.4 * size,
			math.sin(phase) * BOB_ROLL * size
		)
	else
		CameraFx.setBob(0, 0, 0)
	end
end

function FirstPerson.start()
	if #connections > 0 then
		return
	end
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 5, step)
	table.insert(
		connections,
		Players.LocalPlayer.CharacterAdded:Connect(function()
			suspended.Fall = nil
			shown = false -- a new body has its own zoom limits to set
			apply()
		end)
	)
end

function FirstPerson.stop()
	RunService:UnbindFromRenderStep(BIND)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	table.clear(suspended)
	wanted = false
	apply()
end

return FirstPerson
