--!strict
--[[
	Where an ability's effect is and who it reaches, pure. An ability travels a straight line from where it
	was launched. The line is cut into equal slices; each slice is checked once, when the far end of it
	arrives, so the server never steps a projectile per frame. A Projectile stops at the nearest fighter
	in the first slice that has one; a Wave reaches every fighter it passes, once. A Strike does not travel: its one
	slice is the whole reach, checked at the moment it lands, and it reaches everyone in it. Positions are read when a
	slice is checked, so a fighter who has left the lane by then is missed: that is what a dodge is.
	Flat (x, z) geometry plus a height limit; nothing here knows Roblox.
]]

export type Vec = { x: number, y: number, z: number }

export type Target = { id: number, position: Vec, alive: boolean }

export type Slice = {
	fromStuds: number,
	toStuds: number,
	-- Seconds after launch at which the far end of the slice arrives: the moment to check it.
	afterSeconds: number,
}

export type Body = { widthStuds: number, bodyRadiusStuds: number, heightStuds: number }

local AbilitySweep = {}

-- The checks for an effect that travels `rangeStuds` (already cut short by any wall) at `speed`.
-- Empty when there is nothing to travel.
function AbilitySweep.plan(rangeStuds: number, speed: number, slices: number): { Slice }
	local plan: { Slice } = {}
	if not (rangeStuds > 0 and rangeStuds < math.huge and speed > 0 and slices >= 1) then
		return plan
	end
	for i = 1, slices do
		local from, to = rangeStuds * (i - 1) / slices, rangeStuds * i / slices
		table.insert(plan, { fromStuds = from, toStuds = to, afterSeconds = to / speed })
	end
	return plan
end

-- The one check of a Strike that reaches `rangeStuds` (already cut short by any wall): all of it, at once.
-- Empty when there is nothing to reach.
function AbilitySweep.strike(rangeStuds: number): { Slice }
	if not (rangeStuds > 0 and rangeStuds < math.huge) then
		return {}
	end
	return { { fromStuds = 0, toStuds = rangeStuds, afterSeconds = 0 } }
end

-- Who `slice` reaches, in order along the path. `origin` and `direction` (a unit vector, flat) are where it
-- was launched. `hit` holds those it reached already (a Wave reaches each fighter once); `ignore` is the
-- launcher. A Projectile returns at most the nearest.
function AbilitySweep.pick(
	shape: "Projectile" | "Wave" | "Strike",
	origin: Vec,
	direction: Vec,
	slice: Slice,
	body: Body,
	targets: { Target },
	hit: { [number]: boolean },
	ignore: number
): { number }
	local found: { { id: number, along: number } } = {}
	local reach = body.widthStuds / 2 + body.bodyRadiusStuds
	for _, target in targets do
		local p = target.position
		local dx, dz = p.x - origin.x, p.z - origin.z
		local along = dx * direction.x + dz * direction.z
		local across = math.abs(dx * direction.z - dz * direction.x)
		if
			target.alive
			and target.id ~= ignore
			and not hit[target.id]
			and along >= slice.fromStuds
			and along <= slice.toStuds
			and across <= reach
			and math.abs(p.y - origin.y) <= body.heightStuds
			and dx == dx
			and dz == dz
		then
			table.insert(found, { id = target.id, along = along })
		end
	end
	-- Nearest first; equal distance goes to the lower id, so the answer never depends on list order.
	table.sort(found, function(a, b)
		if a.along ~= b.along then
			return a.along < b.along
		end
		return a.id < b.id
	end)
	local ids: { number } = {}
	for _, entry in found do
		table.insert(ids, entry.id)
		if shape == "Projectile" then
			break
		end
	end
	return ids
end

return AbilitySweep
