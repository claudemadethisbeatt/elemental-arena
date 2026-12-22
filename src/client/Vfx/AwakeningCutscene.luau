--!strict
--[[
	Inferno Awakening, the local player's 9 s real-time cutscene (UltRules.CUTSCENE_SECONDS):
	  0.0-1.4  a low-angle swoop in on the crouched one-fist ground slam, head down
	  1.4-3.4  a slow orbit round the fighter while the crimson/gold energy condenses (the ult's charge
	           stage, UltRules.chargeSeconds("Heavy"), the camera ends in front of the face)
	  3.4      the beam releases: the head snaps up and Inferno Ascension ignites
	  3.4-7.4  a sweeping hero pull-back and tilt-up while the beam roars; FOV spike, shake
	  7.4-9.0  the camera blends back into the normal gameplay camera
	The cutscene ends one second BEFORE the beam stops (UltRules.BEAM_STOP_SECONDS = 10 s), so the last second
	of the beam roars up into the sky while the player already has their camera back. The beam, ground fracture,
	golden lightning and the Level 250 Domain sky come from UltPresentation at the same moment (castLocal).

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
local InfernoAscension = require("./InfernoAscension")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")

local AwakeningCutscene = {}

AwakeningCutscene.TOTAL = UltRules.CUTSCENE_SECONDS
AwakeningCutscene.RELEASE = UltRules.chargeSeconds("Heavy")
AwakeningCutscene.HOLD_UNTIL = AwakeningCutscene.TOTAL - 1.6 -- the scripted camera hands over here
AwakeningCutscene.HARD_LIMIT = AwakeningCutscene.TOTAL + 0.8 -- failsafe, never shorter than the cutscene
local SWOOP_END = 1.4
local LONG_CLIP = "AwakeningSlamLong"

local token = 0
local running = false
local stopShot: (() -> ())? = nil

local function smooth(x: number): number
	local c = math.clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- The short AwakeningSlam clip (crouch, slam, head-down hold, snap-up, flare) stretched over the whole
-- cutscene with its own keyframes: the slam still lands at 0.2 s, then the head-down hold slowly deepens
-- until just before the release, the snap-up lands exactly ON the release, the flare holds until the
-- camera hands back, and it eases into the guard at the end. Built once from the library's clip.
-- `prefix` is "" for the library's own and "<Class>." for a class that has another (ClassClips).
local function registerLongClip(prefix: string)
	local base = ClipFamilies.CLIPS[prefix .. "AwakeningSlam"]
	if not base or ClipLibrary.CLIPS[prefix .. LONG_CLIP] then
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
	ClipLibrary.CLIPS[prefix .. LONG_CLIP] = ClipLibrary.freeClip(total, frames)
end

-- Where the camera sits at time t (seconds), as a CFrame looking at the fighter, and the FOV.
function AwakeningCutscene.cameraAt(ground: Vector3, forward: Vector3, t: number): (CFrame, number)
	local release, holdUntil = AwakeningCutscene.RELEASE, AwakeningCutscene.HOLD_UNTIL
	local radius: number
	local angle: number
	local height: number
	local lookY: number
	local fov: number
	if t < SWOOP_END then
		-- low, from behind the fighter's shoulder, swooping in
		local u = smooth(t / SWOOP_END)
		radius = lerp(9, 5.2, u)
		angle = math.rad(lerp(170, 140, u))
		height = lerp(0.6, 1.1, u)
		lookY = 1.1
		fov = lerp(70, 56, u)
	elseif t < release then
		-- a slow orbit as the energy condenses: round to the front, rising and tightening
		local u = smooth((t - SWOOP_END) / (release - SWOOP_END))
		radius = lerp(5.2, 4.3, u)
		angle = math.rad(lerp(140, 0, u))
		height = lerp(1.1, 1.9, u)
		lookY = lerp(1.1, 1.7, u)
		fov = lerp(56, 48, u)
	else
		-- the hero pull-back: away, up, tilting to follow the beam, drifting a little round
		local v = smooth((t - release) / (holdUntil - release))
		radius = lerp(4.3, 17, v)
		angle = math.rad(lerp(0, -28, v))
		height = lerp(1.9, 8.5, v)
		lookY = lerp(1.7, 14, v)
		-- a spike as the head snaps up, settling wider than the build-up
		local spike = smooth(math.min((t - release) / 0.35, 1))
		fov = lerp(48, 90, spike) + (76 - 90) * smooth((t - release - 0.3) / 1.4)
	end
	local dir = CFrame.Angles(0, angle, 0) * forward
	local position = ground + dir * radius + Vector3.new(0, height, 0)
	return CFrame.lookAt(position, ground + Vector3.new(0, lookY, 0)), fov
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
	for _, prefix in { "", "VoltHerald.", "RimeWarden.", "DawnTemplar." } do
		registerLongClip(prefix)
	end
	AwakeningCutscene.clearAll()
	token += 1
	local myToken = token

	local ground = root.Position - Vector3.new(0, 2.9, 0)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local forward = if look.Magnitude < 0.01 then Vector3.new(0, 0, -1) else look.Unit
	local snapped = false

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
				-- Inferno Ascension lights as the beam releases and ends with the Awakening (cast + AWAKENED_SECONDS),
				-- the same moment the crimson sky starts to dissolve
				InfernoAscension.activate(
					character,
					UltRules.AWAKENED_SECONDS - AwakeningCutscene.RELEASE
				)
			end
			local cf, fov = AwakeningCutscene.cameraAt(ground, forward, t)
			-- a short shake right after the release
			if t > AwakeningCutscene.RELEASE and t < AwakeningCutscene.RELEASE + 0.35 then
				local k = (1 - (t - AwakeningCutscene.RELEASE) / 0.35) * 0.35
				cf = cf * CFrame.new((math.random() - 0.5) * k, (math.random() - 0.5) * k, 0)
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
