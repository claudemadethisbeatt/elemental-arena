--!strict
--[[
	What a class's power does on the floor in the moment it is let go, in place of a disc that opens. Four functions of one
	shape, so any of them stands where another could: `radius` is always how far it reaches, because a fighter reads from it
	where not to stand.

	  flame    tongues that run outward and curl, none as long as the next
	  fork     lightning over stone: a few trunks that bend and branch their way out
	  frost    a star of flat splinters, broken off at different lengths
	  rosette  a six-pointed figure drawn with a ruler, and a mark at every point

	Pieces are Vfx/FxParts', few enough for a phone: a preset without layers draws about half.
]]

local FxParts = require("./FxParts")
local Quality = require("../World/Quality")

export type Draw = (
	at: Vector3,
	radius: number,
	color: Color3,
	ms: number,
	alpha: number?,
	waitMs: number?
) -> ()

local FloorFx = {}

local FLAT = CFrame.Angles(0, 0, math.pi / 2) -- a wedge laid on its side: a triangle on the ground
local THIN = 0.12

-- How many pieces of `most` this preset draws.
local function pieces(most: number): number
	return if Quality.preset.layers > 0 then most else math.ceil(most * 0.55)
end

local function way(angle: number): Vector3
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

FloorFx.flame = function(at, radius, color, ms, alpha, waitMs)
	local n = pieces(9)
	local turn = math.random() * 6.28
	for i = 1, n do
		local angle = turn + i / n * math.pi * 2 + (math.random() - 0.5) * 0.3
		local long = radius * (if i % 3 == 0 then 1 else 0.6 + math.random() * 0.34)
		local out, curl = way(angle), way(angle + 0.55)
		local tip = at + out * long
		local middle = at + out * long * 0.62
		FxParts.show({
			shape = "Wedge",
			color = color,
			from = CFrame.lookAt(at + out * 0.4, at + out) * FLAT,
			to = CFrame.lookAt(middle, middle + (tip - middle).Unit:Lerp(curl, 0.45)) * FLAT,
			size = Vector3.new(THIN, radius * 0.1, radius * 0.12),
			grow = Vector3.new(THIN / 2, radius * 0.24, long * 0.72),
			alpha = alpha or 0.35,
			ms = ms,
			waitMs = (waitMs or 0) + i % 3 * 18,
		})
	end
end :: Draw

FloorFx.fork = function(at, radius, color, ms, alpha, waitMs)
	local n = pieces(6)
	local turn = math.random() * 6.28
	for i = 1, n do
		local angle = turn + (i + (math.random() - 0.5) * 0.5) / n * math.pi * 2
		local out = way(angle)
		local side = out:Cross(Vector3.yAxis)
		local from = at + out * 0.3
		local steps = 3
		for k = 1, steps do
			local bend = (math.random() - 0.5) * radius * 0.26
			local to = if k == steps
				then at + out * radius
				else at + out * radius * k / steps + side * bend
			FxParts.bar(
				from,
				to,
				0.2 - k * 0.04,
				color,
				ms * 0.8,
				alpha or 0.2,
				(waitMs or 0) + k * 16
			)
			if k == 2 then
				local branch = way(angle + (if i % 2 == 0 then 0.8 else -0.8))
				FxParts.bar(
					from,
					from + branch * radius * 0.3,
					0.07,
					color,
					ms * 0.6,
					alpha or 0.2,
					(waitMs or 0) + 40
				)
			end
			from = to
		end
	end
end :: Draw

FloorFx.frost = function(at, radius, color, ms, alpha, waitMs)
	local n = pieces(11)
	local turn = math.random() * 6.28
	for i = 1, n do
		local angle = turn + (i + (math.random() - 0.5) * 0.6) / n * math.pi * 2
		local out = way(angle)
		local long = radius * (if i % 4 == 0 then 1 else 0.5 + math.random() * 0.42)
		local middle = at + out * long / 2
		FxParts.show({
			shape = "Wedge",
			color = color,
			-- the broad end at the foot, the point outward
			from = CFrame.lookAt(at + out * 0.3, at + out) * FLAT,
			to = CFrame.lookAt(middle, middle + out) * FLAT,
			size = Vector3.new(THIN, radius * 0.06, 0.4),
			grow = Vector3.new(THIN, radius * (0.14 + i % 3 * 0.05), long),
			alpha = alpha or 0.35,
			ms = ms,
			waitMs = waitMs,
			material = Enum.Material.Glass,
		})
	end
end :: Draw

FloorFx.rosette = function(at, radius, color, ms, alpha, waitMs)
	local side = radius * math.sqrt(3)
	for i = 1, 6 do
		local out = way(i / 6 * math.pi * 2)
		local rest = at + out * radius / 2
		FxParts.show({
			shape = "Block",
			color = color,
			from = CFrame.lookAt(at + out * radius * 0.2, at + out * radius),
			to = CFrame.lookAt(rest, rest + out),
			size = Vector3.new(side * 0.3, THIN, 0.24),
			grow = Vector3.new(side, THIN / 2, 0.1),
			alpha = alpha or 0.35,
			ms = ms,
			waitMs = waitMs,
		})
		if Quality.preset.layers > 0 then
			local point = way((i + 0.5) / 6 * math.pi * 2)
			FxParts.bar(
				at + point * radius * 0.62,
				at + point * radius * 0.96,
				0.14,
				color,
				ms,
				alpha or 0.35,
				(waitMs or 0) + 60
			)
		end
	end
end :: Draw

FloorFx.OF = table.freeze({
	InfernoBrawler = FloorFx.flame,
	VoltHerald = FloorFx.fork,
	RimeWarden = FloorFx.frost,
	DawnTemplar = FloorFx.rosette,
}) :: { [string]: Draw }

-- The one of a class; the Brawler's for a body without one.
function FloorFx.of(classId: string?): Draw
	return FloorFx.OF[classId or ""] or FloorFx.flame
end

return FloorFx
