--!strict
--[[
	Rain that has been falling for a while: the ground darkens a little at a time, drops ring in the puddles around the
	camera, and it all dries again when the rain is over. The ground's colours are changed on this client only and put back
	exactly. Rings are the shared pool's, few on a low preset and none under a roof.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BiomeController = require("./BiomeController")
local FxPool = require("./FxPool")
local Ms = require(ReplicatedStorage.Shared.Ms)
local Quality = require("./Quality")

local MATERIALS = {
	Enum.Material.Grass,
	Enum.Material.LeafyGrass,
	Enum.Material.Ground,
	Enum.Material.Mud,
	Enum.Material.Rock,
	Enum.Material.Slate,
	Enum.Material.Cobblestone,
	Enum.Material.Pavement,
}
local DARKEST = 0.3 -- of a colour, when soaked
local STEPS = 5 -- the ground is repainted this many times on the way, not every frame
local SOAK_MS, DRY_MS = 9000, 22000
local RING_MS = 240
local REACH = 34

local Wetness = {}

local dry: { [Enum.Material]: Color3 } = {}
local level = 0
local painted = 0
local sinceRing = 0
local params: RaycastParams

function Wetness.level(): number
	return level
end

function Wetness.start()
	params = RaycastParams.new()
	params.IgnoreWater = false
	params.RespectCanCollide = true
	for _, material in MATERIALS do
		dry[material] = workspace.Terrain:GetMaterialColor(material)
	end
end

local function paint(step: number)
	painted = step
	local share = 1 - DARKEST * step / STEPS
	for material, color in dry do
		workspace.Terrain:SetMaterialColor(
			material,
			Color3.new(color.R * share, color.G * share, color.B * share)
		)
	end
end

local function ring(eye: Vector3)
	local angle, far = math.random() * math.pi * 2, math.sqrt(math.random()) * REACH
	local from = eye + Vector3.new(math.cos(angle) * far, 24, math.sin(angle) * far)
	local hit = workspace:Raycast(from, Vector3.new(0, -70, 0), params)
	if not hit or hit.Normal.Y < 0.9 then
		return
	end
	FxPool.ring({
		frame = CFrame.new(hit.Position + Vector3.new(0, 0.05, 0)),
		from = 0.1,
		to = 0.7 + math.random() * 0.7,
		ms = 460,
		width = 0.05,
		height = 0.03,
		color = Color3.fromRGB(206, 222, 240),
		alpha = 0.45,
	})
end

function Wetness.step(dt: number, sheltered: boolean)
	local rain = BiomeController.current.drizzle
	local ms = if rain > level then SOAK_MS else DRY_MS
	level += math.clamp(rain - level, -dt / Ms.seconds(ms), dt / Ms.seconds(ms))
	local step = math.floor(level * STEPS + 0.5)
	if step ~= painted then
		paint(step)
	end
	sinceRing += dt * rain * Quality.preset.emitterRate
	local camera = workspace.CurrentCamera
	if sinceRing >= Ms.seconds(RING_MS) and camera then
		sinceRing = 0
		if not sheltered then
			ring(camera.CFrame.Position)
		end
	end
end

function Wetness.clearAll()
	level = 0
	if painted ~= 0 then
		paint(0)
	end
	table.clear(dry)
end

return Wetness
