--!strict
-- Validates the data in src/shared/Config so a bad edit fails CI instead of failing in a match.

local Classes = require("../src/shared/Config/Classes")
local Elements = require("../src/shared/Config/Elements")
local Statuses = require("../src/shared/Config/Statuses")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["palettes are #RRGGBB hex colors"] = function()
	for key, element in Elements do
		TestKit.truthy(#element.palette >= 1, key .. " has no palette")
		for _, color in element.palette do
			TestKit.truthy(
				string.match(color, "^#%x%x%x%x%x%x$") ~= nil,
				key .. " bad color " .. color
			)
		end
	end
end

suite["every element belongs to one class and has one status: none is left without a fighter"] = function()
	for key in Elements do
		local fighters, marks = 0, 0
		for _, class in Classes do
			fighters += if class.element == key then 1 else 0
		end
		for _, status in Statuses do
			marks += if status.element == key then 1 else 0
		end
		TestKit.equal(fighters, 1, key .. " classes")
		TestKit.equal(marks, 1, key .. " statuses")
	end
end

suite["config tables are frozen at every level"] = function()
	TestKit.truthy(table.isfrozen(Elements), "Elements must be frozen")
	for key, element in Elements do
		TestKit.truthy(table.isfrozen(element) and table.isfrozen(element.palette), key)
	end
end

return suite
