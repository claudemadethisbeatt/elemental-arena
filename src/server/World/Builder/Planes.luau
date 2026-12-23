--!strict
--!native
--[[
	Finds what shimmers: two visible faces of different parts that look the same way from (nearly) the same plane. The
	depth buffer cannot tell them apart, so the picture flickers between them as the camera moves.

	Every flat face counts, whichever way it looks: the sides of blocks and wedges and the ends of cylinders; so does the
	round of two cylinders on one axis. Faces that look at each other do not, because each hides the other. What a third
	part or the ground covers is not seen and is not reported, but for level tops at exactly one height.

	Vectors are plain { x, y, z } tables: this looks at some 180,000 faces, and tables of numbers are what native code is
	quick with.
]]
local Planes = {}

export type Vec = { number }
export type Face = { n: Vec, points: { Vec } }
export type Solid = {
	part: Part,
	index: number, -- in the order the parts were given
	at: Vec,
	axes: { Vec },
	half: Vec,
	shape: string,
	opaque: boolean,
	low: Vec,
	high: Vec,
	faces: { Face },
}
-- `faceA`, `faceB`: which face of each; Planes.ROUND is a cylinder's side
export type Clash = {
	a: Solid,
	b: Solid,
	faceA: number,
	faceB: number,
	gap: number,
	area: number,
	at: Vec,
	n: Vec,
}
export type Ground = (x: number, y: number, z: number) -> number
export type Index = { solids: { Solid }, grid: { [number]: { Solid } } }

Planes.ROUND = 0
-- the faces of a wedge; a block's are 2 * axis - 1 (its low side) and 2 * axis (its high side), a cylinder's ends 1 and 2
Planes.WEDGE = table.freeze({ bottom = 1, back = 2, right = 3, left = 4, slope = 5 })

local CELL = 12
local PARALLEL = 0.99998 -- 0.36 degrees: planes that lean apart by more cross in a line, not in a sheet
local SIDES = 16 -- of the polygon that stands for a circle
local LEAST_AREA = 0.015 -- square studs
local LEAST_WIDTH = 0.1 -- a sliver has area and shows nothing
local SHOWN = 0.95 -- transparency
local HAIR = 0.01
local SAME, LEVEL = 0.006, 0.9999
local LEAN = 0.4 -- how far apart two planes that are not quite parallel may be at the corners compared first

local function dot(a: Vec, b: Vec): number
	return a[1] * b[1] + a[2] * b[2] + a[3] * b[3]
end

local function step(at: Vec, along: Vec, far: number): Vec
	return { at[1] + along[1] * far, at[2] + along[2] * far, at[3] + along[3] * far }
end

local function minus(n: Vec): Vec
	return { -n[1], -n[2], -n[3] }
end

local function facesOf(solid: Solid): { Face }
	local out: { Face } = {}
	local at, axes, half = solid.at, solid.axes, solid.half
	local function corner(x: number, y: number, z: number): Vec
		return step(
			step(step(at, axes[1], x * half[1]), axes[2], y * half[2]),
			axes[3],
			z * half[3]
		)
	end
	local function add(n: Vec, points: { Vec })
		table.insert(out, { n = n, points = points })
	end
	if solid.shape == "Cylinder" then
		for _, side in { -1, 1 } do
			local points = {}
			for i = 0, SIDES - 1 do
				local turn = i / SIDES * math.pi * 2
				table.insert(points, corner(side, math.cos(turn), math.sin(turn)))
			end
			add(if side > 0 then axes[1] else minus(axes[1]), points)
		end
	elseif solid.shape == "Wedge" then
		add(minus(axes[2]), {
			corner(-1, -1, -1),
			corner(1, -1, -1),
			corner(1, -1, 1),
			corner(-1, -1, 1),
		})
		add(axes[3], { corner(-1, -1, 1), corner(1, -1, 1), corner(1, 1, 1), corner(-1, 1, 1) })
		add(axes[1], { corner(1, -1, -1), corner(1, -1, 1), corner(1, 1, 1) })
		add(minus(axes[1]), { corner(-1, -1, -1), corner(-1, -1, 1), corner(-1, 1, 1) })
		local long = math.sqrt(half[2] ^ 2 + half[3] ^ 2)
		local slope = step(step({ 0, 0, 0 }, axes[2], half[3] / long), axes[3], -half[2] / long)
		add(slope, { corner(-1, -1, -1), corner(1, -1, -1), corner(1, 1, 1), corner(-1, 1, 1) })
	elseif solid.shape == "Block" then
		for axis = 1, 3 do
			local u, v = axis % 3 + 1, (axis + 1) % 3 + 1
			for _, side in { -1, 1 } do
				local points = {}
				for _, pair in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
					local own = { 0, 0, 0 }
					own[axis], own[u], own[v] = side, pair[1], pair[2]
					table.insert(points, corner(own[1], own[2], own[3]))
				end
				add(if side > 0 then axes[axis] else minus(axes[axis]), points)
			end
		end
	end
	return out
