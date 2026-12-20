--!strict

local HudLayoutModel = require("../src/client/Hud/HudLayoutModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["all 7 presets exist, contain every widget, and stay inside desktop/mobile/tablet bounds"] = function()
	local expectedPresets = {
		"Standard",
		"ThreeFingerClaw",
		"FourFingerClaw",
		"Tablet",
		"LeftHanded",
		"Minimalist",
		"Custom",
	}
	TestKit.equal(#HudLayoutModel.PRESET_ORDER, 7)
	for _, name in expectedPresets do
		TestKit.truthy(HudLayoutModel.isPresetName(name), "missing preset " .. name)
		local state = HudLayoutModel.new(name :: HudLayoutModel.PresetName)
		TestKit.equal(state.preset, name)
		for _, id in HudLayoutModel.WIDGET_IDS do
			local w = state.widgets[id]
			TestKit.truthy(w ~= nil, name .. " missing widget " .. id)
			TestKit.truthy(
				w.scale >= HudLayoutModel.MIN_SCALE and w.scale <= HudLayoutModel.MAX_SCALE,
				name .. "." .. id .. " scale bounds"
			)
			TestKit.truthy(
				w.opacity >= HudLayoutModel.MIN_VISIBLE_OPACITY
					and w.opacity <= HudLayoutModel.MAX_OPACITY,
				name .. "." .. id .. " opacity bounds"
			)
			-- Verify clamping keeps every widget strictly inside 1920x1080, 1024x768, and 733x391
			for _, vp in { { 1920, 1080 }, { 1024, 768 }, { 733, 391 } } do
				local c = HudLayoutModel.clampToScreen(w, vp[1], vp[2])
				local left = c.posX * vp[1] - c.anchorX * c.width * c.scale
				local right = left + c.width * c.scale
				local top = c.posY * vp[2] - c.anchorY * c.height * c.scale
				local bottom = top + c.height * c.scale
				local m = HudLayoutModel.SAFE_MARGIN_PX
				TestKit.truthy(left >= m - 1e-4, name .. "." .. id .. " clipped left")
				TestKit.truthy(right <= vp[1] - m + 1e-4, name .. "." .. id .. " clipped right")
				TestKit.truthy(top >= m - 1e-4, name .. "." .. id .. " clipped top")
				TestKit.truthy(bottom <= vp[2] - m + 1e-4, name .. "." .. id .. " clipped bottom")
			end
		end
	end
end

suite["clampToScreen prevents off-screen dragging and enforces scale/opacity/visibility bounds"] = function()
	local state = HudLayoutModel.new("Standard")
	local nan = 0 / 0

	-- Attempt to drag HealthHeader far off-screen, shrink below MIN_SCALE, drop opacity, and hide it
	local ok = HudLayoutModel.updateWidget(state, "HealthHeader", {
		posX = 5.0,
		posY = -3.0,
		scale = 0.10,
		opacity = 0.0,
		visible = false,
	}, 1280, 720)
	TestKit.truthy(ok, "updateWidget succeeded")
	TestKit.equal(state.preset, "Custom")

	local w = state.widgets.HealthHeader
	TestKit.equal(w.scale, HudLayoutModel.MIN_SCALE)
	TestKit.equal(w.opacity, HudLayoutModel.MIN_VISIBLE_OPACITY)
	TestKit.truthy(w.visible, "essential widget cannot be hidden")
	TestKit.truthy(w.posX <= 1.0 and w.posY >= 0.0, "clamped inside viewport")

	-- Oversized scale and NaN inputs clamp cleanly
	HudLayoutModel.updateWidget(state, "AwakeningMeter", {
		posX = nan,
		posY = math.huge,
		scale = 9.0,
		opacity = 4.0,
	}, 1920, 1080)
	local m = state.widgets.AwakeningMeter
	TestKit.equal(m.scale, HudLayoutModel.MAX_SCALE)
	TestKit.equal(m.opacity, HudLayoutModel.MAX_OPACITY)
	TestKit.truthy(m.posX == m.posX and m.posY == m.posY, "NaN/inf clamped to finite values")
	TestKit.falsy(HudLayoutModel.updateWidget(state, "UnknownWidget", {}, 1920, 1080), "unknown")
end

suite["resetWidgetToPreset and resetAll restore exact preset values"] = function()
	local original = HudLayoutModel.new("Standard")
	local origHeaderX = original.widgets.HealthHeader.posX
	local origHeaderScale = original.widgets.HealthHeader.scale

	HudLayoutModel.updateWidget(original, "HealthHeader", { posX = 0.25, scale = 1.35 }, 1920, 1080)
	TestKit.equal(original.preset, "Custom")
	TestKit.truthy(
		HudLayoutModel.resetWidgetToPreset(original, "HealthHeader", "Standard"),
		"reset single widget"
	)
	TestKit.equal(original.widgets.HealthHeader.posX, origHeaderX)
	TestKit.equal(original.widgets.HealthHeader.scale, origHeaderScale)
	TestKit.falsy(
		HudLayoutModel.resetWidgetToPreset(original, "NoSuchWidget", "Standard"),
		"bad id"
	)

	local tablet = HudLayoutModel.resetAll(original, "Tablet")
	TestKit.equal(tablet.preset, "Tablet")
	TestKit.equal(tablet.widgets.HealthHeader.scale, 1.08)
end

suite["round-trip serialize and deserialize preserve custom state and reject malformed payloads"] = function()
	local state = HudLayoutModel.new("LeftHanded")
	HudLayoutModel.updateWidget(
		state,
		"AbilityStack",
		{ posX = 0.12, posY = 0.55, scale = 1.15, opacity = 0.80 },
		1920,
		1080
	)

	local payload = HudLayoutModel.serialize(state)
	TestKit.equal(payload.version, HudLayoutModel.SCHEMA_VERSION)
	TestKit.equal(payload.preset, "Custom")

	local restored, valid = HudLayoutModel.deserialize(payload, 1920, 1080)
	TestKit.truthy(valid, "round-trip deserialize must report valid")
	TestKit.equal(restored.preset, "Custom")
	TestKit.truthy(
		math.abs(restored.widgets.AbilityStack.posX - state.widgets.AbilityStack.posX) < 1e-6,
		"posX preserved"
	)
	TestKit.truthy(
		math.abs(restored.widgets.AbilityStack.posY - state.widgets.AbilityStack.posY) < 1e-6,
		"posY preserved"
	)
	TestKit.equal(restored.widgets.AbilityStack.scale, 1.15)
	TestKit.equal(restored.widgets.AbilityStack.opacity, 0.80)

	-- Malformed payloads safely fall back to Standard with valid = false
	for _, bad in
		{
			nil,
			"garbage",
			{ version = 999, preset = "Standard", widgets = {} },
			{ version = 1, preset = "Invalid", widgets = {} },
			{ version = 1, preset = "Standard" },
		}
	do
		local fb, ok = HudLayoutModel.deserialize(bad, 1920, 1080)
		TestKit.falsy(ok, "malformed payload must report invalid")
		TestKit.equal(fb.preset, "Standard")
	end
end

return suite
