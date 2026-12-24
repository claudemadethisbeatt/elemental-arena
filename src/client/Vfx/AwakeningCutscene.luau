--!strict
--[[
	The Awakening, the local player's 9 s real-time cutscene (UltRules.CUTSCENE_SECONDS). Three moments are the same for
	every class; what happens between them is not:
	  0.0   the fighter gathers: the class's own pose (Animation/ClassMoves, ClipLibrary) and camera (Vfx/UltCameras)
	  3.4   the power lets go (UltRules.chargeSeconds("Heavy")): the class's show (Vfx/UltShows) and its awakened form
	  7.4   the camera blends back into the normal gameplay camera, done at 9.0
	The cutscene ends one second BEFORE the show stops (UltRules.BEAM_STOP_SECONDS = 10 s), so the last second of it
	still stands while the player already has their camera back. The show and the Level 250 sky come from UltPresentation
	at the same moment (castLocal).

	Safe by construction: the camera belongs to Feedback/CameraFeel, which hands it back (with the blend above) at
	7.4 s and also on death, on losing the character, on any error and after a hard 9.8 s limit (above the 9.0 s the
	choreography needs). Walking is frozen and damage refused by the SERVER for the cutscene's length (Combat.awaken
	with Invulnerable); this client module moves nothing.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Classes = require(ReplicatedStorage.Shared.Config.Classes)
local UltRules = require(ReplicatedStorage.Shared.UltRules)

local CameraFeel = require("../Feedback/CameraFeel")
local ClipFamilies = require("../Animation/ClipFamilies")
local ClipLibrary = require("../Animation/ClipLibrary")
local ConserveMotion = require("../Settings/ConserveMotion")
local InfernoAscension = require("./InfernoAscension")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local UltCameras = require("./UltCameras")

local AwakeningCutscene = {}

AwakeningCutscene.TOTAL = UltRules.CUTSCENE_SECONDS
AwakeningCutscene.RELEASE = UltRules.chargeSeconds("Heavy")
AwakeningCutscene.HOLD_UNTIL = AwakeningCutscene.TOTAL - 1.6 -- the scripted camera hands over here
AwakeningCutscene.HARD_LIMIT = AwakeningCutscene.TOTAL + 0.8 -- failsafe, never shorter than the cutscene
local SHAKE_SECONDS = 0.8
local LONG_CLIP = "AwakeningSlamLong"

local LENS = 0.9 -- studs of room round the lens

local token = 0
local running = false
local stopShot: (() -> ())? = nil

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- The Brawler's: his short AwakeningSlam clip (crouch, slam, head-down hold, snap-up, flare) stretched over the whole
-- cutscene with its own keyframes: the slam still lands at 0.2 s, then the head-down hold slowly deepens
-- until just before the release, the snap-up lands exactly ON the release, the flare holds until the
-- camera hands back, and it eases into the guard at the end. The other classes have nine seconds of their own
-- (Animation/ClassMoves). Made once, when this module loads, so other people's fighters can play it too.
local function registerLongClip()
	local base = ClipFamilies.CLIPS.AwakeningSlam
	if not base or ClipLibrary.CLIPS[LONG_CLIP] then
		return
	end
	-- original time -> stretched time, piecewise linear between these anchors
	local release, total = AwakeningCutscene.RELEASE, AwakeningCutscene.TOTAL
	local anchors = {
		{ 0, 0 },
		{ 0.2, 0.2 },
		{ 0.66, release - 0.18 },
		{ 0.84, release },
		{ 1.5, AwakeningCutscene.HOLD_UNTIL },
		{ 2.0, total },
	}
	local function remap(t: number): number
		for i = 1, #anchors - 1 do
			local a, b = anchors[i], anchors[i + 1]
			if t <= b[1] then
				return lerp(a[2], b[2], (t - a[1]) / math.max(1e-6, b[1] - a[1]))
			end
		end
		return total
	end
	local frames = {}
	for _, k in base.keyframes do
		table.insert(frames, { time = remap(k.time), pose = k.pose, ease = k.ease })
	end
	ClipLibrary.CLIPS[LONG_CLIP] = ClipLibrary.freeClip(total, frames)
end
registerLongClip()

-- How far the view is free from a point: past nothing solid, and with room round the lens. A sphere that starts in a wall does
-- not see it, so a plain ray goes along.
local function reachPast(character: Model): UltCameras.Reach
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local bodies: { Instance } = { character }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(bodies, player.Character)
		end
	end
	params.FilterDescendantsInstances = bodies
	return function(from, way)
		local far = way.Magnitude
		local wide = workspace:Spherecast(from, LENS, way, params)
		if wide then
			far = math.min(far, wide.Distance)
		end
		local thin = workspace:Raycast(from, way, params)
		if thin then
			far = math.min(far, thin.Distance - LENS)
		end
		return math.max(0, far)
	end
end

AwakeningCutscene.reachPast = reachPast

-- Where the camera sits at time t (seconds) in a class's cutscene, as a CFrame, and the field of view.
function AwakeningCutscene.cameraAt(
	classId: string?,
	ground: Vector3,
	forward: Vector3,
	t: number
): (CFrame, number)
	local frame, fov = UltCameras.shot(classId, {
		release = AwakeningCutscene.RELEASE,
		holdUntil = AwakeningCutscene.HOLD_UNTIL,
	})(ground, forward, t)
	return frame, fov
end

function AwakeningCutscene.isPlaying(): boolean
	return running
end

-- Plays the cutscene for the local character. Returns false (and does nothing) when it cannot: no camera or
-- another scripted camera, no living character, or a class whose ult is not Heavy (Light ults have no cutscene).
-- The camera is CameraFeel's (play, replacing a drop-in shot); the fighter's stillness and untouchability are the
-- server's, set by Combat.awaken for the cutscene's length.
function AwakeningCutscene.play(character: Model): boolean
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) or humanoid.Health <= 0 then
		return false
	end
	local classId = Players.LocalPlayer:GetAttribute("ClassId")
	local class = (if type(classId) == "string" then Classes[classId] else nil)
		or Classes.InfernoBrawler
	if class.ult.weight ~= "Heavy" then
		return false
	end
	AwakeningCutscene.clearAll()
	token += 1
	local myToken = token

	local ground = root.Position - Vector3.new(0, 2.9, 0)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local forward = if look.Magnitude < 0.01 then Vector3.new(0, 0, -1) else look.Unit
	local snapped = false
	local shot = UltCameras.shot(class.id, {
		release = AwakeningCutscene.RELEASE,
		holdUntil = AwakeningCutscene.HOLD_UNTIL,
	})
	local guard = UltCameras.guard(reachPast(character))
	local eyes = ground + Vector3.new(0, UltCameras.EYES, 0)
	local shake =
		ConserveMotion.shake(UltCameras.SHAKE[class.id] or UltCameras.SHAKE.InfernoBrawler)

	local release = CameraFeel.play({
		frame = function(t)
			if
				token ~= myToken
				or t > AwakeningCutscene.HARD_LIMIT
				or not character.Parent
				or not root.Parent
				or humanoid.Health <= 0
				or t >= AwakeningCutscene.HOLD_UNTIL
			then
				return nil -- CameraFeel blends the rest of the way back to the gameplay camera
			end
			if not snapped and t >= AwakeningCutscene.RELEASE then
				snapped = true
				-- the awakened form lights as the power lets go and ends with the Awakening (cast + AWAKENED_SECONDS),
				-- the same moment the sky starts to dissolve
				InfernoAscension.activate(
					character,
					UltRules.AWAKENED_SECONDS - AwakeningCutscene.RELEASE
				)
			end
			local wanted, fov, at, roll = shot(ground, forward, t)
			local cf = UltCameras.aim(guard(eyes, wanted.Position, t), at, roll)
			-- the release is felt: a slow shake by the square of what is left of it, never a rattle
			local since = t - AwakeningCutscene.RELEASE
			if shake > 0 and since > 0 and since < SHAKE_SECONDS then
				local left = 1 - since / SHAKE_SECONDS
				local k = left * left * shake
				cf = cf
					* CFrame.new(math.noise(t * 9, 1.7) * k, math.noise(2.3, t * 9) * k, 0)
					* CFrame.Angles(0, 0, math.noise(t * 7, 5.1) * k * 0.03)
			end
			return cf, fov
		end,
		blendSeconds = AwakeningCutscene.TOTAL - AwakeningCutscene.HOLD_UNTIL,
		onEnd = function()
			if token == myToken then
				running = false
				stopShot = nil
			end
		end,
	}, true)
	if not release then
		return false
	end
	running = true
	stopShot = release

	if not ProceduralAnimator.play(LONG_CLIP) then
		ProceduralAnimator.play("AwakeningSlam")
	end
	return true
end

function AwakeningCutscene.clearAll()
	token += 1
	running = false
	local release = stopShot
	stopShot = nil
	if release then
		release()
	end
end

return AwakeningCutscene