end

-- Reads the part's place and size again.
local function read(solid: Solid)
	local part = solid.part
	local x, y, z, a, b, c, d, e, f, g, h, i = part.CFrame:GetComponents()
	local size = part.Size
	solid.at = { x, y, z }
	solid.axes = { { a, d, g }, { b, e, h }, { c, f, i } }
	solid.half = { size.X / 2, size.Y / 2, size.Z / 2 }
	for k = 1, 3 do
		local reach = 0
		for axis = 1, 3 do
			reach += math.abs(solid.axes[axis][k]) * solid.half[axis]
		end
		solid.low[k], solid.high[k] = solid.at[k] - reach, solid.at[k] + reach
	end
	solid.faces = facesOf(solid)
end

local function key(x: number, y: number, z: number): number
	return (x + 1000) * 4000000 + (y + 1000) * 2000 + z + 1000
end

local function keyOf(at: Vec): number
	return key(at[1] // CELL, at[2] // CELL, at[3] // CELL)
end

local function cellsOf(low: Vec, high: Vec, look: (key: number) -> ())
	for x = low[1] // CELL, high[1] // CELL do
		for y = low[2] // CELL, high[2] // CELL do
			for z = low[3] // CELL, high[3] // CELL do
				look(key(x, y, z))
			end
		end
	end
end

local function enter(index: Index, solid: Solid)
	cellsOf(solid.low, solid.high, function(place)
		local cell = index.grid[place]
		if cell then
			table.insert(cell, solid)
		else
			index.grid[place] = { solid }
		end
	end)
end

function Planes.index(parts: { Part }): Index
	local index: Index = { solids = {}, grid = {} }
	for _, part in parts do
		if part.Transparency < SHOWN then
			local solid: Solid = {
				part = part,
				index = #index.solids + 1,
				at = {},
				axes = {},
				half = {},
				shape = part.Shape.Name,
				opaque = part.Transparency < 0.05,
				low = {},
				high = {},
				faces = {},
			}
			read(solid)
			table.insert(index.solids, solid)
			enter(index, solid)
		end
	end
	return index
end

-- After a part has been moved or resized.
function Planes.renew(index: Index, solid: Solid)
	cellsOf(solid.low, solid.high, function(place)
		local cell = index.grid[place]
		local spot = cell and table.find(cell, solid)
		if spot then
			table.remove(cell, spot)
		end
	end)
	read(solid)
	enter(index, solid)
end

local function radius(solid: Solid): number
	return math.min(solid.half[2], solid.half[3])
end

local function holds(solid: Solid, at: Vec): boolean
	local away = { at[1] - solid.at[1], at[2] - solid.at[2], at[3] - solid.at[3] }
	local x, y, z = dot(away, solid.axes[1]), dot(away, solid.axes[2]), dot(away, solid.axes[3])
	local half = solid.half
	if math.abs(x) > half[1] or math.abs(y) > half[2] or math.abs(z) > half[3] then
		return false
	end
	if solid.shape == "Cylinder" then
		return y * y + z * z <= radius(solid) ^ 2
	elseif solid.shape == "Ball" then
		return x * x + y * y + z * z <= half[1] ^ 2
	elseif solid.shape == "Wedge" then
		return y / half[2] <= z / half[3]
	end
	return solid.shape == "Block"
end

-- Is this point inside anything solid?
function Planes.filled(index: Index, at: Vec): boolean
	local cell: { Solid } = index.grid[keyOf(at)] or {}
	for _, solid in cell do
		if solid.part.CanCollide and holds(solid, at) then
			return true
		end
	end
	return false
end

-- What two flat shapes on one plane share (Sutherland and Hodgman).
local function clip(points: { Vec }, by: Face): { Vec }
	local out = points
	local edges = by.points
	local n = by.n
	local middle = { 0, 0, 0 }
	for _, p in edges do
		middle = step(middle, p, 1 / #edges)
	end
	for i = 1, #edges do
		local a, b = edges[i], edges[i % #edges + 1]
		local along = { b[1] - a[1], b[2] - a[2], b[3] - a[3] }
		local side = {
			along[2] * n[3] - along[3] * n[2],
			along[3] * n[1] - along[1] * n[3],
			along[1] * n[2] - along[2] * n[1],
		}
		local limit = dot(side, a)
		if dot(side, middle) > limit then
			side, limit = minus(side), -limit
		end
		local kept: { Vec } = {}
		for k = 1, #out do
			local p, q = out[k], out[k % #out + 1]
			local from, to = dot(side, p) - limit, dot(side, q) - limit
			if from <= 0 then
				table.insert(kept, p)
			end
			if (from < 0 and to > 0) or (from > 0 and to < 0) then
				local t = from / (from - to)
				table.insert(kept, {
					p[1] + (q[1] - p[1]) * t,
					p[2] + (q[2] - p[2]) * t,
					p[3] + (q[3] - p[3]) * t,
				})
			end
		end
		out = kept
		if #out < 3 then
			return {}
		end
	end
	return out
end

-- The area of a flat shape, how wide it is, and its middle.
local function measure(points: { Vec }): (number, number, Vec)
	local sum, middle = { 0, 0, 0 }, { 0, 0, 0 }
	local round = 0
	local a = points[1]
	for i = 1, #points do
		local p, q = points[i], points[i % #points + 1]
		middle = step(middle, p, 1 / #points)
		round += math.sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2)
		local u = { p[1] - a[1], p[2] - a[2], p[3] - a[3] }
		local v = { q[1] - a[1], q[2] - a[2], q[3] - a[3] }
		sum = step(sum, {
			u[2] * v[3] - u[3] * v[2],
			u[3] * v[1] - u[1] * v[3],
			u[1] * v[2] - u[2] * v[1],
		}, 0.5)
	end
	local area = math.sqrt(dot(sum, sum))
	return area, if round > 0 then area * 4 / round else 0, middle
end

-- Does anyone see a point just off the faces of these two?
local function seen(index: Index, at: Vec, a: Solid, b: Solid, ground: Ground?): boolean
	if ground and ground(at[1], at[2], at[3]) > at[2] + 0.02 then
		return false
	end
	local cell: { Solid } = index.grid[keyOf(at)] or {}
	for _, solid in cell do
		if solid ~= a and solid ~= b and solid.opaque and holds(solid, at) then
			return false
		end
	end
	return true
end

-- Where two solids shimmer, if they do, for each pair of faces.
local function compare(
	index: Index,
	a: Solid,
	b: Solid,
	near: number,
	ground: Ground?,
	only: number?, -- one face of `a`
	found: (clash: Clash) -> ()
)
	for k = 1, 3 do
		if a.low[k] - near > b.high[k] or b.low[k] - near > a.high[k] then
			return
		end
	end
	for i, one in a.faces do
		if only and only ~= i then
			continue
		end
		for k, two in b.faces do
			if dot(one.n, two.n) < PARALLEL then
				continue
			end
			local level = dot(two.n, two.points[1])
			if math.abs(dot(one.n, one.points[1]) - level) >= near + LEAN then
				continue
			end
			local shared = clip(one.points, two)
			if #shared < 3 then
				continue
			end
			local area, wide, middle = measure(shared)
			local above = level - dot(two.n, middle)
			local gap = math.abs(above)
			if gap >= near or area < LEAST_AREA or wide < LEAST_WIDTH then
				continue
			end
			-- looked at from just in front of the outer of the two, so the answer is the same whichever comes first
			local off = math.max(0, above) + HAIR
			local show = seen(index, step(middle, one.n, off), a, b, ground)
			for _, p in shared do
				if show then
					break
				end
				local at = {
					middle[1] + (p[1] - middle[1]) * 0.8,
					middle[2] + (p[2] - middle[2]) * 0.8,
					middle[3] + (p[3] - middle[3]) * 0.8,
				}
				show = seen(index, step(at, one.n, off), a, b, ground)
			end
			-- level tops that coincide outright count even where they are covered: what covers them may break
			if show or (gap < SAME and one.n[2] > LEVEL) then
				found({
					a = a,
					b = b,
					faceA = i,
					faceB = k,
					gap = gap,
					area = area,
					at = middle,
					n = one.n,
				})
			end
		end
	end
	if a.shape ~= "Cylinder" or b.shape ~= "Cylinder" or (only and only ~= Planes.ROUND) then
		return
	end
	local axis, wide = a.axes[1], radius(a)
	if math.abs(dot(axis, b.axes[1])) < PARALLEL or math.abs(wide - radius(b)) >= near then
		return
	end
	local away = { b.at[1] - a.at[1], b.at[2] - a.at[2], b.at[3] - a.at[3] }
	local along = dot(away, axis)
	local apart = math.sqrt(math.max(0, dot(away, away) - along * along))
	local from = math.max(-a.half[1], along - b.half[1])
	local to = math.min(a.half[1], along + b.half[1])
	if apart >= near or to - from < LEAST_WIDTH then
		return
	end
	local middle = step(a.at, axis, (from + to) / 2)
	for _, side in { a.axes[2], minus(a.axes[2]), a.axes[3], minus(a.axes[3]) } do
		if seen(index, step(middle, side, wide + near + HAIR), a, b, ground) then
			found({
				a = a,
				b = b,
				faceA = Planes.ROUND,
				faceB = Planes.ROUND,
				gap = math.abs(wide - radius(b)),
				area = (to - from) * wide * math.pi * 2,
				at = step(middle, side, wide),
				n = side,
			})
			return
		end
	end
end

-- The clashes of one solid, or of only one of its faces, with all round it.
function Planes.around(
	index: Index,
	solid: Solid,
	near: number,
	ground: Ground?,
	only: number?
): { Clash }
	local out: { Clash } = {}
	local met: { [Solid]: boolean } = { [solid] = true }
	cellsOf(solid.low, solid.high, function(place)
		local cell: { Solid } = index.grid[place] or {}
		for _, other in cell do
			if not met[other] then
				met[other] = true
				compare(index, solid, other, near, ground, only, function(clash)
					table.insert(out, clash)
				end)
			end
		end
	end)
	return out
end

-- One pair, whichever of the two was looked at first.
function Planes.same(clash: Clash): string
	local a, b = clash.a.index * 10 + clash.faceA, clash.b.index * 10 + clash.faceB
	return math.min(a, b) .. " " .. math.max(a, b)
end

-- Every clash there is: planes closer than `near` studs. `ground` is the height of the drawn land.
function Planes.clashes(index: Index, near: number, ground: Ground?): { Clash }
	local out: { Clash } = {}
	for _, solid in index.solids do
		local met: { [Solid]: boolean } = {}
		cellsOf(solid.low, solid.high, function(place)
			for _, other in index.grid[place] do
				if other.index > solid.index and not met[other] then
					met[other] = true
					compare(index, solid, other, near, ground, nil, function(clash)
						table.insert(out, clash)
					end)
				end
			end
		end)
	end
	return out
end

return Planes
