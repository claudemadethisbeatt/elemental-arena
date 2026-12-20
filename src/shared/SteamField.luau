--!strict
--[[
	The Steam clouds that exist, pure: when one appears, refreshes, ticks and ends. SteamRules decides whether a
	new cloud appears; this applies the decision and keeps the clock. A cloud ticks every `tickSeconds` from the
	moment it appears, the last tick landing on its end (5 s at 0.5 s: ten ticks), and a refresh restarts the
	duration but not the tick rhythm. One cloud never slows or hurts by itself twice: the server asks `inside`
	once per tick for each fighter. Time is a parameter and every number comes from Config/Reactions.
]]

local SteamRules = require("./SteamRules")

export type Zone = SteamRules.Zone & { nextTickAt: number }

export type Field = { zones: { Zone }, nextId: number }

export type Config = SteamRules.Config & {
	durationSeconds: number,
	tickSeconds: number,
	radiusStuds: number,
}

-- Tick moments are summed from the start, so the last one can land a hair past the end.
local SLACK_SECONDS = 1e-6

local SteamField = {}

function SteamField.new(): Field
	return { zones = {}, nextId = 1 }
end

local function indexOf(field: Field, id: number): number?
	for index, zone in field.zones do
		if zone.id == id then
			return index
		end
	end
	return nil
end

-- A reaction happened at (x, y, z) because of `owner`. Applies SteamRules' decision and returns it.
function SteamField.admit(
	field: Field,
	owner: number,
	x: number,
	y: number,
	z: number,
	now: number,
	config: Config
): SteamRules.Decision
	local decision =
		SteamRules.admit(field.zones, { owner = owner, x = x, y = y, z = z }, now, config)
	if decision.kind == "refresh" and decision.zoneId then
		local index = indexOf(field, decision.zoneId)
		if index then
			field.zones[index].startedAt = now
		end
	elseif decision.kind == "create" then
		if decision.evictId then
			local index = indexOf(field, decision.evictId)
			if index then
				table.remove(field.zones, index)
			end
		end
		table.insert(field.zones, {
			id = field.nextId,
			owner = owner,
			x = x,
			y = y,
			z = z,
			startedAt = now,
			nextTickAt = now + config.tickSeconds,
		})
		field.nextId += 1
	end
	return decision
end

local function endsAt(zone: Zone, config: Config): number
	return zone.startedAt + config.durationSeconds
end

-- When the cloud's next tick or its end is due: whichever comes first.
local function eventAt(zone: Zone, config: Config): (number, boolean)
	local ends = endsAt(zone, config)
	if zone.nextTickAt <= ends + SLACK_SECONDS then
		return zone.nextTickAt, true
	end
	return ends, false
end

function SteamField.nextEventAt(field: Field, config: Config): number?
	local soonest: number? = nil
	for _, zone in field.zones do
		local at = eventAt(zone, config)
		if soonest == nil or at < soonest then
			soonest = at
		end
	end
	return soonest
end

-- Run every tick and end due by `now`, in time order (equal moments: lower id first). `onTick(zone, at)` is
-- called for each tick, `onEnd(zone, at)` for each cloud that ends; neither may change the field. Returns
-- whether anything ran.
function SteamField.advance(
	field: Field,
	config: Config,
	now: number,
	onTick: (zone: Zone, at: number) -> (),
	onEnd: ((zone: Zone, at: number) -> ())?
): boolean
	local ran = false
	while true do
		local next: Zone? = nil
		local nextAt, nextIsTick = math.huge, false
		for _, zone in field.zones do
			local at, isTick = eventAt(zone, config)
			if
				at <= now and (at < nextAt or (at == nextAt and next ~= nil and zone.id < next.id))
			then
				next, nextAt, nextIsTick = zone, at, isTick
			end
		end
		if next == nil then
			return ran
		end
		ran = true
		if nextIsTick then
			onTick(next, nextAt)
			next.nextTickAt += config.tickSeconds
		else
			local index = indexOf(field, next.id)
			if index then
				table.remove(field.zones, index)
			end
			if onEnd then
				onEnd(next, nextAt)
			end
		end
	end
end

-- The owner left: every cloud of theirs goes at once. Returns the ids that went.
function SteamField.removeOwner(field: Field, owner: number): { number }
	local kept: { Zone } = {}
	local removed: { number } = {}
	for _, zone in field.zones do
		if zone.owner ~= owner then
			table.insert(kept, zone)
		else
			table.insert(removed, zone.id)
		end
	end
	field.zones = kept
	return removed
end

-- Is a body at (x, y, z) in the cloud: within radiusStuds flat and `heightStuds` up or down.
function SteamField.inside(
	zone: Zone,
	x: number,
	y: number,
	z: number,
	config: Config,
	heightStuds: number
): boolean
	local dx, dz = x - zone.x, z - zone.z
	return dx * dx + dz * dz <= config.radiusStuds * config.radiusStuds
		and math.abs(y - zone.y) <= heightStuds
end

-- Is the body in any cloud of the field.
function SteamField.anyInside(
	field: Field,
	x: number,
	y: number,
	z: number,
	config: Config,
	heightStuds: number
): boolean
	for _, zone in field.zones do
		if SteamField.inside(zone, x, y, z, config, heightStuds) then
			return true
		end
	end
	return false
end

return SteamField
