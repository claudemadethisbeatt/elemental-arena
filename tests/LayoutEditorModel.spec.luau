--!strict

local HudLayoutModel = require("../src/client/Hud/HudLayoutModel")
local LayoutEditorModel = require("../src/client/Hud/LayoutEditorModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local NAN = 0 / 0
-- The sizes the preset overlap test checks, plus the two the layout is designed around.
local VIEWPORTS = { { 733, 391 }, { 1024, 768 }, { 1280, 720 }, { 1920, 1080 } }

local SMALL_VIEWPORTS = { { 568, 284 }, { 640, 324 }, { 733, 355 } }

local function near(actual: number, expected: number, message: string)
	TestKit.truthy(math.abs(actual - expected) < 1e-9, message)
end

-- A widget's box on a screen, the way the preset overlap test computes it.
local function box(widget: HudLayoutModel.WidgetTransform, vw: number, vh: number)
	local width, height = widget.width * widget.scale, widget.height * widget.scale
	local left = widget.posX * vw - widget.anchorX * width
	local top = widget.posY * vh - widget.anchorY * height
	return left, top, left + width, top + height
end

suite["the preset buttons offer every preset but Custom, and each one applies"] = function()
	local buttons = LayoutEditorModel.PRESET_BUTTONS
	TestKit.equal(#buttons, #HudLayoutModel.PRESET_ORDER - 1, "all but one")
	TestKit.falsy(table.find(buttons, "Custom"), "Custom is what an edit makes, not a button")
	for _, name in HudLayoutModel.PRESET_ORDER do
		if name == "Custom" then
			continue
		end
		TestKit.truthy(table.find(buttons, name), name .. " has a button")
		local applied =
			LayoutEditorModel.applyPreset(HudLayoutModel.new("Standard"), name, 1920, 1080)
		TestKit.truthy(applied and applied.preset == name, name .. " applies")
	end
	local state = HudLayoutModel.new("Standard")
	TestKit.equal(
		LayoutEditorModel.applyPreset(state, "Custom", 1920, 1080),
		nil,
		"Custom is not offered"
	)
	TestKit.equal(
		LayoutEditorModel.applyPreset(state, "Bogus", 1920, 1080),
		nil,
		"an unknown name is refused"
	)
	TestKit.equal(
		LayoutEditorModel.applyPreset(state, "", 1920, 1080),
		nil,
		"an empty name is refused"
	)
end

suite["a preset button replaces the edits and leaves the old layout alone"] = function()
	local state = HudLayoutModel.new("Standard")
	LayoutEditorModel.drag(state, "HealthHeader", 0.985, 0.025, -400, 300, 1920, 1080)
	local before = state.widgets.HealthHeader.posX
	local applied = LayoutEditorModel.applyPreset(state, "LeftHanded", 1920, 1080)
	TestKit.truthy(applied ~= nil and applied ~= state, "a new layout")
	local fresh = HudLayoutModel.new("LeftHanded")
	if applied then
		near(applied.widgets.HealthHeader.posX, fresh.widgets.HealthHeader.posX, "preset position")
	end
	near(state.widgets.HealthHeader.posX, before, "the layout it came from is untouched")
end

suite["a drag moves a widget by the pointer's travel, as a share of the screen"] = function()
	local state = HudLayoutModel.new("Standard")
	local widget = state.widgets.HealthHeader
	local startX, startY = widget.posX, widget.posY
	TestKit.truthy(
		LayoutEditorModel.drag(state, "HealthHeader", startX, startY, 192, 108, 1920, 1080),
		"moved"
	)
	near(state.widgets.HealthHeader.posX, startX + 0.1, "a tenth of the width to the right")
	near(state.widgets.HealthHeader.posY, startY + 0.1, "a tenth of the height down")
	TestKit.equal(state.preset, "Custom", "an edit makes the layout Custom")
	-- The same pointer travel on a narrower screen is a larger share of it.
	local narrow = HudLayoutModel.new("Standard")
	LayoutEditorModel.drag(narrow, "HealthHeader", startX, startY, 192, 0, 960, 540)
	near(narrow.widgets.HealthHeader.posX, startX + 0.2, "192 px is a fifth of 960")
end

suite["a drag is measured from where the widget was grabbed, not from where it is"] = function()
	local state = HudLayoutModel.new("Standard")
	local startX, startY = state.widgets.HealthHeader.posX, state.widgets.HealthHeader.posY
	LayoutEditorModel.drag(state, "HealthHeader", startX, startY, 100, 0, 1920, 1080)
	LayoutEditorModel.drag(state, "HealthHeader", startX, startY, 100, 0, 1920, 1080)
	near(state.widgets.HealthHeader.posX, startX + 100 / 1920, "the second event does not add")
end

suite["no drag can take a widget off the screen, at any size"] = function()
	for _, vp in VIEWPORTS do
		for _, id in HudLayoutModel.WIDGET_IDS do
			for _, travel in { { 9e5, 9e5 }, { -9e5, -9e5 }, { 9e5, -9e5 }, { -9e5, 9e5 } } do
				local state = HudLayoutModel.new("ThreeFingerClaw")
				local widget = state.widgets[id]
				LayoutEditorModel.drag(
					state,
					id,
					widget.posX,
					widget.posY,
					travel[1],
					travel[2],
					vp[1],
					vp[2]
				)
				local left, top, right, bottom = box(state.widgets[id], vp[1], vp[2])
				local where = string.format("%s at %dx%d", id, vp[1], vp[2])
				TestKit.truthy(left >= HudLayoutModel.SAFE_MARGIN_PX - 1e-6, where .. " left edge")
				TestKit.truthy(top >= HudLayoutModel.SAFE_MARGIN_PX - 1e-6, where .. " top edge")
				TestKit.truthy(
					right <= vp[1] - HudLayoutModel.SAFE_MARGIN_PX + 1e-6,
					where .. " right"
				)
				TestKit.truthy(
					bottom <= vp[2] - HudLayoutModel.SAFE_MARGIN_PX + 1e-6,
					where .. " bottom"
				)
			end
		end
	end
end

suite["a pointer that is not a number leaves the widget where it was"] = function()
	local inf = math.huge
	for _, bad in { NAN, inf, -inf } do
		local state = HudLayoutModel.new("Standard")
		local before = state.widgets.HealthHeader.posX
		TestKit.falsy(
			LayoutEditorModel.drag(state, "HealthHeader", 0.5, 0.5, bad, 0, 1920, 1080),
			"a bad delta"
		)
		TestKit.falsy(
			LayoutEditorModel.drag(state, "HealthHeader", bad, 0.5, 0, 0, 1920, 1080),
			"a bad start"
		)
		near(state.widgets.HealthHeader.posX, before, "unmoved")
		TestKit.equal(state.preset, "Standard", "and not turned into Custom")
	end
	local state = HudLayoutModel.new("Standard")
	TestKit.falsy(
		LayoutEditorModel.drag(state, "HealthHeader", 0.5, 0.5, 5, 5, 0, 1080),
		"no width"
	)
	TestKit.falsy(
		LayoutEditorModel.drag(state, "Nope", 0.5, 0.5, 5, 5, 1920, 1080),
		"no such widget"
	)
end

suite["scale steps by 0.05 and stops at the model's limits"] = function()
	local state = HudLayoutModel.new("Standard")
	TestKit.truthy(LayoutEditorModel.stepScale(state, "HealthHeader", 1, 1920, 1080), "bigger")
	near(state.widgets.HealthHeader.scale, 1.05, "one step up from 1.00")
	LayoutEditorModel.stepScale(state, "HealthHeader", -1, 1920, 1080)
	LayoutEditorModel.stepScale(state, "HealthHeader", -1, 1920, 1080)
	near(state.widgets.HealthHeader.scale, 0.95, "two steps down")
	for _ = 1, 60 do
		LayoutEditorModel.stepScale(state, "LightAttack", -1, 1920, 1080)
	end
	near(state.widgets.LightAttack.scale, HudLayoutModel.MIN_SCALE, "the smallest")
	for _ = 1, 60 do
		LayoutEditorModel.stepScale(state, "LightAttack", 1, 1920, 1080)
	end
	near(state.widgets.LightAttack.scale, HudLayoutModel.MAX_SCALE, "the largest")
	TestKit.falsy(LayoutEditorModel.stepScale(state, "HealthHeader", 0, 1920, 1080), "no zero step")
	TestKit.falsy(LayoutEditorModel.stepScale(state, "HealthHeader", 2, 1920, 1080), "no jump")
	TestKit.falsy(LayoutEditorModel.stepScale(state, "HealthHeader", NAN, 1920, 1080), "no NaN")
	TestKit.falsy(LayoutEditorModel.stepScale(state, "Nope", 1, 1920, 1080), "no such widget")
end

suite["a widget scaled up against a screen edge is pulled back onto the screen"] = function()
	local state = HudLayoutModel.new("Standard")
	-- Into the bottom right corner first, where growing would push it off.
	local header = state.widgets.HealthHeader
	LayoutEditorModel.drag(state, "HealthHeader", header.posX, header.posY, 9e5, 9e5, 733, 391)
	for _ = 1, 60 do
		LayoutEditorModel.stepScale(state, "HealthHeader", 1, 733, 391)
	end
	near(state.widgets.HealthHeader.scale, HudLayoutModel.MAX_SCALE, "it did grow")
	local left, top, right, bottom = box(state.widgets.HealthHeader, 733, 391)
	TestKit.truthy(left >= 8 - 1e-6 and top >= 8 - 1e-6, "inside, top left")
	TestKit.truthy(right <= 733 - 8 + 1e-6 and bottom <= 391 - 8 + 1e-6, "inside, bottom right")
end

suite["opacity steps by 0.05, and an essential widget stays above its floor"] = function()
	local state = HudLayoutModel.new("Standard")
	LayoutEditorModel.stepOpacity(state, "HealthHeader", -1, 1920, 1080)
	near(state.widgets.HealthHeader.opacity, 0.90, "0.95 down one step")
	for _ = 1, 60 do
		LayoutEditorModel.stepOpacity(state, "HealthHeader", -1, 1920, 1080)
	end
	near(state.widgets.HealthHeader.opacity, HudLayoutModel.MIN_VISIBLE_OPACITY, "essential floor")
	local touch = HudLayoutModel.new("ThreeFingerClaw")
	for _ = 1, 60 do
		LayoutEditorModel.stepOpacity(touch, "Dash", -1, 1920, 1080)
	end
	near(touch.widgets.Dash.opacity, HudLayoutModel.MIN_OPACITY, "a button may go fainter")
	for _ = 1, 60 do
		LayoutEditorModel.stepOpacity(touch, "Dash", 1, 1920, 1080)
	end
	near(touch.widgets.Dash.opacity, HudLayoutModel.MAX_OPACITY, "and back to full")
	TestKit.falsy(LayoutEditorModel.stepOpacity(touch, "Dash", 0.5, 1920, 1080), "no half step")
end

suite["an essential widget cannot be hidden; a button can, and comes back"] = function()
	local state = HudLayoutModel.new("ThreeFingerClaw")
	for _, id in { "HealthHeader", "AbilityStack", "AwakeningMeter", "EnergyBar" } do
		TestKit.falsy(LayoutEditorModel.toggleVisible(state, id, 1920, 1080), id .. " is locked")
		TestKit.truthy(state.widgets[id].visible, id .. " is still shown")
		TestKit.equal(
			LayoutEditorModel.visibilityText(state.widgets[id]),
			"ALWAYS ON (ESSENTIAL)",
			id
		)
	end
	TestKit.equal(state.preset, "ThreeFingerClaw", "a refused toggle is not an edit")
	TestKit.equal(LayoutEditorModel.visibilityText(state.widgets.Dash), "SHOWN", "shown")
	TestKit.truthy(LayoutEditorModel.toggleVisible(state, "Dash", 1920, 1080), "hidden")
	TestKit.falsy(state.widgets.Dash.visible, "now hidden")
	TestKit.equal(LayoutEditorModel.visibilityText(state.widgets.Dash), "HIDDEN", "hidden")
	TestKit.truthy(LayoutEditorModel.toggleVisible(state, "Dash", 1920, 1080), "shown again")
	TestKit.truthy(state.widgets.Dash.visible, "back")
	TestKit.falsy(LayoutEditorModel.toggleVisible(state, "Nope", 1920, 1080), "no such widget")
end

suite["reset all goes back to the device's preset, not to a fixed one"] = function()
	for _, device in { "ThreeFingerClaw", "Tablet", "Standard" } do
		local state = HudLayoutModel.new(device :: HudLayoutModel.PresetName)
		LayoutEditorModel.drag(state, "HealthHeader", 0.5, 0.5, 200, 100, 1920, 1080)
		LayoutEditorModel.stepScale(state, "AbilityStack", 1, 1920, 1080)
		local reset = LayoutEditorModel.resetAll(state, device :: HudLayoutModel.PresetName)
		local expected = HudLayoutModel.new(device :: HudLayoutModel.PresetName)
		TestKit.equal(reset.preset, device, device .. " is the preset again")
		for _, id in HudLayoutModel.WIDGET_IDS do
			near(reset.widgets[id].posX, expected.widgets[id].posX, device .. " " .. id .. " x")
			near(
				reset.widgets[id].scale,
				expected.widgets[id].scale,
				device .. " " .. id .. " scale"
			)
			TestKit.equal(reset.widgets[id].visible, expected.widgets[id].visible, id .. " shown")
		end
	end
end

suite["reset selected returns one widget to the device preset and keeps the other edits"] = function()
	local state = HudLayoutModel.new("ThreeFingerClaw")
	local untouched = state.widgets.Block.posX
	LayoutEditorModel.drag(state, "Dash", state.widgets.Dash.posX, 0.5, -300, 0, 1920, 1080)
	LayoutEditorModel.drag(state, "Block", state.widgets.Block.posX, 0.5, -300, 0, 1920, 1080)
	TestKit.truthy(LayoutEditorModel.resetWidget(state, "Dash", "ThreeFingerClaw"), "reset")
	local fresh = HudLayoutModel.new("ThreeFingerClaw")
	near(state.widgets.Dash.posX, fresh.widgets.Dash.posX, "Dash is back")
	near(state.widgets.Dash.posY, fresh.widgets.Dash.posY, "Dash is back, vertically")
	TestKit.truthy(math.abs(state.widgets.Block.posX - untouched) > 0.01, "Block keeps its edit")
	TestKit.falsy(LayoutEditorModel.resetWidget(state, "Nope", "ThreeFingerClaw"), "no such widget")
end

suite["the readouts say what the widget has"] = function()
	local state = HudLayoutModel.new("Standard")
	TestKit.equal(LayoutEditorModel.scaleText(state.widgets.HealthHeader), "SCALE  1.00x", "scale")
	TestKit.equal(
		LayoutEditorModel.opacityText(state.widgets.HealthHeader),
		"OPACITY  95%",
		"opacity"
	)
	LayoutEditorModel.stepScale(state, "HealthHeader", -1, 1920, 1080)
	LayoutEditorModel.stepOpacity(state, "HealthHeader", -1, 1920, 1080)
	TestKit.equal(LayoutEditorModel.scaleText(state.widgets.HealthHeader), "SCALE  0.95x", "down")
	TestKit.equal(
		LayoutEditorModel.opacityText(state.widgets.HealthHeader),
		"OPACITY  90%",
		"fainter"
	)
end

suite["the chip covers no widget of any preset, at every size the presets are meant for"] = function()
	local sizes = table.clone(VIEWPORTS)
	-- The HUD's space is the viewport less Roblox's top bar (36 px), so a phone's gui is shorter than its screen.
	table.move(SMALL_VIEWPORTS, 1, #SMALL_VIEWPORTS, #sizes + 1, sizes)
	for _, name in HudLayoutModel.PRESET_ORDER do
		for _, vp in sizes do
			if not HudLayoutModel.presetFits(name, vp[1], vp[2]) then
				continue
			end
			local state = HudLayoutModel.new(name)
			local x, y = LayoutEditorModel.chipPosition(state, vp[1], vp[2])
			local where = string.format("%s at %dx%d", name, vp[1], vp[2])
			TestKit.truthy(x >= 0 and y >= 0, where .. ": inside, top left")
			TestKit.truthy(x + LayoutEditorModel.CHIP_WIDTH <= vp[1], where .. ": inside, right")
			TestKit.truthy(y + LayoutEditorModel.CHIP_HEIGHT <= vp[2], where .. ": inside, bottom")
			for _, id in HudLayoutModel.WIDGET_IDS do
				local widget = HudLayoutModel.clampToScreen(state.widgets[id], vp[1], vp[2])
				local left, top, right, bottom = box(widget, vp[1], vp[2])
				local overlapX = math.min(right, x + LayoutEditorModel.CHIP_WIDTH)
					- math.max(left, x)
				local overlapY = math.min(bottom, y + LayoutEditorModel.CHIP_HEIGHT)
					- math.max(top, y)
				TestKit.truthy(overlapX <= 0.5 or overlapY <= 0.5, where .. ": chip covers " .. id)
			end
		end
	end
end

suite["the chip sits top left unless a widget is there, then moves"] = function()
	-- The left-handed layout puts the health header at the top right, leaving the top left free.
	local lefty = HudLayoutModel.new("LeftHanded")
	local x, y = LayoutEditorModel.chipPosition(lefty, 1920, 1080)
	TestKit.equal(x, 10, "top left, x")
	TestKit.equal(y, 10, "top left, y")
	-- The standard layout puts the health header at the top left; the chip steps aside.
	local standard = HudLayoutModel.new("Standard")
	local movedX, movedY = LayoutEditorModel.chipPosition(standard, 733, 391)
	TestKit.truthy(movedX ~= 10 or movedY ~= 10, "not under the header")
	-- Drag the header into the top left of a left-handed layout: the chip leaves that corner too.
	local dragged = HudLayoutModel.new("LeftHanded")
	LayoutEditorModel.drag(dragged, "HealthHeader", 0.985, 0.025, -1900, 0, 1920, 1080)
	local draggedX, draggedY = LayoutEditorModel.chipPosition(dragged, 1920, 1080)
	TestKit.truthy(
		draggedX ~= 10 or draggedY ~= 10,
		"an edit that covers the corner moves the chip"
	)
end

suite["on a small screen an edit keeps the scale the player chose, not the scale fitted to the screen"] = function()
	local state = HudLayoutModel.new("ThreeFingerClaw")
	local before = state.widgets.HealthHeader.scale
	TestKit.truthy(
		LayoutEditorModel.stepScale(state, "HealthHeader", 1, 568, 284),
		"a step applies"
	)
	near(
		state.widgets.HealthHeader.scale,
		before + LayoutEditorModel.SCALE_STEP,
		"one step up, once"
	)
	LayoutEditorModel.drag(state, "HealthHeader", 0.98, 0.03, -20, 10, 568, 284)
	LayoutEditorModel.stepOpacity(state, "HealthHeader", -1, 568, 284)
	near(
		state.widgets.HealthHeader.scale,
		before + LayoutEditorModel.SCALE_STEP,
		"a drag or an opacity step leaves it"
	)
	for _ = 1, 3 do
		LayoutEditorModel.stepScale(state, "HealthHeader", 1, 568, 284)
	end
	near(
		state.widgets.HealthHeader.scale,
		before + 4 * LayoutEditorModel.SCALE_STEP,
		"and four steps are four steps"
	)
end

suite["the Tablet button is offered only on a screen a tablet has"] = function()
	TestKit.truthy(LayoutEditorModel.offered("Tablet", 1024, 768), "a tablet-sized screen")
	TestKit.falsy(LayoutEditorModel.offered("Tablet", 733, 391), "a phone's screen")
	TestKit.falsy(LayoutEditorModel.offered("Tablet", 1280, 599), "the short side decides")
	TestKit.truthy(
		LayoutEditorModel.offered("LeftHanded", 568, 284),
		"every other preset is offered everywhere"
	)
	TestKit.falsy(LayoutEditorModel.offered("Custom", 1920, 1080), "Custom is not a button")
	TestKit.equal(
		LayoutEditorModel.applyPreset(HudLayoutModel.new("ThreeFingerClaw"), "Tablet", 733, 391),
		nil,
		"applying it on a phone is refused, not just hidden"
	)
end

suite["resetting one widget to another preset's marks the layout Custom"] = function()
	local state = HudLayoutModel.new("Desktop")
	TestKit.truthy(
		LayoutEditorModel.resetWidget(state, "Dash", "ThreeFingerClaw"),
		"the reset applies"
	)
	TestKit.equal(state.preset, "Custom", "a mix of two presets is neither")
	local same = HudLayoutModel.new("ThreeFingerClaw")
	LayoutEditorModel.resetWidget(same, "Dash", "ThreeFingerClaw")
	TestKit.equal(same.preset, "ThreeFingerClaw", "the preset's own widget keeps the name")
end

suite["every widget and every preset has a name the player reads"] = function()
	for _, id in HudLayoutModel.WIDGET_IDS do
		local name = LayoutEditorModel.WIDGET_NAMES[id]
		TestKit.truthy(type(name) == "string" and #name > 0, id .. " has a name")
	end
	TestKit.equal(LayoutEditorModel.WIDGET_NAMES.HealthHeader, "Health", "health")
	TestKit.equal(LayoutEditorModel.WIDGET_NAMES.LightAttack, "Attack", "attack")
	for _, preset in HudLayoutModel.PRESET_ORDER do
		local name = LayoutEditorModel.PRESET_NAMES[preset]
		TestKit.truthy(type(name) == "string" and #name > 0, preset .. " has a name")
	end
	TestKit.equal(LayoutEditorModel.PRESET_NAMES.ThreeFingerClaw, "Three-finger claw", "spaced")
end

suite["the panel docks to the side away from the selected widget"] = function()
	-- Standard puts the health header top left, left-handed puts it top right.
	local standard = HudLayoutModel.new("Standard")
	TestKit.equal(
		LayoutEditorModel.panelSide(standard, "HealthHeader", 1920, 1080),
		"Right",
		"left"
	)
	local lefty = HudLayoutModel.new("LeftHanded")
	TestKit.equal(LayoutEditorModel.panelSide(lefty, "HealthHeader", 1920, 1080), "Left", "right")
	-- Dragged across the middle, the panel changes sides with it.
	local header = standard.widgets.HealthHeader
	LayoutEditorModel.drag(standard, "HealthHeader", header.posX, header.posY, 1500, 0, 1920, 1080)
	TestKit.equal(
		LayoutEditorModel.panelSide(standard, "HealthHeader", 1920, 1080),
		"Left",
		"moved"
	)
	-- The side follows the box the controller draws, so a small screen agrees with a large one.
	TestKit.equal(LayoutEditorModel.panelSide(lefty, "HealthHeader", 568, 284), "Left", "small")
end

suite["the bars show where scale and opacity sit between their limits"] = function()
	local state = HudLayoutModel.new("Standard")
	local dash = state.widgets.Dash
	dash.scale = HudLayoutModel.MIN_SCALE
	near(LayoutEditorModel.scaleFraction(dash), 0, "smallest")
	dash.scale = HudLayoutModel.MAX_SCALE
	near(LayoutEditorModel.scaleFraction(dash), 1, "largest")
	dash.scale = 1
	local expected = (1 - HudLayoutModel.MIN_SCALE)
		/ (HudLayoutModel.MAX_SCALE - HudLayoutModel.MIN_SCALE)
	near(LayoutEditorModel.scaleFraction(dash), expected, "in between")
	dash.scale = NAN
	near(LayoutEditorModel.scaleFraction(dash), 0, "not a number")
	dash.opacity = HudLayoutModel.MIN_OPACITY
	near(LayoutEditorModel.opacityFraction(dash), 0, "a button's faintest")
	-- An essential widget's bar starts at its legibility floor, the lowest it can go.
	local health = state.widgets.HealthHeader
	health.opacity = HudLayoutModel.MIN_VISIBLE_OPACITY
	near(LayoutEditorModel.opacityFraction(health), 0, "an essential widget's faintest")
	health.opacity = HudLayoutModel.MAX_OPACITY
	near(LayoutEditorModel.opacityFraction(health), 1, "full")
end

suite["the panel's picker reaches every widget, so one the panel covers can still be selected"] = function()
	local ids = HudLayoutModel.WIDGET_IDS
	local seen: { [string]: boolean } = {}
	local id = ids[1]
	for _ = 1, #ids do
		seen[id] = true
		id = LayoutEditorModel.cycle(id, 1)
	end
	TestKit.equal(id, ids[1], "a full turn comes back")
	for _, each in ids do
		TestKit.truthy(seen[each], each .. " is reached")
	end
	TestKit.equal(LayoutEditorModel.cycle(ids[1], -1), ids[#ids], "back from the first is the last")
	TestKit.equal(
		LayoutEditorModel.cycle(LayoutEditorModel.cycle(ids[3], 1), -1),
		ids[3],
		"and steps undo"
	)
	-- Selecting a covered widget docks the panel on its other side, so almost all of it is uncovered.
	local state = HudLayoutModel.new("ThreeFingerClaw")
	for _, vp in { { 568, 284 }, { 733, 355 } } do
		local width, height = vp[1], vp[2]
		for _, each in ids do
			local rect = LayoutEditorModel.widgetBox(state, each, width, height)
			local side = LayoutEditorModel.panelSide(state, each, width, height)
			local panelL = if side == "Left" then 10 else width - 10 - 280
			local covered = math.max(0, math.min(rect.r, panelL + 280) - math.max(rect.l, panelL))
			local share = covered / math.max(1e-9, rect.r - rect.l)
			TestKit.truthy(
				share <= 0.1,
				string.format(
					"%s at %dx%d: %.0f%% under the panel",
					each,
					width,
					height,
					share * 100
				)
			)
		end
	end
end

return suite
