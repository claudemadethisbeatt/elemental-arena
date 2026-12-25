--!strict
--[[
	Camera feel: a tiny, bounded nudge of the LOCAL camera when the local fighter is hit, and a smaller one when
	its own hit lands. It only writes Humanoid.CameraOffset of the local player's character, never the camera's
	CFrame, because there is no camera owner yet and the default camera must keep working. Every number is in
	Shared/FeedbackLook (cap about 0.35 studs, gone 0.15 s after the last bump); this file only applies them.
	It is also the one place that takes the camera itself: hold() gives a caller (Developer 2's showcase) a fixed
	shot and puts the camera back as it was; play() runs a moving shot (the start menu pan, the drop-in dive, the
	Awakening cutscene), hands the camera back with an optional blend, and ends it when the character dies.

	One loop owner: a RenderStepped connection that exists only while a nudge runs and ends when it is gone, on
	stop() and when the character changes. The offset is put back to what it was before. With the player's
	"ReducedMotion" attribute set to true nothing moves. A nudge is Provisional: nobody has felt it.
	shortcut: assumes nothing else writes CameraOffset during the 0.15 s of a nudge, until a camera owner exists.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Clarity = require(script.Parent.Parent.Settings.Clarity)
local FeedbackLook = require(ReplicatedStorage.Shared.FeedbackLook)
local Ms = require(ReplicatedStorage.Shared.Ms)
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
	size *= Clarity.shake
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

-- A moving shot: the start menu's pan, the drop-in dive and the Awakening cutscene. They give the frames; this
-- module is the only one that sets CameraType and CameraSubject, takes the camera and hands it back.
export type Shot = {
	-- Called every frame with the seconds since the shot began and since the last frame. Returns the camera's
	-- CFrame and, optionally, its field of view (nil leaves FieldOfView to whoever else sets it). Returns nil when
	-- the shot is over.
	frame: (elapsed: number, dt: number) -> (CFrame?, number?),
	-- Seconds to ease from the last frame into the player's own camera when the shot ends. 0 cuts.
	blendSeconds: number?,
	-- Called once when the shot is over, for whatever reason: "done", "released", "replaced", "died", "taken",
	-- "error" or "stopped". It may start another shot.
	onEnd: ((reason: string) -> ())?,
}

type Active = {
	shot: Shot,
	camera: Camera,
	humanoid: Humanoid?,
	diedConnection: RBXScriptConnection?,
	startedAt: number,
	fov0: number, -- the field of view to give back
	setsFov: boolean,
	last: CFrame,
	phase: "play" | "blend",
	blendFrom: CFrame,
	blendStart: number,
	blendSeconds: number,
}

local SHOT_BIND = "CameraFeelShot"
local active: Active? = nil

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Give the camera back to the player's own camera script, once its character has a Humanoid to follow.
local function giveBack(camera: Camera)
	camera.CameraType = Enum.CameraType.Custom
	local character = player.Character
	local own = character and character:FindFirstChildOfClass("Humanoid")
	if own then
		camera.CameraSubject = own
		return
	end
	task.spawn(function()
		local spawned = player.Character or player.CharacterAdded:Wait()
		local found = spawned:WaitForChild("Humanoid", 5)
		if found and found:IsA("Humanoid") and camera.CameraType == Enum.CameraType.Custom then
			camera.CameraSubject = found
		end
	end)
end

-- End the shot. `restore`: put the camera, subject and field of view back (only when we still own the camera).
local function finish(reason: string, restore: boolean)
	local current = active
	if not current then
		return
	end
	active = nil
	pcall(function()
		RunService:UnbindFromRenderStep(SHOT_BIND)
	end)
	if current.diedConnection then
		current.diedConnection:Disconnect()
	end
	if restore and current.camera.Parent then
		if current.camera.CameraType == Enum.CameraType.Scriptable then
			giveBack(current.camera)
		end
		if current.setsFov then
			current.camera.FieldOfView = current.fov0
		end
	end
	local onEnd = current.shot.onEnd
	if onEnd then
		onEnd(reason)
	end
end

-- The shot is over and the camera the player's; what is left is to ease away from the last frame.
local function ease(current: Active, now: number)
	current.phase = "blend"
	current.blendFrom = current.last
	current.blendStart = now
	giveBack(current.camera) -- the default camera places itself first each frame; we ease away from the shot
end

local function shotStep(dt: number)
	local current = active
	if not current then
		return
	end
	local camera, now = current.camera, os.clock()
	if current.phase == "play" then
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			finish("taken", false) -- something else owns the camera now: leave it alone
			return
		end
		local ok, cframe, fov = pcall(current.shot.frame, now - current.startedAt, dt)
		if not ok then
			finish("error", true)
			return
		end
		if cframe == nil then
			if current.blendSeconds <= 0 then
				finish("done", true)
				return
			end
			ease(current, now)
			return
		end
		camera.CFrame = cframe
		current.last = cframe
		if fov ~= nil then
			current.setsFov = true
			camera.FieldOfView = fov
		end
		return
	end
	local alpha = smooth((now - current.blendStart) / math.max(current.blendSeconds, 1e-3))
	camera.CFrame = current.blendFrom:Lerp(camera.CFrame, alpha)
	if current.setsFov then
		camera.FieldOfView += (current.fov0 - camera.FieldOfView) * alpha
	end
	if alpha >= 1 then
		finish("done", false) -- already the player's camera: nothing left to restore
	end
end

-- Ends a shot early (safe twice): easing back over `blendSeconds`, or with none at once.
export type Release = (blendSeconds: number?) -> ()

-- Take the camera for a shot. Returns the function that ends it early, or nil when it cannot start:
-- no camera, or another shot is playing and `replace` is not true. One that is over and only easing back is in nobody's way. A cutscene passes replace = true, a decoration
-- such as the drop-in dive does not, so it never fights a cutscene.
function CameraFeel.play(shot: Shot, replace: boolean?): Release?
	local camera = workspace.CurrentCamera
	if camera == nil then
		return nil
	end
	local previous = active
	if previous then
		if replace ~= true and previous.phase == "play" then
			return nil
		end
		finish("replaced", false) -- the new shot inherits the field of view to give back
	elseif camera.CameraType == Enum.CameraType.Scriptable then
		return nil -- somebody else's scripted camera
	end
	local character = player.Character
	local found = character and character:FindFirstChildOfClass("Humanoid")
	local mine: Active = {
		shot = shot,
		camera = camera,
		humanoid = found,
		diedConnection = nil,
		startedAt = os.clock(),
		fov0 = if previous then previous.fov0 else camera.FieldOfView,
		setsFov = if previous then previous.setsFov else false,
		last = camera.CFrame,
		phase = "play",
		blendFrom = camera.CFrame,
		blendStart = 0,
		blendSeconds = shot.blendSeconds or 0,
	}
	if found then
		mine.diedConnection = found.Died:Connect(function()
			if active == mine then
				finish("died", true)
			end
		end)
	end
	active = mine
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(SHOT_BIND, Enum.RenderPriority.Camera.Value + 1, shotStep)
	return function(blendSeconds)
		if active ~= mine then
			return
		elseif not blendSeconds then
			finish("released", true)
		elseif mine.phase == "play" then
			mine.blendSeconds = blendSeconds
			ease(mine, os.clock())
		end
	end
end

-- Look through the fighter's own eyes, or from behind it again. The default camera does the work: this only tells it how
-- near it may come and how far it may go, and gives back the limits the place had. Feedback/FirstPerson decides when.
local STEP_BACK_MS = 200
local zoom: { near: number, far: number }? = nil -- the place's own limits, while they are not in force
local zoomTurn = 0

function CameraFeel.setFirstPerson(on: boolean)
	zoomTurn += 1
	local mine = zoomTurn
	if on then
		-- still stepping back from last time: the limits kept then are the real ones
		zoom = zoom or { near = player.CameraMinZoomDistance, far = player.CameraMaxZoomDistance }
		player.CameraMaxZoomDistance = 0.5
		player.CameraMinZoomDistance = 0.5
	elseif zoom then
		local own = zoom
		player.CameraMaxZoomDistance = own.far
		-- step back at once instead of staying in the head until the player scrolls
		player.CameraMinZoomDistance = math.min(12, own.far)
		task.delay(Ms.seconds(STEP_BACK_MS), function()
			if zoomTurn == mine then
				zoom = nil
				player.CameraMinZoomDistance = own.near
			end
		end)
	end
end

function CameraFeel.isPlaying(): boolean
	return active ~= nil
end

function CameraFeel.start()
	assert(#connections == 0, "CameraFeel is already started")
	table.insert(connections, player.CharacterRemoving:Connect(rest))
	table.insert(connections, player.CharacterAdded:Connect(rest))
end

function CameraFeel.stop()
	finish("stopped", true)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	rest()
end

return CameraFeel
