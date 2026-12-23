--!strict
--[[
	The ear a step ahead of the body. One look a few times a second along the way the local fighter is going (Audio/
	PathModel), 150 to 400 ms on, so that sound arrives with the moment and not after it:

	  the next footfall takes the surface it will land on, not the one it left;
	  the rush of air before a heavy landing begins so that it ends at the ground;
	  the wind of the next biome begins to rise before the border;
	  the mix steps back just before a parry, a finisher or a clash, not once it is over.

	One ray a look, two in the air, for this player only. It changes sounds and nothing else.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BiomeController = require("../World/BiomeController")
local Biomes = require(ReplicatedStorage.Shared.World.Biomes)
local Cleanup = require(ReplicatedStorage.Shared.Cleanup)
local FootstepModel = require("./FootstepModel")
local Mixer = require("./Mixer")
local Ms = require(ReplicatedStorage.Shared.Ms)
local PathModel = require("./PathModel")
local Presentation = require(ReplicatedStorage.Shared.Presentation)
local Quality = require("../World/Quality")
local SfxController = require("./SfxController")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local PathAudio = {}

local LOOK_EVERY_MS, LOOK_EVERY_LOW_MS = 50, 110
local HEAVY = 46 -- studs/s: a landing this fast has a rush of air before it
local RUSH_MS = 300 -- how long that rush lasts
local BRACE_MS = 260
local FRESH_MS = 160 -- an older look is not trusted

local surface: FootstepModel.Surface? = nil
local surfaceAt = -math.huge
local windAhead: number? = nil
local rushed = false
local waited = 0
local looks = 0
local lifetime = Cleanup.new()
local params: RaycastParams

-- The surface under the next footfall, or nil when nothing recent is known.
function PathAudio.nextSurface(): FootstepModel.Surface?
	return if os.clock() - surfaceAt < Ms.seconds(FRESH_MS) then surface else nil
end

-- The wind of the place being entered, 0 to 1, or nil while staying in one.
function PathAudio.windAhead(): number?
	return windAhead
end

function PathAudio.looks(): number
	return looks
end

local function wetAt(at: Vector3, body: number): boolean
	local level = WorldShape.waterLevel(at.X, at.Z)
	return level ~= nil and at.Y < level and body - level < 4
end

local function look(character: Model, root: BasePart, humanoid: Humanoid)
	looks += 1
	local velocity = root.AssemblyLinearVelocity
	local flat = Vector3.new(velocity.X, 0, velocity.Z)
	local ahead = root.Position + flat * Ms.seconds(PathModel.lookMs(flat.Magnitude))
	params.FilterDescendantsInstances = { character }

	local name = BiomeController.at(ahead)
	windAhead = if name ~= BiomeController.at(root.Position)
		then Biomes.get(name).mood.windSound
		else nil

	local stand = humanoid.HipHeight + root.Size.Y / 2
	local below = workspace:Raycast(ahead, Vector3.new(0, -(stand + 2), 0), params)
	if below and velocity.Y > -20 then
		rushed = false
		surface = FootstepModel.surface(
			below.Material.Name,
			below.Material == Enum.Material.Water or wetAt(below.Position, root.Position.Y)
		)
		surfaceAt = os.clock()
		return
	end
	if velocity.Y > -10 or rushed then
		return
	end
	local ground = workspace:Raycast(ahead, Vector3.new(0, -60, 0), params)
	if not ground then
		return
	end
	local drop = root.Position.Y - stand - ground.Position.Y
	local seconds = PathModel.landsIn(drop, velocity.Y, workspace.Gravity)
	if
		seconds
		and seconds <= Ms.seconds(RUSH_MS)
		and PathModel.landingSpeed(drop, velocity.Y, workspace.Gravity) > HEAVY
	then
		rushed = true
		SfxController.play("LandingRush", root)
		Mixer.brace(seconds * 1000 + 80)
	end
end

local function step(dt: number)
	waited += dt
	local every = if Quality.preset.ambientParticles and Quality.relief == 0
		then LOOK_EVERY_MS
		else LOOK_EVERY_LOW_MS
	if waited < Ms.seconds(every) then
		return
	end
	waited = 0
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if
		character
		and humanoid
		and root
		and root:IsA("BasePart")
		and humanoid.Health > 0
		and not root.Anchored
		and character:GetAttribute("SpawnDropState") ~= "Diving"
	then
		look(character, root, humanoid)
	else
		windAhead, surface = nil, nil
	end
end

-- Another fighter's blow, before it lands.
function PathAudio.onEvent(event: Presentation.Event, characterOf: (id: number) -> Model?)
	local me = Players.LocalPlayer
	local mine = me.Character
	if (event.kind ~= "Swing" and event.kind ~= "Cast") or event.who == nil or not mine then
		return
	end
	local other = characterOf(event.who)
	if not other then
		return
	end
	local far = if other == mine
		then 0
		else (other:GetPivot().Position - mine:GetPivot().Position).Magnitude
	local guarding = other ~= mine and mine:GetAttribute("CombatState") == "Blocking"
	if PathModel.worthBracing(event.kind, event.stage, far, guarding) then
		Mixer.brace(BRACE_MS)
	end
end

function PathAudio.start()
	if lifetime.count() > 0 then
		return
	end
	params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = false
	params.RespectCanCollide = true
	lifetime.add(RunService.Heartbeat:Connect(step))
end

function PathAudio.stop()
	lifetime.clean()
	surface, windAhead = nil, nil
end

return PathAudio
