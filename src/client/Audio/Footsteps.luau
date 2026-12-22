--!strict
--[[
	Footsteps for every fighter near the camera, in place of Roblox's one running loop. Each footfall is a sound at the
	feet, shaped by the ground under them (Audio/FootstepModel); a landing is a heavier one. Roblox's own "Running" sound
	is silenced on each body, and nothing else of its character sounds is touched.

	One loop for everyone; a body is looked at only while it is on the ground and moving.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CharacterWatch = require("../Vfx/CharacterWatch")
local FootstepModel = require("./FootstepModel")
local OwnerLook = require("../Vfx/OwnerLook")
local PathAudio = require("./PathAudio")
local SfxController = require("./SfxController")
local Synergy = require("../World/Synergy")
local DROP_STATE = "SpawnDropState"
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

type Walker = { travelled: number, airborne: boolean, fall: number }

local EAR = 70 -- studs from the camera within which steps are worth playing
local LANDING_FALL = 24 -- studs/s downward that makes a landing audible
local SPRINT = 22 -- faster than a walk: these steps leave a print

local Footsteps = {}

local walkers: { [Model]: Walker } = {}
local stopWatching: (() -> ())? = nil
local stepping: RBXScriptConnection? = nil
local params: RaycastParams

local function silence(character: Model)
	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", 10)
		local running = root and root:WaitForChild("Running", 5)
		if running and running:IsA("Sound") then
			running.Volume = 0
			-- the engine's own script may set it again when it starts the loop
			running:GetPropertyChangedSignal("Volume"):Connect(function()
				if running.Volume ~= 0 then
					running.Volume = 0
				end
			end)
		end
	end)
end

local function play(at: Vector3, surface: FootstepModel.Surface, speed: number, own: boolean)
	local voice = FootstepModel.voice(surface, speed, math.random() * 2 - 1, own)
	local cue = if speed > SPRINT then "SprintStep" else "Footstep"
	SfxController.playAtPosition(cue, at, { pitch = voice.pitch, volume = voice.volume })
	if voice.layer and voice.layerVolume > 0 then
		SfxController.playAtPosition(voice.layer, at, { volume = voice.layerVolume })
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local ear = camera.CFrame.Position
	local mine: Model? = Players.LocalPlayer.Character
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			not (character and humanoid and root and root:IsA("BasePart"))
			or humanoid.Health <= 0
			or character:GetAttribute(DROP_STATE) == "Diving"
			or (root.Position - ear).Magnitude > EAR
		then
			continue
		end
		local walker = walkers[character]
		if walker == nil then
			walker = { travelled = 0, airborne = false, fall = 0 }
			walkers[character] = walker
		end
		local velocity = root.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		walker.travelled += speed * dt
		local due = speed >= FootstepModel.LEAST_SPEED
			and walker.travelled >= FootstepModel.stride(speed)
		if not due and not walker.airborne and velocity.Y > -LANDING_FALL then
			continue
		end
		params.FilterDescendantsInstances = { character }
		local reach = humanoid.HipHeight + root.Size.Y / 2 + 1
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), params)
		if not hit then
			walker.airborne = true
			walker.fall = math.max(walker.fall, -velocity.Y)
			walker.travelled = 0
			continue
		end
		local level = WorldShape.waterLevel(hit.Position.X, hit.Position.Z)
		local wet = hit.Material == Enum.Material.Water
			or (level ~= nil and hit.Position.Y < level and root.Position.Y - level < 4)
		local surface: FootstepModel.Surface = FootstepModel.surface(hit.Material.Name, wet)
		if character == mine and not walker.airborne then
			surface = PathAudio.nextSurface() or surface -- the ground the foot comes down on
		end
		if walker.airborne then
			walker.airborne = false
			if walker.fall > LANDING_FALL then
				play(hit.Position, surface, 24 + walker.fall * 0.2, character == mine)
				Synergy.touch(OwnerLook.classOf(character), hit.Position, surface, 0.9)
			end
			walker.fall = 0
			walker.travelled = 0
		elseif due then
			walker.travelled = 0
			play(hit.Position, surface, speed, character == mine)
			if speed > SPRINT then
				Synergy.touch(OwnerLook.classOf(character), hit.Position, surface, 0.3)
				Synergy.print(hit.Position, velocity, surface)
			end
		end
	end
end

function Footsteps.start()
	if stepping then
		return
	end
	params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	params.RespectCanCollide = true
	stopWatching = CharacterWatch.start(function(_, character)
		silence(character)
		character.Destroying:Once(function()
			walkers[character] = nil
		end)
	end)
	stepping = RunService.Heartbeat:Connect(step)
end

function Footsteps.stop()
	if stepping then
		stepping:Disconnect()
		stepping = nil
	end
	if stopWatching then
		stopWatching()
		stopWatching = nil
	end
	table.clear(walkers)
end

return Footsteps
