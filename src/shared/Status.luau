--!strict
--[[
	A fighter's elemental statuses (Burning, Soaked...): a set of kind -> the moment it ends. Pure; time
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

-- When the status ends, or nil when it was never applied or was used up. It may already be past.
function Status.endsAt(set: Set, kind: string): number?
	return set[kind]
end

function Status.isActive(set: Set, kind: string, now: number): boolean
	local endsAt = set[kind]
	return endsAt ~= nil and endsAt > now
end

-- Removes the status; true when it was active. An expired entry is removed too, and is not "active".
function Status.consume(set: Set, kind: string, now: number): boolean
	local active = Status.isActive(set, kind, now)
	set[kind] = nil
	return active
end

-- Drops what has ended by `now`, so the set holds only what is still running.
function Status.expire(set: Set, now: number)
	for kind, endsAt in set do
		if endsAt <= now then
			set[kind] = nil
		end
	end
end

-- The soonest end moment, or nil when nothing runs: what the one timer must wake for.
function Status.nextEndAt(set: Set): number?
	local soonest: number? = nil
	for _, endsAt in set do
		if soonest == nil or endsAt < soonest then
			soonest = endsAt
		end
	end
	return soonest
end

function Status.clear(set: Set)
	table.clear(set)
end

return Status
