--!strict
local PlayerLevel = require("../src/shared/PlayerLevel")
local Ranks = require("../src/shared/Config/Ranks")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["a level earns the highest rank it has reached, and the table is ordered"] = function()
	local last = 0
	for _, entry in Ranks.ALL do
		TestKit.truthy(entry.minLevel > last, "ranks rise with the level")
		last = entry.minLevel
	end
	TestKit.equal(Ranks.forLevel(1).tag, "I")
	TestKit.equal(Ranks.forLevel(14).tag, "I")
	TestKit.equal(Ranks.forLevel(15).tag, "II")
	TestKit.equal(Ranks.forLevel(100).tag, "V")
	TestKit.equal(Ranks.forLevel(249).tag, "VI")
	TestKit.equal(Ranks.forLevel(250).tag, "VII")
	TestKit.equal(Ranks.forLevel(499).tag, "IX")
	TestKit.equal(Ranks.forLevel(500).tag, "X")
	TestKit.equal(Ranks.forLevel(999).tag, "XIII")
	TestKit.equal(Ranks.forLevel(1000).tag, "MAX")
end

suite["the top rank is the maximum level, and a bad level is level 1"] = function()
	TestKit.equal(Ranks.ALL[#Ranks.ALL].minLevel, PlayerLevel.MAX)
	TestKit.equal(Ranks.forLevel(9999).tag, "MAX")
	for _, bad in { 0, -5, 0 / 0, "250", {}, true } do
		TestKit.equal(Ranks.forLevel(bad).tag, "I", "bad level " .. tostring(bad))
	end
end

suite["each class climbs the same ladder under names of its own, and the insignia only ever gains"] = function()
	local seen: { [string]: string } = {}
	for classId, ladder in Ranks.LADDERS do
		TestKit.equal(#ladder, #Ranks.ALL, classId)
		local order = 1
		for i, entry in ladder do
			local first = Ranks.ALL[i]
			TestKit.equal(entry.minLevel, first.minLevel, classId)
			TestKit.equal(entry.rank.tag, first.rank.tag, classId)
			TestKit.falsy(seen[entry.rank.title], entry.rank.title .. " twice")
			seen[entry.rank.title] = classId
			TestKit.truthy(entry.rank.order >= order, entry.rank.title .. " loses a wing")
			order = entry.rank.order
			TestKit.equal(Ranks.forLevel(entry.minLevel, classId).title, entry.rank.title)
		end
		TestKit.equal(order, 6, classId .. " ends with all of it")
	end
	TestKit.equal(Ranks.forLevel(250, "NoSuchClass").title, Ranks.forLevel(250).title)
	for level, order in { [99] = 1, [100] = 2, [250] = 3, [500] = 4, [999] = 5, [1000] = 6 } do
		TestKit.equal(Ranks.forLevel(level).order, order, "at " .. level)
	end
end

suite["every rank has a title, a tag and two hex colours"] = function()
	for _, entry in Ranks.ALL do
		TestKit.truthy(#entry.rank.title > 0 and #entry.rank.tag > 0)
		TestKit.truthy(string.match(entry.rank.accentHex, "^#%x%x%x%x%x%x$") ~= nil)
		TestKit.truthy(string.match(entry.rank.bgHex, "^#%x%x%x%x%x%x$") ~= nil)
	end
end

return suite
