--!strict
local Classes = require("../src/shared/Config/Classes")
local Loadout = require("../src/shared/Loadout")
local TestKit = require("./TestKit")
local Unlocks = require("../src/shared/Config/Unlocks")

local suite: TestKit.Suite = {}

suite["classes trade progression speed for peak power"] = function()
	local list = {}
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
		table.insert(list, class)
	end
	table.sort(list, function(a, b)
		return a.xpRate > b.xpRate
	end)
	TestKit.truthy(#list >= 4, "at least four classes")
	for i = 2, #list do
		TestKit.truthy(
			list[i].powerCap > list[i - 1].powerCap,
			"slower classes hit harder: " .. list[i].id
		)
	end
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

suite["loadout: unlocks gate by level, equips swap freely, bad input never errors"] = function()
	local state = Loadout.default()
	TestKit.equal(state.ComboStyle, "Classic")
	TestKit.equal(state.UltPalette, "Default")
	TestKit.falsy(Loadout.equip(state, "Tempest", 9), "locked until level 10")
	TestKit.truthy(Loadout.equip(state, "Tempest", 10))
	TestKit.equal(state.ComboStyle, "Tempest")
	TestKit.truthy(Loadout.equip(state, "Classic", 10), "can always swap back")
	TestKit.truthy(Loadout.equip(state, "Ironclad", 250))
	for _, bad in { 5, false, "Nope" } do
		TestKit.falsy(Loadout.equip(state, bad, 250), "unknown id rejected")
	end
	TestKit.falsy(Loadout.equip(state, "Solar", "x"), "bad level rejected")
	TestKit.equal(#Loadout.unlockedFor("ComboStyle", 30), 3)
	local clean = Loadout.sanitize({ ComboStyle = "Phantom", UltPalette = "Voidlight" }, 20)
	TestKit.equal(clean.ComboStyle, "Classic", "phantom needs level 60")
	TestKit.equal(clean.UltPalette, "Default", "voidlight needs level 80")
end

suite["every unlock id is unique within its slot"] = function()
	local seen: { [string]: boolean } = {}
	for _, unlock in Unlocks do
		local key = unlock.slot .. "/" .. unlock.id
		TestKit.falsy(seen[key], "duplicate " .. key)
		seen[key] = true
	end
end

return suite
