--!strict
--[[
	What a place does about an ult or a heavy slam near by, beside the leaves and lights that answer everywhere
	(ReactiveEnvironmentClient.wave). Each outland answers with what it is made of:

	  Vale   its lanterns swing and flare; on the Volt Herald's account they lose their nerve instead
	  Flats  the glass carries the light: slow rings of the caster's colour run out over the ground
	  Mere   spray along the shore, and mist off the water
	  Moor   the wind takes it up: one long gust across the heath, away from the blow

	Elsewhere there is nothing here. Shown once per blow, near the camera, with Vfx/FxParts and World/FxPool only.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AmbientCulling = require("./AmbientCulling")
local FoliageSway = require("./FoliageSway")
local FxParts = require("../Vfx/FxParts")
local FxPool = require("./FxPool")
local FxTint = require("../Vfx/FxTint")
local WaterFx = require("./WaterFx")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local NEAR = 220 -- studs from the camera
local LEAST_GAP = 0.25 -- seconds between two answers of the same place
local MIST = Color3.fromRGB(214, 234, 238)

local ZoneReactions = {}

local origin = Vector3.zero
local lastAt: { [string]: number } = {}

local ANSWERS: { [string]: (at: Vector3, classId: string?, power: number) -> () } = {
	Vale = function(at, classId, power)
		if classId == "VoltHerald" then
			AmbientCulling.falter(at, 95, 1.4 * power)
		else
			AmbientCulling.flare(at, 95, power)
		end
		FoliageSway.shock(at, 80, 0.8 * power, 0, 0)
	end,
	Flats = function(at, classId, power)
		local tint = FxTint.forClass(classId, nil)
		for i = 1, 3 do
			FxParts.show({
				shape = "Cylinder",
				color = if i == 2 then tint.core else tint.glow,
				from = CFrame.new(at + Vector3.new(0, 0.12 + i * 0.03, 0))
					* CFrame.Angles(0, 0, math.pi / 2),
				size = Vector3.new(0.05, 6, 6),
				grow = Vector3.new(0.05, 60 + i * 16, 60 + i * 16),
				alpha = 0.86,
				ms = 1500 + i * 260,
				waitMs = i * 240,
				material = Enum.Material.Glass,
			})
		end
		AmbientCulling.flare(at, 60, 0.6 * power)
	end,
	Mere = function(at, _, power)
		-- the spots of water nearest the blow, in every direction
		for i = 0, 6 do
			local angle = i / 7 * math.pi * 2
			for reach = 6, 42, 9 do
				local x, z = at.X + math.cos(angle) * reach, at.Z + math.sin(angle) * reach
				local level = WorldShape.waterLevel(x - origin.X, z - origin.Z)
				if level and WorldShape.height(x - origin.X, z - origin.Z) < level - 0.4 then
					local on = Vector3.new(x, level + origin.Y, z)
					WaterFx.crown(on, 3.2 * power)
					FxPool.burst("Dust", on + Vector3.new(0, 1.2, 0), 7, MIST)
					break
				end
			end
		end
	end,
	Moor = function(at, _, power)
		-- the wind of the moor blows one way; what was struck only makes it do so harder
		local way = Vector3.new(0.86, 0, 0.51)
		FoliageSway.shock(at, 110, power, way.X, way.Z)
		for i = 1, 9 do
			local side = Vector3.new(-way.Z, 0, way.X) * ((i - 5) * 9)
			local from = at + side - way * 20 + Vector3.new(0, 2 + i % 4 * 2.6, 0)
			FxParts.show({
				shape = "Block",
				color = Color3.fromRGB(214, 226, 240),
				from = CFrame.lookAt(from, from + way),
				to = CFrame.lookAt(from + way * 90, from + way * 91),
				size = Vector3.new(0.1, 0.1, 9),
				grow = Vector3.new(0.05, 0.05, 20),
				alpha = 0.72,
				ms = 900,
				waitMs = i * 55,
				ease = "line",
				material = Enum.Material.SmoothPlastic,
			})
		end
		FxPool.burst("Wind", at, 26, nil, way)
	end,
}

function ZoneReactions.start(at: Vector3)
	origin = at
end

-- Returns the realm that answered, or nil.
function ZoneReactions.answer(at: Vector3, classId: string?, power: number): string?
	local camera = workspace.CurrentCamera
	if at.Y - origin.Y > 300 or not camera or (camera.CFrame.Position - at).Magnitude > NEAR then
		return nil
	end
	local realm = WorldShape.realm(at.X - origin.X, at.Z - origin.Z) :: string
	local answer = ANSWERS[realm]
	local now = os.clock()
	if not answer or now - (lastAt[realm] or -math.huge) < LEAST_GAP then
		return nil
	end
	lastAt[realm] = now
	answer(at, classId, power)
	return realm
end

return ZoneReactions
