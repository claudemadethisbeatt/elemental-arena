--!strict
-- The numbers behind the profile card, the climbs, the reward for a knockout, and the view through the fighter's eyes.
local Courses = require("../src/shared/Config/Courses")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local XpRules = require("../src/shared/XpRules")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3

local function with(): (any, any, any, any)
	local g = Play.boot()
	Play.start(g)
	local foe = Play.join(g.engine, "B", Vector3.new(0, 3, 4))
	return g.engine, g.player, foe, g.engine.server("Combat")
end

suite["beating the same player again soon is worth half each time, then nothing"] = function()
	local ledger = XpRules.new()
	local paid = {}
	for i = 1, 7 do
		table.insert(paid, XpRules.reward(ledger, 7, 40, i * 10))
	end
	TestKit.equal(table.concat(paid, " "), "40 20 10 5 0 0 0")
	TestKit.equal(XpRules.reward(ledger, 8, 40, 80), 40, "somebody else")
	TestKit.equal(XpRules.reward(ledger, 7, 40, 5000), 40, "much later")
end

suite["a knockout counts once, pays its XP, and shows on the profile"] = function()
	local engine, player, foe, combat = with()
	combat.areaHit(player, foe.UserId, player.root.Position, 500, 0)
	engine.advance(0.3)
	TestKit.equal(player:GetAttribute("Kos"), 1)
	local state = engine.client("Profile").get()
	TestKit.equal(state.stats.kos, 1)
	TestKit.equal(state.xp, XpRules.KO)
	local panel = engine.client("Hud/ProfilePanel")
	TestKit.equal(panel.favourite(state.slots), "InfernoBrawler")
	-- the next one as another class: its own first, and nothing more for the first class
	local profiles = engine.server("ProfileService")
	profiles.setClass(player, "DawnTemplar")
	TestKit.equal(engine.client("Profile").get().stats.kos, 0)
	engine.advance(12)
	local other = Play.join(engine, "C", player.root.Position + Vector3.new(3, 0, 0))
	combat.areaHit(player, other.UserId, player.root.Position, 500, 0)
	engine.advance(0.3)
	state = engine.client("Profile").get()
	TestKit.equal(state.stats.kos, 1)
	TestKit.truthy(state.xp > 0, "paid to the Templar")
	TestKit.equal(state.slots.InfernoBrawler.xp, XpRules.KO, "and not to the Brawler")
	TestKit.equal(state.slots.InfernoBrawler.kos, 1)
	TestKit.equal(panel.time(41230), "41.2 s")
	TestKit.equal(panel.time(95000), "1:35")
	TestKit.equal(panel.time(0), "none yet")
end

suite["five parries in a row make a Parry Wall; a blow that lands ends the run"] = function()
	local engine, player, foe, combat = with()
	local stats = engine.server("StatsService")
	local runs = {}
	stats.onParry(function(_, run: number)
		table.insert(runs, run)
	end)
	local presentation = engine.shared("Presentation")
	local function blow(guard: string?, amount: number)
		-- the same event Combat sends, through the same observers
		for _, observer in combat.observers() do
			observer(presentation.hit(player.UserId, foe.UserId, nil, amount, guard ~= nil, guard))
		end
	end
	for _ = 1, 3 do
		blow("Parry", 0)
	end
	blow(nil, 6)
	for _ = 1, 5 do
		blow("Parry", 0)
	end
	TestKit.equal(table.concat(runs, " "), "1 2 3 1 2 3 4 5")
	local state = engine.client("Profile").get()
	engine.advance(0.1)
	state = engine.client("Profile").get()
	TestKit.equal(state.stats.bestParries, 5)
	TestKit.truthy(table.find(state.titles, "ParryWall"), "earned")
	-- four as one class and one as another are no five
	local profiles = engine.server("ProfileService")
	profiles.setClass(player, "VoltHerald")
	for _ = 1, 4 do
		blow("Parry", 0)
	end
	profiles.setClass(player, "RimeWarden")
	blow("Parry", 0)
	engine.advance(0.1)
	state = engine.client("Profile").get()
	TestKit.equal(state.stats.bestParries, 0)
	TestKit.falsy(table.find(state.titles, "ParryWall"), "not the Warden's")
