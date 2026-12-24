--!strict
--[[
	The frost a Rime Warden walks on over Mirrormere: with every step a plate of ice shoots out crooked under the foot,
	crackles, and melts from its edge a few seconds later. It holds nobody; the server decides whom the lake holds
	(Server/World/FrostStepService) and says so on the body.

	One ring of parts for everybody's steps, the oldest used again; how many there are is the preset's.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FighterSensor = require(ReplicatedStorage.Shared.World.FighterSensor)
local FrostRules = require(ReplicatedStorage.Shared.World.FrostRules)
local FxPool = require("./FxPool")
local Quality = require("./Quality")
local Ring = require("../Vfx/Ring")
local SfxController = require("../Audio/SfxController")

type Shard = { part: Part, at: CFrame, size: Vector3, age: number, life: number, alpha: number }
type Walk = { at: Vector3, since: number, steps: number }

local FrostPads = {}

FrostPads.LIFE = 3.2 -- seconds
FrostPads.MOST = { [0] = 12, [1] = 24, [2] = 40, [3] = 60 } :: { [number]: number } -- by the preset's layers
local SHARDS = 4 -- to a step
local STRIDE = 2.7 -- studs between two
local RENEW = 1.6 -- seconds, for one who stands
local FAR = 130 -- studs from the camera
local GROW, MELT = 0.14, 0.45 -- shares of a life: shot out, and from when it goes
local LEAD = 0.09 -- seconds ahead of the body: the ice is there before the foot
local AWAY = CFrame.new(0, -970, 0)
local PALE, DEEP = Color3.fromRGB(226, 246, 255), Color3.fromRGB(150, 206, 236)

local parent: Instance? = nil
local origin = Vector3.zero
local walks: { [Model]: Walk } = {}

local shards = Ring.new(function()
	return FrostPads.MOST[Quality.preset.layers] or FrostPads.MOST[0]
end, function(): Shard
	local part = FxPool.plain("FrostPad")
	part.Shape = Enum.PartType.Wedge
	part.Material = Enum.Material.Ice
	part.CFrame, part.Transparency = AWAY, 1
	part.Parent = parent
	return { part = part, at = AWAY, size = Vector3.one, age = 0, life = 0, alpha = 0 }
end, function(shard: Shard)
	shard.part:Destroy()
end)

local function step(at: Vector3, steps: number)
	local turn = math.random() * math.pi * 2
	for i = 1, SHARDS do
		local shard = shards.take()
		local angle = turn + i / SHARDS * math.pi * 2 + (math.random() - 0.5) * 0.7
		local long, wide = 1.7 + math.random() * 1.5, 1.1 + math.random() * 1.1
		-- a wedge laid flat, its point outward
		shard.at = CFrame.new(at + Vector3.new(0, 0.02 + i * 0.011, 0))
			* CFrame.Angles(0, angle, 0)
			* CFrame.new(0, 0, -long * 0.42)
			* CFrame.Angles(0, 0, math.pi / 2)
		shard.size = Vector3.new(0.07, wide, long)
		shard.age, shard.life = 0, FrostPads.LIFE * (0.8 + math.random() * 0.3)
		shard.alpha = 0.18 + math.random() * 0.2
		shard.part.Color = DEEP:Lerp(PALE, math.random())
	end
	FxPool.burst("Mist", at, 1, PALE)
	if steps % 2 == 0 then
		SfxController.playAtPosition("WorldCrack", at, { volume = 0.16, pitch = 1.9 })
	end
end

local function walk(character: Model, now: number, eye: Vector3)
	local humanoid, root = FighterSensor.parts(character)
	if not (humanoid and root) or (root.Position - eye).Magnitude > FAR then
		return
	end
	local own = root.Position - origin
	local feet = own.Y - humanoid.HipHeight - root.Size.Y / 2
	if math.abs(feet - FrostRules.TOP) > 0.9 then
		return -- in the air, or on the shore's stones
	end
	local ahead = own + root.AssemblyLinearVelocity * LEAD
	local known = walks[character]
	if
		known
		and (Vector3.new(ahead.X, 0, ahead.Z) - known.at).Magnitude < STRIDE
		and now - known.since < RENEW
	then
		return
	end
	if not FrostRules.overWater(ahead.X, ahead.Z) then
		return
	end
	local steps = if known then known.steps + 1 else 1
	walks[character] = { at = Vector3.new(ahead.X, 0, ahead.Z), since = now, steps = steps }
	step(origin + Vector3.new(ahead.X, FrostRules.TOP, ahead.Z), steps)
end

function FrostPads.start(effects: Instance, world: Instance)
	local at = world:GetAttribute("Origin")
	origin = if typeof(at) == "Vector3" then at else Vector3.zero
	parent = effects
end

function FrostPads.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera or not parent then
		return
	end
	local now, eye = os.clock(), camera.CFrame.Position
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character and character:GetAttribute(FrostRules.ATTRIBUTE) == true then
			walk(character, now, eye)
		end
	end
	for character in walks do
		if character.Parent == nil or character:GetAttribute(FrostRules.ATTRIBUTE) ~= true then
			walks[character] = nil
		end
	end
	shards.each(function(shard)
		if shard.life <= 0 then
			return
		end
		shard.age += dt
		local t = shard.age / shard.life
		if t >= 1 then
			shard.life = 0
			shard.part.CFrame, shard.part.Transparency = AWAY, 1
			return
		end
		local out = math.min(1, t / GROW)
		local gone = math.clamp((t - MELT) / (1 - MELT), 0, 1)
		local size = shard.size * ((1 - (1 - out) ^ 3) * (1 - gone * 0.55))
		shard.part.Size = Vector3.new(shard.size.X, math.max(0.05, size.Y), math.max(0.05, size.Z))
		shard.part.CFrame = shard.at
		shard.part.Transparency = shard.alpha + (1 - shard.alpha) * gone * gone
	end)
end

-- How many plates lie on the water now, and how many parts there are for them.
function FrostPads.count(): (number, number)
	local n = 0
	shards.each(function(shard)
		n += if shard.life > 0 then 1 else 0
	end)
	return n, shards.made()
end

function FrostPads.clearAll()
	shards.clear()
	table.clear(walks)
	parent = nil
end

return FrostPads
