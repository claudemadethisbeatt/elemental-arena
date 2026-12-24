--!strict
--[[
	The white sheets (Hud/Palette.PAPER): how a fight ended, the offer to go again, and every menu (profile, wardrobe,
	leaderboard, audio and settings, shrines). Every word on them is
	dark enough to read by the measure web pages are held to (4.5 to 1, 3 to 1 for large type), nothing of the arena shines
	through, and each fits the screen on a desk, a tablet and a phone held either way.
]]
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector2, Vector3 = Engine.roblox.Vector2, Engine.roblox.Vector3
local PAD = Vector3.new(-14, 3, 30)
local SCREENS = {
	{ "a desk", 1280, 720 },
	{ "a tablet", 1024, 768 },
	{ "a tablet upright", 768, 1024 },
	{ "a phone", 844, 390 },
	{ "a phone upright", 390, 844 },
	{ "a small phone", 568, 320 },
}

local function light(color: any): number
	local function channel(value: number): number
		return if value <= 0.03928 then value / 12.92 else ((value + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * channel(color.R) + 0.7152 * channel(color.G) + 0.0722 * channel(color.B)
end

local function contrast(a: any, b: any): number
	local one, two = light(a), light(b)
	return (math.max(one, two) + 0.05) / (math.min(one, two) + 0.05)
end

-- The darkest a thing's own background gets: its colour under its gradient.
local function ground(item: any): any
	local color = item.BackgroundColor3
	local fade = item:FindFirstChildOfClass("UIGradient")
	if fade then
		local darkest = color
		for _, stop in fade.Color.Keypoints do
			local at = Engine.roblox.Color3.new(
				color.R * stop.Value.R,
				color.G * stop.Value.G,
				color.B * stop.Value.B
			)
			if light(at) < light(darkest) then
				darkest = at
			end
		end
		return darkest
	end
	return color
end

local function readable(sheet: any, name: string): number
	TestKit.truthy(light(ground(sheet)) > 0.8, name .. " is white")
	TestKit.truthy(sheet.BackgroundTransparency <= 0.1, name .. " hides what is behind it")
	local words = 0
	for _, item in sheet:GetDescendants() do
		if item:IsA("TextLabel") or item:IsA("TextButton") then
			local under = item
			while under ~= sheet and under.BackgroundTransparency > 0.5 do
				under = under.Parent
			end
			if
				item.Text == ""
				or (item:FindFirstAncestorWhichIsA("ScrollingFrame") or item).Visible == false
			then
				continue
			end
			local ratio = contrast(item.TextColor3, ground(under))
			local least = if item.TextSize >= 24 then 3 else 4.5
			TestKit.truthy(
				ratio >= least,
				string.format("%s: %s reads %.1f to 1 (%q)", name, item.Name, ratio, item.Text)
			)
			words += 1
		end
	end
	return words
end

local function inside(sheet: any, name: string, width: number, height: number)
	local scaling = sheet:FindFirstChildOfClass("UIScale")
	local scale = if scaling then scaling.Scale else 1
	local wide, tall = sheet.Size.X.Offset * scale, sheet.Size.Y.Offset * scale
	local left = sheet.Position.X.Scale * width
		+ sheet.Position.X.Offset
		- sheet.AnchorPoint.X * wide
	local top = sheet.Position.Y.Scale * height
		+ sheet.Position.Y.Offset
		- sheet.AnchorPoint.Y * tall
	TestKit.truthy(
		left >= -0.5 and left + wide <= width + 0.5,
		string.format("%s runs from %.0f to %.0f of %d", name, left, left + wide, width)
	)
	TestKit.truthy(
		top >= -0.5 and top + tall <= height + 0.5,
		string.format("%s runs from %.0f to %.0f of %d down", name, top, top + tall, height)
	)
end

local function started(width: number, height: number): (any, any)
	local g = Play.boot()
	g.engine.workspace.CurrentCamera.ViewportSize = Vector2.new(width, height)
	Play.start(g)
	return g.engine, g.player
end

-- Does anything on the sheet lie outside it, or outside the part of the sheet it belongs to?
local function nothingCut(sheet: any, name: string)
	local function visit(parent: any, width: number, height: number)
		for _, item in parent:GetChildren() do
			if not item:IsA("GuiObject") or not item.Visible then
				continue
			end
			local wide = item.Size.X.Scale * width + item.Size.X.Offset
			local tall = item.Size.Y.Scale * height + item.Size.Y.Offset
			local left = item.Position.X.Scale * width
				+ item.Position.X.Offset
				- item.AnchorPoint.X * wide
			if parent:FindFirstChildOfClass("UIListLayout") then
				left = 0
			end
			if item:IsA("TextLabel") or item:IsA("TextButton") or item:IsA("TextBox") then
				TestKit.truthy(
					left >= -0.5 and left + wide <= width + 0.5,
					string.format(
						"%s: %s runs from %.0f to %.0f of %.0f",
						name,
						item:GetFullName(),
						left,
						left + wide,
						width
					)
				)
			end
			visit(item, wide, tall)
		end
	end
	visit(sheet, sheet.Size.X.Offset, sheet.Size.Y.Offset)
end

suite["the knockout card, won and lost, on every screen"] = function()
	for _, screen in SCREENS do
		local engine, player = started(screen[2], screen[3])
		local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
		local combat = engine.server("Combat")
		combat.areaHit(player, foe.UserId, player.root.Position, 500, 0)
		engine.advance(0.7)
		local card = Play.find(player.screen, "KoCard")
		TestKit.truthy(card.Visible, "won")
		TestKit.truthy(readable(card, "the winner's card on " .. screen[1]) >= 12)
		inside(card, "the winner's card on " .. screen[1], screen[2], screen[3])
		engine.advance(9)
		Play.land(engine, foe)
		combat.areaHit(foe, player.UserId, foe.root.Position, 500, 0)
		engine.advance(1.8)
		TestKit.truthy(card.Visible and Play.find(card, "Rise").Visible, "lost, and may rise")
		readable(card, "the fallen's card on " .. screen[1])
		inside(card, "the fallen's card on " .. screen[1], screen[2], screen[3])
	end
end

suite["level and XP stand on a white sheet of their own: whole, readable, under nothing, on every screen"] = function()
	for _, screen in SCREENS do
		local _, player = started(screen[2], screen[3])
		local widget = Play.find(player.screen, "HealthHeader")
		local sheet = Play.find(widget, "LevelSheet")
		TestKit.truthy(sheet and sheet.Visible, "there is a sheet on " .. screen[1])
		TestKit.truthy(readable(sheet, "the level's sheet on " .. screen[1]) >= 3)
		nothingCut(sheet, "the level's sheet on " .. screen[1])
		local track = Play.find(sheet, "XpBar")
		local fill = Play.find(track, "Fill")
		TestKit.truthy(track.BackgroundTransparency == 0 and track.Size.Y.Offset >= 5, "a real bar")
		TestKit.truthy(contrast(ground(fill), track.BackgroundColor3) >= 3, "its fill stands out")
		-- the paper lies under what is written on it, and everything else in the widget keeps clear of it
		for _, item in sheet:GetDescendants() do
			if item:IsA("GuiObject") and item.Parent == sheet then
				TestKit.truthy(item.ZIndex > sheet.ZIndex, item.Name .. " lies over the paper")
			end
		end
		local right = sheet.Position.X.Offset + sheet.Size.X.Offset
		local content = sheet.Parent
		for _, item in content:GetChildren() do
			if item:IsA("GuiObject") and item ~= sheet and item.Position.X.Scale == 0 then
				TestKit.truthy(item.Position.X.Offset >= right, item.Name .. " is beside the sheet")
			end
		end
		TestKit.truthy(
			sheet.Position.Y.Offset + sheet.Size.Y.Offset
				<= widget.Size.Y.Offset + content.Size.Y.Offset,
			"and all of it is inside the widget"
		)
	end
end

suite["what is earned is said on the sheet, the bar follows it, and another class's XP is no gain"] = function()
	local engine, player = started(1280, 720)
	local sheet = Play.find(player.screen, "LevelSheet")
	local above, fill = Play.find(sheet, "Above"), Play.find(sheet, "Fill")
	engine.advance(1)
	TestKit.equal(above.Text, "LV")
	local before = fill.Size.X.Scale
	engine.server("ProfileService").addXp(player, 30, "test")
	engine.advance(0.1)
	TestKit.equal(above.Text, "+30")
	readable(sheet, "while it is said")
	local soon = fill.Size.X.Scale
	engine.advance(1)
	TestKit.truthy(soon > before and fill.Size.X.Scale > soon, "it fills, and not in one jump")
	engine.advance(1.2)
	TestKit.equal(above.Text, "LV", "said, and gone")
	engine.request(player, "ClassRequest", { classId = "RimeWarden" })
	engine.advance(0.3)
	TestKit.equal(above.Text, "LV", "its own XP, not earned now")
end

suite["a level gained is told on a white sheet as well"] = function()
	local engine, player = started(1280, 720)
	engine.server("ProfileService").addXp(player, 5000, "test")
	engine.advance(0.6)
	local toast = Play.find(player.screen, "LevelToast")
	TestKit.equal(toast.GroupTransparency, 0, "shown")
	TestKit.truthy(readable(toast, "the level toast") >= 1)
end

suite["an announcement is a sheet as wide as what it says, readable, and inside every screen"] = function()
	for _, screen in SCREENS do
		local engine, player = started(screen[2], screen[3])
		local place = Play.find(player.screen, "BannerPlace")
		local sheet = Play.find(place, "Banner")
		local profiles = engine.server("ProfileService")
		profiles.discoverShrine(player, "Moon", "Shrine of the Pale Moon", 120)
		for _ = 1, 40 do
			if Play.find(sheet, "Title").Text == "Shrine of the Pale Moon" then
				break
			end
			engine.advance(0.2)
		end
		engine.advance(0.4)
		TestKit.equal(Play.find(sheet, "Title").Text, "Shrine of the Pale Moon")
		TestKit.truthy(sheet.GroupTransparency < 0.05, "it is there")
		TestKit.equal(readable(sheet, "an announcement on " .. screen[1]), 2)
		local wide = sheet.Size.X.Offset
		TestKit.truthy(wide <= place.Size.X.Offset and wide >= 200, "wide " .. wide)
		TestKit.truthy(sheet.Size.Y.Offset <= place.Size.Y.Offset, "tall")
	end
	local width = Engine.new().client("Hud/Widgets/Banner").width
	TestKit.truthy(width("MOOR", "") < width("SHRINE OF THE PALE MOON", ""), "by the title")
	TestKit.truthy(width("X", string.rep("word ", 12)) > width("X", "word"), "or by the line")
end

suite["the line of keys after the start menu is a sheet with room for all of its words, inside every desk's screen"] = function()
	for _, wide in { 1024, 1500, 1920 } do
		local engine, player = started(wide, 760)
		local strip = Play.find(player.screen, "ControlsHintStrip")
		local bar = strip:FindFirstChildWhichIsA("CanvasGroup")
		engine.advance(0.1)
		TestKit.equal(readable(bar, "the keys at " .. wide), 2)
		local label = bar:FindFirstChildWhichIsA("TextLabel")
		local room = bar.Size.X.Offset + label.Size.X.Offset
		TestKit.truthy(#label.Text > 60 and room >= #label.Text * 12 * 0.5, "room " .. room)
		local scale = bar:FindFirstChildWhichIsA("UIScale").Scale
		TestKit.truthy(bar.Size.X.Offset * scale <= wide, "inside " .. wide)
		TestKit.truthy(scale >= 0.8, "and not tiny")
	end
end

suite["the end of a duel: the call, the ribbon and the offer, for the winner and the loser"] = function()
	for i, screen in SCREENS do
		local engine, player = started(screen[2], screen[3])
		local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
		Play.go(engine, player, PAD)
		Play.go(engine, foe, PAD)
		engine.advance(5.2)
		local wins = i % 2 == 1
		local winner, loser = if wins then player else foe, if wins then foe else player
		local combat = engine.server("Combat")
		local called = Play.find(player.screen, "CallSheet")
		for round = 1, 2 do
			combat.areaHit(winner, loser.UserId, winner.root.Position, 500, 0)
			engine.advance(0.5)
			TestKit.truthy(called.Visible, "the round is called")
			readable(called, "the call on " .. screen[1])
			inside(called, "the call on " .. screen[1], screen[2], screen[3])
			engine.advance(if round == 1 then 5 else 2.6)
		end
		local ribbon = Play.find(player.screen, "Ribbon")
		TestKit.truthy(ribbon.Visible, "the ribbon")
		inside(
			Play.find(player.screen, "DuelBoard"),
			"the scoreboard on " .. screen[1],
			screen[2],
			screen[3]
		)
		TestKit.equal(Play.find(ribbon, "Result").Text, if wins then "VICTORY" else "DEFEAT")
		readable(ribbon, "the ribbon on " .. screen[1])
		inside(ribbon, "the ribbon on " .. screen[1], screen[2], screen[3])
		engine.advance(3.6)
		local offer = Play.find(player.screen, "Offer")
		TestKit.truthy(offer.Visible, "the offer")
		TestKit.truthy(readable(offer, "the offer on " .. screen[1]) >= 4)
		inside(offer, "the offer on " .. screen[1], screen[2], screen[3])
		TestKit.falsy(called.Visible, "the call has gone")
	end
end

suite["wardrobe, leaderboard, audio, settings and shrines are white sheets too, on every page and every screen"] = function()
	for _, screen in SCREENS do
		local engine, player = started(screen[2], screen[3])
		local menus = Play.find(player.screen, "ElementalMenus")
		for _, menu in
			{ { "N", "Wardrobe" }, { "L", "Leaders" }, { "O", "Settings" }, { "M", "Travel" } }
		do
			Play.tap(engine, menu[1])
			engine.advance(1.3)
			local sheet = Play.find(menus, menu[2])
			local where = menu[2] .. " on " .. screen[1]
			TestKit.truthy(sheet.Visible, where .. " is open")
			TestKit.truthy(Play.find(menus, menu[2] .. "Shadow").Visible, where .. " has a shadow")
			inside(sheet, where, screen[2], screen[3])
			if menu[2] ~= "Settings" then
				readable(sheet, where)
				nothingCut(sheet, where)
				continue
			end
			local tabs =
				{ "Audio", "Graphics", "Clarity", "Interface", "Controls", "Layout", "Learn" }
			for _, tab in tabs do
				Play.click(Play.find(sheet, tab .. "Tab"))
				engine.advance(0.1)
				TestKit.truthy(Play.find(sheet, tab).Visible, tab .. " is shown")
				readable(sheet, tab .. " in " .. where)
				nothingCut(sheet, tab .. " in " .. where)
			end
			Play.click(Play.find(sheet, "Close"))
			engine.advance(0.5)
			Play.click(Play.find(player.screen, "Rail"):FindFirstChild("Audio"))
			engine.advance(0.5)
			TestKit.truthy(sheet.Visible and Play.find(sheet, "Audio").Visible, "straight to Audio")
		end
	end
end

suite["the wardrobe on every screen: each shelf fits, and every row and button is large enough to press"] = function()
	for _, screen in SCREENS do
		local engine, player = started(screen[2], screen[3])
		Play.tap(engine, "N")
		engine.advance(0.6)
		local sheet = Play.find(Play.find(player.screen, "ElementalMenus"), "Wardrobe")
		local scale = sheet:FindFirstChildOfClass("UIScale").Scale
		local phone = math.min(screen[2], screen[3]) < 600
		local shelves: { string } = {}
		for _, group in engine.client("Hud/WardrobePanel").CATEGORIES do
			for _, entry in group.shelves do
				table.insert(shelves, entry.name)
			end
		end
		TestKit.equal(#shelves, 13)
		for _, shelf in shelves do
			Play.click(Play.find(sheet, "Shelf" .. shelf))
			engine.advance(0.05)
			local where = shelf .. " on " .. screen[1]
			readable(sheet, where)
			nothingCut(sheet, where)
			inside(sheet, where, screen[2], screen[3])
			local list = Play.find(sheet, "List")
			for _, item in sheet:GetDescendants() do
				if item:IsA("TextButton") and item.Visible and item.Size.Y.Scale == 0 then
					local tall = item.Size.Y.Offset * scale
					TestKit.truthy(
						tall >= (if phone then 22 else 20),
						string.format("%s: %s is %.0f pixels tall", where, item.Name, tall)
					)
				end
			end
			TestKit.truthy(
				list.Size.Y.Offset * scale >= 110,
				where .. ": room for the list: " .. list.Size.Y.Offset * scale
			)
		end
	end
end

suite["the profile: every number, title and deed, new and well travelled, on every screen"] = function()
	for _, screen in SCREENS do
		local engine, player = started(screen[2], screen[3])
		Play.tap(engine, "B")
		engine.advance(0.5)
		local sheet = Play.find(Play.find(player.screen, "ElementalMenus"), "Profile")
		TestKit.truthy(sheet.Visible, "open")
		TestKit.truthy(readable(sheet, "a new profile") >= 18)
		inside(sheet, "the profile on " .. screen[1], screen[2], screen[3])
		local profiles = engine.server("ProfileService")
		profiles.addXp(player, 60000, "test")
		profiles.grantTitle(player, "IronWill")
		TestKit.truthy(Play.find(sheet, "None").Visible, "no duels yet, and it says so")
		for i = 1, 7 do
			profiles.recordDuel(player, {
				at = i,
				foe = if i % 2 == 0 then "Al" else "ANameAsLongAsTheyComeHere",
				foeClass = "RimeWarden",
				class = "InfernoBrawler",
				won = i % 3 == 0,
				left = i == 7,
				parries = i * 3,
				fastestKoMs = i * 11000,
			})
		end
		engine.advance(0.4)
		readable(sheet, "an old profile")
		nothingCut(sheet, "an old profile on " .. screen[1])
		inside(sheet, "an old profile on " .. screen[1], screen[2], screen[3])
		TestKit.falsy(Play.find(sheet, "None").Visible)
		TestKit.truthy(Play.find(sheet, "Duel5").Visible, "the last five")
		TestKit.equal(Play.find(sheet, "Duel2").Won.Text, "WON", "the newest first")
		TestKit.equal(Play.find(sheet, "Duel1").Sum.Text, "You left   21 parries   KO 1:17")
	end
end

return suite
