--!strict
--[[
	Camera feel: a tiny, bounded nudge of the LOCAL camera when the local fighter is hit, and a smaller one when
	its own hit lands. It only writes Humanoid.CameraOffset of the local player's character, never the camera's
	CFrame, because there is no camera owner yet and the default camera must keep working. Every number is in
	Shared/FeedbackLook (cap about 0.35 studs, gone 0.15 s after the last bump); this file only applies them.
	It is also the one place that takes the camera itself: hold() gives a caller (Developer 2's showcase) a fixed
	shot and puts the camera back as it was.

	One loop owner: a RenderStepped connection that exists only while a nudge runs and ends when it is gone, on
	stop() and when the character changes. The offset is put back to what it was before. With the player's
	"ReducedMotion" attribute set to true nothing moves. A nudge is Provisional: nobody has felt it.
	shortcut: assumes nothing else writes CameraOffset during the 0.15 s of a nudge, until a camera owner exists.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Presentation = require(ReplicatedStorage.Shared.Presentation)

local CameraFeel = {}

local player = Players.LocalPlayer
local shake = FeedbackLook.noShake
local frames = 0 -- counts frames of a nudge, so each one points a different way
local humanoid: Humanoid? = nil -- whose CameraOffset moves, while a nudge runs
local base = Vector3.zero -- that CameraOffset from before the nudge
local loop: RBXScriptConnection? = nil
local connections: { RBXScriptConnection } = {}

-- End any nudge: stop the loop and put the offset back. Safe at any time, and twice.
local function rest()
	if loop then
		loop:Disconnect()
		loop = nil
	end
	local moved = humanoid
	humanoid = nil
	shake = FeedbackLook.noShake
	if moved and moved.Parent then
		moved.CameraOffset = base
	end
	base = Vector3.zero
end

local function frame(seconds: number)
	local moved = humanoid
	if moved == nil or moved.Parent == nil or player:GetAttribute("ReducedMotion") == true then
		rest() -- reduced motion turned on mid-nudge ends it now
		return
	end
	shake = FeedbackLook.shakeTick(shake, seconds)
	local level = FeedbackLook.shakeLevel(shake)
	if level <= 0 then
		rest()
		return
	end
	frames += 1
	local x, y = FeedbackLook.shakeOffset(level, frames)
	moved.CameraOffset = base + Vector3.new(x, y, 0)
end

local function bump(size: number)
	if not (size > 0) then
		return
	end
	local character = player.Character
	local found = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if found == nil then
		return
	end
	if humanoid ~= found then
		rest() -- a nudge of another life ends with it
		humanoid = found
		base = found.CameraOffset
	end
	shake = FeedbackLook.shakeAdd(shake, size)
	if loop == nil then
		loop = RunService.RenderStepped:Connect(frame)
	end
end

-- The local player's own Hit events move the camera; every other event, and a burn or cloud tick (no `by`), does not.
function CameraFeel.onEvent(event: Presentation.Event)
	if event.kind ~= "Hit" then
		return
	end
	local reduced = player:GetAttribute("ReducedMotion") == true
	local me = player.UserId
	if event.who == me then
		if event.by ~= nil then
			bump(FeedbackLook.hurtBump(event.amount :: number, event.blocked :: boolean, reduced))
		end
	elseif event.by == me and event.blocked == false then
		bump(FeedbackLook.landBump(event.amount :: number, reduced))
	end
end

-- A fixed shot for as long as a caller needs it (Developer 2's showcase capture): the camera owner takes the
-- camera and gives it back as it was. Returns the function that gives it back (safe twice); nil with no camera.
function CameraFeel.hold(cframe: CFrame, fieldOfView: number): (() -> ())?
	local camera = workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local cameraType, before, fov = camera.CameraType, camera.CFrame, camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = fieldOfView
	camera.CFrame = cframe
	local released = false
	return function()
		if released then
			return
		end
		released = true
		if camera.Parent then
			camera.FieldOfView = fov
			camera.CameraType = cameraType
			camera.CFrame = before
		end
	end
end

function CameraFeel.start()
	assert(#connections == 0, "CameraFeel is already started")
	table.insert(connections, player.CharacterRemoving:Connect(rest))
	table.insert(connections, player.CharacterAdded:Connect(rest))
end

function CameraFeel.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	rest()
end

return CameraFeel
