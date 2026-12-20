--!strict
--[[
	Whether a new Steam cloud appears, pure. The order is fixed (Provisional, T1.0 decision sheet row 8):
	1. dedupe: the same owner's cloud started within `dedupeSeconds` and `dedupeRadiusStuds` (and
	   `refreshHeightStuds` up or down) -> ignore;
	2. refresh: any cloud within `refreshRadiusStuds` (flat) and `refreshHeightStuds` -> restart it,
	   even when the server is full;
	3. per-owner cap: the owner already has `maxPerOwner` clouds -> the owner's oldest goes, a new one appears;
	4. global cap: `maxActive` clouds exist -> refuse.
	The server applies the decision; this only decides. Every number comes from Config/Reactions.
]]

export type Zone = {
	id: number,
	owner: number, -- the UserId of whoever caused it
	x: number,
	y: number,
	z: number,
	startedAt: number, -- when it appeared or was last refreshed
}

export type Candidate = { owner: number, x: number, y: number, z: number }

export type Config = {
	dedupeSeconds: number,
	dedupeRadiusStuds: number,
	refreshRadiusStuds: number,
	refreshHeightStuds: number,
	maxPerOwner: number,
	maxActive: number,
}

export type Decision = {
	kind: "ignore" | "refresh" | "create" | "refuse",
	zoneId: number?, -- refresh: the cloud to restart
	evictId: number?, -- create: the owner's oldest cloud to remove first
}

local SteamRules = {}

local function flatDistance(zone: Zone, c: Candidate): number
	local dx, dz = zone.x - c.x, zone.z - c.z
	return math.sqrt(dx * dx + dz * dz)
end

function SteamRules.admit(
	zones: { Zone },
	candidate: Candidate,
	now: number,
	config: Config
): Decision
	for _, zone in zones do
		if
			zone.owner == candidate.owner
			and now - zone.startedAt < config.dedupeSeconds
			and flatDistance(zone, candidate) <= config.dedupeRadiusStuds
			and math.abs(zone.y - candidate.y) <= config.refreshHeightStuds
		then
			return { kind = "ignore" }
		end
	end

	-- The nearest in range, so the result does not depend on the order of `zones`.
	local nearest: Zone? = nil
	local nearestDistance = math.huge
	for _, zone in zones do
		local distance = flatDistance(zone, candidate)
		if
			distance <= config.refreshRadiusStuds
			and math.abs(zone.y - candidate.y) <= config.refreshHeightStuds
			and (
				distance < nearestDistance
				or (distance == nearestDistance and nearest ~= nil and zone.id < nearest.id)
			)
		then
			nearest, nearestDistance = zone, distance
		end
	end
	if nearest then
		return { kind = "refresh", zoneId = nearest.id }
	end

	local owned, oldest = 0, nil :: Zone?
	for _, zone in zones do
		if zone.owner == candidate.owner then
			owned += 1
			if
				oldest == nil
				or zone.startedAt < oldest.startedAt
				or (zone.startedAt == oldest.startedAt and zone.id < oldest.id)
			then
				oldest = zone
			end
		end
	end
	if owned >= config.maxPerOwner and oldest then
		return { kind = "create", evictId = oldest.id } -- one leaves, one arrives: the total stays
	end

	if #zones >= config.maxActive then
		return { kind = "refuse" }
	end
	return { kind = "create" }
end

return SteamRules
