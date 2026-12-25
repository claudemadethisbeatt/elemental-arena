--!strict
--[[
	The first step into a land: the camera leaves the player's shoulder, shows them the whole of it (World/Tours), and comes
	back to their face, where they do what this place makes them do (Animation/PlaceClips), and to where it was. Once for
	each land and session. Another class of theirs that comes there later is greeted too, but only with the last part of it.

	It begins at once, also for somebody who runs: the camera sets off at their pace and the body comes to rest by itself,
	since keys that mean "forward" mean nothing while the camera is elsewhere. A key that is already down when it begins is
	that run and no answer; any key, button, stick or finger after that ends it on the spot, and the body is the player's
	from the same frame. So does a blow, a duel or a fight close by. It never begins in a duel, in or near a fight, in the air
	or with a menu open; it comes as soon as that is over, if they are still there.

	Feedback/CameraFeel owns the camera; this module only says where it would like it, and only where there is room: no nearer
	the land than Vfx/UltCameras.LEAST and through no wall. Without room for the tour there is the last part of it, and
	without room for that, in first person or with reduced motion, the camera stays the player's own and only the gesture is
	played.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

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
local Tours = require("./Tours")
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
	voice: string,
	gestureAt: number, -- when the clip is played, and the voice with it; math.huge once they were
	endsAt: number,
	release: CameraFeel.Release?, -- while the camera is on its way
	over: boolean,
	pushed: boolean, -- the stick is held, as it was when this began
	listening: { RBXScriptConnection },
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
Arrivals.BLEND = 0.45 -- seconds back to the player's own camera
local FARTHER = 1 / 260 -- and this much more for each stud it is away
local FLINCH = 0.18 -- seconds, however far, for who is being hit
local REST = 0.45 -- seconds in which a running body comes to rest
local STRUCK = 40 -- studs around in which nobody may be fighting
local CHANNEL, HUSH = "arrival", 0.25 -- the voice of it, and the seconds it takes to go when the scene is ended
local PUSHED, LET_GO = 0.5, 0.2 -- of a stick's way
local TURN_MOST = 120 -- degrees the camera comes round
local EASE_IN = 0.5 -- seconds from where it was
local EYES = Vector3.new(0, UltCameras.EYES, 0)
local NEAREST, HIGHEST = 5, 14 -- a face nearer than this, or seen from so far above, is no picture
local SAMPLES, CLIMB = 80, 18 -- looks at the ground under the way; studs a second up or down over it
local DIP = UltCameras.LEAST - UltCameras.EYES + 0.01
local LOOK_EVERY = 0.1

local seen: { [string]: boolean } = {} -- "land", and "class.land"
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

-- Left in peace, on their feet, and nobody at each other's throats close by.
local function free(character: Model, humanoid: Humanoid, root: BasePart): boolean
	local server = workspace:GetServerTimeNow()
	if
		CombatLock.reason(CombatLock.read(character, humanoid.Health > 0, server)) ~= nil
		or root.Anchored
	then
		return false
	end
	for _, player in Players:GetPlayers() do
		local other = if player ~= Players.LocalPlayer then player.Character else nil
		if
			other
			and (other:GetPivot().Position - root.Position).Magnitude < STRUCK
			and not CombatLock.isPeaceful(other, server)
		then
			return false
		end
	end
	return true
end

-- What it held is let go, whichever way it ended.
local function close(now: Now)
	now.over = true
	if playing == now then
		playing = nil
	end
	for _, connection in now.listening do
		connection:Disconnect()
	end
	Affinities.hold(false)
end

-- `at`: "gently" the camera eases back from wherever it is, "quickly" it hurries, and "once" it is simply there. The body is
-- the player's in every case.
local function finish(now: Now, at: "once" | "quickly" | "gently")
	if now.over then
		return
	end
	close(now)
	ProceduralAnimator.stopClip(now.clip)
	SfxController.stopChannel(CHANNEL, now.character, HUSH)
	local release, camera = now.release, workspace.CurrentCamera
	if at == "once" and release then
		release()
	elseif release and camera then
		local root = now.character:FindFirstChild("HumanoidRootPart")
		local far = if root and root:IsA("BasePart")
			then (camera.CFrame.Position - root.Position).Magnitude
			else 0
		release(if at == "quickly" then FLINCH else Arrivals.BLEND + far * FARTHER)
	end
end

-- Whatever the player does ends it. The camera eases back; they have their body again since the key went down.
function Arrivals.skip()
	if playing then
		finish(playing, "gently")
	end
end

-- Any answer at all, but for what is typed into a box.
local function listen(now: Now)
	table.insert(
		now.listening,
		UserInputService.InputBegan:Connect(function()
			if UserInputService:GetFocusedTextBox() == nil then
				finish(now, "gently")
			end
		end)
	)
	table.insert(
		now.listening,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			if input.KeyCode ~= Enum.KeyCode.Thumbstick1 then
				return
			end
			local way = Vector2.new(input.Position.X, input.Position.Y).Magnitude
			if way < LET_GO then
				now.pushed = false
			elseif way > PUSHED and not now.pushed then
				finish(now, "gently")
			end
		end)
	)
end

function Arrivals.isPlaying(): boolean
	return playing ~= nil
end

-- `whole`: with the tour of the land, and not only its last part.
local function begin(
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	name: string,
	whole: boolean
)
	local class = OwnerLook.classOf(character) or "InfernoBrawler"
	local framing = FRAMINGS[class] or FRAMINGS.InfernoBrawler
	local going = flat(root.AssemblyLinearVelocity)
	local started = os.clock()
	local rests = started + (if going.Magnitude > 2 then REST else 0)
	local now: Now = {
		character = character,
		clip = Affinities.gesture(class, name) or "Arrive",
		voice = framing.voice,
		gestureAt = rests,
		endsAt = rests + framing.seconds,
		release = nil,
		over = false,
		pushed = humanoid.MoveDirection.Magnitude > 0.1,
		listening = {},
	}
	playing = now
	Affinities.hold(true)
	listen(now)

	local ground = root.Position - Vector3.new(0, humanoid.HipHeight + root.Size.Y / 2, 0)
	local tint = FxTint.forCharacter(character)
	FxPool.burst(framing.air, ground + Vector3.new(0, 0.8, 0), 10, tint.glow)
	FoliageSway.shock(ground, 26, 0.3, 0, 0)
	AmbientCulling.flare(ground, 34, 0.5)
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
	local fov = camera.FieldOfView
	-- it slows evenly, so it gets half as far as it would have
	local rest = ground + going * (rests - started) / 2
	local tour: Tours.Tour? = nil
	if whole then
		local view = {
			first = first,
			fov = fov,
			ground = ground,
			velocity = going,
			rest = rest,
			forward = forward,
		}
		tour = Tours.find(Tours.SIGHTS[name], Arrivals.origin, view, framing, function(at)
			return least(at, rest)
		end, reach)
	end
	local seconds: number
	local picture: (t: number) -> (CFrame, number)
	if tour then
		seconds, picture = tour.seconds, tour.frame
		now.gestureAt = started + tour.faceAt - 0.4
	else
		if
			not Arrivals.fits(
				Arrivals.path(framing, rest, forward, first.Position, reach),
				framing.seconds,
				rest
			)
		then
			return
		end
		local path = Arrivals.path(framing, rest, forward, first.Position, reach)
		local face = rest + Vector3.new(0, 4, 0)
		seconds = framing.seconds
		picture = function(t)
			local wanted = CFrame.lookAt(path(t), face)
			local into = smooth(t / EASE_IN)
			local frame = if into < 1 then first:Lerp(wanted, into) else wanted
			return frame, fov + (framing.fov - fov) * smooth(t / framing.seconds)
		end
	end
	now.endsAt = started + seconds
	local walk = humanoid.WalkSpeed
	local pace = if walk > 0 then going / walk else Vector3.zero
	now.release = CameraFeel.play({
		frame = function(t)
			if now.over or t >= seconds or root.Parent == nil then
				return nil
			end
			-- after the player's own controls in the same frame, so this is what counts
			Players.LocalPlayer:Move(pace * math.max(0, 1 - t / REST), false)
			return picture(t)
		end,
		blendSeconds = Arrivals.BLEND,
		onEnd = function(reason)
			now.release = nil
			BiomeController.follow(nil) -- not before: on its way back it still flies over other lands
			if reason ~= "done" then
				finish(now, "gently")
			end
		end,
	})
	if now.release then
		BiomeController.follow(root)
	end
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
		if
			character ~= running.character
			or not (character and humanoid and root)
			or character:GetAttribute("InDuel") == true
			or root.Anchored
		then
			finish(running, "once") -- gone, or taken to where another picture waits
		elseif not free(character, humanoid, root) then
			finish(running, "quickly")
		elseif now >= running.endsAt then
			close(running) -- the clip runs out by itself, and the camera is on its last few inches
		elseif now >= running.gestureAt then
			running.gestureAt = math.huge
			ProceduralAnimator.play(running.clip)
			SfxController.at(running.character, nil, running.voice, { channel = CHANNEL })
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
		return
	end
	local here = BiomeController.at(root.Position)
	local sight = Tours.SIGHTS[here]
	if not sight then
		return -- the woods and the rim between the lands
	end
	if sight.within then
		local off = root.Position - Arrivals.origin - Vector3.new(sight.x, 0, sight.z)
		if flat(off).Magnitude > sight.within then
			return
		end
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
		local whole = not seen[here]
		seen[here], seen[key] = true, true
		begin(character, humanoid, root, here, whole)
	end
end

function Arrivals.clearAll()
	if playing then
		finish(playing, "once")
	end
	table.clear(seen)
end

return Arrivals
