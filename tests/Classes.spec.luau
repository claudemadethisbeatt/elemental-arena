--!strict
local Classes = require("../src/shared/Config/Classes")
local StylesConfig = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["every class has a look, names a real style or none, and carries no combat number"] = function()
	local count = 0
	for id, class in Classes do
		TestKit.equal(class.id, id, "key matches id")
		TestKit.truthy(#class.abilities == 3, id .. " has its own three abilities")
		TestKit.truthy(
			class.ult.weight == "Light" or class.ult.weight == "Heavy",
			id .. " ult weight"
		)
		for _, hex in { class.palette.core, class.palette.glow, class.palette.accent } do
			TestKit.truthy(string.match(hex, "^%x%x%x%x%x%x$") ~= nil, id .. " palette hex " .. hex)
		end
		count += 1
		TestKit.truthy(
			class.style == nil or StylesConfig.defs[class.style] ~= nil,
			id .. " names an unknown style"
		)
		TestKit.equal(class.status == "Implemented", class.style ~= nil, id .. " status")
		for key, value in class :: { [string]: any } do
			TestKit.falsy(type(value) == "number", id .. "." .. key .. " is a number")
		end
	end
	TestKit.truthy(count >= 8, "the shipped pair and the preview elements")
	TestKit.equal(Classes.EclipseSovereign.ult.weight, "Heavy")
	TestKit.equal(Classes.TidalDuelist.ult.weight, "Light")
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
