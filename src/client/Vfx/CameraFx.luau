--!strict
--[[
	Applies CameraFxModel offsets to the current camera every frame, after the camera script has run.

	Works for both the default camera (which rewrites CFrame each frame) and the Scriptable menu camera.
	We remember what we last wrote: if the camera still holds our value nobody rewrote it, so we rebuild
	from the previous base instead of stacking offsets. When everything has settled we stop touching it.
]]

local RunService = game:GetService("RunService")

local CameraFxModel = require("./CameraFxModel")
local Clarity = require("../Settings/Clarity")

local BIND_NAME = "ElementalCameraFx"

local CameraFx = {}

local state = CameraFxModel.new(math.random() * 100)
local bound = false
local lastBase: CFrame? = nil
local lastApplied: CFrame? = nil
local lastBaseFov = 70
local lastAppliedFov = 70
local touched = false
-- Sustained FOV widening (sky-drop dive): eased toward the target, independent of the spring model
local fovBiasTarget = 0
local fovBiasShown = 0
-- A slow sway carried on top of everything (the steps of first person), set afresh each frame by its owner
local bobX, bobY, bobRoll = 0, 0, 0

local function release(cam: Camera)
	if touched and lastBase and cam.CFrame == lastApplied then
		cam.CFrame = lastBase
	end
	if touched and cam.FieldOfView == lastAppliedFov then
		cam.FieldOfView = lastBaseFov
	end
	touched = false
	lastBase, lastApplied = nil, nil
end

local function update(dt: number)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	fovBiasShown += math.clamp(fovBiasTarget - fovBiasShown, -dt * 24, dt * 24)
	local still = bobX == 0 and bobY == 0 and bobRoll == 0
	if
		still
		and CameraFxModel.isIdle(state)
		and math.abs(fovBiasShown) < 0.01
		and fovBiasTarget == 0
	then
		fovBiasShown = 0
		if touched then
			release(cam)
		end
		return
	end
	local offsets = CameraFxModel.step(state, dt)
	-- the player's own limit on every nudge, punch and shake; the dive's slow widening is no shake
	local share = if Clarity.reducedMotion then 0 else Clarity.shake
	for channel, value in offsets :: any do
		(offsets :: any)[channel] = value * share
	end
	offsets.fov += fovBiasShown
	offsets.x += bobX
	offsets.y += bobY
	offsets.roll += bobRoll

	local base = cam.CFrame
	if lastApplied ~= nil and lastBase ~= nil and base == lastApplied then
		base = lastBase
	end
	local baseFov = cam.FieldOfView
	if touched and baseFov == lastAppliedFov then
		baseFov = lastBaseFov
	end

	local applied = base
		* CFrame.new(offsets.x, offsets.y, offsets.z)
		* CFrame.Angles(math.rad(offsets.pitch), math.rad(offsets.yaw), math.rad(offsets.roll))
	cam.CFrame = applied
	cam.FieldOfView = math.clamp(baseFov + offsets.fov, 20, 120)
	lastBase, lastApplied = base, applied
	lastBaseFov, lastAppliedFov = baseFov, cam.FieldOfView
	touched = true
end

function CameraFx.start()
	if bound then
		return
	end
	bound = true
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, update)
end

function CameraFx.stop()
	if not bound then
		return
	end
	bound = false
	RunService:UnbindFromRenderStep(BIND_NAME)
	local cam = workspace.CurrentCamera
	if cam then
		release(cam)
	end
	state = CameraFxModel.new(state.seed)
end

-- Thrown-punch kick, tied to the throwing arm ("L" / "R") and combo stage 1-4.
function CameraFx.strikePunch(stage: number, arm: string, weight: number?)
	CameraFx.start()
	CameraFxModel.punch(state, CameraFxModel.strikeImpulse(stage, arm, weight))
end

-- Widen (positive) or tighten (negative, a zoom-in) the FOV by `degrees`; 0 releases it. Eased in and out.
function CameraFx.setFovBias(degrees: number)
	CameraFx.start()
	fovBiasTarget = if degrees ~= degrees then 0 else math.clamp(degrees, -14, 20)
end

-- The sway of a step: studs across and up, degrees of roll. Zeros end it. The caller scales it for comfort.
function CameraFx.setBob(x: number, y: number, roll: number)
	if x ~= 0 or y ~= 0 or roll ~= 0 then
		CameraFx.start()
	end
	bobX, bobY, bobRoll = x, y, roll
end

-- A short push of the field of view, in degrees: positive opens it, negative closes in.
function CameraFx.kick(degrees: number)
	if degrees ~= 0 and degrees == degrees then
		CameraFx.start()
		CameraFxModel.punch(state, { fov = math.clamp(degrees, -14, 14) })
	end
end

-- A finisher connected: FOV pinch plus a roll away from the throwing side ("L" or "R").
function CameraFx.finisher(arm: string)
	CameraFx.start()
	CameraFxModel.punch(state, CameraFxModel.finisherImpulse(if arm == "L" then 1 else -1))
	CameraFxModel.shake(state, 0.22, 0.35)
end

-- Hit-confirm kick: dip, FOV pinch and a short deep shake. weight ~0.5 light .. 1.5 heavy.
function CameraFx.impact(weight: number)
	CameraFx.start()
	CameraFxModel.punch(state, CameraFxModel.impactImpulse(weight))
	CameraFxModel.shake(state, 0.18 * weight, 0.35)
end

-- A nudge along a direction in the world (a blow taken, a parry given), with a touch of shake. `strength` 0 to 1.
function CameraFx.push(direction: Vector3, strength: number)
	local camera = workspace.CurrentCamera
	if not camera or not (strength > 0) or direction.Magnitude < 0.01 then
		return
	end
	CameraFx.start()
	local own = camera.CFrame:VectorToObjectSpace(direction.Unit) * strength
	CameraFxModel.punch(state, {
		x = own.X * 0.12,
		z = own.Z * 0.12,
		yaw = -own.X * 0.9,
		roll = -own.X * 0.7,
		pitch = own.Z * 0.6,
	})
	CameraFxModel.shake(state, 0.16 * strength, 0.16)
end

function CameraFx.shake(intensity: number, seconds: number)
	CameraFx.start()
	CameraFxModel.shake(state, intensity, seconds)
end

return CameraFx
