--!strict
--[[
	The drop-in camera: while you dive after PLAY, a short scripted shot orbits you from a low angle, looking
	up at the one-foot-down SkyDive pose against the sky, with embers streaming past. SkyDropFx starts it with
	the local dive and releases it on touchdown, when it blends back into the normal gameplay camera.

	Ownership and safety:
	  - it never takes a camera that is already scripted, and never fights AwakeningCutscene: if the cutscene
	    starts (or anything else changes the camera type) this module lets go WITHOUT touching the camera
	  - on death, character removal, a reset, clearAll(), or after MAX_SECONDS it unbinds and, if it still owns
	    the camera, hands it back as CameraType.Custom on your humanoid
	  - release() (touchdown) blends from the last shot to the live gameplay camera over BLEND_SECONDS, then
	    cleans up; FOV is left to CameraFx, which already pulls it wider while you fall
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local SpawnDropRules = require(ReplicatedStorage.Shared.SpawnDropRules)

local AwakeningCutscene = require("./AwakeningCutscene")

local DropCamera = {}

local BIND_NAME = "DropCameraStep"
local MAX_SECONDS = 7 -- failsafe: the server's own dive limit is 9 s, the shot never outlives this
local SHOT_SECONDS = 2.2 -- the orbit completes in this long; later it just holds the final framing
local BLEND_SECONDS = 0.4
local ORBIT_START = math.rad(215)
local ORBIT_SWEEP = math.rad(105)

type Session = {
	camera: Camera,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	startedAt: number,
	focus: Vector3,
	died: RBXScriptConnection,
	embers: ParticleEmitter,
	phase: "orbit" | "blend",
	blendFrom: CFrame,
	blendStart: number,
}

local session: Session? = nil
local flashEffect: ColorCorrectionEffect? = nil

local function ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Unbind and destroy everything; `restore` hands the camera back (only when we still own it)
local function finish(restore: boolean)
	local s = session
	session = nil
	pcall(function()
		RunService:UnbindFromRenderStep(BIND_NAME)
	end)
	if not s then
		return
	end
	s.died:Disconnect()
	s.embers:Destroy()
	if restore and s.camera.CameraType == Enum.CameraType.Scriptable then
		s.camera.CameraType = Enum.CameraType.Custom
		if s.humanoid.Parent then
			s.camera.CameraSubject = s.humanoid
		end
	end
end

local function shot(s: Session, t: number): CFrame
	local p = ease(t / SHOT_SECONDS)
	local angle = ORBIT_START - ORBIT_SWEEP * p
	-- the final acceleration pushes the shot in tight and tips it toward the ground it is about to hit
	local slam = SpawnDropRules.slamAmount(-s.root.AssemblyLinearVelocity.Y)
	local radius = 15 - 5 * p - 4 * slam
	local height = -5 + 6.5 * p + 1.5 * slam -- starts below the diver looking up, finishes just above
	local offset = Vector3.new(math.sin(angle) * radius, height, math.cos(angle) * radius)
	local target = s.focus + Vector3.new(0, 0.5 - 2.5 * slam, 0)
	local sway = math.sin(t * 7) * math.rad(1.2 + 3 * slam)
	return CFrame.lookAt(target + offset, target) * CFrame.Angles(0, 0, sway)
end

local function step(dt: number)
	local s = session
	if not s then
		return
	end
	-- somebody else owns the camera now (the Awakening cutscene, a menu, a script): let go without touching it
	if AwakeningCutscene.isPlaying() or s.camera.CameraType ~= Enum.CameraType.Scriptable then
		if s.phase == "orbit" or s.camera.CameraType == Enum.CameraType.Scriptable then
			finish(false)
			return
		end
	end
	if not s.character.Parent or s.humanoid.Health <= 0 or not s.root.Parent then
		finish(true)
		return
	end
	local now = os.clock()
	if s.phase == "orbit" then
		-- smoothed focus: the physics body jitters, the shot should not
		s.focus = s.focus:Lerp(s.root.Position, 1 - math.exp(-24 * dt))
		local t = now - s.startedAt
		if t > MAX_SECONDS then
			DropCamera.release()
			return
		end
		s.camera.CFrame = shot(s, t)
	else
		-- the gameplay camera (CameraType.Custom) has already placed the camera this frame; ease from the shot
		local alpha = ease((now - s.blendStart) / BLEND_SECONDS)
		s.camera.CFrame = s.blendFrom:Lerp(s.camera.CFrame, alpha)
		if now - s.blendStart >= BLEND_SECONDS then
			finish(false) -- already Custom, so there is nothing left to restore
		end
	end
end

function DropCamera.start(character: Model): boolean
	DropCamera.clearAll()
	local camera = workspace.CurrentCamera
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if
		not camera
		or not humanoid
		or not (root and root:IsA("BasePart"))
		or humanoid.Health <= 0
		or camera.CameraType == Enum.CameraType.Scriptable -- menu pan, cutscene or another script owns it
		or AwakeningCutscene.isPlaying()
	then
		return false
	end

	-- embers streaming up past the lens while you fall (local only: client-created, never replicated)
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "DropCameraEmbers"
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 226, 150), Color3.fromRGB(255, 106, 26))
	embers.Rate = 55
	embers.Lifetime = NumberRange.new(0.5, 1.0)
	embers.Speed = NumberRange.new(26, 44)
	embers.EmissionDirection = Enum.NormalId.Top
	embers.SpreadAngle = Vector2.new(35, 35)
	embers.LightEmission = 1
	embers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	embers.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	embers.Parent = root

	local died = humanoid.Died:Connect(function()
		finish(true)
	end)
	session = {
		camera = camera,
		character = character,
		humanoid = humanoid,
		root = root,
		startedAt = os.clock(),
		focus = root.Position,
		died = died,
		embers = embers,
		phase = "orbit",
		blendFrom = camera.CFrame,
		blendStart = 0,
	}
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 2, step)
	return true