end

suite["a climb: the clock starts at the leaving, a teleport ends it, the summit gives its title once"] = function()
	local engine, player = with()
	local course = Courses[1]
	local function at(spot: any)
		player.place(Vector3.new(spot.x, spot.y + 1, spot.z))
		engine.advance(0.3)
	end
	at(course.from)
	player.place(Vector3.new(0, -44, -306))
	engine.advance(5)
	at(course.to)
	local state = engine.client("Profile").get()
	local best = state.runs.SkybreakClimb
	TestKit.truthy(best > 4800 and best < 6000, "timed by the server: " .. tostring(best))
	TestKit.truthy(table.find(state.titles, "SkyWalker"), "the summit's title")
	at(course.from)
	player.place(Vector3.new(0, -44, -306))
	engine.advance(1)
	player.Character:SetAttribute("TeleportedAt", engine.now())
	at(course.to)
	TestKit.equal(engine.client("Profile").get().runs.SkybreakClimb, best, "a journey is no run")
end

suite["V: through the fighter's eyes and back, the arms stay, and other needs of the body come first"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, player = g.engine, g.player
	local eyes = engine.client("Feedback/FirstPerson")
	local head = player.Character:FindFirstChild("Head")
	local hand = Engine.roblox.Instance.new("Part")
	hand.Name = "RightHand"
	hand.Parent = player.Character
	Play.tap(engine, "V")
	engine.advance(0.1)
	TestKit.truthy(eyes.isActive())
	TestKit.equal(player.CameraMaxZoomDistance, 0.5)
	TestKit.equal(head.LocalTransparencyModifier, 1, "no head in the way")
	TestKit.equal(hand.LocalTransparencyModifier, 0, "the hands are seen")
	TestKit.truthy(player.screen:FindFirstChild("ElementalEyes").Enabled, "the rim is on")
	eyes.suspend("Victory", true)
	engine.advance(0.1)
	TestKit.falsy(eyes.isActive(), "a pose needs the whole body")
	TestKit.equal(head.LocalTransparencyModifier, 0)
	eyes.suspend("Victory", false)
	engine.advance(0.1)
	TestKit.truthy(eyes.isActive(), "and gives the eyes back")
	Play.tap(engine, "V")
	engine.advance(0.5)
	TestKit.falsy(eyes.isActive())
	TestKit.equal(player.CameraMaxZoomDistance, 128, "the place's own limits again")
	TestKit.equal(player.CameraMinZoomDistance, 0.5)
end

-- The wardrobe, open, with a body on both sides of the glass.
local function wardrobe(width: number?, height: number?): (any, any, any)
	local g = Play.boot()
	if width then
		g.engine.workspace.CurrentCamera.ViewportSize = Engine.roblox.Vector2.new(width, height)
	end
	Play.start(g)
	Play.tap(g.engine, "N")
	g.engine.advance(0.6)
	return g.engine, g.player, Play.find(Play.find(g.player.screen, "ElementalMenus"), "Wardrobe")
end

local function shown(sheet: any): { any }
	local out = {}
	for _, item in Play.find(sheet, "List"):GetChildren() do
		if item:IsA("GuiObject") and item.Visible then
			table.insert(out, item)
		end
	end
	return out
end

suite["wardrobe: the pointer tries a look on, a press keeps it on, and leaving goes back to what is worn"] = function()
	local engine, _, sheet = wardrobe()
	local caption, differs = Play.find(sheet, "Caption"), Play.find(sheet, "Differs")
	local rows = shown(sheet)
	TestKit.truthy(#rows >= 20, "every look of the class, locked or not: " .. #rows)
	local worn = caption.Text
	local locked = rows[#rows]
	TestKit.truthy(locked.Lock.Visible and not locked.Wear.Visible, "the last is far off")
	Engine.signalOf(locked, "MouseEnter"):Fire()
	TestKit.equal(caption.Text, locked:FindFirstChild("Name").Text, "a locked look is shown too")
	TestKit.truthy(string.find(differs.Text, "Changes"), "and what it changes: " .. differs.Text)
	local figure = Play.find(sheet, "Figure")
	TestKit.truthy(figure, "on the figure")
	Engine.signalOf(locked, "MouseLeave"):Fire()
	TestKit.equal(caption.Text, worn, "and off again")
	Play.click(locked)
	Engine.signalOf(rows[2], "MouseEnter"):Fire()
	Engine.signalOf(rows[2], "MouseLeave"):Fire()
	TestKit.equal(caption.Text, locked:FindFirstChild("Name").Text, "pressed: it stays")
	-- a finger holds, and lets go
	local touch = { UserInputType = Engine.roblox.Enum.UserInputType.Touch }
	Engine.signalOf(rows[3], "InputBegan"):Fire(touch)
	TestKit.equal(caption.Text, rows[3]:FindFirstChild("Name").Text)
	Engine.signalOf(rows[3], "InputEnded"):Fire(touch)
	TestKit.equal(caption.Text, locked:FindFirstChild("Name").Text)
	engine.advance(0.1)
end

suite["wardrobe: WORN appears when the server says so, and the list keeps its rows and its place"] = function()
	local engine, player, sheet = wardrobe()
	local rows = shown(sheet)
	local list = Play.find(sheet, "List")
	list.CanvasPosition = Engine.roblox.Vector2.new(0, 120)
	TestKit.truthy(rows[1].Worn.Visible and not rows[1].Wear.Visible, "the first is worn")
	TestKit.truthy(rows[2].Wear.Visible, "the second may be")
	Play.click(rows[2].Wear)
	engine.advance(0.2)
	TestKit.equal(player:GetAttribute("Look"), rows[2].Name)
	TestKit.truthy(rows[2].Worn.Visible and not rows[2].Wear.Visible, "now it is")
	TestKit.truthy(rows[1].Wear.Visible, "and the first no longer")
	TestKit.equal(shown(sheet)[2], rows[2], "the row is the same row")
	TestKit.equal(list.CanvasPosition.Y, 120, "and the list has not moved")
	engine.server("ProfileService").addXp(player, 30, "test")
	engine.advance(0.1)
	TestKit.equal(shown(sheet)[2], rows[2], "XP that comes in rebuilds nothing")
	-- an answer that never comes
	engine.server("ProfileService").previewLevel(player, 500)
	engine.advance(0.1)
	local far = shown(sheet)[28]
	TestKit.truthy(far.Wear.Visible, "open at 500")
	engine.server("ProfileService").previewLevel(player, 1)
	Play.click(far.Wear)
	engine.advance(0.1)
	TestKit.falsy(far.Worn.Visible, "not on the client's word")
	engine.advance(2)
	TestKit.equal(player:GetAttribute("Look"), rows[2].Name, "nothing was put on")
	TestKit.equal(#shown(sheet), 36)
end

suite["wardrobe: shelves, classes and filters each show their own, and nothing is left over from the last"] = function()
	local engine, _, sheet = wardrobe()
	local caption = Play.find(sheet, "Caption")
	local worn = caption.Text
	Play.click(Play.find(sheet, "ClassRimeWarden"))
	engine.advance(0.1)
	TestKit.truthy(string.find(Play.find(sheet, "Under").Text, "Play as Rime Warden"), "browsing")
	for _, row in shown(sheet) do
		TestKit.equal(string.sub(row.Name, 1, 4), "Rime", row.Name)
		TestKit.falsy(row.Wear.Visible, "another class's cannot be put on")
	end
	Play.click(Play.find(sheet, "ShelfFall"))
	engine.advance(0.1)
	TestKit.equal(#shown(sheet), 5, "five falls")
	TestKit.equal(caption.Text, "Standard drop", "the one worn, by the class that is played")
	Play.click(Play.find(sheet, "ShelfLooks"))
	Play.click(Play.find(sheet, "ClassInfernoBrawler"))
	TestKit.equal(caption.Text, worn, "back to what is worn")
	Play.click(Play.find(sheet, "FilterLocked"))
	for _, row in shown(sheet) do
		TestKit.truthy(row.Lock.Visible, row.Name)
	end
	TestKit.equal(caption.Text, worn, "even when its row is filtered out")
	Play.find(sheet, "Search").Text = "no such thing"
	Engine.signalOf(Play.find(sheet, "Search"), "PropertyText"):Fire()
	TestKit.equal(#shown(sheet), 0)
	TestKit.truthy(Play.find(sheet, "Nothing").Visible, "and it says so")
end

suite["wardrobe: the figure turns by itself and by hand, is lit from the side one sees, and goes home"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine = g.engine
	local mannequin = engine.client("Cosmetics/Mannequin")
	local holder = Engine.roblox.Instance.new("Frame")
	local figure = mannequin.build(holder, "VoltHerald", nil)
	local function lit(): boolean
		local eye = figure.frame:FindFirstChildOfClass("Camera").CFrame.LookVector
		return figure.frame.LightDirection.Unit:Dot(eye) > 0.5
	end
	TestKit.equal(figure.angle(), mannequin.HOME)
	TestKit.truthy(lit(), "from the front")
	for _ = 1, 60 do
		figure.step(1 / 30)
	end
	TestKit.truthy(figure.angle() > mannequin.HOME + 0.5, "by itself")
	figure.hold(true)
	figure.turn(2.5)
	local at = figure.angle()
	figure.step(0.5)
	TestKit.equal(figure.angle(), at, "held")
	TestKit.truthy(lit(), "from behind too")
	figure.turn(20)
	figure.hold(false)
	figure.home()
	for _ = 1, 30 do
		figure.step(1 / 60)
	end
	TestKit.truthy(math.abs(figure.angle() - mannequin.HOME) < 0.01, "home within half a second")
	figure.step(1)
	TestKit.truthy(math.abs(figure.angle() - mannequin.HOME) < 0.01, "and it rests there")
	engine.client("Settings/Clarity").reducedMotion = true
	for _ = 1, 200 do
		figure.step(1 / 30)
	end
	TestKit.truthy(math.abs(figure.angle() - mannequin.HOME) < 0.01, "still, under reduced motion")
	engine.client("Settings/Clarity").reducedMotion = false
	figure.destroy()
end

suite["the lock key holds on to a fighter: abilities go to it, and it is let go when it falls"] = function()
	local engine, player, foe, combat = with()
	engine.workspace.CurrentCamera.CFrame =
		Engine.roblox.CFrame.lookAt(Vector3.new(0, 8, 20), Vector3.new(0, 3, 4))
	player.place(Vector3.new(6, 3, 10))
	engine.advance(0.2)
	local soft = engine.client("Feedback/SoftTarget")
	Play.tap(engine, "T")
	TestKit.equal(soft.locked(), foe.Character)
	engine.requests = {}
	Play.tap(engine, "One")
	local sent = engine.requests[1].payload
	TestKit.truthy(
		sent.dx < -0.5 and sent.dz < -0.5,
		"aimed at the one held: " .. sent.dx .. " " .. sent.dz
	)
	engine.advance(0.1)
	TestKit.truthy(Play.find(player.screen, "Reticle").Visible, "and marked")
	combat.areaHit(player, foe.UserId, player.root.Position, 500, 0)
	engine.advance(0.2)
	TestKit.equal(soft.locked(), nil)
end

return suite
