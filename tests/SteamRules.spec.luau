--!strict
local SteamRules = require("../src/shared/SteamRules")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local CONFIG: SteamRules.Config = {
	dedupeSeconds = 1,
	dedupeRadiusStuds = 4,
	refreshRadiusStuds = 6,
	refreshHeightStuds = 6,
	maxPerOwner = 2,
	maxActive = 8,
}

local function zone(
	id: number,
	owner: number,
	x: number,
	z: number,
	startedAt: number,
	y: number?
): SteamRules.Zone
	return { id = id, owner = owner, x = x, y = y or 0, z = z, startedAt = startedAt }
end

local function at(owner: number, x: number, z: number, y: number?): SteamRules.Candidate
	return { owner = owner, x = x, y = y or 0, z = z }
end

suite["an empty server creates"] = function()
	local d = SteamRules.admit({}, at(1, 0, 0), 0, CONFIG)
	TestKit.equal(d.kind, "create", "kind")
	TestKit.equal(d.evictId, nil, "nothing to evict")
end

suite["step 1: the same owner within 4 studs and 1 s is ignored"] = function()
	local zones = { zone(1, 7, 0, 0, 10) }
	TestKit.equal(SteamRules.admit(zones, at(7, 4, 0), 10.5, CONFIG).kind, "ignore", "inside")
	TestKit.equal(
		SteamRules.admit(zones, at(7, 4, 0), 10.999, CONFIG).kind,
		"ignore",
		"just inside the second"
	)
end

suite["step 1 edges: 1 s over, beyond 4 studs, another owner"] = function()
	local zones = { zone(1, 7, 0, 0, 10) }
	TestKit.equal(
		SteamRules.admit(zones, at(7, 4, 0), 11, CONFIG).kind,
		"refresh",
		"after the second: refresh"
	)
	TestKit.equal(
		SteamRules.admit(zones, at(7, 4.01, 0), 10.5, CONFIG).kind,
		"refresh",
		"beyond 4 studs: refresh"
	)
	TestKit.equal(
		SteamRules.admit(zones, at(8, 1, 0), 10.5, CONFIG).kind,
		"refresh",
		"another owner is not deduped"
	)
end

suite["step 2: within 6 studs restarts the cloud, at 6.01 does not"] = function()
	local zones = { zone(3, 7, 0, 0, 0) }
	local d = SteamRules.admit(zones, at(8, 6, 0), 5, CONFIG)
	TestKit.equal(d.kind, "refresh", "at 6")
	TestKit.equal(d.zoneId, 3, "which cloud")
	TestKit.equal(SteamRules.admit(zones, at(8, 6.01, 0), 5, CONFIG).kind, "create", "beyond 6")
end

suite["step 2 uses flat distance and a height limit"] = function()
	local zones = { zone(1, 7, 0, 0, 0) }
	TestKit.equal(
		SteamRules.admit(zones, at(8, 3, 4, 6), 5, CONFIG).kind,
		"refresh",
		"5 flat, 6 up"
	)
	TestKit.equal(SteamRules.admit(zones, at(8, 0, 1, 6.5), 5, CONFIG).kind, "create", "too high")
	TestKit.equal(
		SteamRules.admit(zones, at(8, 4, 4, 0), 5, CONFIG).kind,
		"refresh",
		"5.66 flat is in range"
	)
	TestKit.equal(
		SteamRules.admit(zones, at(8, 5, 4, 0), 5, CONFIG).kind,
		"create",
		"6.40 flat is out"
	)
end

suite["step 2 picks the nearest cloud, whatever the list order"] = function()
	local near, far = zone(2, 7, 2, 0, 0), zone(1, 7, 5, 0, 0)
	TestKit.equal(SteamRules.admit({ far, near }, at(8, 0, 0), 5, CONFIG).zoneId, 2, "far first")
	TestKit.equal(SteamRules.admit({ near, far }, at(8, 0, 0), 5, CONFIG).zoneId, 2, "near first")
	local a, b = zone(5, 7, 3, 0, 0), zone(4, 7, -3, 0, 0)
	TestKit.equal(
		SteamRules.admit({ a, b }, at(8, 0, 0), 5, CONFIG).zoneId,
		4,
		"a tie goes to the lower id"
	)
end

suite["step 3: the owner's third cloud evicts the owner's oldest"] = function()
	local zones = { zone(1, 7, 100, 0, 5), zone(2, 7, 200, 0, 1), zone(3, 8, 300, 0, 0) }
	local d = SteamRules.admit(zones, at(7, 0, 300), 20, CONFIG)
	TestKit.equal(d.kind, "create", "kind")
	TestKit.equal(d.evictId, 2, "the oldest of the owner, not of everyone")
end

suite["step 3 beats step 4: evicting makes room even when the server is full"] = function()
	local zones: { SteamRules.Zone } = { zone(1, 7, 0, 0, 1), zone(2, 7, 100, 0, 2) }
	for i = 3, 8 do
		table.insert(zones, zone(i, 8 + i, i * 100, 500, 3))
	end
	TestKit.equal(#zones, 8, "full")
	local d = SteamRules.admit(zones, at(7, -300, 0), 20, CONFIG)
	TestKit.equal(d.kind, "create", "kind")
	TestKit.equal(d.evictId, 1, "oldest of the owner")
end

suite["step 4: a full server refuses a new owner far from every cloud"] = function()
	local zones: { SteamRules.Zone } = {}
	for i = 1, 8 do
		table.insert(zones, zone(i, i, i * 100, 0, 0))
	end
	TestKit.equal(SteamRules.admit(zones, at(99, 0, 500), 5, CONFIG).kind, "refuse", "refused at 8")
	zones[8] = nil
	TestKit.equal(SteamRules.admit(zones, at(99, 0, 500), 5, CONFIG).kind, "create", "room at 7")
end

suite["step 2 still works when the server is full"] = function()
	local zones: { SteamRules.Zone } = {}
	for i = 1, 8 do
		table.insert(zones, zone(i, i, i * 100, 0, 0))
	end
	local d = SteamRules.admit(zones, at(99, 205, 0), 5, CONFIG)
	TestKit.equal(d.kind, "refresh", "refresh at the cap")
	TestKit.equal(d.zoneId, 2, "the cloud at x = 200")
end

suite["dedupe comes before refresh, so a repeat is not an extension"] = function()
	local zones = { zone(1, 7, 0, 0, 10) }
	TestKit.equal(
		SteamRules.admit(zones, at(7, 0, 0), 10.2, CONFIG).kind,
		"ignore",
		"same spot, same owner"
	)
end

return suite
