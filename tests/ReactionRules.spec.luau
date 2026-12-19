--!strict

local ReactionRules = require("../src/shared/ReactionRules")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["Fire and Water make Steam in either order"] = function()
	local a = ReactionRules.find("Fire", "Water")
	local b = ReactionRules.find("Water", "Fire")
	TestKit.equal(a and a.id, "Steam")
	TestKit.equal(b and b.id, "Steam")
end

suite["one element with itself makes nothing"] = function()
	TestKit.equal(ReactionRules.find("Fire", "Fire"), nil)
end

suite["unknown elements make nothing"] = function()
	TestKit.equal(ReactionRules.find("Fire", "Lightning"), nil)
	TestKit.equal(ReactionRules.find("", ""), nil)
end

return suite
