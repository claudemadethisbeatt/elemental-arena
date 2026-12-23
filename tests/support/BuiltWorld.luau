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

return BuiltWorld
