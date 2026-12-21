--!strict
local HudLayoutModel = require("../src/client/Hud/HudLayoutModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

type Box = { name: string, left: number, right: number, top: number, bottom: number }

local function box(name: string, w: any, vw: number, vh: number, hudScale: number): Box
	local c = HudLayoutModel.clampToScreen(w, vw, vh, hudScale)
	local pixels = HudLayoutModel.pixelScale(c, vw, vh, hudScale)
	local left = c.posX * vw - c.anchorX * c.width * pixels
	local top = c.posY * vh - c.anchorY * c.height * pixels
	return {
		name = name,
		left = left,
		right = left + c.width * pixels,
		top = top,
		bottom = top + c.height * pixels,
	}
end

local function overlap(a: Box, b: Box): boolean
	return a.left < b.right - 0.5
		and b.left < a.right - 0.5
		and a.top < b.bottom - 0.5
		and b.top < a.bottom - 0.5
end

suite["every preset has every widget, whole and on the screen, at every size and HUD scale"] = function()
	TestKit.equal(#HudLayoutModel.PRESET_ORDER, 8)
	for _, name in HudLayoutModel.PRESET_ORDER do
		TestKit.truthy(HudLayoutModel.isPresetName(name), "missing preset " .. name)
		local state = HudLayoutModel.new(name)
		TestKit.equal(state.preset, name)
		for _, id in HudLayoutModel.WIDGET_IDS do
			local w = state.widgets[id]
			TestKit.truthy(w ~= nil, name .. " missing widget " .. id)
			for _, vp in
				{ { 1920, 1080 }, { 1280, 720 }, { 1024, 768 }, { 812, 375 }, { 667, 375 } }
			do
				for _, hudScale in { 0.8, 1, 1.2 } do
					local b = box(id, w, vp[1], vp[2], hudScale)
					local m = HudLayoutModel.SAFE_MARGIN_PX
					TestKit.truthy(
						b.left >= m - 1e-3
							and b.right <= vp[1] - m + 1e-3
							and b.top >= m - 1e-3
							and b.bottom <= vp[2] - m + 1e-3,
						string.format("%s.%s leaves %dx%d", name, id, vp[1], vp[2])
					)
				end
			end
		end
	end
end

suite["nothing shown covers anything else, nor Roblox's own thumbstick corner and jump button"] = function()
	local screens: { [string]: { { number } } } = {
		Desktop = { { 1920, 1080 }, { 1280, 720 }, { 1024, 768 } },
		Minimalist = { { 1920, 1080 }, { 1280, 720 } },
		Custom = { { 1920, 1080 } },
		Standard = { { 812, 375 }, { 932, 430 }, { 736, 414 } },
		ThreeFingerClaw = { { 812, 375 }, { 932, 430 }, { 736, 414 } },
		FourFingerClaw = { { 812, 375 }, { 932, 430 } },
		LeftHanded = { { 812, 375 }, { 932, 430 }, { 736, 414 } },
		Tablet = { { 1024, 768 }, { 1180, 820 }, { 1366, 1024 } },
	}
	local found = {}
	for name, sizes in screens do
		local state = HudLayoutModel.new(name :: any)
		for _, vp in sizes do
			local boxes: { Box } = {}
			for _, id in HudLayoutModel.WIDGET_IDS do
				if state.widgets[id].visible then
					table.insert(boxes, box(id, state.widgets[id], vp[1], vp[2], 1))
				end
			end
			if
				name ~= "Desktop"
				and name ~= "Minimalist"
				and name ~= "Custom"
				and name ~= "LeftHanded"
			then
				-- Roblox's jump button: 70 px on a small screen, 120 on a large one, in the corner
				local small = math.min(vp[1], vp[2]) <= 500
				local size = if small then 70 else 120
				local inset = if small then { 95, 90 } else { 170, 210 }
				table.insert(boxes, {
					name = "Roblox jump",
					left = vp[1] - inset[1],
					right = vp[1] - inset[1] + size,
					top = vp[2] - inset[2],
					bottom = vp[2] - inset[2] + size,
				})
				table.insert(boxes, {
					name = "thumbstick",
					left = 0,
					right = vp[1] * 0.24,
					top = vp[2] * 0.52,
					bottom = vp[2],
				})
			end
			for i = 1, #boxes do
				for j = i + 1, #boxes do
					if overlap(boxes[i], boxes[j]) then
						table.insert(
							found,
							string.format(
								"%s %dx%d: %s and %s",
								name,
								vp[1],
								vp[2],
								boxes[i].name,
								boxes[j].name
							)
						)
					end
				end
			end
		end
	end
	table.sort(found)
	TestKit.equal(#found, 0, "\n      " .. table.concat(found, "\n      "))
end

suite["a finger can hit every touch button, on the smallest phone at the smallest HUD scale"] = function()
	local state = HudLayoutModel.new("Standard")
	for _, id in { "LightAttack", "Block", "Dash", "Sprint" } do
		local b = box(id, state.widgets[id], 667, 375, 0.8)
		TestKit.truthy(b.right - b.left >= 36, id .. " is " .. (b.right - b.left) .. " px wide")
	end
end

suite["the desk's health stands bottom left, and touch buttons are hidden there"] = function()
	local desk = HudLayoutModel.new("Desktop")
	local health = box("HealthHeader", desk.widgets.HealthHeader, 1920, 1080, 1)
	TestKit.truthy(health.left < 60 and health.bottom > 1020, "bottom left")
	for _, id in { "LightAttack", "Block", "Dash", "Sprint", "Charge", "Jump" } do
		TestKit.falsy(desk.widgets[id].visible, id)
	end
	TestKit.equal(HudLayoutModel.presetFor("Phone"), "Standard")
	TestKit.equal(HudLayoutModel.presetFor("Tablet"), "Tablet")
	TestKit.equal(HudLayoutModel.presetFor("Desktop"), "Desktop")
end

suite["dragging, scaling and hiding stay in bounds, whatever is asked"] = function()
	local state = HudLayoutModel.new("Standard")
	local nan = 0 / 0
	TestKit.truthy(HudLayoutModel.updateWidget(state, "HealthHeader", {
		posX = 5,
		posY = -3,
		scale = 0.1,
		opacity = 0.05,
		visible = false,
	}, 1920, 1080))
	local w = state.widgets.HealthHeader
	TestKit.equal(state.preset, "Custom", "a change makes it the player's own")
	TestKit.equal(w.scale, HudLayoutModel.MIN_SCALE)
	TestKit.equal(w.opacity, HudLayoutModel.MIN_VISIBLE_OPACITY)
	TestKit.truthy(w.visible, "what is essential cannot be hidden")
	TestKit.truthy(w.posX < 1 and w.posY > 0, "back on the screen")
	HudLayoutModel.updateWidget(state, "Dash", { visible = false }, 1920, 1080)
	TestKit.falsy(state.widgets.Dash.visible, "a button can be hidden")
	HudLayoutModel.updateWidget(state, "Dash", { posX = nan, scale = nan, opacity = nan }, nan, -1)
	local dash = state.widgets.Dash
	TestKit.truthy(
		dash.posX == dash.posX and dash.scale == dash.scale and dash.opacity == dash.opacity,
		"no NaN stays"
	)
	TestKit.falsy(HudLayoutModel.updateWidget(state, "NoSuchWidget", {}, 1920, 1080), "unknown")
	TestKit.truthy(HudLayoutModel.resetWidgetToPreset(state, "HealthHeader", "Standard"))
	TestKit.equal(
		state.widgets.HealthHeader.posX,
		HudLayoutModel.new("Standard").widgets.HealthHeader.posX,
		"put back"
	)
end

suite["a layout survives saving, and junk falls back whole"] = function()
	local state = HudLayoutModel.new("LeftHanded")
	HudLayoutModel.updateWidget(
		state,
		"AbilityStack",
		{ posX = 0.3, posY = 0.55, scale = 1.15, opacity = 0.8 },
		1920,
		1080
	)
	local restored, whole = HudLayoutModel.deserialize(HudLayoutModel.serialize(state), 1920, 1080)
	TestKit.truthy(whole, "whole")
	TestKit.equal(restored.preset, "Custom")
	for _, field in { "posX", "posY", "scale", "opacity" } do
		TestKit.truthy(
			math.abs(
				(restored.widgets.AbilityStack :: any)[field]
					- (state.widgets.AbilityStack :: any)[field]
			) < 1e-6,
			field
		)
	end
	for _, bad in
		{
			nil,
			"garbage",
			{ version = 999, preset = "Standard", widgets = {} },
			{ version = 1, preset = "Standard", widgets = {} },
			{ version = 2, preset = "Invalid", widgets = {} },
			{ version = 2, preset = "Standard" },
		} :: { any }
	do
		local fell, ok = HudLayoutModel.deserialize(bad, 1920, 1080, "Desktop")
		TestKit.falsy(ok, "junk is reported")
		TestKit.equal(fell.preset, "Desktop", "and replaced by the fallback")
	end
	local partial = HudLayoutModel.serialize(state) :: any
	partial.widgets.Dash = { px = "x", s = 1e9 }
	partial.widgets.Block = nil
	local mended, ok = HudLayoutModel.deserialize(partial, 1920, 1080)
	TestKit.falsy(ok, "a missing widget is reported")
	TestKit.equal(mended.widgets.Dash.scale, HudLayoutModel.MAX_SCALE, "and a wild number clamped")
end

return suite
