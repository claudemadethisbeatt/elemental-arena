--!strict
local Reactions = require("../src/shared/Config/Reactions")
local SteamField = require("../src/shared/SteamField")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local CONFIG = Reactions.Steam

local function ticks(field: SteamField.Field, now: number): { string }
	local seen: { string } = {}
	SteamField.advance(field, CONFIG, now, function(zone, at)
		table.insert(seen, string.format("%d@%.2f", zone.id, at))
	end)
	return seen
end

suite["a created cloud lives its duration and ticks ten times, the last on its end"] = function()
	local field = SteamField.new()
	TestKit.equal(SteamField.admit(field, 1, 0, 0, 0, 10, CONFIG).kind, "create", "created")
	TestKit.equal(SteamField.nextEventAt(field, CONFIG), 10.5, "first tick")
	local seen = ticks(field, 14.99)
	TestKit.equal(#seen, 9, "nine ticks before the end")
	TestKit.equal(#field.zones, 1, "still there")
	seen = ticks(field, 15)
	TestKit.equal(#seen, 1, "the tenth tick lands on the end")
	TestKit.equal(seen[1], "1@15.00", "which one")
	TestKit.equal(#field.zones, 0, "gone after the end")
	TestKit.equal(SteamField.nextEventAt(field, CONFIG), nil, "nothing due")
end

suite["a tick sum that lands a hair past the end still counts"] = function()
	local field = SteamField.new()
	SteamField.admit(field, 1, 0, 0, 0, 0.1, CONFIG)
	local count = 0
	SteamField.advance(field, CONFIG, 100, function()
		count += 1
	end)
	TestKit.equal(count, 10, "ten ticks from a start that is not a round number")
end

suite["a late advance runs every tick in order, then removes the cloud"] = function()
	local field = SteamField.new()
	SteamField.admit(field, 1, 0, 0, 0, 0, CONFIG)
	local seen = ticks(field, 60)
	TestKit.equal(#seen, 10, "all ten")
	TestKit.equal(seen[1], "1@0.50", "first")
	TestKit.equal(seen[10], "1@5.00", "last")
	TestKit.equal(#field.zones, 0, "removed")
end

suite["a refresh restarts the duration and keeps the tick rhythm"] = function()
	local field = SteamField.new()
	SteamField.admit(field, 1, 0, 0, 0, 0, CONFIG)
	ticks(field, 3.2) -- ticks at 0.5 to 3.0
	local decision = SteamField.admit(field, 2, 3, 0, 0, 3.2, CONFIG)
	TestKit.equal(decision.kind, "refresh", "another owner's hit nearby refreshes")
	TestKit.equal(field.zones[1].startedAt, 3.2, "restarted")
	TestKit.equal(field.zones[1].owner, 1, "the owner is unchanged")
	local seen = ticks(field, 3.6)
	TestKit.equal(seen[1], "1@3.50", "the next tick is where it would have been")
	seen = ticks(field, 8.1)
	TestKit.equal(seen[#seen], "1@8.00", "the last tick is within the new duration (3.2 + 5 = 8.2)")
	TestKit.equal(#field.zones, 1, "ends at 8.2, not yet at 8.1")
	ticks(field, 8.2)
	TestKit.equal(#field.zones, 0, "gone at 8.2")
end

suite["dedupe, the per-owner cap and the global cap come from SteamRules"] = function()
	local field = SteamField.new()
	TestKit.equal(SteamField.admit(field, 1, 0, 0, 0, 0, CONFIG).kind, "create", "first")
	TestKit.equal(SteamField.admit(field, 1, 1, 0, 0, 0.5, CONFIG).kind, "ignore", "dedupe")
	TestKit.equal(
		SteamField.admit(field, 1, 20, 0, 0, 1, CONFIG).kind,
		"create",
		"second of the owner"
	)
	TestKit.equal(#field.zones, 2, "two")
	local decision = SteamField.admit(field, 1, 40, 0, 0, 2, CONFIG)
	TestKit.equal(decision.kind, "create", "a third evicts the owner's oldest")
	TestKit.equal(#field.zones, 2, "still two")
	TestKit.equal(field.zones[1].x, 20, "the oldest (x = 0) went")
	for i = 1, 6 do
		SteamField.admit(field, 10 + i, 100 + i * 30, 0, 0, 2, CONFIG)
	end
	TestKit.equal(#field.zones, CONFIG.maxActive, "full")
	TestKit.equal(
		SteamField.admit(field, 99, 500, 0, 0, 2, CONFIG).kind,
		"refuse",
		"refused at the cap"
	)
	TestKit.equal(#field.zones, CONFIG.maxActive, "unchanged")
end

suite["advance tells when a cloud ends, and the ticks come first"] = function()
	local field = SteamField.new()
	SteamField.admit(field, 1, 0, 0, 0, 0, CONFIG)
	local log: { string } = {}
	SteamField.advance(field, CONFIG, 9, function(zone, at)
		table.insert(log, string.format("tick%d@%.1f", zone.id, at))
	end, function(zone, at)
		table.insert(log, string.format("end%d@%.1f", zone.id, at))
	end)
	TestKit.equal(#log, 11, "ten ticks and one end")
	TestKit.equal(log[10], "tick1@5.0", "last tick")
	TestKit.equal(log[11], "end1@5.0", "then the end, on the same moment")
end

suite["ids are never reused"] = function()
	local field = SteamField.new()
	SteamField.admit(field, 1, 0, 0, 0, 0, CONFIG)
	ticks(field, 6)
	SteamField.admit(field, 1, 0, 0, 0, 6, CONFIG)
	TestKit.equal(field.zones[1].id, 2, "a new cloud gets a new id")
end

suite["removeOwner removes only that owner's clouds"] = function()
	local field = SteamField.new()
	SteamField.admit(field, 1, 0, 0, 0, 0, CONFIG)
	SteamField.admit(field, 2, 50, 0, 0, 0, CONFIG)
	SteamField.admit(field, 1, 100, 0, 0, 0, CONFIG)
	local removed = SteamField.removeOwner(field, 1)
	TestKit.equal(table.concat(removed, ","), "1,3", "their ids")
	TestKit.equal(#field.zones, 1, "one left")
	TestKit.equal(field.zones[1].owner, 2, "the other owner's")
	TestKit.equal(#SteamField.removeOwner(field, 1), 0, "nothing to remove twice")
end

suite["inside is a flat circle with a height limit, edge included"] = function()
	local field = SteamField.new()
	SteamField.admit(field, 1, 0, 10, 0, 0, CONFIG)
	local zone = field.zones[1]
	TestKit.truthy(SteamField.inside(zone, 8, 10, 0, CONFIG, 5), "on the edge")
	TestKit.falsy(SteamField.inside(zone, 8.01, 10, 0, CONFIG, 5), "just outside")
	TestKit.truthy(SteamField.inside(zone, 5.6, 10, 5.6, CONFIG, 5), "diagonal inside (7.9)")
	TestKit.falsy(SteamField.inside(zone, 6, 10, 6, CONFIG, 5), "diagonal outside (8.49)")
	TestKit.truthy(SteamField.inside(zone, 0, 15, 0, CONFIG, 5), "5 up")
	TestKit.falsy(SteamField.inside(zone, 0, 15.1, 0, CONFIG, 5), "too high")
	TestKit.falsy(SteamField.inside(zone, 0, 4.9, 0, CONFIG, 5), "too low")
	TestKit.truthy(SteamField.anyInside(field, 1, 10, 1, CONFIG, 5), "in some cloud")
	TestKit.falsy(SteamField.anyInside(field, 30, 10, 0, CONFIG, 5), "in none")
end

suite["clouds tick in time order across the field, equal moments lower id first"] = function()
	local field = SteamField.new()
	SteamField.admit(field, 1, 0, 0, 0, 0, CONFIG)
	SteamField.admit(field, 2, 50, 0, 0, 0.25, CONFIG)
	local seen = ticks(field, 1.3)
	TestKit.equal(table.concat(seen, ","), "1@0.50,2@0.75,1@1.00,2@1.25", "interleaved by time")
	SteamField.admit(field, 3, 100, 0, 0, 1.3, CONFIG)
	local tied = SteamField.new()
	SteamField.admit(tied, 5, 0, 0, 0, 0, CONFIG)
	SteamField.admit(tied, 4, 50, 0, 0, 0, CONFIG)
	TestKit.equal(table.concat(ticks(tied, 0.5), ","), "1@0.50,2@0.50", "equal moments: lower id")
end

return suite
