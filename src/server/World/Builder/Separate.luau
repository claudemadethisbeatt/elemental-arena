--!strict
--[[
	Takes the shimmer out of the masonry. Zones are written part by part, and pieces that meet, cross or lie in one another
	end up with faces on one plane (Planes.luau says why that flickers). Once everything stands, and the ground has been cut,
	this moves the lesser of the two faces of each such pair by a few hundredths of a stud, until no two that anybody can see
	are closer than GAP: too little to notice, enough for the depth buffer.

	It looks at parts in the order they were built and uses no chance, so every bake is the same bake.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Carve = require("./Carve")
local Kit = require("./Kit")
local LandCode = require("./LandCode")
local Pace = require("./Pace")
local Planes = require("./Planes")
local WorldShape = require(ReplicatedStorage.Shared.World.WorldShape)

local Separate = {}

Separate.GAP = 0.055 -- studs between two planes that look the same way
local PASSES = 12
local THIN = 0.55 -- a part keeps at least this share of its thickness
-- How far a face may go, in steps of GAP: the least first, and back into its own part before out of it.
local TRIES = { -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6 }

export type Result = {
	found: number,
	moved: number,
	left: number,
	lip: number, -- the most that anything one stands on went up or down
}
local STOOD_ON = 0.7 -- up vector of a face

-- The survey as Planes asks for it. The cavern's ground is its roof.
function Separate.ground(land: LandCode.Land): Planes.Ground
	return function(x, y, z)
		return if WorldShape.inCave(x, y, z) then -math.huge else Carve.surface(land, x, z)
	end
end

local UNITS = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }

-- Moves one face of a part out (or, when negative, in) by `far` studs. False when the part is too thin for it.
local function shift(part: Part, shape: string, face: number, far: number): boolean
	local size, frame = part.Size, part.CFrame
	if face == Planes.ROUND then
		if math.min(size.Y, size.Z) + far * 2 < math.min(size.Y, size.Z) * THIN then
			return false
		end
		part.Size = size + Vector3.new(0, far * 2, far * 2)
		return true
	end
	local axis, side: number
	if shape == "Wedge" then
		if face == Planes.WEDGE.slope then
			local slope = Vector3.new(0, size.Z, -size.Y).Unit
			part.CFrame = frame * CFrame.new(slope * far)
			return true
		end
		axis = if face == Planes.WEDGE.bottom then 2 elseif face == Planes.WEDGE.back then 3 else 1
		side = if face == Planes.WEDGE.bottom or face == Planes.WEDGE.left then -1 else 1
	else
		axis = (face + 1) // 2
		side = if face % 2 == 0 then 1 else -1
	end
	local unit = UNITS[axis]
	local thick = size:Dot(unit)
	if thick + far < thick * THIN then
		return false
	end
	part.Size = size + unit * far
	part.CFrame = frame * CFrame.new(unit * (side * far / 2))
	return true
end

-- Of two parts, the one whose face gives way: trim before what is stood on, then the smaller, then the later.
local function lesser(a: Planes.Solid, b: Planes.Solid): boolean
	if a.part.CanCollide ~= b.part.CanCollide then
		return not a.part.CanCollide
	end
	local bulkA = a.half[1] * a.half[2] * a.half[3]
	local bulkB = b.half[1] * b.half[2] * b.half[3]
	if math.abs(bulkA - bulkB) > 0.001 * math.max(bulkA, bulkB) then
		return bulkA < bulkB
	end
	return a.index > b.index
end

function Separate.run(root: Instance, land: LandCode.Land): Result
	local parts: { Part } = {}
	for _, item in root:GetDescendants() do
		if item:IsA("Part") then
			table.insert(parts, item)
		end
	end
	local index = Planes.index(parts)
	Pace.breathe()
	local ground = Separate.ground(land)
	local clashes = Planes.clashes(index, Separate.GAP, ground)
	local found, moved = #clashes, 0
	local shifted: { [string]: number } = {} -- of each face that is stood on
	local lip = 0

	local function clear(solid: Planes.Solid, face: number): boolean
		return #Planes.around(index, solid, Separate.GAP, ground, face) == 0
	end

	-- Puts a face where it clashes with nothing. False, with the part as it was, when there is no such place.
	local function settle(solid: Planes.Solid, face: number): boolean
		local part = solid.part
		local size, frame = part.Size, part.CFrame
		for _, try in TRIES do
			if shift(part, solid.shape, face, try * (Separate.GAP + 0.001)) then
				Planes.renew(index, solid)
				if clear(solid, face) then
					moved += 1
					local own = solid.faces[face]
					if own and part.CanCollide and own.n[2] > STOOD_ON then
						local key = solid.index .. " " .. face
						local far = (shifted[key] or 0) + try * Separate.GAP
						shifted[key] = far
						lip = math.max(lip, math.abs(far))
					end
					if math.max(part.Size.X, part.Size.Y, part.Size.Z) < Kit.SHADOW_LEAST then
						part.CastShadow = false
					end
					return true
				end
				part.Size, part.CFrame = size, frame
			end
		end
		Planes.renew(index, solid)
		return false
	end

	for _ = 1, PASSES do
		if #clashes == 0 then
			break
		end
		-- moving one face settles all its clashes, so most of the list is stale by the time it is reached
		local touched: { [Planes.Solid]: boolean } = {}
		local again: { Planes.Solid } = {}
		local before = moved
		for _, clash in clashes do
			local first, other = clash.a, clash.b
			local faceFirst, faceOther = clash.faceA, clash.faceB
			if lesser(other, first) then
				first, other = other, first
				faceFirst, faceOther = faceOther, faceFirst
			end
			for _, solid in { first, other } do
				if not touched[solid] then
					touched[solid] = true
					table.insert(again, solid)
				end
			end
			if not clear(first, faceFirst) and not settle(first, faceFirst) then
				if not clear(other, faceOther) then
					settle(other, faceOther)
				end
			end
		end
		Pace.breathe()
		-- only what was moved, or could not be, can clash now
		clashes = {}
		local known: { [string]: boolean } = {}
		for _, solid in again do
			for _, clash in Planes.around(index, solid, Separate.GAP, ground) do
				local key = Planes.same(clash)
				if not known[key] then
					known[key] = true
					table.insert(clashes, clash)
				end
			end
		end
		if moved == before then
			break
		end
	end
	return { found = found, moved = moved, left = #clashes, lip = lip }
end

return Separate
