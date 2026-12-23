--!strict
--!native
--[[
	Keeps the ground out of the masonry. The land is written in voxels four studs wide and drawn as a smooth sheet between
	their middles, so where a slab lies on ground that rises beside it, that sheet comes up through the paving. Once every
	zone has been built this looks at each slab, step, kerb, plinth and foot, and lowers the columns of the survey under it
	until the drawn sheet is CLEAR studs below its top.

	Lowering a column also lowers the ground just outside the slab. Where that would leave the slab's underside in the air,
	a skirt of the same stone is set round it, down into the ground.

	What is meant to be half in the ground (rock, roots, ice, lava crust) is left alone, and so is all that stands in the
	cavern: the ground over it is its roof.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require("./Kit")
local LandCode = require("./LandCode")
local Pace = require("./Pace")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local Carve = {}

local CELL = 4
Carve.CLEAR = 0.6 -- studs of air between the top of a slab and the ground under it
local LEAST = 1.2 -- nothing narrower is paving
local STEEP = 0.6 -- up vector: a ramp is paving, a leaning stone is not
local LIP = 0.35 -- how far a skirt stands out from its slab
local SKIRT_CLEAR = 0.5 -- the same air for a skirt's own top
local SUNK = 2.4 -- and how far it goes into the ground
local PASSES = 5

local NATURAL: { [string]: boolean } = {}
for _, name in
	{
		"Crust",
		"IcePlate",
		"IceBlade",
		"IceTip",
		"FrozenFall",
		"Rubble",
		"Trunk",
		"Root",
		"Roots",
		"Buttress",
		"Rib",
		"Limb",
		"Leaves",
		"Cap",
		"Gills",
		"Stem",
		"Rock",
		"RockShell",
		"GlassBlade",
		"GlassSplinter",
		"FloatingKeel",
	}
do
	NATURAL[name] = true
end

type Slab = {
	part: Part,
	at: Vector3,
	up: Vector3, -- of its top face
	middle: Vector3, -- of its top face
	halfX: number, -- of its footprint along `right` and `back`
	halfZ: number,
	right: Vector3,
	back: Vector3,
	thick: number,
	round: boolean,
}

-- What this part is as paving, or nil when it is none.
local function slabOf(part: Part, origin: Vector3): Slab?
	if
		not part.CanCollide
		or part.Transparency > 0.5
		or NATURAL[part.Name]
		or part.Shape == Enum.PartType.Ball
		or part.Shape == Enum.PartType.Wedge
	then
		return nil
	end
	local round = part.Shape == Enum.PartType.Cylinder
	local frame, size = part.CFrame, part.Size
	-- a cylinder's axis is its X
	local up = if round then frame.RightVector else frame.UpVector
	local right = if round then frame.UpVector else frame.RightVector
	local back = -frame.LookVector
	if up.Y < 0 then
		up = -up
	end
	local thick = if round then size.X else size.Y
	local halfX, halfZ = (if round then size.Y else size.X) / 2, size.Z / 2
	if up.Y < STEEP or math.min(halfX, halfZ) * 2 < LEAST then
		return nil
	end
	local at = frame.Position - origin
	if WorldShape.inCave(at.X, at.Y, at.Z) then
		return nil
	end
	return {
		part = part,
		at = at,
		up = up,
		middle = at + up * (thick / 2),
		halfX = halfX,
		halfZ = halfZ,
		right = right,
		back = back,
		thick = thick,
		round = round,
	}
end

-- The height of a slab's top face over (x, z), and how far that point is outside its footprint (0: on it).
function Carve.over(slab: Slab, x: number, z: number): (number, number)
	local dx, dz = x - slab.middle.X, z - slab.middle.Z
	local y = slab.middle.Y - (slab.up.X * dx + slab.up.Z * dz) / slab.up.Y
	local away = Vector3.new(dx, y - slab.middle.Y, dz)
	local a, b = math.abs(away:Dot(slab.right)), math.abs(away:Dot(slab.back))
	if slab.round then
		return y, math.max(0, math.sqrt(a * a + b * b) - slab.halfX)
	end
	return y, math.sqrt(math.max(0, a - slab.halfX) ^ 2 + math.max(0, b - slab.halfZ) ^ 2)
end

-- The ground as it is drawn: a smooth sheet between the middles of the columns.
function Carve.surface(land: LandCode.Land, x: number, z: number): number
	local n = land.columns
	local first = -n * CELL / 2 + CELL / 2
	local a, b = (x - first) / CELL, (z - first) / CELL
	local i, k = math.clamp(math.floor(a), 0, n - 2), math.clamp(math.floor(b), 0, n - 2)
	local u, v = math.clamp(a - i, 0, 1), math.clamp(b - k, 0, 1)
	local function height(row: number, column: number): number
		return buffer.readf32(land.heights, (row * n + column) * 4)
	end
	local near = height(i, k) * (1 - u) + height(i + 1, k) * u
	local far = height(i, k + 1) * (1 - u) + height(i + 1, k + 1) * u
	return near * (1 - v) + far * v
end

-- Points of a slab's footprint about `gap` studs apart; `out` studs beyond its edge when only the rim is asked for.
local function visit(slab: Slab, gap: number, rim: number?, look: (x: number, z: number) -> ())
	local halfX, halfZ = slab.halfX + (rim or 0), slab.halfZ + (rim or 0)
	local nx, nz = math.max(2, math.ceil(halfX * 2 / gap)), math.max(2, math.ceil(halfZ * 2 / gap))
	for i = 0, nx do
		for k = 0, nz do
			if rim and i > 0 and i < nx and k > 0 and k < nz then
				continue
			end
			local a, b = (i / nx * 2 - 1) * halfX, (k / nz * 2 - 1) * halfZ
			if slab.round then
				local r = math.sqrt(a * a + b * b)
				if rim then
					a, b = a / r * halfX, b / r * halfX
				elseif r > halfX then
					continue
				end
			end
			local at = slab.middle + slab.right * a + slab.back * b
			look(at.X, at.Z)
		end
	end
end

-- How far the ground comes above a slab's top, less the air there should be; and the share of the slab under it.
function Carve.bleed(land: LandCode.Land, slab: Slab, air: number): (number, number)
	local most, under, all = -math.huge, 0, 0
	visit(slab, 1.6, nil, function(x, z)
		local top = Carve.over(slab, x, z)
		local above = Carve.surface(land, x, z) - top + air
		most = math.max(most, above)
		all += 1
		if above > 0 then
			under += 1
		end
	end)
	return most, under / math.max(1, all)
end

-- Every piece of paving that the ground touches from above, but not what lies wholly under it: that is a foundation, and
-- nobody sees it.
function Carve.slabs(root: Instance, land: LandCode.Land): { Slab }
	local origin = (root:GetAttribute("Origin") :: Vector3?) or Vector3.zero
	local out: { Slab } = {}
	for _, item in root:GetDescendants() do
		if item:IsA("Part") then
			local slab = slabOf(item, origin)
			if slab then
				local _, share = Carve.bleed(land, slab, 0)
				if share < 1 then
					table.insert(out, slab)
				end
			end
		end
	end
	return out
end

export type Result = { slabs: number, columns: number, skirts: number }

-- Brings the ground down to `clear` studs under one slab's top. Returns how many columns that took.
local function lower(land: LandCode.Land, slab: Slab, clear: number): number
	local n = land.columns
	local first = -n * CELL / 2 + CELL / 2
	-- a column shapes the ground up to one cell away on each side of it
	local reach = math.sqrt(slab.halfX ^ 2 + slab.halfZ ^ 2) + CELL * 1.5
	local function span(middle: number): (number, number)
		return math.max(0, math.floor((middle - reach - first) / CELL)),
			math.min(n - 1, math.ceil((middle + reach - first) / CELL))
	end
	local fromI, toI = span(slab.middle.X)
	local fromK, toK = span(slab.middle.Z)
	local changed = 0
	for i = fromI, toI do
		for k = fromK, toK do
			local top, out = Carve.over(slab, first + i * CELL, first + k * CELL)
			local index = (i * n + k) * 4
			if out <= CELL * 1.42 and buffer.readf32(land.heights, index) > top - clear then
				buffer.writef32(land.heights, index, top - clear)
				changed += 1
			end
		end
	end
	return changed
end

-- Lowers the survey under all of `root`'s paving and sets the skirts. Changes `land`.
function Carve.run(root: Folder, land: LandCode.Land): Result
	local columns, count = 0, 0
	local cut: { [Part]: boolean } = {}
	-- cutting can lay bare the edge of a foundation that was wholly under the ground, so it looks again
	local slabs = Carve.slabs(root, land)
	for _ = 1, PASSES do
		local before = columns
		for _, slab in slabs do
			if Carve.bleed(land, slab, Carve.CLEAR) > 0 then
				columns += lower(land, slab, Carve.CLEAR)
				if not cut[slab.part] then
					cut[slab.part] = true
					count += 1
				end
			end
		end
		Pace.breathe()
		if columns == before then
			break
		end
		slabs = Carve.slabs(root, land)
	end

	-- the skirts, once all the cutting is done: a neighbour may have lowered the ground beside a slab
	local folder = Kit.folder(root, "Skirts")
	local made: { Part } = {}
	for index, slab in slabs do
		if slab.up.Y < 0.999 then
			continue -- a ramp or a bridge has sides of its own
		end
		local lowest = math.huge
		visit(slab, 2, 0.4, function(x, z)
			lowest = math.min(lowest, Carve.surface(land, x, z))
		end)
		local under = slab.middle.Y - slab.thick
		local ground = false
		visit(slab, 2, 0.4, function(x, z)
			ground = ground or Carve.surface(land, x, z) > under - 3
		end)
		if lowest > under - 0.05 or not ground then
			continue -- it reaches the ground all round, or it was never meant to (a deck, a roof)
		end
		if not cut[slab.part] then
			continue -- the ground here is as its builder left it
		end
		-- neighbours overlap at their corners: no two of them end level
		local head = slab.middle.Y - 0.2037 - index * 7 % 23 * 0.0113
		local deep = head - lowest + SUNK
		local skin: Kit.Skin = { material = slab.part.Material, color = slab.part.Color }
		local frame = CFrame.fromMatrix(slab.middle, slab.right, Vector3.yAxis, slab.back)
		-- what belongs to a thing goes with it when it breaks
		local home: Instance = slab.part:FindFirstAncestorOfClass("Model") or folder
		if slab.round then
			table.insert(
				made,
				Kit.drum(
					home,
					"Skirt",
					frame + Vector3.new(0, head - slab.middle.Y - deep, 0),
					deep,
					slab.halfX * 2 + LIP * 2,
					skin,
					{ shadow = false } -- its slab's own shadow covers it
				)
			)
		else
			table.insert(
				made,
				Kit.part(
					home,
					"Skirt",
					frame + Vector3.new(0, head - slab.middle.Y - deep / 2, 0),
					Vector3.new(slab.halfX * 2 + LIP * 2, deep, slab.halfZ * 2 + LIP * 2),
					skin,
					{ shadow = false }
				)
			)
		end
	end
	-- a skirt is wider than its slab: where the slab was let into a slope, the slope must clear the skirt as well
	local origin = (root:GetAttribute("Origin") :: Vector3?) or Vector3.zero
	for _ = 1, PASSES do
		local before = columns
		for _, part in made do
			local slab = slabOf(part, origin)
			if slab and Carve.bleed(land, slab, SKIRT_CLEAR) > 0 then
				columns += lower(land, slab, SKIRT_CLEAR)
			end
		end
		if columns == before then
			break
		end
	end
	return { slabs = count, columns = columns, skirts = #made }
end

return Carve
