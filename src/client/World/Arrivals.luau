--!strict
--[[
	The first time a fighter comes to rest in a land, they take it in: two and a half seconds in which the camera moves round
	from where it was to see their face, they do what this place makes them do (Animation/PlaceClips), and the land answers a
	little. Once for each land, class and session.

	It waits for a moment of peace instead of taking one. Whoever runs through a land is not stopped; the introduction comes
	when they first stand still there. It never begins in a duel, in or near a fight, with somebody else close by, in the air
	or with a menu open, and whatever the player does ends it on the spot: a step, a key, a blow.

	Feedback/CameraFeel owns the camera; this module only says where it would like it, and only where there is room: no nearer
	the land than Vfx/UltCameras.LEAST and through no wall. Without room, in first person or with reduced motion the camera
	stays the player's own and only the gesture is played.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Affinities = require("./Affinities")
local AmbientCulling = require("./AmbientCulling")
local AwakeningCutscene = require("../Vfx/AwakeningCutscene")
local BiomeController = require("./BiomeController")
local CameraFeel = require("../Feedback/CameraFeel")
local CombatLock = require(ReplicatedStorage.Shared.CombatLock)
local ConserveMotion = require("../Settings/ConserveMotion")
local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local FoliageSway = require("./FoliageSway")
local FxPool = require("./FxPool")
local FxTint = require("../Vfx/FxTint")
local OwnerLook = require("../Vfx/OwnerLook")
local Panel = require("../Hud/Panel")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local SfxController = require("../Audio/SfxController")
local UltCameras = require("../Vfx/UltCameras")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

-- How a class is shown: how far the camera comes round to their face (degrees off it), how near, how high, how long it
-- takes, and what stirs.
type Framing = {
	off: number,
	near: number,
	high: number,
	seconds: number,
	fov: number,
	air: string,
	voice: string,
}
type Now = {
	character: Model,
	clip: string,
	endsAt: number,
	release: (() -> ())?,
	over: boolean,
}

local Arrivals = {}

local FRAMINGS: { [string]: Framing } = {
	InfernoBrawler = {
		off = 28,
		near = 9.5,
		high = 5.6,
		seconds = 2.5,
		fov = 62,
		air = "Embers",
		voice = "IdleVoice",
	},
	VoltHerald = {
		off = -44,
		near = 8.5,
		high = 5.2,
		seconds = 2.3,
		fov = 66,
		air = "Static",
		voice = "VoltIdle",
	},
	RimeWarden = {
		off = 58,
		near = 12,
		high = 6.4,
		seconds = 2.8,
		fov = 54,
		air = "Mist",
		voice = "RimeIdle",
	},
	DawnTemplar = {
		off = -22,
		near = 11.5,
		high = 5.4,
		seconds = 2.7,
		fov = 58,
		air = "Shimmer",
		voice = "DawnIdle",
	},
}
Arrivals.FRAMINGS = FRAMINGS
-- lands with an introduction. Not the shrine, which the drop opens on, nor the woods and the rim between the lands.
local LANDS: { [string]: boolean } = {
	Caldera = true,
	Cascades = true,
	Skybreak = true,
	Colosseum = true,
	Frost = true,
	Fen = true,
	Dunes = true,
	Hollow = true,
	Cavern = true,
	Moor = true,
	Mere = true,
	Vale = true,
	Flats = true,
}
Arrivals.BLEND = 0.45 -- seconds back to the player's own camera
local STAY, STILL = 0.8, 0.45 -- seconds in the land, and standing in it, before it begins
local ALONE = 60 -- studs around with no other fighter in them
local TURN_MOST = 120 -- degrees the camera comes round
local EASE_IN = 0.5 -- seconds from where it was
local EYES = Vector3.new(0, UltCameras.EYES, 0)
local NEAREST, HIGHEST = 5, 14 -- a face nearer than this, or seen from so far above, is no picture
local SAMPLES, CLIMB = 80, 18 -- looks at the ground under the way; studs a second up or down over it
local DIP = UltCameras.LEAST - UltCameras.EYES + 0.01
local LOOK_EVERY = 0.1

local seen: { [string]: boolean } = {}
local land, since, stillSince = "", 0, math.huge
local waited = 0
local playing: Now? = nil

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

local function bearing(vector: Vector3): number
	return math.atan2(vector.X, vector.Z)
end

-- The lowest a camera may be at this place: over the land itself, or over the fighter's own floor under a roof.
local function least(at: Vector3, ground: Vector3): number
	local own = at - Arrivals.origin
	local feet = ground - Arrivals.origin
	if WorldShape.inCave(feet.X, feet.Y + 2, feet.Z) then
		return ground.Y + UltCameras.LEAST
	end
	local under = WorldShape.height(own.X, own.Z) + Arrivals.origin.Y
	return math.max(ground.Y, under) + UltCameras.LEAST
end
Arrivals.origin = Vector3.zero

-- The way of the camera, from where it is to beside the fighter's face. Pure but for the rays of `reach`.
function Arrivals.path(
	framing: Framing,
	ground: Vector3,
	forward: Vector3,
	from: Vector3,
	reach: UltCameras.Reach
): (t: number) -> Vector3
	local guard = UltCameras.guard(reach)
	local eyes = ground + EYES
	local away = flat(from - eyes)
	local radius = math.clamp(away.Magnitude, 7, 16)
	local start = if away.Magnitude > 0.1 then bearing(away) else bearing(-forward)
	local goal = bearing(forward) + math.rad(framing.off)
	local sweep = (goal - start + math.pi) % (math.pi * 2) - math.pi
	local most = math.rad(TURN_MOST)
	sweep = math.clamp(sweep, -most, most)
	local high = math.max(from.Y - ground.Y, UltCameras.LEAST)
	local function along(share: number): Vector3
		local u = smooth(share)
		local angle = start + sweep * u
		local far = radius + (framing.near - radius) * u
		local over = high + (framing.high - high) * u
		return ground + Vector3.new(math.sin(angle) * far, over, math.cos(angle) * far)
	end
	-- a terrace's edge under the way: it climbs before it and comes down after it, instead of jumping at it
	local heights = table.create(SAMPLES + 1)
	for i = 0, SAMPLES do
		local at = along(i / SAMPLES)
		heights[i + 1] = math.max(at.Y, least(at, ground))
	end
	local climb = CLIMB * framing.seconds / SAMPLES
	for i = 2, SAMPLES + 1 do
		heights[i] = math.max(heights[i], heights[i - 1] - climb)
	end
	for i = SAMPLES, 1, -1 do
		heights[i] = math.max(heights[i], heights[i + 1] - climb)
	end
	return function(t)
		local share = math.clamp(t / framing.seconds, 0, 1)
		local i = math.min(math.floor(share * SAMPLES), SAMPLES - 1)
		local y = heights[i + 1] + (heights[i + 2] - heights[i + 1]) * (share * SAMPLES - i)
		local at = along(share)
		at = Vector3.new(at.X, math.max(y, least(at, ground)), at.Z)
		at = guard(eyes, at, t)
		-- drawn in toward the eyes, which are a little lower than a camera may be
		local short = least(at, ground) - at.Y
		return if short > 0 and short <= DIP then at + Vector3.new(0, short, 0) else at
	end
end

-- Is there room for all of it? Looked at once, before the camera is asked for.
function Arrivals.fits(path: (number) -> Vector3, seconds: number, ground: Vector3): boolean
	for t = 0, seconds, 0.1 do
		local at = path(t)
		if
			(at - (ground + EYES)).Magnitude < NEAREST
			or at.Y < least(at, ground) - 0.05
			or at.Y - ground.Y > HIGHEST
		then
			return false
		end
	end
	return true
end

local function moving(humanoid: Humanoid): boolean
	return humanoid.MoveDirection.Magnitude > 0.1
end

-- Left in peace, on their feet and with nobody about.
local function free(character: Model, humanoid: Humanoid, root: BasePart): boolean
	local facts = CombatLock.read(character, humanoid.Health > 0, workspace:GetServerTimeNow())
	if CombatLock.reason(facts) ~= nil or moving(humanoid) or root.Anchored then
		return false
	end
	for _, player in Players:GetPlayers() do
		local other = if player ~= Players.LocalPlayer then player.Character else nil
		if other and (other:GetPivot().Position - root.Position).Magnitude < ALONE then
			return false
		end
	end
	return true
end

local function finish(now: Now, at: "once" | "gently")
	if now.over then
		return
	end
	now.over = true
	if playing == now then
		playing = nil
	end
	Affinities.hold(false)
	ProceduralAnimator.stopClip(now.clip)
	local release = now.release
	if release and at == "once" then
		release()
	end
end

-- Whatever the player does ends it. The camera eases back; it has been theirs again since the key went down.
function Arrivals.skip()
	if playing then
		finish(playing, "gently")
	end
end

function Arrivals.isPlaying(): boolean
	return playing ~= nil
end

local function begin(character: Model, humanoid: Humanoid, root: BasePart, name: string)
	local class = OwnerLook.classOf(character) or "InfernoBrawler"
	local framing = FRAMINGS[class] or FRAMINGS.InfernoBrawler
	local clip = Affinities.gesture(class, name) or "Arrive"
	local now: Now = {
		character = character,
		clip = clip,
		endsAt = os.clock() + framing.seconds,
		release = nil,
		over = false,
	}
	playing = now
	Affinities.hold(true)
	ProceduralAnimator.play(clip)

	local ground = root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
	local tint = FxTint.forCharacter(character)
	FxPool.burst(framing.air, ground + Vector3.new(0, 0.8, 0), 10, tint.glow)
	FoliageSway.shock(ground, 26, 0.3, 0, 0)
	AmbientCulling.flare(ground, 34, 0.5)
	SfxController.at(character, nil, framing.voice)

	local camera = workspace.CurrentCamera
	if not camera or ConserveMotion.isOn() then
		return
	end
	local first = camera.CFrame
	if flat(first.Position - root.Position).Magnitude < 2.5 then
		return -- through their own eyes
	end
	local look = flat(root.CFrame.LookVector)
	local forward = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local reach = AwakeningCutscene.reachPast(character)
	if
		not Arrivals.fits(
			Arrivals.path(framing, ground, forward, first.Position, reach),
			framing.seconds,
			ground
		)
	then
		return
	end
	local path = Arrivals.path(framing, ground, forward, first.Position, reach)
	local face = ground + Vector3.new(0, 4, 0)
	local fov = camera.FieldOfView
	now.release = CameraFeel.play({
		frame = function(t)
			if now.over or t >= framing.seconds or root.Parent == nil then
				return nil
			end
			local wanted = CFrame.lookAt(path(t), face)
			local into = smooth(t / EASE_IN)
			local frame = if into < 1 then first:Lerp(wanted, into) else wanted
			return frame, fov + (framing.fov - fov) * smooth(t / framing.seconds)
		end,
		blendSeconds = Arrivals.BLEND,
		onEnd = function(reason)
			if reason ~= "done" then
				now.release = nil
				finish(now, "gently")
			end
		end,
	})
end

function Arrivals.start(world: Instance)
	local at = world:GetAttribute("Origin")
	Arrivals.origin = if typeof(at) == "Vector3" then at else Vector3.zero
end

function Arrivals.step(dt: number)
	local character = Players.LocalPlayer.Character
	local humanoid: Humanoid?, root: BasePart? = nil, nil
	if character then
		humanoid, root = FighterSensor.parts(character)
	end
	local now = os.clock()
	local running = playing
	if running then
		if character ~= running.character or not humanoid or not root then
			finish(running, "once")
		elseif not free(character :: Model, humanoid, root) then
			-- a step of their own is eased out of; a blow or a duel has the camera back at once
			finish(running, if moving(humanoid) then "gently" else "once")
		elseif now >= running.endsAt then
			running.over = true
			playing = nil
			Affinities.hold(false)
		end
		return
	end
	waited += dt
	if waited < LOOK_EVERY then
		return
	end
	waited = 0
	local camera = workspace.CurrentCamera
	if not character or not humanoid or not root or not camera then
		stillSince = math.huge
		return
	end
	local here = BiomeController.at(root.Position)
	if here ~= land then
		land, since = here, now
	end
	local resting = not moving(humanoid)
		and root.AssemblyLinearVelocity.Magnitude < 1.5
		and humanoid.Health > 0
	stillSince = if resting then math.min(stillSince, now) else math.huge
	if not LANDS[here] or now - since < STAY or now - stillSince < STILL then
		return
	end
	local key = (OwnerLook.classOf(character) or "") .. "." .. here
	if
		seen[key]
		or camera.CameraType ~= Enum.CameraType.Custom
		or CameraFeel.isPlaying()
		or Panel.anyOpen()
		or not free(character, humanoid, root)
	then
		return
	end
	local ground = FighterSensor.sense(character)
	if ground and ground.grounded then
		seen[key] = true
		begin(character, humanoid, root, here)
	end
end

function Arrivals.clearAll()
	if playing then
		finish(playing, "once")
	end
	table.clear(seen)
	land, since, stillSince = "", 0, math.huge
end

return Arrivals
