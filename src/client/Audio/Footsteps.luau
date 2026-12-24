--!strict
--[[
	Footsteps for every fighter near the camera, in place of Roblox's one running loop. A step is heard when the animated
	leg comes down (the stride both animators keep: Animation/ProceduralAnimator for this fighter, RemoteAnimator for the
	others), from the foot that did it, shaped by the ground under it (Audio/FootstepModel). A landing is a heavier one, as
	heavy as the fall was long.

	Each fighter's footfalls are counted for as long as the body lasts, and every other one is heard: no clock is involved, so
	no speed, frame rate or change of pace can let two in a row through. A landing is a step that is heard, so the first
	foot after it is not. There is one voice to a fighter's feet (one slot in SfxController, and a new step takes it), and
	none at all in the air, standing, sliding or being carried by a blow. What the feet leave on the ground is theirs at
	every step. Roblox's own "Running" sound is silenced on each body.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CharacterWatch = require("../Vfx/CharacterWatch")
local FootstepModel = require("./FootstepModel")
local OwnerLook = require("../Vfx/OwnerLook")
local PathAudio = require("./PathAudio")
local ProceduralAnimator = require("../Animation/ProceduralAnimator")
local RemoteAnimator = require("../Animation/RemoteAnimator")
local SfxController = require("./SfxController")
local Synergy = require("../World/Synergy")
local UltModeRules = require(ReplicatedStorage.Shared.UltModeRules)
local UltStances = require("../Animation/UltStances")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

type Walker = {
	plant: number?,
	stepCount: number,
	airborne: boolean,
	fall: number,
	trailAt: number,
}

local CHANNEL = "steps" -- of each body
local EAR = 55 -- studs from the camera within which steps are worth playing
local SPRINT = 22 -- faster than a walk: these steps leave a print
local DASH_TRAIL = 0.07 -- seconds between two marks of a dash, whose feet hardly touch the ground
-- What the legs do in these states is not walking, whatever the body's speed.
local STILL: { [string]: boolean } = {
	Dashing = true,
	Sliding = true,
	Stunned = true,
	Charging = true,
	Casting = true,
	Dead = true,
}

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

local function play(
	character: Model,
	foot: string,
	surface: FootstepModel.Surface,
	speed: number,
	own: boolean
)
	local voice = FootstepModel.voice(surface, speed, math.random() * 2 - 1, own)
	SfxController.at(character, foot, if speed > SPRINT then "SprintStep" else "Footstep", {
		pitch = voice.pitch,
		volume = voice.volume,
		channel = CHANNEL,
	})
end

-- The surface under a body, or nil when its feet are off the ground.
local function under(
	root: BasePart,
	humanoid: Humanoid,
	character: Model
): (FootstepModel.Surface?, Vector3)
	params.FilterDescendantsInstances = { character }
	params.CollisionGroup = root.CollisionGroup -- a floor that holds only some (Shared/World/FrostRules)
	local reach = humanoid.HipHeight + root.Size.Y / 2 + 1
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), params)
	if not hit then
		return nil, root.Position
	end
	local at = hit.Position
	local level = WorldShape.waterLevel(at.X, at.Z)
	local wet = hit.Material == Enum.Material.Water
		or (level ~= nil and at.Y < level and root.Position.Y - level < 4)
	return FootstepModel.surface(hit.Material.Name, wet, WorldShape.realm(at.X, at.Z)), at
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local ear = camera.CFrame.Position
	local now = os.clock() -- for the marks of a dash alone
	local mine: Model? = Players.LocalPlayer.Character
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			not (character and humanoid and root and root:IsA("BasePart"))
			or not character:IsDescendantOf(workspace) -- on its way out: it has been forgotten
			or humanoid.Health <= 0
			or character:GetAttribute("SpawnDropState") == "Diving"
			or character:GetAttribute("RagdollSeq") ~= nil
			or (root.Position - ear).Magnitude > EAR
		then
			continue
		end
		local own = character == mine
		local walker = walkers[character]
		if walker == nil then
			walker = { plant = nil, stepCount = 0, airborne = false, fall = 0, trailAt = 0 }
			walkers[character] = walker
		end
		local velocity = root.AssemblyLinearVelocity
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		local phase = if own then ProceduralAnimator.stride() else RemoteAnimator.stride(character)
		local plant = FootstepModel.plant(phase)
		local before = walker.plant
		walker.plant = plant
		-- a foot came down since the last frame; a stride that begins anew runs backwards, and is no step
		local came = before ~= nil and plant > before
		-- a body that is carried slides: its legs may turn, but nobody is walking
		local walking = speed >= FootstepModel.LEAST_SPEED
			and not STILL[tostring(character:GetAttribute("CombatState"))]
			and not UltStances.HAS[tostring(character:GetAttribute(UltModeRules.MODE))]
			and (not own or humanoid.MoveDirection.Magnitude > 0.1)
		if
			character:GetAttribute("CombatState") == "Dashing"
			and speed > SPRINT
			and now - walker.trailAt >= DASH_TRAIL
		then
			walker.trailAt = now
			local ground: FootstepModel.Surface?, at = under(root, humanoid, character)
			if ground then
				Synergy.trail(OwnerLook.classOf(character), at, velocity, ground)
			end
		end
		local due = came and walking
		if not due and not walker.airborne and velocity.Y > -FootstepModel.LANDING_FALL then
			continue
		end
		local surface: FootstepModel.Surface?, at = under(root, humanoid, character)
		if surface == nil then
			walker.airborne = true
			walker.fall = math.max(walker.fall, -velocity.Y)
			continue
		end
		if walker.airborne then
			walker.airborne = false
			if walker.fall > FootstepModel.LANDING_FALL then
				walker.stepCount = 0
				play(character, "RightFoot", surface, FootstepModel.landing(walker.fall), own)
				Synergy.touch(OwnerLook.classOf(character), at, surface, 0.9)
			end
			walker.fall = 0
		elseif due then
			walker.stepCount += 1
			if own then
				surface = PathAudio.nextSurface() or surface -- the ground the foot comes down on
			end
			if FootstepModel.heard(walker.stepCount) then
				local foot = if plant % 2 == 0 then "LeftFoot" else "RightFoot"
				play(character, foot, surface, speed, own)
			end
			if speed > SPRINT then
				Synergy.touch(OwnerLook.classOf(character), at, surface, 0.3)
				Synergy.print(at, velocity, surface)
				Synergy.trail(OwnerLook.classOf(character), at, velocity, surface)
			end
		end
	end
end

local function forget(character: Model)
	if walkers[character] then
		walkers[character] = nil
		SfxController.stopChannel(CHANNEL, character)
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
		local leaving: RBXScriptConnection
		leaving = character.AncestryChanged:Connect(function()
			if not character:IsDescendantOf(game) then
				leaving:Disconnect()
				forget(character)
			end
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
	for character in walkers do
		forget(character)
	end
end

return Footsteps
