--!strict
--[[
	Makes the ground, leaves, cloth, water and fire answer what fighters do. It watches every character the way
	the server does (Shared/ImpactRules), so nobody has to be told anything: the same dash that chips a pillar on
	the server bends the grass here.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AmbientCulling = require("./AmbientCulling")
local AwakeningVoice = require("../Audio/AwakeningVoice")
local DebrisPool = require("./DebrisPool")
local DoubleJumpController = require("./DoubleJumpController")
local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local FoliageSway = require("./FoliageSway")
local FootstepModel = require("../Audio/FootstepModel")
local FxPool = require("./FxPool")
local FxTint = require("../Vfx/FxTint")
local GroundScars = require("./GroundScars")
local ImpactRules = require(ReplicatedStorage.Shared.World.ImpactRules)
local Layers = require("../Vfx/Layers")
local OwnerLook = require("../Vfx/OwnerLook")
local Quality = require("./Quality")
local SfxController = require("../Audio/SfxController")
local Synergy = require("./Synergy")
local WaterFx = require("./WaterFx")
local ZoneReactions = require("./ZoneReactions")

local STEP = 1 / 30 -- a rate, not a delay: at most this often

-- Heat of the mark each kind leaves: 0 is bare broken stone, above it the cracks glow and cool.
local HEAT: { [string]: number } = { SkyLanding = 1, Ultimate = 1, Awaken = 1, Cast = 1, Slam = 0 }

type Watch = { character: Model, memory: ImpactRules.Memory, flying: boolean }

local ReactiveEnvironmentClient = {}

local watched: { [Player]: Watch } = {}
local waited = 0

local function characters(): { Instance }
	local list: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	return list
end

-- Whose power a mark in the ground is, for GroundScars.
function ReactiveEnvironmentClient.look(character: Model): GroundScars.Look
	local tint = FxTint.forCharacter(character)
	return { class = OwnerLook.classOf(character), core = tint.core, glow = tint.glow }
end

-- A heavy blow of somebody's own (Vfx/UltModeFx): the scenery, the place itself, and the mark it leaves.
function ReactiveEnvironmentClient.blow(character: Model, at: Vector3, radius: number, scar: number)
	ReactiveEnvironmentClient.wave(at, radius, 1, 0, 0)
	ZoneReactions.answer(at, OwnerLook.classOf(character), 1)
	if scar > 0 then
		local hit =
			GroundScars.stamp(at, scar, 1, characters(), ReactiveEnvironmentClient.look(character))
		if hit then
			Layers.residue(OwnerLook.classOf(character), hit.Position, scar)
		end
	end
end

-- What an ability's power leaves where it went, from `from` along `way` for `range` studs: burnt patches, frost, forked
-- marks or figures of light, uneven and never in a row. How many is the preset's; so many from one fighter, and so many
-- in all, whatever is thrown.
local SWEEP = { [0] = 1, [1] = 2, [2] = 3, [3] = 5 }
local SWEEP_EVERY, SWEEP_MOST = 0.35, 12 -- seconds between two of one fighter's; marks a second in all
local SWEEP_SPEED = 90 -- studs a second
local VAPOUR: { [string]: string } = {
	InfernoBrawler = "Cinders",
	VoltHerald = "Static",
	RimeWarden = "Mist",
	DawnTemplar = "Shimmer",
}
local swept: { [Model]: number } = {}
local spentAt, spent = 0, 0
function ReactiveEnvironmentClient.sweep(
	character: Model,
	from: Vector3,
	way: Vector3,
	range: number
)
	local now = os.clock()
	if now - (swept[character] or -math.huge) < SWEEP_EVERY then
		return
	end
	if now - spentAt >= 1 then
		spentAt, spent = now, 0
		for body in swept do
			if body.Parent == nil then
				swept[body] = nil
			end
		end
	end
	swept[character] = now
	local class = OwnerLook.classOf(character)
	local count = math.min(SWEEP[Quality.preset.layers] or 1, math.ceil(range / 5))
	local side = way:Cross(Vector3.yAxis)
	for i = 1, count do
		if spent >= SWEEP_MOST then
			return
		end
		spent += 1
		local far = range * (i - 0.35 + math.random() * 0.3) / count
		local at = from + way * far + side * (math.random() - 0.5) * 2.4
		task.delay(far / SWEEP_SPEED, function()
			local size = 1.5 + math.random() * 1.3
			local hit = GroundScars.stamp(
				at,
				size,
				if class == "RimeWarden" then 0 else 1,
				characters(),
				ReactiveEnvironmentClient.look(character)
			)
			if hit then
				FxPool.burst(VAPOUR[class or ""] or "Cinders", hit.Position, 2)
			end
		end)
	end
end

-- A fist or a blade through the air in front of somebody: enough for a lantern (Feedback's Swing events).
local SWING = 60 -- as fast as a dash
function ReactiveEnvironmentClient.swing(character: Model)
	local _, root = FighterSensor.parts(character)
	if root then
		local look = root.CFrame.LookVector
		FoliageSway.boop(root.Position + look * 3 + Vector3.new(0, 1.5, 0), look * SWING, 4.5)
	end
end

-- The scenery's share of any shockwave.
function ReactiveEnvironmentClient.wave(
	at: Vector3,
	radius: number,
	power: number,
	dx: number,
	dz: number
)
	FoliageSway.shock(at, radius * 1.9, power, dx, dz)
	AmbientCulling.flare(at, radius * 1.7, power)
end

local function show(impact: ImpactRules.Impact, character: Model)
	local at = Vector3.new(impact.x, impact.y, impact.z)
	ReactiveEnvironmentClient.wave(at, impact.radius, impact.power, impact.dx, impact.dz)
	if impact.power >= 0.9 then
		ZoneReactions.answer(at, OwnerLook.classOf(character), impact.power)
	end
	if impact.scar <= 0 then
		return
	end
	local water = WaterFx.surface(at)
	if water then
		WaterFx.crown(water, impact.scar * 1.4)
		Synergy.touch(OwnerLook.classOf(character), water, "Water", 1)
		return
	end
	local hit = GroundScars.stamp(
		at,
		impact.scar,
		HEAT[impact.kind] or 0,
		characters(),
		ReactiveEnvironmentClient.look(character)
	)
	if hit then
		if HEAT[impact.kind] == 1 then
			Layers.residue(OwnerLook.classOf(character), hit.Position, impact.scar)
		end
		Synergy.touch(
			OwnerLook.classOf(character),
			hit.Position,
			FootstepModel.surface(hit.Material.Name, false),
			1
		)
		local color = if hit.Instance:IsA("Terrain")
			then workspace.Terrain:GetMaterialColor(hit.Material)
			else (hit.Instance :: BasePart).Color
		FxPool.burst(
			"Dust",
			hit.Position + Vector3.new(0, 0.5, 0),
			impact.scar * 2.4,
			color:Lerp(Color3.new(0.8, 0.78, 0.74), 0.45)
		)
		if impact.scar > 6 then
			DebrisPool.burst(
				hit.Position + Vector3.new(0, 1, 0),
				Vector3.new(impact.scar, 1, impact.scar),
				6,
				hit.Material,
				color,
				Vector3.zero
			)
		end
		if not AwakeningVoice.sounding(character) then -- that has a blow of its own in it
			SfxController.playAtPosition(
				"WorldGround",
				hit.Position,
				{ owner = character, volume = math.clamp(impact.scar / 7, 0.4, 1) }
			)
		end
	end
end

function ReactiveEnvironmentClient.start()
	DoubleJumpController.start(function(at)
		ReactiveEnvironmentClient.wave(at, 11, 0.4, 0, 0)
	end)
	Players.PlayerRemoving:Connect(function(player)
		watched[player] = nil
		WaterFx.forget(player)
	end)
end

function ReactiveEnvironmentClient.step(dt: number)
	waited += dt
	if waited < STEP then
		return
	end
	local passed = waited
	waited = 0
	local now = os.clock()
	local bodies: { { at: Vector3, velocity: Vector3 } } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local snapshot = if character then FighterSensor.sense(character) else nil
		if not (character and snapshot) then
			watched[player] = nil
			continue
		end
		local watch: Watch? = watched[player]
		if watch == nil or watch.character ~= character then
			watch = { character = character, memory = ImpactRules.newMemory(), flying = false }
			watched[player] = watch :: Watch
		end
		for _, impact in ImpactRules.observe((watch :: Watch).memory, snapshot) do
			show(impact, character)
		end
		local at = Vector3.new(snapshot.x, snapshot.y, snapshot.z)
		local velocity = Vector3.new(snapshot.vx, snapshot.vy, snapshot.vz)
		-- a launch pad throws a fighter: the server's constraint on the root says so
		local _, root = FighterSensor.parts(character)
		local flying = root ~= nil and root:FindFirstChild("ValleyGlide") ~= nil
		if root and flying and not (watch :: Watch).flying then
			DoubleJumpController.show(root, velocity, "WorldLaunch")
		end
		local kept = watch :: Watch
		kept.flying = flying
		table.insert(bodies, { at = at, velocity = velocity })
		FoliageSway.boop(at, velocity)
		WaterFx.step(player, at, velocity, now)
	end
	FoliageSway.brush(bodies, passed)
end

return ReactiveEnvironmentClient
