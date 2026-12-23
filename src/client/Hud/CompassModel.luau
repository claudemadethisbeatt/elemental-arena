--!strict
--[[
	Where each mark sits on the compass bar, pure. No map: only bearings. A found shrine always shows, one not found yet
	shows as an unnamed hint when it is near and no secret, an unopened chest glints from close by, and the arena is
	always there. Distances are in studs; the bar spans FIELD degrees with the camera's heading in the middle.
]]

export type Place = {
	id: string,
	kind: "Shrine" | "Unknown" | "Treasure" | "Arena" | "Cardinal",
	x: number,
	z: number,
	title: string,
}

export type Mark = {
	id: string,
	kind: string,
	title: string,
	offset: number, -- -1 at the bar's left end, 1 at its right
	alpha: number, -- 1 shown in full, fading toward the ends
	distance: number, -- 0 for a compass point
}

local CompassModel = {}

CompassModel.FIELD = 150 -- degrees the bar covers
CompassModel.HINT_RADIUS = 240 -- an undiscovered shrine shows from this near

local POINTS: { { name: string, x: number, z: number } } = {
	{ name = "N", x = 0, z = -1 },
	{ name = "E", x = 1, z = 0 },
	{ name = "S", x = 0, z = 1 },
	{ name = "W", x = -1, z = 0 },
}

-- The signed angle in degrees from the heading (lookX, lookZ) to (dx, dz); positive is to the right. Roblox looks down
-- -Z with +X on the right.
function CompassModel.bearing(lookX: number, lookZ: number, dx: number, dz: number): number
	local heading = math.atan2(lookX, -lookZ)
	local toward = math.atan2(dx, -dz)
	local turn = math.deg(toward - heading)
	return (turn + 180) % 360 - 180
end

local function place(bearing: number): (number, number)
	local offset = bearing / (CompassModel.FIELD / 2)
	local edge = math.abs(offset)
	return offset, if edge >= 1 then 0 else math.clamp((1 - edge) / 0.22, 0, 1)
end

function CompassModel.marks(
	places: { Place },
	x: number,
	z: number,
	lookX: number,
	lookZ: number,
	near: (place: Place, distance: number) -> boolean
): { Mark }
	local out: { Mark } = {}
	if lookX == 0 and lookZ == 0 then
		return out
	end
	for _, point in POINTS do
		local offset, alpha = place(CompassModel.bearing(lookX, lookZ, point.x, point.z))
		if alpha > 0 then
			table.insert(out, {
				id = point.name,
				kind = "Cardinal",
				title = point.name,
				offset = offset,
				alpha = alpha,
				distance = 0,
			})
		end
	end
	for _, spot in places do
		local dx, dz = spot.x - x, spot.z - z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance > 1 and near(spot, distance) then
			local offset, alpha = place(CompassModel.bearing(lookX, lookZ, dx, dz))
			if alpha > 0 then
				table.insert(out, {
					id = spot.id,
					kind = spot.kind :: string,
					title = spot.title,
					offset = offset,
					alpha = alpha,
					distance = distance,
				})
			end
		end
	end
	-- far marks first, so a near one is drawn over them
	table.sort(out, function(a, b)
		if (a.distance == 0) ~= (b.distance == 0) then
			return a.distance == 0
		end
		return a.distance > b.distance
	end)
	return out
end

return table.freeze(CompassModel)
