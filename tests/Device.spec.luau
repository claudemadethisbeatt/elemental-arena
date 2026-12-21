--!strict
local Device = require("../src/shared/Device")
local DeviceConfig = require("../src/shared/Config/Device")
local HudLayoutModel = require("../src/client/Hud/HudLayoutModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function facts(
	touch: boolean,
	keyboard: boolean,
	mouse: boolean,
	w: number,
	h: number
): Device.Facts
	return {
		touch = touch,
		keyboard = keyboard,
		mouse = mouse,
		viewportWidth = w,
		viewportHeight = h,
	}
end

suite["a touch-only phone is a Phone in either orientation"] = function()
	TestKit.equal(Device.classify(facts(true, false, false, 844, 390)), "Phone", "landscape")
	TestKit.equal(Device.classify(facts(true, false, false, 390, 844)), "Phone", "portrait")
end

suite["a touch-only tablet is a Tablet in either orientation"] = function()
	TestKit.equal(Device.classify(facts(true, false, false, 1024, 768)), "Tablet", "landscape")
	TestKit.equal(Device.classify(facts(true, false, false, 768, 1024)), "Tablet", "portrait")
end

suite["the shorter side decides, at the threshold"] = function()
	local edge = DeviceConfig.tabletMinShortSide
	TestKit.equal(
		Device.classify(facts(true, false, false, 2000, edge)),
		"Tablet",
		"at the threshold"
	)
	TestKit.equal(Device.classify(facts(true, false, false, 2000, edge - 1)), "Phone", "one below")
	TestKit.equal(
		Device.classify(facts(true, false, false, edge - 1, 2000)),
		"Phone",
		"one below, rotated"
	)
end

suite["a keyboard or a mouse makes any size Desktop"] = function()
	TestKit.equal(Device.classify(facts(true, true, false, 1920, 1080)), "Desktop", "touch laptop")
	TestKit.equal(
		Device.classify(facts(true, false, true, 390, 844)),
		"Desktop",
		"phone with a mouse"
	)
	TestKit.equal(Device.classify(facts(false, true, true, 1280, 720)), "Desktop", "desktop")
end

suite["a device that gains a keyboard changes class, and back when it is removed"] = function()
	local tablet = facts(true, false, false, 1024, 768)
	TestKit.equal(Device.classify(tablet), "Tablet", "before")
	tablet.keyboard = true
	TestKit.equal(Device.classify(tablet), "Desktop", "keyboard attached")
	tablet.keyboard = false
	TestKit.equal(Device.classify(tablet), "Tablet", "keyboard removed")
end

suite["a device with no touch, keyboard or mouse is Desktop"] = function()
	TestKit.equal(Device.classify(facts(false, false, false, 1920, 1080)), "Desktop")
end

suite["an unknown or malformed viewport on a touch-only device is a Phone, never an error"] = function()
	local bad: { number } = { 0, -5, 0 / 0, math.huge, -math.huge }
	for _, size in bad do
		TestKit.equal(
			Device.classify(facts(true, false, false, size, 900)),
			"Phone",
			"width " .. tostring(size)
		)
		TestKit.equal(
			Device.classify(facts(true, false, false, 900, size)),
			"Phone",
			"height " .. tostring(size)
		)
	end
	local text = Device.classify(facts(true, false, false, "900" :: any, 900))
	TestKit.equal(text, "Phone", "a string size")
	TestKit.equal(Device.classify(facts(true, false, false, nil :: any, 900)), "Phone", "no width")
	TestKit.equal(Device.classify(facts(true, false, false, 900, nil :: any)), "Phone", "no height")
end

suite["a valid override wins over every fact"] = function()
	TestKit.equal(Device.classify(facts(true, false, false, 844, 390), "Tablet"), "Tablet")
	TestKit.equal(Device.classify(facts(true, false, false, 1024, 768), "Phone"), "Phone")
	TestKit.equal(Device.classify(facts(true, false, false, 844, 390), "Desktop"), "Desktop")
	TestKit.equal(Device.classify(facts(false, true, true, 1920, 1080), "Phone"), "Phone")
end

suite["an invalid override is ignored"] = function()
	local invalid: { unknown } = { "Console", "", "desktop", 5, true, {}, false }
	-- Two different bases, so a fixed answer for a bad override cannot match both.
	local tablet = facts(true, false, false, 1024, 768)
	local phone = facts(true, false, false, 844, 390)
	for _, value in invalid do
		TestKit.equal(
			Device.classify(tablet, value),
			"Tablet",
			"tablet, override " .. tostring(value)
		)
		TestKit.equal(Device.classify(phone, value), "Phone", "phone, override " .. tostring(value))
	end
	TestKit.equal(Device.classify(tablet, nil), "Tablet", "nil override")
	TestKit.equal(Device.classify(phone, nil), "Phone", "nil override")
end

suite["isClass accepts exactly the three class names"] = function()
	for _, name in { "Desktop", "Tablet", "Phone" } do
		TestKit.truthy(Device.isClass(name), name)
	end
	for _, value in { "desktop", "", "Console", 1, true } do
		TestKit.falsy(Device.isClass(value), tostring(value))
	end
	TestKit.falsy(Device.isClass(nil), "nil")
	TestKit.falsy(Device.isClass({}), "a table")
end

suite["every class starts with a real HUD layout preset, and the config is frozen"] = function()
	TestKit.truthy(table.isfrozen(DeviceConfig), "config")
	TestKit.truthy(table.isfrozen(DeviceConfig.presets), "presets")
	for _, class in { "Desktop", "Tablet", "Phone" } do
		local preset = Device.preset(class :: Device.Class)
		TestKit.truthy(HudLayoutModel.isPresetName(preset), class .. " preset " .. tostring(preset))
	end
	-- Each class gets its own: Desktop hides the touch buttons, so a Phone must not start with it.
	TestKit.equal(Device.preset("Desktop"), "Desktop")
	TestKit.equal(Device.preset("Tablet"), "Tablet")
	TestKit.equal(Device.preset("Phone"), "ThreeFingerClaw")
end

return suite
