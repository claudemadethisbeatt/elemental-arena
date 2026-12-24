--!strict
--[[
	A fighter's elemental statuses (Burning, Shocked...): a set of kind -> the moment it ends. Pure; time
	is always a parameter, so the same code runs in Lune and on the server. A status refreshes, never
	stacks. A status is active strictly before its end moment, so it is already gone at that moment.
	The kinds and their durations are data (Config/Statuses); this module knows neither.
]]

export type Set = { [string]: number } -- kind -> the end moment

local Status = {}

function Status.new(): Set
	return {}
end

-- Starts the status, or restarts it for the full `seconds` (a refresh, not a stack).
function Status.apply(set: Set, kind: string, now: number, seconds: number)
	assert(seconds > 0 and seconds < math.huge, "a status needs a positive finite duration")
	set[kind] = now + seconds
end

-- When the status ends, or nil when it was never applied. It may already be past.
function Status.endsAt(set: Set, kind: string): number?
	return set[kind]
end

function Status.isActive(set: Set, kind: string, now: number): boolean
	local endsAt = set[kind]
	return endsAt ~= nil and endsAt > now
end

return Status
