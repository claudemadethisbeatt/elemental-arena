--!strict
-- Validates the data in src/shared/Config so a bad edit fails CI instead of failing in a match.

local Elements = require("../src/shared/Config/Elements")
local Reactions = require("../src/shared/Config/Reactions")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["every element's id matches its key"] = function()
	for key, element in Elements do
		TestKit.equal(element.id, key, "element id")
	end
end

suite["every element has a passive, 4 abilities and an ultimate"] = function()
	for key, element in Elements do
		TestKit.equal(#element.kit.abilities, 4, key .. " ability count")
		TestKit.truthy(#element.kit.passive > 0, key .. " has no passive")
		TestKit.truthy(#element.kit.ultimate > 0, key .. " has no ultimate")
	end
end

suite["ability names are unique across all elements"] = function()
	local seen: { [string]: string } = {}
	for key, element in Elements do
		local names = table.clone(element.kit.abilities)
		table.insert(names, element.kit.passive)
		table.insert(names, element.kit.ultimate)
		for _, name in names do
			TestKit.falsy(
				seen[name],
				string.format("%q is used by %s and %s", name, tostring(seen[name]), key)
			)
			seen[name] = key
		end
	end
end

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

suite["reactions name two different, existing elements"] = function()
	for key, reaction in Reactions do
		TestKit.equal(reaction.id, key, "reaction id")
		TestKit.equal(#reaction.elements, 2, key .. " element count")
		TestKit.truthy(
			reaction.elements[1] ~= reaction.elements[2],
			key .. " uses one element twice"
		)
		for _, element in reaction.elements do
			TestKit.truthy(Elements[element] ~= nil, key .. " uses unknown element " .. element)
		end
	end
end

suite["no two reactions share an element pair"] = function()
	local seen: { [string]: string } = {}
	for key, reaction in Reactions do
		local pair = table.clone(reaction.elements)
		table.sort(pair)
		local id = table.concat(pair, "+")
		TestKit.falsy(seen[id], id .. " is defined twice")
		seen[id] = key
	end
end

suite["reaction caps are positive integers"] = function()
	for key, reaction in Reactions do
		TestKit.truthy(reaction.maxActive >= 1 and reaction.maxActive % 1 == 0, key .. " maxActive")
	end
end

suite["config tables are frozen at every level"] = function()
	TestKit.truthy(table.isfrozen(Elements), "Elements must be frozen")
	for key, element in Elements do
		for _, part in
			{ element, element.kit, element.kit.abilities, element.identity, element.palette } :: { any }
		do
			TestKit.truthy(table.isfrozen(part), key .. " has an unfrozen table")
		end
	end
	TestKit.truthy(table.isfrozen(Reactions), "Reactions must be frozen")
	for key, reaction in Reactions do
		TestKit.truthy(
			table.isfrozen(reaction) and table.isfrozen(reaction.elements),
			key .. " is not frozen"
		)
	end
end

suite["Steam's numbers are positive and its limits are ordered"] = function()
	local steam = Reactions.Steam
	for name, value in
		{
			radiusStuds = steam.radiusStuds,
			durationSeconds = steam.durationSeconds,
			tickSeconds = steam.tickSeconds,
			tickDamage = steam.tickDamage,
			dedupeSeconds = steam.dedupeSeconds,
			dedupeRadiusStuds = steam.dedupeRadiusStuds,
			refreshRadiusStuds = steam.refreshRadiusStuds,
			refreshHeightStuds = steam.refreshHeightStuds,
		} :: { [string]: number }
	do
		TestKit.truthy(value > 0 and value < math.huge, "Steam." .. name)
	end
	TestKit.truthy(steam.slowFraction >= 0 and steam.slowFraction < 1, "slowFraction")
	TestKit.truthy(steam.maxPerOwner >= 1 and steam.maxPerOwner % 1 == 0, "maxPerOwner")
	TestKit.truthy(steam.maxPerOwner <= steam.maxActive, "one owner cannot exceed the server")
	TestKit.truthy(steam.dedupeRadiusStuds <= steam.refreshRadiusStuds, "dedupe is the inner ring")
	TestKit.truthy(steam.tickSeconds <= steam.durationSeconds, "a cloud ticks at least once")
end

return suite
