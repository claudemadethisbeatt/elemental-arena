--!strict
--[[
	When a quiet place answers (Config/Discoveries), pure: somebody stands in it, in peace, and does not move for as long as
	it asks. The server decides with this what is earned; the client uses the same to show that something is about to happen.
]]

local Discoveries = require("./Config/Discoveries")

export type Seen = {
	x: number,
	z: number,
	feet: number, -- the height of the soles
	classId: string?,
	peaceful: boolean,
}
export type Memory =
	{ place: Discoveries.Place?, since: number, x: number, z: number, told: boolean }

local DiscoveryRules = {}

DiscoveryRules.STILL = 1.2 -- studs one may sway and still stand still

function DiscoveryRules.new(): Memory
	return { place = nil, since = 0, x = 0, z = 0, told = false }
end

function DiscoveryRules.at(seen: Seen): Discoveries.Place?
	for _, place in Discoveries.PLACES do
		local dx, dz = seen.x - place.x, seen.z - place.z
		if
			dx * dx + dz * dz < place.radius * place.radius
			and math.abs(seen.feet - place.y) < place.height
			and (place.classId == nil or place.classId == seen.classId)
		then
			return place
		end
	end
	return nil
end

-- One look. Returns the place that answers now, once for each time somebody comes to rest there. Mutates `memory`.
function DiscoveryRules.step(memory: Memory, seen: Seen, now: number): Discoveries.Place?
	local place = if seen.peaceful then DiscoveryRules.at(seen) else nil
	local dx, dz = seen.x - memory.x, seen.z - memory.z
	local moved = dx * dx + dz * dz > DiscoveryRules.STILL ^ 2
	if place ~= memory.place or moved then
		memory.place, memory.since, memory.told = place, now, false
		memory.x, memory.z = seen.x, seen.z
		return nil
	end
	if place and not memory.told and now - memory.since >= place.seconds then
		memory.told = true
		return place
	end
	return nil
end

-- How far it has come, 0 to 1.
function DiscoveryRules.share(memory: Memory, now: number): number
	local place = memory.place
	return if place then math.clamp((now - memory.since) / place.seconds, 0, 1) else 0
end

return table.freeze(DiscoveryRules)
