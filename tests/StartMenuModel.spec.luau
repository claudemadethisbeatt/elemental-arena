--!strict
local StartMenuModel = require("../src/client/Menu/StartMenuModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["the menu opens in Mobile on touch-only devices and honours a saved pick elsewhere"] = function()
	TestKit.equal(StartMenuModel.initialMode(true, nil), "Mobile")
	TestKit.equal(
		StartMenuModel.initialMode(true, "Desktop"),
		"Mobile",
		"touch-only cannot be forced to Desktop"
	)
	TestKit.equal(StartMenuModel.initialMode(false, nil), "Desktop")
	TestKit.equal(StartMenuModel.initialMode(false, "Mobile"), "Mobile")
	for _, junk in { "", "mobile", 3, true } do
		TestKit.equal(
			StartMenuModel.initialMode(false, junk),
			"Desktop",
			"junk saved value " .. tostring(junk)
		)
	end
end

suite["only Mobile is pickable on a touch-only device, and only the two real modes anywhere"] = function()
	TestKit.truthy(StartMenuModel.canPick(false, "Desktop"))
	TestKit.truthy(StartMenuModel.canPick(false, "Mobile"))
	TestKit.truthy(StartMenuModel.canPick(true, "Mobile"))
	TestKit.falsy(StartMenuModel.canPick(true, "Desktop"))
	TestKit.falsy(StartMenuModel.canPick(false, "Console"))
	TestKit.falsy(StartMenuModel.canPick(false, nil))
end

suite["PLAY launches exactly once however many times it is pressed"] = function()
	local launch = StartMenuModel.newLaunch()
	TestKit.truthy(StartMenuModel.claim(launch), "first press launches")
	for _ = 1, 5 do
		TestKit.falsy(StartMenuModel.claim(launch), "later presses are dropped")
	end
	TestKit.truthy(StartMenuModel.claim(StartMenuModel.newLaunch()), "a fresh menu launches again")
end

suite["the layout scale follows the viewport within bounds and survives junk"] = function()
	TestKit.equal(StartMenuModel.viewScale(1280, 720), 1)
	TestKit.truthy(StartMenuModel.viewScale(640, 360) < 1)
	TestKit.equal(StartMenuModel.viewScale(100, 100), 0.55)
	TestKit.equal(StartMenuModel.viewScale(9000, 9000), 1.25)
	TestKit.equal(StartMenuModel.viewScale(0 / 0, -5), 1)
end

return suite
