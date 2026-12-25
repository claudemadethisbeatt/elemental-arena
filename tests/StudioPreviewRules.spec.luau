--!strict
local StudioPreviewRules = require("../src/shared/StudioPreviewRules")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["a live server never gets a preview level, whatever is set"] = function()
	for _, attribute in { true, 250, 100, false, "250" } do
		TestKit.equal(
			StudioPreviewRules.level(false, true, attribute),
			nil,
			"attribute " .. tostring(attribute)
		)
	end
	TestKit.equal(StudioPreviewRules.level(false, true, nil), nil, "even with the default on")
	TestKit.equal(StudioPreviewRules.level(false, false, nil), nil)
end

suite["the preview is off in Studio unless the attribute or the default turns it on"] = function()
	TestKit.equal(StudioPreviewRules.level(true, false, nil), nil, "default off")
	TestKit.equal(StudioPreviewRules.level(true, true, nil), 1000, "default on")
	TestKit.equal(StudioPreviewRules.level(true, false, true), 1000, "attribute true")
	TestKit.equal(StudioPreviewRules.level(true, false, 100), 100, "attribute number")
	TestKit.equal(StudioPreviewRules.level(true, false, 9999), 1000, "clamped to the maximum")
	TestKit.equal(StudioPreviewRules.level(true, false, 1), 1)
end

suite["the attribute can switch a default-on preview off, and junk never grants a level"] = function()
	TestKit.equal(StudioPreviewRules.level(true, true, false), nil, "false turns it off")
	for _, junk in { 0, -5, 0 / 0, math.huge, "250", {} } do
		TestKit.equal(StudioPreviewRules.level(true, true, junk), nil, "junk " .. tostring(junk))
		TestKit.equal(
			StudioPreviewRules.level(true, false, junk),
			nil,
			"junk off " .. tostring(junk)
		)
	end
end

suite["whatever the repository default is, only Studio ever honours it"] = function()
	TestKit.equal(StudioPreviewRules.ENABLED_BY_DEFAULT, false, "Studio shows the real level")
	TestKit.equal(
		StudioPreviewRules.level(false, StudioPreviewRules.ENABLED_BY_DEFAULT, nil),
		nil,
		"a live server gets nothing from the default"
	)
	TestKit.equal(
		StudioPreviewRules.level(true, StudioPreviewRules.ENABLED_BY_DEFAULT, false),
		nil,
		"the attribute can always switch it off in Studio"
	)
end

return suite
