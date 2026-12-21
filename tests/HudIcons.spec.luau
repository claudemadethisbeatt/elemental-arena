--!strict

local AbilitiesConfig = require("../src/shared/Config/Abilities")
local HudIcons = require("../src/client/Hud/HudIcons")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

suite["every ability, Awaken and every touch control has its own icon"] = function()
	for id in AbilitiesConfig.defs do
		TestKit.truthy(HudIcons.has(id), id .. " has an icon")
	end
	for _, id in { "Awaken", "LightAttack", "Block", "Dash", "Charge" } do
		TestKit.truthy(HudIcons.has(id), id .. " has an icon")
	end
end

suite["no two icons are the same drawing"] = function()
	local seen: { [string]: string } = {}
	local ids = { "Awaken", "LightAttack", "Block", "Dash", "Charge" }
	for id in AbilitiesConfig.defs do
		table.insert(ids, id)
	end
	for _, id in ids do
		local parts = {}
		for _, shape in HudIcons.of(id) do
			table.insert(
				parts,
				string.format(
					"%s%.2f%.2f%.2f%.2f%.0f",
					shape.kind,
					shape.x,
					shape.y,
					shape.w,
					shape.h,
					shape.rotation or 0
				)
			)
		end
		local key = table.concat(parts, "|")
		TestKit.truthy(seen[key] == nil, id .. " looks like " .. tostring(seen[key]))
		seen[key] = id
	end
end

suite["every shape is centered inside its box, with a size, and a known tone"] = function()
	local tones = { text = true, accent = true, muted = true, deep = true, hot = true, ink = true }
	local kinds = { bar = true, diamond = true, disc = true, frame = true, ring = true }
	for id in AbilitiesConfig.defs do
		local icon = HudIcons.of(id)
		TestKit.truthy(#icon > 0, id .. " draws something")
		for _, shape in icon do
			TestKit.truthy(kinds[shape.kind] == true, id .. ": known kind")
			TestKit.truthy(tones[shape.tone] == true, id .. ": known tone")
			TestKit.truthy(
				shape.x > 0 and shape.x < 1 and shape.y > 0 and shape.y < 1,
				id .. ": centered inside"
			)
			TestKit.truthy(
				shape.w > 0 and shape.h > 0 and shape.w <= 1 and shape.h <= 1,
				id .. ": sized"
			)
		end
	end
end

local function tones(id: string): (number, number)
	local accent, plain = 0, 0
	for _, shape in HudIcons.of(id) do
		if shape.tone == "accent" then
			accent += 1
		else
			plain += 1
		end
	end
	return accent, plain
end

suite["every ability icon is several parts in more than one tone"] = function()
	for id in AbilitiesConfig.defs do
		local accent, plain = tones(id)
		TestKit.truthy(accent + plain >= 4, id .. " has at least four parts")
		TestKit.truthy(accent > 0, id .. " has hot details")
		TestKit.truthy(plain > 0, id .. " has a second tone")
	end
end

suite["every touch control is two-tone too, so it reads on a colored plate"] = function()
	for _, id in { "LightAttack", "Block", "Dash", "Charge" } do
		local accent, plain = tones(id)
		TestKit.truthy(accent > 0 and plain > 0, id .. " has both tones")
	end
end

suite["every bar is bold enough to read as ink at a small size"] = function()
	local ids = { "Awaken", "LightAttack", "Block", "Dash", "Charge" }
	for id in AbilitiesConfig.defs do
		table.insert(ids, id)
	end
	for _, id in ids do
		for _, shape in HudIcons.of(id) do
			if shape.kind == "bar" then
				TestKit.truthy(math.min(shape.w, shape.h) >= 0.07, id .. ": a bar too thin to read")
			end
		end
	end
end

suite["an id without an icon gets the fallback mark, not an error"] = function()
	TestKit.equal(HudIcons.of("NoSuchAbility"), HudIcons.FALLBACK, "fallback")
	TestKit.falsy(HudIcons.has("NoSuchAbility"), "not claimed")
end

return suite
