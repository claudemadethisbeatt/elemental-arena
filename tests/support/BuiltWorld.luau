--!strict
--[[
	The real world builder, run once in the mock engine and shared by every spec that looks at the result: building it
	takes seconds. Treat what it returns as read-only.
]]
local Engine = require("./Engine")

export type Solid = { part: any, at: any, x: number, y: number, z: number }

local BuiltWorld = {}

local cached: any = nil

-- Half extents of a part's box along the world axes.
function BuiltWorld.reach(part: any): (number, number, number)
	local _, _, _, a, b, c, d, e, f, g, h, i = part.CFrame:GetComponents()
	local s = part.Size / 2
	return math.abs(a) * s.X + math.abs(b) * s.Y + math.abs(c) * s.Z,
		math.abs(d) * s.X + math.abs(e) * s.Y + math.abs(f) * s.Z,
		math.abs(g) * s.X + math.abs(h) * s.Y + math.abs(i) * s.Z
end

function BuiltWorld.get(): any
	if cached == nil then
		local engine = Engine.new()
		local wait_ = engine.environment.task.wait
		engine.environment.task = table.clone(engine.environment.task)
		engine.environment.task.wait = function() end -- the builder's breathing pauses
		local builder = engine.server("World/Builder/Main")
		local land = builder.survey()
		local world, stats =
			builder.build(engine.workspace.Terrain, Engine.roblox.Vector3.zero, land)
		engine.environment.task.wait = wait_
		local parts = Engine.baseParts(world)
		local solids: { Solid } = {}
		for _, part in parts do
			if part.CanCollide then
				local x, y, z = BuiltWorld.reach(part)
				table.insert(
					solids,
					{ part = part, at = part.CFrame.Position, x = x, y = y, z = z }
				)
			end
		end
		cached = {
			engine = engine,
			world = world,
			land = land,
			stats = stats,
			parts = parts,
			solids = solids,
			shape = engine.shared("World/WorldShape"),
		}
	end
	return cached
end

-- Where a vertical ray down from (x, y, z) first enters a solid part or the ground, and the part (nil: the ground).
-- `skip` leaves out parts under that ancestor. Inside the cavern the ground is the cave's own floor.
function BuiltWorld.support(x: number, y: number, z: number, skip: any?): (number, any)
	local built = BuiltWorld.get()
	local Vector3 = Engine.roblox.Vector3
	local shape = built.shape
	local ground = if shape.inCave(x, y, z) then shape.CAVE.floor else shape.height(x, z)
	local best, bestPart = ground, nil
	for _, item in built.solids do
		if
			math.abs(x - item.at.X) < item.x
			and math.abs(z - item.at.Z) < item.z
			and item.at.Y - item.y < y
			and not (skip and item.part:IsDescendantOf(skip))
		then
			local part = item.part
			local own = part.CFrame:PointToObjectSpace(Vector3.new(x, y, z))
			local down = part.CFrame:VectorToObjectSpace(Vector3.new(0, -1, 0))
			local near, far = -math.huge, math.huge
			local half = part.Size / 2
			local round = part:IsA("Part") and part.Shape.Name == "Cylinder"
			for _, axis in { "X", "Y", "Z" } do
				local o, d, h = own[axis], down[axis], half[axis]
				if math.abs(d) < 1e-6 then
					if math.abs(o) > h then
						near = math.huge
					end
				else
					local a, b = (-h - o) / d, (h - o) / d
					near, far = math.max(near, math.min(a, b)), math.min(far, math.max(a, b))
				end
			end
			-- an upright cylinder is a circle seen from above
			if round and math.abs(down.X) > 0.99 and own.Y ^ 2 + own.Z ^ 2 > half.Y ^ 2 then
				near = math.huge
			end
			if near <= far and far > 0 then
				local top = y - math.max(near, 0)
				if top > best then
					best, bestPart = top, part
				end
			end
		end
	end
	return best, bestPart
end

-- The solid part a body-wide box round (x, z), from `low` to `high`, meets; nil: it is free.
function BuiltWorld.meets(x: number, low: number, high: number, z: number, half: number): any
	local Vector3 = Engine.roblox.Vector3
	for _, item in BuiltWorld.get().solids do
		if
			math.abs(x - item.at.X) < item.x + half
			and math.abs(z - item.at.Z) < item.z + half
			and item.at.Y - item.y < high
			and item.at.Y + item.y > low
		then
			local size = item.part.Size / 2
			for _, dx in { -half, 0, half } do
				for _, dz in { -half, 0, half } do
					for k = 0, 8 do
						local own = item.part.CFrame:PointToObjectSpace(
							Vector3.new(x + dx, low + (high - low) * k / 8, z + dz)
						)
						if
							math.abs(own.X) < size.X
							and math.abs(own.Y) < size.Y
							and math.abs(own.Z) < size.Z
						then
							return item.part
						end
					end
				end
			end
		end
	end
	return nil
end

-- What Shared/World/Footing asks of a world, answered by the built one (Server/Teleport and client World/CrowdFx cast rays).
function BuiltWorld.probe(): any
	local shape = BuiltWorld.get().shape
	return {
		ground = function(x: number, y: number, z: number): number?
			local ground = BuiltWorld.support(x, y + 4, z)
			local level = shape.waterLevel(x, z)
			return if y - ground > 6 or (level and level > ground + 0.2) then nil else ground
		end,
		free = function(x: number, ground: number, z: number): boolean
			return BuiltWorld.meets(x, ground + 1, ground + 5.2, z, 1) == nil
		end,
		open = function(
			x: number,
			ground: number,
			z: number,
			dx: number,
			dz: number,
			far: number
		): number
			for step = 1, far * 2 do
				local d = step / 2
				if
					BuiltWorld.meets(x + dx * d, ground + 2.5, ground + 4.5, z + dz * d, 0.2)
					or shape.height(x + dx * d, z + dz * d) > ground + 3
						and not shape.inCave(x, ground, z)
				then
					return d - 0.5
				end
			end
			return far
		end,
	}
end

return BuiltWorld
