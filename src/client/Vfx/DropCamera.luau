--!strict
--[[
	The drop-in camera: while you dive after PLAY, a short scripted shot orbits you from a low angle, looking
	up at the one-foot-down SkyDive pose against the sky, with embers streaming past. SkyDropFx starts it with
	the local dive and releases it on touchdown, when it blends back into the normal gameplay camera.

	It does not own the camera: Feedback/CameraFeel does (CameraFeel.play), so this module only supplies the
	frames. Because the shot is started without `replace`, it never starts over the Awakening cutscene (which
	replaces it) and a cutscene that begins mid-dive simply ends it. CameraFeel ends the shot on death, on a
	character reset and if anything else takes the camera; onEnd then removes the embers. FOV stays with
	CameraFx, which already pulls it wider while you fall.
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local SpawnDropRules = require(ReplicatedStorage.Shared.SpawnDropRules)

local AwakeningCutscene = require("./AwakeningCutscene")
local CameraFeel = require("../Feedback/CameraFeel")
local ConserveMotion = require("../Settings/ConserveMotion")
local OwnerLook = require("./OwnerLook")

local DropCamera = {}

local MAX_SECONDS = 7 -- failsafe: the server's own dive limit is 9 s, the shot never outlives this
local SHOT_SECONDS = 2.2 -- the orbit completes in this long; later it just holds the final framing
local BLEND_SECONDS = 0.4
-- Each class arrives in its own shot: where the orbit starts and how far it goes, how near, how low, how long.
type Framing = {
	start: number,
	sweep: number,
	near: number,
	low: number,
	seconds: number,
	sway: number,
}
local FRAMINGS: { [string]: Framing } = {
	InfernoBrawler = {
		start = math.rad(215),
		sweep = math.rad(105),
		near = 15,
		low = -5,
		seconds = SHOT_SECONDS,
		sway = 1.2,
	},
	-- quick and close, whipping round
	VoltHerald = {
		start = math.rad(160),
		sweep = math.rad(190),
		near = 12,
		low = -2,
		seconds = 1.5,
		sway = 2.2,
	},
	-- slow, level and still
	RimeWarden = {
		start = math.rad(200),
		sweep = math.rad(40),
		near = 18,
		low = -7,
		seconds = 2.6,
		sway = 0.3,
	},
	-- from far below, the light coming down
	DawnTemplar = {
		start = math.rad(190),
		sweep = math.rad(70),
		near = 21,
		low = -11,
		seconds = 2.4,
		sway = 0.6,
	},
}

type Session = {
	root: BasePart,
	focus: Vector3,
	embers: ParticleEmitter,
	touchedDown: boolean,
	framing: Framing,
	release: () -> (),
}

local session: Session? = nil
local flashEffect: ColorCorrectionEffect? = nil

local function ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function shot(s: Session, t: number): CFrame
	local f = s.framing
	local p = ease(t / f.seconds)
	local angle = f.start - f.sweep * p
	-- the final acceleration pushes the shot in tight and tips it toward the ground it is about to hit
	local slam = SpawnDropRules.slamAmount(-s.root.AssemblyLinearVelocity.Y)
	local radius = f.near * (1 - p / 3) - 4 * slam
	local height = f.low + (1.5 - f.low) * p + 1.5 * slam -- starts below the diver looking up, finishes just above
	local offset = Vector3.new(math.sin(angle) * radius, height, math.cos(angle) * radius)
	local target = s.focus + Vector3.new(0, 0.5 - 2.5 * slam, 0)
	local sway = math.sin(t * 7) * math.rad(f.sway + 3 * slam)
	return CFrame.lookAt(target + offset, target) * CFrame.Angles(0, 0, sway)
end

function DropCamera.start(character: Model): boolean
	DropCamera.clearAll()
	if ConserveMotion.isOn() then
		return false -- the ordinary camera follows the fall
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not (root and root:IsA("BasePart")) or humanoid.Health <= 0 then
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

	local mine: Session = {
		root = root,
		focus = root.Position,
		embers = embers,
		touchedDown = false,
		framing = FRAMINGS[OwnerLook.classOf(character) or ""] or FRAMINGS.InfernoBrawler,
		release = function() end,
	}
	local release = CameraFeel.play({
		frame = function(elapsed, dt)
			-- smoothed focus: the physics body jitters, the shot should not
			mine.focus = mine.focus:Lerp(root.Position, 1 - math.exp(-24 * dt))
			if mine.touchedDown or elapsed > MAX_SECONDS or not root.Parent then
				return nil -- ends the shot: CameraFeel blends back into the gameplay camera
			end
			return shot(mine, elapsed), nil
		end,
		blendSeconds = BLEND_SECONDS,
		onEnd = function()
			embers:Destroy()
			if session == mine then
				session = nil
			end
		end,
	})
	if not release then
		embers:Destroy() -- a cutscene or another scripted camera owns the view: no drop shot
		return false
	end
	mine.release = release
	session = mine
	return true
end

-- Touchdown: the shot ends on its next frame and CameraFeel blends back into the gameplay camera
function DropCamera.release()
	local s = session
	if s then
		s.touchedDown = true
		s.embers.Enabled = false
	end
end

-- A brief exposure snap on contact: a warm-white brightness and contrast spike that falls away in a fraction of
-- a second. strength 0..1; skipped entirely while the Awakening cutscene owns the view.
function DropCamera.flash(strength: number)
	if AwakeningCutscene.isPlaying() then
		return
	end
	local s = ConserveMotion.flash(if strength == strength then math.clamp(strength, 0, 1) else 0)
	if flashEffect then
		flashEffect:Destroy()
	end
	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "DropImpactFlash"
	cc.Brightness = 0.32 * s
	cc.Contrast = 0.26 * s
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

-- Immediate cleanup for death, reset, leaving, teardown: ends the shot now and restores the camera
function DropCamera.clearAll()
	if flashEffect then
		flashEffect:Destroy()
		flashEffect = nil
	end
	local s = session
	if s then
		session = nil
		s.release()
	end
end

return DropCamera