end

-- Touchdown: hand the camera back to the gameplay camera with a short blend, then clean up
function DropCamera.release()
	local s = session
	if not s or s.phase == "blend" then
		return
	end
	if s.camera.CameraType ~= Enum.CameraType.Scriptable or AwakeningCutscene.isPlaying() then
		finish(false)
		return
	end
	s.embers.Enabled = false
	s.blendFrom = s.camera.CFrame
	s.blendStart = os.clock()
	s.phase = "blend"
	s.camera.CameraType = Enum.CameraType.Custom
	s.camera.CameraSubject = s.humanoid
end

-- A brief exposure snap on contact: a warm-white brightness and contrast spike that falls away in a fraction of
-- a second. strength 0..1; skipped entirely while the Awakening cutscene owns the view.
function DropCamera.flash(strength: number)
	if AwakeningCutscene.isPlaying() then
		return
	end
	local s = if strength == strength then math.clamp(strength, 0, 1) else 0
	if flashEffect then
		flashEffect:Destroy()
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "DropImpactFlash"
	cc.Brightness = 0.2 + 0.35 * s
	cc.Contrast = 0.15 + 0.3 * s
	cc.TintColor = Color3.fromRGB(255, 236, 205)
	cc.Parent = Lighting
	flashEffect = cc
	TweenService:Create(
		cc,
		TweenInfo.new(0.1 + 0.2 * s, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Brightness = 0, Contrast = 0, TintColor = Color3.new(1, 1, 1) }
	):Play()
	Debris:AddItem(cc, 0.6)
end

-- Immediate cleanup for death, reset, leaving, teardown: restores the camera if we still own it
function DropCamera.clearAll()
	if flashEffect then
		flashEffect:Destroy()
		flashEffect = nil
	end
	finish(true)
end

return DropCamera
