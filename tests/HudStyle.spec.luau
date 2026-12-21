--!strict

local ElementsConfig = require("../src/shared/Config/Elements")
local HudStyle = require("../src/client/Hud/HudStyle")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local HEX = "^#%x%x%x%x%x%x$"

suite["every color token is a #RRGGBB hex"] = function()
	for name, value in HudStyle.COLOR do
		TestKit.truthy(string.match(value, HEX) ~= nil, name .. " is a hex color")
	end
	for element, accent in HudStyle.ACCENT do
		for part, value in accent :: any do
			TestKit.truthy(
				string.match(value, HEX) ~= nil,
				element .. "." .. part .. " is a hex color"
			)
		end
	end
	TestKit.truthy(string.match(HudStyle.ENERGY, HEX) ~= nil, "energy is a hex color")
	TestKit.truthy(
		string.match(HudStyle.ENERGY_DEEP, HEX) ~= nil,
		"energy's deep end is a hex color"
	)
end

suite["every element has the four parts of its color identity, and ink reads on each"] = function()
	for element, accent in HudStyle.ACCENT do
		for _, part in { "base", "deep", "highlight", "hot" } do
			TestKit.truthy((accent :: any)[part] ~= nil, element .. " has " .. part)
		end
		-- Ink text sits on the style's colored chips and plates (the identity chip, a lit tag, the AWAKEN gem).
		for _, part in { "deep", "base", "highlight", "hot" } do
			TestKit.truthy(
				HudStyle.contrast(HudStyle.COLOR.INK, (accent :: any)[part]) >= 4.5,
				element .. ": ink on " .. part
			)
		end
	end
	TestKit.truthy(
		HudStyle.contrast(HudStyle.COLOR.INK, HudStyle.ENERGY) >= 4.5,
		"ink on the energy color"
	)
end

suite["text is readable on every surface it sits on (WCAG AA, 4.5 : 1)"] = function()
	local C = HudStyle.COLOR
	TestKit.truthy(HudStyle.contrast(C.TEXT, C.BG) >= 4.5, "text on a plate")
	TestKit.truthy(HudStyle.contrast(C.TEXT, C.SURFACE) >= 4.5, "text on a raised surface")
	TestKit.truthy(HudStyle.contrast(C.MUTED, C.BG) >= 4.5, "labels on a plate")
	TestKit.truthy(HudStyle.contrast(C.INK, C.TEXT) >= 4.5, "a keycap's letter")
end

suite["an element's highlight stands out on a plate, and its accents differ from health's off-white"] = function()
	for element, accent in HudStyle.ACCENT do
		TestKit.truthy(
			HudStyle.contrast(accent.highlight, HudStyle.COLOR.BG) >= 4.5,
			element .. " highlight reads on a plate"
		)
		TestKit.truthy(accent.base ~= HudStyle.COLOR.TEXT, element .. " is not the health color")
	end
	TestKit.truthy(HudStyle.ENERGY ~= HudStyle.COLOR.TEXT, "energy is not the health color")
	for _, accent in HudStyle.ACCENT do
		TestKit.truthy(HudStyle.ENERGY ~= accent.base, "energy is not an element's color")
	end
end

suite["every element has an accent, and an unknown one falls back to Fire's"] = function()
	for id in ElementsConfig :: any do
		TestKit.truthy(HudStyle.ACCENT[id] ~= nil, id .. " has an accent")
	end
	TestKit.equal(HudStyle.accent("Nope"), HudStyle.ACCENT.Fire, "unknown")
	TestKit.equal(HudStyle.accent(nil), HudStyle.ACCENT.Fire, "none")
	TestKit.equal(HudStyle.accent("Water"), HudStyle.ACCENT.Water, "known")
end

suite["contrast is 21 : 1 for black on white and 1 : 1 for a color on itself"] = function()
	TestKit.truthy(math.abs(HudStyle.contrast("#000000", "#FFFFFF") - 21) < 1e-9, "black and white")
	TestKit.truthy(math.abs(HudStyle.contrast("#FFFFFF", "#000000") - 21) < 1e-9, "either order")
	TestKit.truthy(math.abs(HudStyle.contrast("#3A3D44", "#3A3D44") - 1) < 1e-9, "same color")
end

suite["health colors are hex, distinct, and stand out on a plate (3 : 1, a graphic, not text)"] = function()
	local H = HudStyle.HEALTH
	for _, name in { "HIGH", "MID", "LOW", "EDGE" } do
		local value = (H :: any)[name]
		TestKit.truthy(string.match(value, HEX) ~= nil, name .. " is a hex color")
		TestKit.truthy(
			HudStyle.contrast(value, HudStyle.COLOR.BG) >= 3,
			name .. " reads on a plate"
		)
	end
	TestKit.truthy(H.HIGH ~= H.MID and H.MID ~= H.LOW, "three different stops")
	TestKit.truthy(
		H.MID_AT > HudStyle.LOW_HEALTH and H.MID_AT < 1,
		"the middle stop is between low and full"
	)
	TestKit.truthy(string.match(HudStyle.FLAME_CORE, HEX) ~= nil, "the flame core is a hex color")
end

return suite
