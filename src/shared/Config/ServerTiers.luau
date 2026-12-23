--!strict
--[[
	Level brackets for separate servers (PROVISIONAL design). A player belongs in the tier that covers
	their level; src/shared/ServerGate.luau decides, src/server/ServerGateService.luau enforces.

	PLUG IN REAL PLACE IDS HERE: `placeId` is 0 until a human publishes one Roblox place per tier and
	reports its PlaceId (AGENTS.md: never invent IDs). With 0:
	  - a live server cannot tell which tier it is, so the gate stays OFF and logs one line;
	  - nobody can be teleported to that tier.
	Set all three before enabling the gate for real, and publish every tier as its own place of the same
	experience (TeleportService only moves players between places of one universe).
]]

local PlayerLevel = require("../PlayerLevel")

export type Tier = {
	id: string,
	name: string,
	minLevel: number,
	maxLevel: number,
	placeId: number, -- 0 = not configured yet
}

local Tiers: { Tier } = {
	{ id = "Novice", name = "Novice", minLevel = 1, maxLevel = 99, placeId = 0 },
	{ id = "Sky", name = "Sky", minLevel = 100, maxLevel = 249, placeId = 0 },
	{ id = "Domain", name = "Domain", minLevel = 250, maxLevel = PlayerLevel.MAX, placeId = 0 },
}

for _, tier in Tiers do
	table.freeze(tier)
end

return table.freeze(Tiers)
