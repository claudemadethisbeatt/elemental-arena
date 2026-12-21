--!strict

local CombatState = require("../src/shared/CombatState")
local HudModel = require("../src/client/Hud/HudModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["every combat state has a known icon and label"] = function()
	local count = 0
	for state in CombatState.TRANSITIONS do
		count += 1
		local view = HudModel.state(state)
		TestKit.truthy(view.known, state .. " is not known to the HUD")
		TestKit.truthy(#view.label > 0 and #view.icon > 0, state .. " lacks a label or icon")
	end
	TestKit.equal(count, 10)
end

suite["state icons and labels are unique, so no state depends on color"] = function()
	local icons, labels = {}, {}
	for state in CombatState.TRANSITIONS do
		local view = HudModel.state(state)
		TestKit.falsy(icons[view.icon], "duplicate icon " .. view.icon)
		TestKit.falsy(labels[view.label], "duplicate label " .. view.label)
		icons[view.icon] = true
		labels[view.label] = true
	end
end

suite["a missing or unrecognised state is unknown, never an error"] = function()
	for _, bad in { "", "Flying", "idle" } do
		TestKit.falsy(HudModel.state(bad).known, "accepted " .. bad)
	end
	TestKit.falsy(HudModel.state(nil).known, "accepted nil")
	TestKit.falsy(HudModel.state(5).known, "accepted a number")
	TestKit.falsy(HudModel.state({}).known, "accepted a table")
end

suite["health formats current over maximum"] = function()
	local view = HudModel.health(84, 100)
	TestKit.truthy(view.available, "health should be available")
	TestKit.equal(view.text, "84 / 100")
	TestKit.equal(view.fraction, 0.84)
	TestKit.falsy(view.low, "84 percent is not low")
end

suite["a living fighter never reads zero"] = function()
	TestKit.equal(HudModel.health(0.2, 100).text, "1 / 100")
	TestKit.equal(HudModel.health(92.75, 100).text, "93 / 100")
	TestKit.equal(HudModel.health(0, 100).text, "0 / 100")
end

suite["low health starts at a quarter, inclusive"] = function()
	TestKit.truthy(HudModel.health(25, 100).low, "25 percent is low")
	TestKit.falsy(HudModel.health(26, 100).low, "26 percent is not low")
	TestKit.truthy(HudModel.health(0, 100).low, "zero is low")
end

suite["health is clamped to the maximum and to zero"] = function()
	TestKit.equal(HudModel.health(150, 100).fraction, 1)
	TestKit.equal(HudModel.health(-5, 100).fraction, 0)
end

suite["bad health input is unavailable, never an error"] = function()
	local nan = 0 / 0
	for _, pair in
		{
			{ nil, 100 },
			{ 50, nil },
			{ "50", 100 },
			{ 50, "100" },
			{ nan, 100 },
			{ 50, nan },
			{ math.huge, 100 },
			{ 50, math.huge },
			{ -math.huge, 100 },
			{ 50, 0 },
			{ 50, -10 },
			{ 50, 0.5 },
			{ true, false },
		}
	do
		local view = HudModel.health(pair[1], pair[2])
		TestKit.falsy(view.available, "accepted a bad pair")
		TestKit.equal(view.text, "-- / --")
		TestKit.equal(view.fraction, 0)
		TestKit.falsy(view.low, "unavailable health must not claim low")
	end
end

suite["viewport scale uses 1080p reference and clamps narrow widths to prevent horizontal clipping"] = function()
	TestKit.equal(HudModel.scale(1920, 1080), 1)
	TestKit.equal(HudModel.scale(1280, 720), 0.85)
	TestKit.equal(HudModel.scale(3840, 2160), 1.25)
	-- Narrow portrait viewport (300 px wide): (300 - 24) / 360 = 276 / 360
	local narrowScale = HudModel.scale(300, 800)
	TestKit.truthy(
		math.abs(narrowScale - (276 / 360)) < 1e-6,
		"narrow width must shrink cluster below 0.85 so 12 px side margins stay on-screen"
	)
	TestKit.truthy(
		narrowScale * HudModel.CLUSTER_WIDTH + 24 <= 300 + 1e-6,
		"scaled cluster must fit inside 300 px viewport"
	)
	-- Ultra-narrow viewport (120 px wide): no artificial floor, so scaled width + 24 never clips
	local ultraNarrow = HudModel.scale(120, 800)
	TestKit.truthy(
		math.abs(ultraNarrow - (96 / 360)) < 1e-6,
		"ultra-narrow viewport must scale proportionally below 0.5 without clipping"
	)
	TestKit.truthy(
		ultraNarrow * HudModel.CLUSTER_WIDTH + 24 <= 120 + 1e-6,
		"scaled cluster must fit inside 120 px viewport"
	)
	TestKit.equal(HudModel.scale(24, 800), 0)
end

suite["malformed viewport widths fall back to height-based scale across 720, 1080, and 2160"] = function()
	local nan = 0 / 0
	-- Wrapped records prevent Lua array holes from skipping the nil case.
	local badWidths: { { label: string, value: unknown } } = {
		{ label = "nil", value = nil },
		{ label = "0", value = 0 },
		{ label = "-100", value = -100 },
		{ label = "NaN", value = nan },
		{ label = "+inf", value = math.huge },
		{ label = "-inf", value = -math.huge },
		{ label = "invalid", value = "invalid" },
	}
	local executed = 0
	for _, case in
		{
			{ height = 720, expected = 0.85 },
			{ height = 1080, expected = 1.00 },
			{ height = 2160, expected = 1.25 },
		}
	do
		for _, badWidth in badWidths do
			executed += 1
			local actual = HudModel.scale(badWidth.value, case.height)
			TestKit.equal(
				actual,
				case.expected,
				string.format(
					"width=%s height=%d expected=%.2f got=%s",
					badWidth.label,
					case.height,
					case.expected,
					tostring(actual)
				)
			)
		end
	end
	TestKit.equal(executed, 21, "all 21 malformed-width combinations must execute")

	-- Malformed or non-positive heights still fall back to 1.0 without error.
	local badHeights: { { value: unknown } } = {
		{ value = nil },
		{ value = 0 },
		{ value = -100 },
		{ value = nan },
		{ value = math.huge },
		{ value = "1080" },
	}
	for _, badHeight in badHeights do
		TestKit.equal(HudModel.scale(1920, badHeight.value), 1)
	end
end

return suite
