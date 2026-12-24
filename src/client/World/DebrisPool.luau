--!strict
--[[
	Flying rubble. Chunks are pooled, anchored and moved by a few lines of ballistics instead of the physics
	engine: they tumble, bounce once or twice on the ground under the burst and fade, cannot push a fighter, and
	cost the same on every device. The preset caps how many exist; the oldest are taken back first.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")
local Timings = require(ReplicatedStorage.Shared.Config.Timings)

type Chunk = {
	part: Part,
	at: Vector3,
	velocity: Vector3,
	turn: CFrame,
	axis: Vector3,
	rate: number,
	floor: number,
	age: number,
	life: number,
	live: boolean,
}

local GRAVITY = 110 -- a little lighter than the world's, so the pieces hang for a beat

local DebrisPool = {}

local folder: Instance
local chunks: { Chunk } = {}
local cursor = 0

local params = RaycastParams.new()
params.IgnoreWater = true
params.RespectCanCollide = true

function DebrisPool.start(parent: Instance)
	folder = parent
end

local function take(): Chunk
	local cap = Quality.preset.maxDebris
	if #chunks < cap then
		local part = FxPool.plain("Chunk")
		part.CastShadow = true
		part.Parent = folder
		local made: Chunk = {
			part = part,
			at = Vector3.zero,
			velocity = Vector3.zero,
			turn = CFrame.new(),
			axis = Vector3.yAxis,
			rate = 0,
			floor = 0,
			age = 0,
			life = 0,
			live = false,
		}
		table.insert(chunks, made)
		return made
	end
	cursor = cursor % cap + 1
	return chunks[cursor]
end

-- Break `amount` pieces out of a body of this size; `push` leans the burst.
function DebrisPool.burst(
	at: Vector3,
	size: Vector3,
	amount: number,
	material: Enum.Material,
	color: Color3,
	push: Vector3
)
	local hit = workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -30, 0), params)
	local floor = if hit then hit.Position.Y else at.Y - size.Y / 2
	local wanted =
		math.max(3, math.floor(amount * math.min(1, 0.4 + 0.6 * Quality.preset.emitterRate)))
	for _ = 1, wanted do
		local chunk = take()
		local scale = 0.5 + math.random() * 1.1
		local offset = Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5)
			* size
			* 0.8
		chunk.at = at + offset
		chunk.velocity = push * (12 + math.random() * 16)
			+ Vector3.new(offset.X, 0, offset.Z) * 5
			+ Vector3.new(0, 16 + math.random() * 22, 0)
		chunk.turn = CFrame.Angles(math.random() * 6, math.random() * 6, 0)
		chunk.axis =
			Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5 + 0.01).Unit
		chunk.rate = 4 + math.random() * 9
		chunk.floor = floor + scale * 0.35
		chunk.age = 0
		chunk.life = Ms.seconds(Timings.debrisMs) * (0.8 + math.random() * 0.2)
		chunk.live = true
		local part = chunk.part
		part.Size = Vector3.new(
			0.9 + math.random() * 0.6,
			0.6 + math.random() * 0.5,
			0.8 + math.random() * 0.7
		) * scale
		part.Material = material
		part.Color = color:Lerp(Color3.new(0.1, 0.1, 0.1), math.random() * 0.25)
		part.Transparency = 0
	end
end

function DebrisPool.step(dt: number)
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	local last = chunks[#chunks]
	if #chunks > Quality.preset.maxDebris and not last.live then
		table.remove(chunks) -- more than a lower preset has a use for
		last.part:Destroy()
	end
	for _, chunk in chunks do
		if chunk.live then
			chunk.age += dt
			if chunk.age >= chunk.life then
				chunk.live = false
				chunk.part.Transparency = 1
			else
				chunk.velocity -= Vector3.new(0, GRAVITY * dt, 0)
				chunk.at += chunk.velocity * dt
				if chunk.at.Y < chunk.floor and chunk.velocity.Y < 0 then
					local bounce = chunk.velocity
					chunk.at = Vector3.new(chunk.at.X, chunk.floor, chunk.at.Z)
					chunk.velocity = Vector3.new(
						bounce.X * 0.5,
						if bounce.Y < -9 then -bounce.Y * 0.34 else 0,
						bounce.Z * 0.5
					)
					chunk.rate *= 0.45
				end
				chunk.turn = CFrame.fromAxisAngle(chunk.axis, chunk.rate * dt) * chunk.turn
				local left = chunk.life - chunk.age
				if left < 0.8 then
					chunk.part.Transparency = 1 - left / 0.8
				end
				table.insert(parts, chunk.part)
				table.insert(frames, CFrame.new(chunk.at) * chunk.turn)
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

return DebrisPool
