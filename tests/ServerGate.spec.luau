--!strict
local PlayerLevel = require("../src/shared/PlayerLevel")
local ServerGate = require("../src/shared/ServerGate")
local ServerTiers = require("../src/shared/Config/ServerTiers")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["tiers cover every level exactly once, in order, with unconfigured place ids"] = function()
	TestKit.equal(#ServerTiers, 3)
	TestKit.equal(ServerTiers[1].id, "Novice")
	TestKit.equal(ServerTiers[2].id, "Sky")
	TestKit.equal(ServerTiers[3].id, "Domain")
	TestKit.equal(ServerTiers[1].minLevel, 1)
	TestKit.equal(ServerTiers[#ServerTiers].maxLevel, PlayerLevel.MAX)
	for i, tier in ServerTiers do
		TestKit.truthy(tier.minLevel <= tier.maxLevel, tier.id .. " range")
		TestKit.equal(type(tier.placeId), "number")
		TestKit.truthy(tier.placeId >= 0, "never a negative id")
		if i > 1 then
			TestKit.equal(
				tier.minLevel,
				ServerTiers[i - 1].maxLevel + 1,
				tier.id .. " follows the previous tier with no gap or overlap"
			)
		end
	end
	for level = 1, PlayerLevel.MAX do
		local count = 0
		for _, tier in ServerTiers do
			if level >= tier.minLevel and level <= tier.maxLevel then
				count += 1
			end
		end
		TestKit.equal(count, 1, "level " .. level)
	end
end

suite["tierForLevel at every boundary and for bad input"] = function()
	local cases = {
		{ 1, "Novice" },
		{ 99, "Novice" },
		{ 100, "Sky" },
		{ 249, "Sky" },
		{ 250, "Domain" },
		{ 9999, "Domain" },
		{ 0, "Novice" },
		{ -5, "Novice" },
	}
	for _, case in cases do
		TestKit.equal(ServerGate.tierForLevel(case[1]).id, case[2], "level " .. tostring(case[1]))
	end
	for _, bad in { "x", 0 / 0, math.huge, false } do
		TestKit.equal(ServerGate.tierForLevel(bad).id, "Novice")
	end
end

suite["a player in their own bracket is allowed"] = function()
	for _, case in
		{ { 1, "Novice" }, { 99, "Novice" }, { 100, "Sky" }, { 249, "Sky" }, { 250, "Domain" } }
	do
		local ok, reason, target = ServerGate.canJoinServer(case[1], case[2])
		TestKit.truthy(ok, tostring(case[1]) .. " in " .. case[2])
		TestKit.equal(reason, "ok")
		TestKit.equal(target, case[2])
	end
end

suite["a player above a lower server's max level may not stay, and is pointed up"] = function()
	local ok, reason, target = ServerGate.canJoinServer(100, "Novice")
	TestKit.falsy(ok, "level 100 in the Novice server")
	TestKit.equal(target, "Sky")
	TestKit.truthy(string.find(reason, "above the Novice server", 1, true) ~= nil, reason)
	for _, case in
		{
			{ 99, "Novice", true },
			{ 100, "Novice", false },
			{ 250, "Sky", false },
			{ 249, "Sky", true },
			{ 250, "Novice", false },
		}
	do
		local allowed = ServerGate.canJoinServer(case[1], case[2])
		TestKit.equal(allowed, case[3], tostring(case[1]) .. " in " .. case[2])
	end
	local _, _, up = ServerGate.canJoinServer(250, "Novice")
	TestKit.equal(up, "Domain")
end

suite["a player below a higher server's minimum may not enter, and is pointed down"] = function()
	local ok, reason, target = ServerGate.canJoinServer(99, "Sky")
	TestKit.falsy(ok)
	TestKit.equal(target, "Novice")
	TestKit.truthy(string.find(reason, "below the Sky server", 1, true) ~= nil, reason)
	TestKit.falsy((ServerGate.canJoinServer(1, "Domain")))
	TestKit.falsy((ServerGate.canJoinServer(249, "Domain")))
end

suite["unknown tiers and bad levels never error"] = function()
	local ok, reason, target = ServerGate.canJoinServer(50, "Nope")
	TestKit.falsy(ok)
	TestKit.truthy(string.find(reason, "unknown server tier", 1, true) ~= nil)
	TestKit.equal(target, "Novice")
	TestKit.truthy((ServerGate.canJoinServer("junk", "Novice")), "a bad level is level 1")
	TestKit.truthy((ServerGate.canJoinServer(nil, "Novice")))
	TestKit.falsy((ServerGate.canJoinServer(5, nil)))
end

suite["an unconfigured place id never matches a tier (the live gate stays off)"] = function()
	TestKit.equal(ServerGate.tierForPlaceId(0), nil)
	TestKit.equal(ServerGate.tierForPlaceId(-1), nil)
	TestKit.equal(ServerGate.tierForPlaceId("123"), nil)
	TestKit.equal(ServerGate.tierForPlaceId(nil), nil)
	TestKit.equal(ServerGate.tierForPlaceId(987654321), nil, "not any tier's id")
	TestKit.equal(ServerGate.tierById("Sky").name, "Sky")
	TestKit.equal(ServerGate.tierById("sky"), nil, "ids are exact")
end

return suite
