--!strict

local DeviceConfig = require("../src/shared/Config/Device")
local HudLayoutModel = require("../src/client/Hud/HudLayoutModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["all 8 presets exist, contain every widget, and stay inside desktop/mobile/tablet bounds"] = function()
	local expectedPresets = {
		"Desktop",
		"Standard",
		"ThreeFingerClaw",
		"FourFingerClaw",
		"Tablet",
		"LeftHanded",
		"Minimalist",
		"Custom",
	}
	TestKit.equal(#HudLayoutModel.PRESET_ORDER, 8)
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

suite["no two visible widgets of a preset overlap, at every viewport the preset is meant for"] = function()
	-- The meter and the energy bar sit on one line (fractions of the height), so a gap that holds on a short phone
	-- screen also holds on a tall one. A tablet is at least 600 px on its short side (Shared/Device), so its preset
	-- is not checked below that.
	local viewports = { { 733, 391 }, { 1024, 768 }, { 1280, 720 }, { 1920, 1080 } }
	-- The touch presets for a hand-held phone are also checked at the small landscape sizes of the smallest phones.
	-- The HUD's own space is the viewport less Roblox's top bar (36 px), so the last three are those minus it.
	local phoneSizes = { { 568, 320 }, { 640, 360 }, { 568, 284 }, { 640, 324 }, { 733, 355 } }
	for _, name in HudLayoutModel.PRESET_ORDER do
		local sizes = table.clone(viewports)
		table.move(phoneSizes, 1, #phoneSizes, #sizes + 1, sizes)
		for _, vp in sizes do
			if not HudLayoutModel.presetFits(name, vp[1], vp[2]) then
				continue
			end
			local state = HudLayoutModel.new(name)
			local boxes: { { id: string, l: number, t: number, r: number, b: number } } = {}
			for _, id in HudLayoutModel.WIDGET_IDS do
				local w = HudLayoutModel.place(state, id, vp[1], vp[2])
				if not w.visible then
					continue
				end
				local width, height = w.width * w.scale, w.height * w.scale
				local left = w.posX * vp[1] - w.anchorX * width
				local top = w.posY * vp[2] - w.anchorY * height
				table.insert(
					boxes,
					{ id = id, l = left, t = top, r = left + width, b = top + height }
				)
			end
			for i = 1, #boxes do
				for j = i + 1, #boxes do
					local a, b = boxes[i], boxes[j]
					local overlapX = math.min(a.r, b.r) - math.max(a.l, b.l)
					local overlapY = math.min(a.b, b.b) - math.max(a.t, b.t)
					TestKit.truthy(
						overlapX <= 0.5 or overlapY <= 0.5,
						string.format("%s at %dx%d: %s overlaps %s", name, vp[1], vp[2], a.id, b.id)
					)
				end
			end
		end
	end
end

suite["the desktop dock sits on the bottom margin and its meters stand on the strip, at any size"] = function()
	for _, name in { "Desktop", "Minimalist" } do
		for _, vp in { { 1920, 1080 }, { 1280, 480 }, { 568, 284 } } do
			local state = HudLayoutModel.new(name :: HudLayoutModel.PresetName)
			local function edges(id: string): (number, number)
				local w = HudLayoutModel.place(state, id, vp[1], vp[2])
				local bottom = w.posY * vp[2] + (1 - w.anchorY) * w.height * w.scale
				return bottom - w.height * w.scale, bottom
			end
			local stripTop, stripBottom = edges("AbilityStack")
			local _, energyBottom = edges("EnergyBar")
			local _, meterBottom = edges("AwakeningMeter")
			local where = string.format("%s %dx%d", name, vp[1], vp[2])
			TestKit.truthy(
				math.abs(
					stripBottom - math.min(vp[2] * 0.976, vp[2] - HudLayoutModel.SAFE_MARGIN_PX)
				) < 0.01,
				"strip on the margin " .. where
			)
			TestKit.truthy(
				math.abs(energyBottom - stripTop) < 0.01,
				"energy stands on it " .. where
			)
			TestKit.truthy(
				math.abs(meterBottom - stripTop) < 0.01,
				"the gauge stands on it " .. where
			)
		end
	end
end

suite["editing or restoring a docked widget keeps it on the dock"] = function()
	local state = HudLayoutModel.new("Desktop")
	local before = HudLayoutModel.place(state, "EnergyBar", 1920, 1080)
	HudLayoutModel.updateWidget(state, "EnergyBar", { opacity = 0.7 }, 1920, 1080)
	local after = HudLayoutModel.place(state, "EnergyBar", 1920, 1080)
	TestKit.truthy(math.abs(after.posY - before.posY) < 1e-6, "an edit keeps the drawn position")
	local restored = HudLayoutModel.deserialize(HudLayoutModel.serialize(state), 1920, 1080)
	local again = HudLayoutModel.place(restored, "EnergyBar", 1920, 1080)
	TestKit.truthy(math.abs(again.posY - before.posY) < 1e-6, "so does a restore")
end

local function drawnEdges(state: HudLayoutModel.LayoutState, id: string, w: number, h: number)
	local widget = HudLayoutModel.place(state, id, w, h)
	local height = widget.height * widget.scale
	local top = widget.posY * h - widget.anchorY * height
	return top, top + height
end

suite["the meters still meet a resized strip after the screen grows"] = function()
	local state = HudLayoutModel.new("Desktop")
	HudLayoutModel.updateWidget(state, "AbilityStack", { scale = 1.45 }, 733, 391)
	local stripTop = drawnEdges(state, "AbilityStack", 1920, 1080)
	local _, bottom = drawnEdges(state, "EnergyBar", 1920, 1080)
	TestKit.truthy(math.abs(bottom - stripTop) < 0.01, "they meet")
end

suite["a meter reset in a layout with no hotbar takes that preset's place, clear of the other meter"] = function()
	for _, case in
		{
			{ "Standard", "EnergyBar" },
			{ "Standard", "AwakeningMeter" },
			{ "ThreeFingerClaw", "EnergyBar" },
			{ "FourFingerClaw", "AwakeningMeter" },
			{ "LeftHanded", "EnergyBar" },
			{ "Tablet", "AwakeningMeter" },
		}
	do
		local preset, id = case[1] :: HudLayoutModel.PresetName, case[2]
		local state = HudLayoutModel.new(preset)
		HudLayoutModel.updateWidget(state, id, { posX = 0.2, posY = 0.5 }, 733, 391)
		local restored = HudLayoutModel.deserialize(HudLayoutModel.serialize(state), 733, 391)
		HudLayoutModel.resetWidgetToPreset(restored, id, "Desktop")
		local fresh = HudLayoutModel.new(preset)
		local top = drawnEdges(restored, id, 733, 391)
		TestKit.truthy(
			math.abs(top - drawnEdges(fresh, id, 733, 391)) < 0.01,
			preset .. " " .. id .. " is home"
		)
	end
end

suite["a widget wider than the screen shrinks to fit and is centered"] = function()
	local state = HudLayoutModel.new("ThreeFingerClaw")
	-- A custom widget, wider than the screen at its design size (no preset widget is).
	local wide = table.clone(state.widgets.LightAttack) -- anchored at its right edge
	wide.width = 900
	wide.scale = 1
	for _, width in { 800, 750 } do
		local clamped = HudLayoutModel.clampToScreen(wide, width, 600)
		local scaledW = clamped.width * clamped.scale
		local left = clamped.posX * width - clamped.anchorX * scaledW
		local right = left + scaledW
		TestKit.truthy(math.abs(left - (width - right)) < 0.01, "centered at " .. width .. " px")
		TestKit.truthy(left >= 0 and right <= width, "all of it on screen at " .. width .. " px")
	end
	local fits = HudLayoutModel.clampToScreen(state.widgets.LightAttack, 1920, 1080)
	TestKit.truthy(fits.posX > 0.9, "a widget that fits keeps its place at the right")
end

suite["on a screen smaller than the design size every widget shrinks by one factor, the stored scale untouched"] = function()
	local state = HudLayoutModel.new("ThreeFingerClaw")
	local button = state.widgets.LightAttack
	local full = HudLayoutModel.clampToScreen(button, 733, 391)
	TestKit.equal(full.scale, button.scale, "no change at the design size")
	TestKit.equal(
		HudLayoutModel.clampToScreen(button, 1920, 1080).scale,
		button.scale,
		"nor above it"
	)
	local half = HudLayoutModel.clampToScreen(button, 733 / 2, 391 / 2)
	TestKit.truthy(math.abs(half.scale - button.scale / 2) < 1e-9, "half the screen, half the size")
	local tall = HudLayoutModel.clampToScreen(button, 733, 391 / 2)
	TestKit.truthy(math.abs(tall.scale - button.scale / 2) < 1e-9, "the smaller side decides")
	TestKit.equal(button.scale, 0.96, "the widget in the layout keeps the preset's scale")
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

	-- Non-essential touch buttons can be hidden/restored while core telemetry stays locked on
	local desktop = HudLayoutModel.new("Desktop")
	TestKit.falsy(desktop.widgets.LightAttack.visible, "Desktop hides touch LightAttack by default")
	TestKit.falsy(desktop.widgets.Block.visible, "Desktop hides touch Block by default")
	TestKit.falsy(desktop.widgets.Dash.visible, "Desktop hides touch Dash by default")
	TestKit.falsy(desktop.widgets.Charge.visible, "Desktop hides touch Charge by default")
	TestKit.truthy(desktop.widgets.HealthHeader.visible, "HealthHeader stays visible on Desktop")
	TestKit.truthy(desktop.widgets.AbilityStack.visible, "AbilityStack stays visible on Desktop")
	TestKit.truthy(
		desktop.widgets.AwakeningMeter.visible,
		"AwakeningMeter stays visible on Desktop"
	)
	TestKit.truthy(desktop.widgets.EnergyBar.visible, "EnergyBar stays visible on Desktop")

	for _, id in { "HealthHeader", "AbilityStack", "AwakeningMeter", "EnergyBar" } do
		local coreState = HudLayoutModel.new("Standard")
		HudLayoutModel.updateWidget(coreState, id, { visible = false }, 1920, 1080)
		TestKit.truthy(coreState.widgets[id].visible, id .. " essential widget cannot be hidden")
	end

	for _, id in { "LightAttack", "Block", "Dash", "Charge" } do
		local touchState = HudLayoutModel.new("ThreeFingerClaw")
		TestKit.truthy(touchState.widgets[id].visible, id .. " visible on ThreeFingerClaw")
		HudLayoutModel.updateWidget(touchState, id, { visible = false }, 1920, 1080)
		TestKit.falsy(touchState.widgets[id].visible, id .. " non-essential can be hidden")
		HudLayoutModel.updateWidget(touchState, id, { visible = true }, 1920, 1080)
		TestKit.truthy(touchState.widgets[id].visible, id .. " non-essential can be shown")
		HudLayoutModel.updateWidget(touchState, id, { visible = false }, 1920, 1080)
		HudLayoutModel.resetWidgetToPreset(touchState, id, "ThreeFingerClaw")
		TestKit.truthy(
			touchState.widgets[id].visible,
			id .. " resetWidgetToPreset restores visibility"
		)
	end

	local tablet = HudLayoutModel.resetAll(original, "Tablet")
	TestKit.equal(tablet.preset, "Tablet")
	TestKit.equal(tablet.widgets.HealthHeader.scale, 1.08)
end

suite["keybind sanitization, overrides, reset, and serialization round-trip safely"] = function()
	TestKit.equal(HudLayoutModel.sanitizeKeybindLabel("  e "), "E")
	TestKit.equal(HudLayoutModel.sanitizeKeybindLabel("space"), "SPACE")
	TestKit.equal(HudLayoutModel.sanitizeKeybindLabel("m1"), "M1")
	TestKit.equal(HudLayoutModel.sanitizeKeybindLabel(""), nil)
	TestKit.equal(HudLayoutModel.sanitizeKeybindLabel("   "), nil)
	TestKit.equal(HudLayoutModel.sanitizeKeybindLabel("TOOLONG"), nil)
	TestKit.equal(HudLayoutModel.sanitizeKeybindLabel("F!"), nil)
	TestKit.equal(HudLayoutModel.sanitizeKeybindLabel(123), nil)

	local state = HudLayoutModel.new("Desktop")
	TestKit.equal(state.keybinds.LightAttack, "M1")
	TestKit.equal(state.keybinds.Block, "F")
	TestKit.equal(state.keybinds.Dash, "Q")
	TestKit.equal(state.keybinds.Ability1, "1")
	TestKit.equal(state.keybinds.Ability2, "2")
	TestKit.equal(state.keybinds.Ability3, "3")
	TestKit.equal(state.keybinds.Awaken, "G")
	TestKit.equal(state.keybinds.Charge, "R")

	TestKit.truthy(HudLayoutModel.setKeybind(state, "Block", "r"), "valid rebind")
	TestKit.equal(state.keybinds.Block, "R")
	TestKit.falsy(HudLayoutModel.setKeybind(state, "Block", "BAD!"), "punctuation rejected")
	TestKit.equal(state.keybinds.Block, "R")
	TestKit.falsy(HudLayoutModel.setKeybind(state, "Block", "ABCDEFG"), "overlong rejected")
	TestKit.falsy(HudLayoutModel.setKeybind(state, "UnknownAction", "X"), "unknown action rejected")

	local payload = HudLayoutModel.serialize(state)
	TestKit.equal(payload.kb.Block, "R")

	local restored, valid = HudLayoutModel.deserialize(payload, 1920, 1080)
	TestKit.truthy(valid, "deserialize valid with custom keybinds")
	TestKit.equal(restored.preset, "Desktop")
	TestKit.equal(restored.keybinds.Block, "R")
	TestKit.equal(restored.keybinds.Dash, "Q")

	-- Malformed keybind entries fall back to defaults safely
	payload.kb.Dash = "!!!"
	payload.kb.Ability1 = "TOOLONG123"
	local restoredBadKb, validBadKb = HudLayoutModel.deserialize(payload, 1920, 1080)
	TestKit.truthy(validBadKb, "payload remains valid with bad kb entries ignored")
	TestKit.equal(restoredBadKb.keybinds.Dash, "Q")
	TestKit.equal(restoredBadKb.keybinds.Ability1, "1")
	TestKit.equal(restoredBadKb.keybinds.Block, "R")

	-- Presets preserve custom keybinds; resetKeybinds and resetAll restore defaults
	local switched = HudLayoutModel.applyPreset(state, "Standard")
	TestKit.equal(switched.keybinds.Block, "R")
	HudLayoutModel.resetKeybinds(switched)
	TestKit.equal(switched.keybinds.Block, "F")
	local fullyReset = HudLayoutModel.resetAll(state, "Desktop")
	TestKit.equal(fullyReset.keybinds.Block, "F")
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

suite["the Tablet preset's size limit is the device class's"] = function()
	TestKit.equal(
		HudLayoutModel.TABLET_MIN_SHORT_SIDE,
		DeviceConfig.tabletMinShortSide,
		"one number"
	)
	TestKit.truthy(HudLayoutModel.presetFits("Tablet", 1024, 600), "at the limit")
	TestKit.falsy(HudLayoutModel.presetFits("Tablet", 1024, 599), "below it")
	TestKit.truthy(HudLayoutModel.presetFits("Desktop", 320, 240), "the others fit anywhere")
end

suite["a saved Custom layout keeps the box its preset gave the ability tiles, and only a known box"] = function()
	for _, name in { "Desktop", "ThreeFingerClaw" } do
		local state = HudLayoutModel.new(name)
		local before = state.widgets.AbilityStack
		state.preset = "Custom" -- what any edit does
		local restored = HudLayoutModel.deserialize(HudLayoutModel.serialize(state), 1920, 1080)
		TestKit.equal(restored.widgets.AbilityStack.width, before.width, name .. " width")
		TestKit.equal(restored.widgets.AbilityStack.height, before.height, name .. " height")
	end
	local saved = HudLayoutModel.serialize(HudLayoutModel.new("Desktop"))
	saved.preset = "Custom"
	saved.widgets.AbilityStack.w = 5000
	local restored = HudLayoutModel.deserialize(saved, 1920, 1080)
	local custom = HudLayoutModel.new("Custom").widgets.AbilityStack
	TestKit.equal(
		restored.widgets.AbilityStack.width,
		custom.width,
		"an unknown box is not restored"
	)
	TestKit.equal(restored.widgets.AbilityStack.height, custom.height, "nor half of it")
end

suite["a strip scaled up on a small screen stays whole"] = function()
	local state = HudLayoutModel.new("Desktop")
	HudLayoutModel.updateWidget(state, "AbilityStack", { scale = 1.45 }, 733, 391)
	local strip = HudLayoutModel.place(state, "AbilityStack", 733, 391)
	local width = strip.width * strip.scale
	local left = strip.posX * 733 - strip.anchorX * width
	TestKit.truthy(left >= 0 and left + width <= 733, "inside the screen")
end

suite["the meters stand on the strip at any strip size"] = function()
	for _, scale in { 0.65, 1, 1.45 } do
		for _, size in { { 1920, 1080 }, { 1280, 720 } } do
			local w, h = size[1], size[2]
			local state = HudLayoutModel.new("Desktop")
			HudLayoutModel.updateWidget(state, "AbilityStack", { scale = scale }, w, h)
			local strip = HudLayoutModel.place(state, "AbilityStack", w, h)
			local stripTop = strip.posY * h - strip.anchorY * strip.height * strip.scale
			for _, id in { "EnergyBar", "AwakeningMeter" } do
				local meter = HudLayoutModel.place(state, id, w, h)
				local bottom = meter.posY * h + (1 - meter.anchorY) * meter.height * meter.scale
				TestKit.truthy(
					math.abs(bottom - stripTop) < 0.01,
					id .. " meets the strip at " .. scale
				)
			end
		end
	end
end

suite["dragging a docked meter takes it off the dock, to the bottom of the screen"] = function()
	local state = HudLayoutModel.new("Desktop")
	local before = HudLayoutModel.place(state, "EnergyBar", 1920, 1080)
	HudLayoutModel.updateWidget(state, "EnergyBar", { posX = 0.1, posY = before.posY }, 1920, 1080)
	local same = HudLayoutModel.place(state, "EnergyBar", 1920, 1080)
	TestKit.truthy(math.abs(same.posY - before.posY) < 1e-6, "no jump when the drag starts")
	HudLayoutModel.updateWidget(state, "EnergyBar", { posY = 1 }, 1920, 1080)
	local low = HudLayoutModel.place(state, "EnergyBar", 1920, 1080)
	local bottom = low.posY * 1080 + (1 - low.anchorY) * low.height * low.scale
	TestKit.truthy(math.abs(bottom - 1072) < 0.01, "on the bottom margin")
end

suite["desktop health sits bottom left, level with the hotbar, and clear of the dock when narrow"] = function()
	local state = HudLayoutModel.new("Desktop")
	for _, size in { { 1920, 1080 }, { 1280, 720 } } do
		local w, h = size[1], size[2]
		local top, bottom = drawnEdges(state, "HealthHeader", w, h)
		local _, stripBottom = drawnEdges(state, "AbilityStack", w, h)
		TestKit.truthy(math.abs(bottom - stripBottom) < 0.01, "level at " .. w)
		TestKit.truthy(top > h / 2, "in the lower half")
	end
	for _, size in { { 1024, 600 }, { 733, 480 } } do
		local w, h = size[1], size[2]
		local _, bottom = drawnEdges(state, "HealthHeader", w, h)
		local meterTop = drawnEdges(state, "EnergyBar", w, h)
		TestKit.truthy(bottom <= meterTop + 0.01, "above the dock at " .. w)
	end
end

suite["a customized desktop keeps health on screen and clear of the meters"] = function()
	-- A big health display under a hotbar dragged up: it stops at the top margin instead of leaving the screen.
	local raised = HudLayoutModel.new("Desktop")
	HudLayoutModel.updateWidget(raised, "HealthHeader", { scale = 1.45 }, 733, 391)
	HudLayoutModel.updateWidget(raised, "AbilityStack", { posY = 248 / 391 }, 733, 391)
	local top = drawnEdges(raised, "HealthHeader", 733, 391)
	TestKit.truthy(top >= HudLayoutModel.SAFE_MARGIN_PX - 0.01, "on screen")
	-- A small hotbar under full-size meters: health beside the strip must still clear the wider energy meter.
	local small = HudLayoutModel.new("Desktop")
	HudLayoutModel.updateWidget(small, "AbilityStack", { scale = 0.65 }, 900, 600)
	local _, bottom = drawnEdges(small, "HealthHeader", 900, 600)
	local meterTop = drawnEdges(small, "EnergyBar", 900, 600)
	TestKit.truthy(bottom <= meterTop + 0.01, "above the meters")
end

-- The first visible widget a `width` x `height` area ending at `bottom`, centered across the screen, runs into.
local function inTheWay(
	state: HudLayoutModel.LayoutState,
	w: number,
	h: number,
	width: number,
	height: number,
	bottom: number
): string?
	for id, widget in state.widgets do
		if widget.visible then
			local placed = HudLayoutModel.place(state, id, w, h)
			local own = placed.width * placed.scale
			local x = placed.posX * w - placed.anchorX * own
			local y, under = drawnEdges(state, id, w, h)
			local across = x < (w + width) / 2 and x + own > (w - width) / 2
			if across and y < bottom - 0.01 and under > bottom - height + 0.01 then
				return id
			end
		end
	end
	return nil
end

-- The notice the meter asks room for (its words, 340 x 44, scaled with it): on screen, and clear of every widget
-- wherever the screen has that much free space.
local function assertNoticeClear(
	state: HudLayoutModel.LayoutState,
	w: number,
	h: number,
	label: string
)
	local scale = HudLayoutModel.place(state, "AwakeningMeter", w, h).scale
	local width, height = 340 * scale, 44 * scale
	local margin = HudLayoutModel.SAFE_MARGIN_PX
	local bottom = HudLayoutModel.noticeBottom(state, w, h, width, height)
	TestKit.truthy(bottom - height >= margin - 0.01 and bottom <= h, "on screen " .. label)
	local hit = inTheWay(state, w, h, width, height, bottom)
	if hit == nil then
		return
	end
	for free = h - margin, margin + height, -1 do
		TestKit.truthy(
			inTheWay(state, w, h, width, height + 2 * margin, free + margin) ~= nil,
			`covers {hit} with free space at {free}, {label}`
		)
	end
end

suite["a notice stays on screen and clear of the widgets, in every preset"] = function()
	local presets = {
		"Desktop",
		"Standard",
		"ThreeFingerClaw",
		"FourFingerClaw",
		"Tablet",
		"LeftHanded",
		"Minimalist",
	}
	for _, preset in presets do
		for _, size in { { 733, 391 }, { 844, 390 }, { 1280, 720 }, { 1920, 1080 } } do
			local state = HudLayoutModel.new(preset :: HudLayoutModel.PresetName)
			assertNoticeClear(state, size[1], size[2], `{preset} {size[1]}`)
		end
	end
	-- Where the reviewers found it on the health bar, and on the default desktop: always clear.
	for _, case in { { "Standard", 733, 391 }, { "Desktop", 733, 391 }, { "Desktop", 1920, 1080 } } do
		local state = HudLayoutModel.new(case[1] :: HudLayoutModel.PresetName)
		local w, h = case[2] :: number, case[3] :: number
		local bottom = HudLayoutModel.noticeBottom(state, w, h, 340, 44)
		TestKit.equal(inTheWay(state, w, h, 340, 44, bottom), nil, case[1] :: string)
	end
end

suite["a notice sits over the meters, not in the margin under them, on tall screens"] = function()
	for _, preset in { "Desktop", "Standard", "Minimalist" } do
		for _, size in { { 1366, 900 }, { 1920, 1080 }, { 2560, 1440 } } do
			local state = HudLayoutModel.new(preset :: HudLayoutModel.PresetName)
			local bottom = HudLayoutModel.noticeBottom(state, size[1], size[2], 340, 44)
			for _, id in { "EnergyBar", "AwakeningMeter" } do
				local top = drawnEdges(state, id, size[1], size[2])
				TestKit.truthy(bottom <= top, `over {id}, {preset} {size[1]}`)
			end
		end
	end
end

suite["a notice finds the free space when a widget was dragged away from the dock"] = function()
	local meter = HudLayoutModel.new("Standard")
	HudLayoutModel.updateWidget(meter, "EnergyBar", { posY = 0.58 }, 733, 391)
	assertNoticeClear(meter, 733, 391, "Standard, dragged meter")
	local strip = HudLayoutModel.new("Minimalist")
	HudLayoutModel.updateWidget(strip, "AbilityStack", { posY = 0.61 }, 733, 391)
	assertNoticeClear(strip, 733, 391, "Minimalist, dragged strip")
end

suite["a notice stays clear of widgets the player resized"] = function()
	for _, resized in
		{ { "HealthHeader", 1.45 }, { "AwakeningMeter", 0.65 }, { "AwakeningMeter", 1.45 } }
	do
		local state = HudLayoutModel.new("Desktop")
		HudLayoutModel.updateWidget(
			state,
			resized[1] :: string,
			{ scale = resized[2] :: number },
			733,
			391
		)
		assertNoticeClear(state, 733, 391, `{resized[1]} {resized[2]}`)
	end
end

suite["health keeps its place when the dock leaves no room above it"] = function()
	local state = HudLayoutModel.new("Desktop")
	HudLayoutModel.updateWidget(state, "HealthHeader", { scale = 1.45 }, 733, 391)
	HudLayoutModel.updateWidget(state, "AbilityStack", { posY = 248 / 391 }, 733, 391)
	local placed = HudLayoutModel.place(state, "HealthHeader", 733, 391)
	local own = HudLayoutModel.clampToScreen(state.widgets.HealthHeader, 733, 391)
	TestKit.equal(placed.posY, own.posY, "not pushed into the meters")
end

return suite
