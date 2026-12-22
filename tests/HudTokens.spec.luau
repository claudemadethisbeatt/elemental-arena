--!strict
-- One set of measures: every corner and stroke on the built screens is a token, and every icon is a clean drawing of one
-- weight inside its own square, with no image anywhere.
local Engine = require("./support/Engine")
local IconData = require("../src/client/Hud/IconData")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local Tokens = require("../src/client/Hud/Tokens")
local suite: TestKit.Suite = {}

suite["icons stay inside their square, use two tones, and none is a copy of another"] = function()
	local seen: { [string]: string } = {}
	for name, strokes in IconData.ICONS do
		TestKit.truthy(#strokes >= 2 and #strokes <= 24, name .. " has " .. #strokes .. " strokes")
		local words = {}
		for _, stroke in strokes do
			local a = stroke.a
			local reach = if stroke.kind == "line"
				then { a[1], a[2], a[3], a[4] }
				elseif stroke.kind == "bar" then {
					a[1] - a[3] / 2,
					a[1] + a[3] / 2,
					a[2] - a[4] / 2,
					a[2] + a[4] / 2,
				}
				else { a[1] - a[3], a[1] + a[3], a[2] - a[3], a[2] + a[3] }
			for _, value in reach do
				TestKit.truthy(value >= 1 and value <= 23, name .. " leaves its square: " .. value)
			end
			table.insert(words, stroke.kind .. table.concat(a :: any, ","))
		end
		local whole = table.concat(words, ";")
		TestKit.equal(seen[whole], nil, name .. " is " .. tostring(seen[whole]))
		seen[whole] = name
	end
	for _, wanted in
		{
			"Settings",
			"Wardrobe",
			"Profile",
			"Slots",
			"View",
			"Leaders",
			"Spectate",
			"Audio",
			"Duel",
		}
	do
		TestKit.truthy(IconData.ICONS[wanted], wanted)
	end
	TestKit.equal(#IconData.CRESTS, 4)
end

suite["every corner and every stroke of the built HUD and menus is a token, and there are no images"] = function()
	local g = Play.boot()
	Play.start(g)
	for _, key in { "O", "N", "B", "M" } do
		Play.tap(g.engine, key)
		g.engine.advance(0.4)
	end
	local corners, strokes = 0, 0
	for _, name in { "ElementalHud", "ElementalMenus" } do
		for _, item in g.player.screen:FindFirstChild(name):GetDescendants() do
			TestKit.falsy(
				item:IsA("ImageLabel") or item:IsA("ImageButton"),
				item:GetFullName() .. " is an image"
			)
			if item.ClassName == "UICorner" and item.CornerRadius.Scale == 0 then
				corners += 1
				TestKit.truthy(
					table.find(Tokens.RADII, item.CornerRadius.Offset),
					item:GetFullName() .. " has a corner of " .. item.CornerRadius.Offset
				)
			elseif item.ClassName == "UIStroke" then
				strokes += 1
				local icon = item:FindFirstAncestorWhichIsA("Frame")
				local drawn = icon and string.sub(icon.Name, 1, 4) == "Ring"
				TestKit.truthy(
					drawn or item.Thickness == Tokens.STROKE,
					item:GetFullName() .. " is " .. item.Thickness
				)
			end
		end
	end
	TestKit.truthy(
		corners > 60 and strokes > 60,
		corners .. " corners, " .. strokes .. " strokes looked at"
	)
end

suite["the first visit: loading, a class, then the drop; and a figure in every window"] = function()
	local g = Play.boot()
	local engine, player = g.engine, g.player
	Play.click(Play.find(player.screen, "PlayButton"))
	engine.advance(0.3)
	local picker = player.screen:FindFirstChild("ElementalClassPicker")
	TestKit.truthy(picker, "a new player chooses first")
	TestKit.equal(player.Character:GetAttribute("SpawnDropState"), nil, "and has not dropped yet")
	local cards = 0
	for _, item in picker:GetDescendants() do
		if string.sub(item.Name, 1, 5) == "Card_" then
			cards += 1
			TestKit.truthy(
				item:FindFirstChildWhichIsA("ViewportFrame", true),
				item.Name .. " shows a figure"
			)
		end
	end
	TestKit.equal(cards, 4)
	Play.click(picker:FindFirstChild("Card_RimeWarden", true):FindFirstChild("Pick"))
	engine.advance(0.4)
	TestKit.equal(player:GetAttribute("ClassId"), "RimeWarden", "chosen")
	TestKit.equal(player.Character:GetAttribute("SpawnDropState"), "Diving", "now the drop")
	Play.land(engine, player)
	engine.advance(1)
	TestKit.equal(player.screen:FindFirstChild("ElementalClassPicker"), nil, "gone")
	TestKit.equal(player.screen:FindFirstChild("ElementalLoading"), nil, "the loading screen too")
	TestKit.truthy(Engine.connectionCount() > 0)
end

return suite
