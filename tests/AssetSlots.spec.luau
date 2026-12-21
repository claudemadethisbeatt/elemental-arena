--!strict
-- The list of empty asset slots is complete, true, and equal to the document people read.
local AssetSlots = require("../src/client/Config/AssetSlots")
local TestKit = require("./TestKit")
local fs = require("@lune/fs")
local suite: TestKit.Suite = {}

local function slots(): { AssetSlots.Slot }
	return AssetSlots.collect({
		manifest = require("../src/client/Config/AssetManifest"),
		sfx = require("../src/client/Audio/SfxConfig"),
		animations = require("../src/shared/Config/Animations"),
		style = require("../src/shared/Config/Style"),
	})
end

suite["docs/ASSET_SLOTS.md is what the configs say (lune run slots writes it)"] = function()
	TestKit.truthy(
		fs.readFile("docs/ASSET_SLOTS.md") == AssetSlots.document(slots()),
		"the document is out of date: lune run slots"
	)
end

suite["every slot the output used to complain about has something in its place"] = function()
	local byKey: { [string]: AssetSlots.Slot } = {}
	for _, slot in slots() do
		if byKey[slot.key] == nil then
			byKey[slot.key] = slot
		end
	end
	for _, key in
		{
			"Idle",
			"Walk",
			"Run",
			"Jump",
			"Fall",
			"Block",
			"DashForward",
			"Style Swing1",
			"Style Swing4",
			"Style Dash",
			"Style LaunchIgnitionFist",
			"Style LaunchCrimsonRush",
			"Style LaunchInfernalRoar",
			"BlockParry",
			"ShockBrace",
			"Footstep",
		}
	do
		local slot = byKey[key]
		TestKit.truthy(slot, key .. " is listed")
		TestKit.truthy(slot.status ~= "silent", key .. " is silent")
	end
end

suite["what is really silent is known by name"] = function()
	local silent = {}
	for _, slot in slots() do
		if slot.status == "silent" then
			table.insert(silent, slot.key)
		end
	end
	table.sort(silent)
	TestKit.equal(
		table.concat(silent, " "),
		"MusicCombat MusicExplore StaggerLight Style ChargeLoop",
		"new silent slots need a stand-in or a place on this list"
	)
end

return suite
