--!strict
--[[
	Pure level-gate decisions. No Roblox: the server service asks, this answers.

	Strict rule: a player above a server's maxLevel may not stay in it (they belong higher), and a
	player below its minLevel may not enter it (they would be one-shot by its players). Both bounds
	are enforced; the third result names the tier the player belongs in.
]]

local PlayerLevel = require("./PlayerLevel")
local ServerTiers = require("./Config/ServerTiers")

export type Tier = ServerTiers.Tier

local ServerGate = {}

function ServerGate.tierById(id: unknown): Tier?
	for _, tier in ServerTiers do
		if tier.id == id then
			return tier
		end
	end
	return nil
end

-- Bad levels are level 1 (PlayerLevel.clamp), so there is always an answer.
function ServerGate.tierForLevel(level: unknown): Tier
	local l = PlayerLevel.clamp(level)
	for _, tier in ServerTiers do
		if l >= tier.minLevel and l <= tier.maxLevel then
			return tier
		end
	end
	return ServerTiers[1] -- unreachable while Config tests pass: the tiers cover 1..MAX
end

-- Only configured places count: placeId 0 never matches anything.
function ServerGate.tierForPlaceId(placeId: unknown): Tier?
	if type(placeId) ~= "number" or placeId <= 0 then
		return nil
	end
	for _, tier in ServerTiers do
		if tier.placeId == placeId then
			return tier
		end
	end
	return nil
end

-- (allowed, reason, tier the player belongs in)
function ServerGate.canJoinServer(level: unknown, serverTierId: unknown): (boolean, string, string)
	local l = PlayerLevel.clamp(level)
	local target = ServerGate.tierForLevel(l)
	local server = ServerGate.tierById(serverTierId)
	if server == nil then
		return false, "unknown server tier " .. tostring(serverTierId), target.id
	end
	if l > server.maxLevel then
		return false,
			string.format(
				"level %d is above the %s server (%d-%d); you belong in %s",
				l,
				server.name,
				server.minLevel,
				server.maxLevel,
				target.name
			),
			target.id
	elseif l < server.minLevel then
		return false,
			string.format(
				"level %d is below the %s server (%d-%d); you belong in %s",
				l,
				server.name,
				server.minLevel,
				server.maxLevel,
				target.name
			),
			target.id
	end
	return true, "ok", server.id
end

return ServerGate
