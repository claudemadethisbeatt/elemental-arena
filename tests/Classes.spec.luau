--!strict
local Classes = require("../src/shared/Config/Classes")
local StylesConfig = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["four classes, each with a look, a real style of its own and a place in the picker, and no combat number"] = function()
	local count = 0
	local taken: { [string]: string } = {}
	for id, class in Classes do
		TestKit.equal(class.id, id, "key matches id")
		TestKit.truthy(#class.abilities == 3, id .. " has its own three abilities")
		for _, own in { "style " .. class.style, "place " .. class.order } do
			TestKit.equal(taken[own], nil, own)
			taken[own] = id
		end
		TestKit.truthy(#class.blurb > 0, id .. " has nothing to say for itself")
		for _, hex in { class.palette.core, class.palette.glow, class.palette.accent } do
			TestKit.truthy(string.match(hex, "^%x%x%x%x%x%x$") ~= nil, id .. " palette hex " .. hex)
		end
		count += 1
		TestKit.truthy(StylesConfig.defs[class.style] ~= nil, id .. " names an unknown style")
		for key, value in class :: { [string]: any } do
			TestKit.falsy(type(value) == "number", id .. "." .. key .. " is a number")
		end
	end
	TestKit.equal(count, 4)
	for style in StylesConfig.defs do
		TestKit.truthy(taken["style " .. style], style .. " is nobody's")
	end
end

suite["no two classes share abilities or ults"] = function()
	local seen: { [string]: string } = {}
	for id, class in Classes do
		for _, name in { class.ult.name, table.unpack(class.abilities) } do
			TestKit.falsy(
				seen[name],
				name .. " is shared between " .. id .. " and " .. tostring(seen[name])
			)
			seen[name] = id
		end
	end
end

return suite
