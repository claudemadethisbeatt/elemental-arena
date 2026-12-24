--!strict
--[[
	Still water that is not still: lines of foam that come in to the shore and fade, long low swells that the wind drives over
	the open water, and glints that open and close on it. On the moat, the river, the pools, the fen and the mere, near the camera; how many at once is the preset's
	(`shoreRings`). The water itself (its colour, depth, waves and sky) is World/LightingRig's, the spray under the
	falls is theirs, and what fighters do to water is World/WaterFx's.

	Where there is water, and where its edge is, the land says (Shared/World/WorldShape). A few thin parts, made once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BiomeController = require("./BiomeController")
local FxPool = require("./FxPool")
local Quality = require("./Quality")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

type Slot = {
	part: Part,
	solid: number, -- how much of it is to be seen at its height
	from: CFrame,
	drift: Vector3,
	size: Vector3,
	age: number,
	life: number, -- 0 when it rests
}

local WaterLife = {}

local REACH = 78
local LOOK_EVERY = 0.09
local TRIES = 3
local SWELL_SHARE, SWELL_DEEP = 0.4, 1.6 -- of what appears out on the water; studs of depth it needs
local FOAM, GLINT = Color3.fromRGB(228, 244, 246), Color3.fromRGB(236, 248, 255)
local AWAY = CFrame.new(0, -970, 0)

local folder: Instance? = nil
local origin = Vector3.zero
local slots: { Slot } = {}
local waited = 0

function WaterLife.start(effects: Instance, world: Instance)
	folder = effects
	local at = world:GetAttribute("Origin")
	origin = if typeof(at) == "Vector3" then at else Vector3.zero
end

-- How deep the water is over a place of the land, or nil where there is none.
local function depth(x: number, z: number): (number?, number)
	local level = WorldShape.waterLevel(x, z)
	if level == nil then
		return nil, 0
	end
	local deep = level - WorldShape.height(x, z)
	return if deep > 0 then deep else nil, level
end

-- From a place in the water, uphill to its edge: the last wet place, and the way to the shore. Nil when it is not near.
function WaterLife.shore(x: number, z: number): (Vector3?, Vector3)
	local wet: Vector3? = nil
	local toward = Vector3.zero
	for _ = 1, 7 do
		local dx, dz, steep = 0, 0, 0
		for _, look in { 1.5, 4.5 } do -- over a level bed one looks further
			dx = WorldShape.height(x + look, z) - WorldShape.height(x - look, z)
			dz = WorldShape.height(x, z + look) - WorldShape.height(x, z - look)
			steep = math.sqrt(dx * dx + dz * dz)
			if steep >= 0.05 then
				break
			end
		end
		if steep < 0.05 then
			return nil, Vector3.zero -- far out
		end
		local way = Vector3.new(dx / steep, 0, dz / steep)
		local deep, level = depth(x, z)
		if deep == nil then
			return wet, toward -- it rose like a wall
		end
		wet, toward = Vector3.new(x, level, z), way
		if deep < 0.9 then
			return wet, way
		end
		x += way.X * 1.6
		z += way.Z * 1.6
	end
	return nil, Vector3.zero
end

local function free(): Slot?
	for _, slot in slots do
		if slot.life <= 0 then
			return slot
		end
	end
	if #slots >= Quality.preset.shoreRings then
		return nil
	end
	local part = FxPool.plain("WaterLine")
	part.Material = Enum.Material.SmoothPlastic
	part.Transparency = 1
	part.CFrame = AWAY
	part.Parent = folder
	local made: Slot = {
		part = part,
		solid = 0,
		from = AWAY,
		drift = Vector3.zero,
		size = Vector3.one,
		age = 0,
		life = 0,
	}
	table.insert(slots, made)
	return made
end

local function spawn(eye: Vector3)
	local own = eye - origin
	for _ = 1, TRIES do
		local angle, far = math.random() * math.pi * 2, math.sqrt(math.random()) * REACH
		local x, z = own.X + math.cos(angle) * far, own.Z + math.sin(angle) * far
		local deep, level = depth(x, z)
		if deep == nil or math.abs(level - own.Y) > REACH then
			continue
		end
		local slot = free()
		if slot == nil then
			return
		end
		local edge, way = WaterLife.shore(x, z)
		slot.age = 0
		if edge then
			local at = origin + edge + Vector3.new(0, 0.05, 0) - way * 1.6
			slot.from = CFrame.lookAt(at, at + way)
			slot.drift = way * 1.5
			slot.size = Vector3.new(2 + math.random() * 3, 0.04, 0.22)
			slot.life = 2.6 + math.random() * 1.6
			slot.solid = 0.42
			slot.part.Color = FOAM
		elseif deep > SWELL_DEEP and math.random() < SWELL_SHARE then
			-- a crest across the wind, going with it: paler than the water, never white
			local wind = workspace.GlobalWind * Vector3.new(1, 0, 1)
			local with = if wind.Magnitude > 0.5 then wind.Unit else Vector3.xAxis
			local at = origin + Vector3.new(x, level + 0.03, z)
			local turn = CFrame.Angles(0, math.random() * 0.4 - 0.2, 0)
			slot.from = CFrame.lookAt(at, at + with) * turn
			slot.drift = with * (4 + math.random() * 3)
			slot.size = Vector3.new(5 + math.random() * 6, 0.03, 0.4)
			slot.life = 3 + math.random() * 1.5
			slot.solid = 0.24
			local tone = BiomeController.current.water
			slot.part.Color = Color3.fromRGB(tone[1], tone[2], tone[3]):Lerp(FOAM, 0.55)
		else
			slot.solid = 0.6
			slot.from = CFrame.new(origin + Vector3.new(x, level + 0.04, z))
				* CFrame.Angles(0, math.random() * math.pi, 0)
			slot.drift = Vector3.zero
			slot.size = Vector3.new(0.5 + math.random() * 1.2, 0.03, 0.07)
			slot.life = 0.7 + math.random() * 0.8
			slot.part.Color = GLINT
		end
		return
	end
end

function WaterLife.step(dt: number)
	local camera = workspace.CurrentCamera
	if not camera or folder == nil then
		return
	end
	waited += dt
	if waited >= LOOK_EVERY then
		waited = 0
		if
			Quality.preset.shoreRings > 0
			and Quality.relief == 0
			and BiomeController.name ~= "Cavern"
		then
			spawn(camera.CFrame.Position)
		end
	end
	for _, slot in slots do
		if slot.life <= 0 then
			continue
		end
		slot.age += dt
		local t = slot.age / slot.life
		if t >= 1 then
			slot.life = 0
			slot.part.CFrame = AWAY
			slot.part.Transparency = 1
			continue
		end
		local swell = math.sin(t * math.pi)
		slot.part.CFrame = slot.from + slot.drift * t
		slot.part.Size = Vector3.new(slot.size.X * (0.5 + 0.5 * swell), slot.size.Y, slot.size.Z)
		slot.part.Transparency = 1 - slot.solid * swell
	end
end

-- How many lines are on the water now, and how many parts there are for them.
function WaterLife.count(): (number, number)
	local n = 0
	for _, slot in slots do
		n += if slot.life > 0 then 1 else 0
	end
	return n, #slots
end

function WaterLife.clearAll()
	for _, slot in slots do
		slot.part:Destroy()
	end
	table.clear(slots)
	folder = nil
end

return WaterLife
