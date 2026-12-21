--!strict
local Features = require("../src/shared/Config/Features")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["every feature flag is a boolean and the table cannot be changed at run time"] = function()
	for name, value in Features do
		TestKit.equal(type(value), "boolean", name .. " must be true or false")
	end
	TestKit.truthy(table.isfrozen(Features), "frozen")
end

suite["the level-gated server tier stays OFF until a human turns it on per place"] = function()
	TestKit.equal(Features.serverGate, false)
end

return suite
