--!strict
--[[
	Reads what the engine says about this client's input and screen, and names the device class (Shared/Device).
	Presentation only: nothing here reaches the server.

	shortcut: read when asked, not followed. A rotation, a resized window or a keyboard attached later changes
	nothing until the next read; upgrade to a watch when the HUD (N3) needs to react without a restart.
	Call it after the game has loaded: the camera's viewport is a placeholder size before that.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Device = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Device"))

local DeviceClass = {}

-- The class, and the facts it came from (for a log line or a test). `override` is a player's own choice, if any.
function DeviceClass.current(override: unknown?): (Device.Class, Device.Facts)
	local camera = Workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.zero
	local facts: Device.Facts = {
		touch = UserInputService.TouchEnabled,
		keyboard = UserInputService.KeyboardEnabled,
		mouse = UserInputService.MouseEnabled,
		viewportWidth = size.X,
		viewportHeight = size.Y,
	}
	return Device.classify(facts, override), facts
end

return DeviceClass
