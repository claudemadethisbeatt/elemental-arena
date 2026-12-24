--!strict
--[[
	The lessons: ten of them, of things the game really has, done live in the hub with the real moves; asked for once by
	somebody new, forced on nobody, left or passed over at any moment and begun again as often as wanted.
]]
local ClassKits = require("../src/shared/Config/ClassKits")
local Engine = require("./support/Engine")
local InputConfig = require("../src/shared/Config/Input")
local LessonRules = require("../src/shared/LessonRules")
local Lessons = require("../src/shared/Config/Lessons")
local Play = require("./support/Play")
local StylesConfig = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector2, Vector3 = Engine.roblox.Vector2, Engine.roblox.Vector3
local MAT = Vector3.new(-50, 3, 60) -- the training floor of the small world

-- In the game, with a class chosen for the first time a moment ago; the offer is on the screen.
local function newcomer(): (any, any, any)
	local g = Play.boot()
	Play.start(g)
	g.engine.advance(0.5)
	return g.engine, g.player, Play.find(g.player.screen, "Lessons")
end

local function title(sheet: any): string
	return Play.find(sheet, "Heading").Text
end

suite["ten lessons, of actions that exist, with a count each and a signal of their own"] = function()
	TestKit.equal(#Lessons, 10)
	local ids: { [string]: boolean } = {}
	for _, lesson in Lessons do
		TestKit.falsy(ids[lesson.id], lesson.id)
		ids[lesson.id] = true
		TestKit.truthy(#lesson.drills >= 1 and #lesson.drills <= 4, lesson.id)
		local signals: { [string]: boolean } = {}
		local texts = { lesson.line }
		for _, drill in lesson.drills do
			TestKit.falsy(signals[drill.signal], lesson.id .. " " .. drill.signal)
			signals[drill.signal] = true
			TestKit.truthy(drill.count >= 1, drill.signal)
			table.insert(texts, drill.text)
		end
		for _, text in texts do
			for action in string.gmatch(text, "{(%w+)}") do
				TestKit.truthy(InputConfig.actions[action :: string], "no such action: " .. action)
			end
		end
	end
	-- what the fourth lesson says of every class
	for id, style in StylesConfig.defs do
		if id ~= "duo" then
			local last = style.combo.stages[#style.combo.stages]
			TestKit.truthy(last.stunSeconds > 0, id .. ": its last strike stuns")
		end
	end
	TestKit.truthy(ClassKits, "the kits are among them")
end

suite["a lesson counts only what it asks for, ends with its last drill, and any can be passed over or taken alone"] = function()
	local progress = LessonRules.new(2)
	TestKit.equal(LessonRules.feed(progress, "Slide"), nil, "that is the next one's")
	TestKit.equal(LessonRules.feed(progress, "Walk", 39.5), nil, "nearly")
	TestKit.equal(LessonRules.feed(progress, "Walk", -5), nil)
	TestKit.equal(LessonRules.feed(progress, "Walk", 500), "drill")
	TestKit.equal(progress.counts[1], 40, "no more than was asked")
	TestKit.equal(LessonRules.feed(progress, "Walk", 5), nil, "done is done")
	LessonRules.feed(progress, "Dash")
	TestKit.equal(LessonRules.feed(progress, "Dash"), "drill")
	TestKit.falsy(LessonRules.isDone(progress, 2))
	TestKit.equal(LessonRules.feed(progress, "AirJump"), "lesson", "in whatever order")
	TestKit.equal(progress.at, 2, "it is looked at before the next")
	TestKit.equal(LessonRules.pass(progress), "lesson")
	TestKit.equal(progress.at, 3)
	TestKit.falsy(LessonRules.isDone(progress, 1), "with nothing done yet")
	for _ = 4, #Lessons do
		TestKit.equal(LessonRules.pass(progress), "lesson")
	end
	TestKit.equal(LessonRules.pass(progress), "end")
	TestKit.equal(LessonRules.lesson(progress), nil)
	TestKit.equal(LessonRules.feed(progress, "Walk", 5), nil, "after the end nothing counts")
	local alone = LessonRules.new(5, true)
	TestKit.equal(LessonRules.pass(alone), "end", "just the one")
	TestKit.equal(LessonRules.new(0).at, 1)
	TestKit.equal(LessonRules.new(99).at, #Lessons)
end

suite["somebody new is asked once and may say no; somebody who has played is never asked"] = function()
	local engine, player, sheet = newcomer()
	TestKit.truthy(sheet.Visible, "asked, now that they stand")
	TestKit.equal(title(sheet), "NEW HERE?")
	Play.click(Play.find(sheet, "End"))
	engine.advance(5)
	TestKit.falsy(sheet.Visible, "no is no")
	player.humanoid.Health = 100
	engine.advance(5)
	TestKit.falsy(sheet.Visible)
	-- another who has a class from an earlier day
	local g = Play.boot()
	g.engine.server("ProfileService").setClass(g.player, "RimeWarden")
	g.engine.advance(0.3)
	Play.start(g)
	g.engine.advance(3)
	TestKit.falsy(Play.find(g.player.screen, "Lessons").Visible, "nobody is made to")
end

suite["the start menu's other button plays and begins them, for whoever presses it"] = function()
	local g = Play.boot()
	g.engine.server("ProfileService").setClass(g.player, "VoltHerald")
	g.engine.advance(0.3)
	Engine.signalOf(Play.find(g.player.screen, "LearnButton"), "Activated"):Fire()
	g.engine.advance(0.3)
	local sheet = Play.find(g.player.screen, "Lessons")
	TestKit.falsy(sheet.Visible, "not during the fall")
	Play.land(g.engine, g.player)
	TestKit.truthy(sheet.Visible)
	TestKit.equal(title(sheet), "WHO YOU ARE")
	TestKit.falsy(Play.find(g.player.screen, "PlayButton"), "and the menu has gone")
end

suite["all ten, played: every drill is ticked by really doing it, and the last says so"] = function()
	local engine, player, sheet = newcomer()
	local body = player.Character
	local combat = engine.server("Combat")
	local heard = engine.game:GetService("ReplicatedStorage").Remotes.CombatHappened
	local function done(drill: number): boolean
		return Play.find(Play.find(sheet, "Drill" .. drill), "Text").TextColor3
			== engine.client("Hud/Palette").PAPER.FAINT
	end
	local function on(name: string)
		for _ = 1, 40 do
			if title(sheet) == name then
				break
			end
			engine.advance(0.1)
		end
		TestKit.equal(title(sheet), name)
	end
	Play.click(Play.find(sheet, "Skip"))
	TestKit.equal(title(sheet), "WHO YOU ARE")
	TestKit.truthy(done(1) and done(2), "they have just chosen")

	on("ON YOUR FEET")
	for i = 1, 30 do
		player.place(Vector3.new(i * 0.8, 3, 8), Vector3.new(16, 0, 0))
		engine.advance(0.05)
	end
	TestKit.falsy(done(1), "twenty-four studs are not forty")
	for i = 30, 1, -1 do
		player.place(Vector3.new(i * 0.8, 3, 8), Vector3.new(-16, 0, 0))
		engine.advance(0.05)
	end
	TestKit.truthy(done(1), "walked")
	player.root.AssemblyLinearVelocity = Vector3.zero
	body:SetAttribute("AirJumpSeq", 1)
	engine.advance(0.05)
	TestKit.truthy(done(2), "leapt")
	Play.tap(engine, "Q")
	engine.advance(1.6)
	TestKit.falsy(done(3), "one of two")
	Play.tap(engine, "Q")

	on("THE SLIDE")
	engine.advance(3)
	Play.tap(engine, "C")
	engine.advance(4)
	Play.tap(engine, "C")

	on("FOUR STRIKES")
	TestKit.truthy(Play.find(player.screen, "LessonMarker").Visible, "the way to the floor")
	Play.go(engine, player, MAT)
	engine.advance(0.3)
	TestKit.falsy(Play.find(player.screen, "LessonMarker").Visible, "and there it goes")
	local presentation = engine.shared("Presentation")
	-- the blows themselves are Combat's (tests/LightCombo.spec); here is its word for them, by the way it always comes
	local function word(event: any)
		Engine.signalOf(heard, "OnClientEvent"):Fire(event)
		engine.advance(0.05)
	end
	local me = player.UserId
	for stage = 1, 4 do
		word(presentation.swing(me, stage))
		word(presentation.hit(-1, me, nil, 5, false))
	end

	on("GUARD AND PARRY")
	Play.click(Play.find(player.screen, "DojoRecord"))
	engine.advance(0.2)
	Play.tap(engine, "", "MouseButton1")
	engine.advance(3.2)
	TestKit.truthy(done(1), "the dummy has learned it")
	word(presentation.hit(me, -1, nil, 2, true))
	TestKit.falsy(done(2))
	word(presentation.hit(me, -1, nil, 0, true, "Parry"))
	TestKit.truthy(done(2) and done(3), "a parry is a guard too")
	Play.click(Play.find(player.screen, "DojoStop"))

	on("EARLY IS ON TIME")
	engine.advance(1)
	combat.stun(player, 0.5)
	engine.advance(0.42)
	TestKit.truthy(done(1), "stunned")
	TestKit.falsy(done(2))
	Play.tap(engine, "", "MouseButton1")
	engine.advance(0.3)

	on("YOUR ELEMENT")
	local style = StylesConfig.defs.inferno_brawler
	for slot = 1, 3 do
		word(presentation.cast(me, style.loadout[slot]))
		TestKit.truthy(done(slot), "ability " .. slot)
	end
	word(presentation.shockwave(me, 0, 0, 0))

	on("THE AWAKENING")
	TestKit.falsy(done(1), "the meter is not full")
	local held = Play.press(engine, "R")
	engine.advance(28) -- an empty meter takes twenty-five seconds (Config/Energy)
	Play.release(engine, held)
	engine.advance(0.2)
	TestKit.truthy(done(1), "full")
	Play.tap(engine, "G")

	on("SHRINES")
	-- nobody travels while Awakened: the lesson says so, and waits
	engine.advance(30)
	TestKit.equal(title(sheet), "SHRINES")
	Play.tap(engine, "M")
	engine.advance(0.3)
	TestKit.truthy(done(1), "open")
	Play.click(Play.find(Play.find(player.screen, "Travel"), "Home"))

	on("WHAT IS YOURS")
	engine.advance(4)
	Play.tap(engine, "N")
	engine.advance(0.4)
	Play.tap(engine, "B")
	on("THAT IS ALL OF IT")
	engine.advance(7)
	TestKit.falsy(sheet.Visible, "and it goes by itself")
end

suite["passed over, ended, and begun again from the settings: all of them, or one alone"] = function()
	local engine, player, sheet = newcomer()
	Play.click(Play.find(sheet, "Skip"))
	for i = 2, 6 do
		Play.click(Play.find(sheet, "Skip"))
		engine.advance(0.05)
		TestKit.equal(title(sheet), string.upper(Lessons[i].title), "passed over at once")
	end
	Play.click(Play.find(sheet, "End"))
	TestKit.falsy(sheet.Visible, "left at once")
	engine.advance(4)
	TestKit.falsy(sheet.Visible)
	Play.tap(engine, "O")
	engine.advance(0.5)
	Play.click(Play.find(player.screen, "LearnTab"))
	Play.click(Play.find(player.screen, "LearnSlide"))
	engine.advance(0.5)
	TestKit.equal(title(sheet), "THE SLIDE")
	Play.click(Play.find(sheet, "Skip"))
	TestKit.equal(title(sheet), "DONE", "that one alone")
	Play.click(Play.find(sheet, "Skip"))
	TestKit.equal(title(sheet), "THE SLIDE", "once more")
	Play.click(Play.find(sheet, "End"))
	Play.tap(engine, "O")
	engine.advance(0.5)
	Play.click(Play.find(player.screen, "LearnAll"))
	engine.advance(0.2)
	TestKit.equal(title(sheet), "WHO YOU ARE")
	engine.advance(3)
	TestKit.equal(title(sheet), "WHO YOU ARE", "somebody who returns has it to do")
end

suite["it steps aside for a duel, survives a fall, holds no key, and takes the player's own keys and fingers"] = function()
	local engine, player, sheet = newcomer()
	Play.click(Play.find(sheet, "Skip"))
	engine.advance(1.5)
	TestKit.equal(title(sheet), "ON YOUR FEET")
	local tutorial = engine.client("Tutorial/Tutorial")
	local function key(action: string): string
		return if action == "Dash" then "Z" else ""
	end
	TestKit.equal(tutorial.say("Dash: {Dash}", key, false), "Dash: Z", "their own key")
	TestKit.equal(tutorial.say("Dash: {Dash}", key, true), "Dash: DASH", "or the button")
	for action in InputConfig.actions do
		TestKit.truthy(#tutorial.say("{" .. action .. "}", key, true) > 0, action)
	end
	engine.requests = {}
	Play.tap(engine, "", "MouseButton1")
	TestKit.equal(engine.requests[1].payload.action, "LightAttack", "the fighter fights on")
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	engine.advance(4)
	local pad = Vector3.new(-14, 3, 30)
	Play.go(engine, player, pad)
	Play.go(engine, foe, pad)
	engine.advance(2)
	TestKit.falsy(sheet.Visible, "a duel has the screen")
	engine.request(player, "DuelRequest", { action = "Leave" })
	for _ = 1, 100 do
		if sheet.Visible then
			break
		end
		engine.advance(0.2)
	end
	TestKit.truthy(sheet.Visible, "and gives it back")
	TestKit.equal(title(sheet), "ON YOUR FEET", "where one was")
end

suite["on every screen the sheet is inside, its buttons can be pressed, and announcements begin below it"] = function()
	for _, size in { { 1280, 720 }, { 1024, 768 }, { 844, 390 }, { 390, 844 }, { 568, 320 } } do
		local g = Play.boot()
		g.engine.workspace.CurrentCamera.ViewportSize = Vector2.new(size[1], size[2])
		Play.start(g)
		g.engine.advance(0.5)
		local sheet = Play.find(g.player.screen, "Lessons")
		Play.click(Play.find(sheet, "Skip"))
		for i = 1, 7 do
			local where = string.format("%s on %d by %d", Lessons[i].id, size[1], size[2])
			TestKit.equal(title(sheet), string.upper(Lessons[i].title))
			g.engine.advance(0.05)
			local scale = sheet:FindFirstChildOfClass("UIScale").Scale
			local wide, tall = sheet.Size.X.Offset * scale, sheet.Size.Y.Offset * scale
			local left = sheet.Position.X.Scale * size[1]
				+ sheet.Position.X.Offset
				- sheet.AnchorPoint.X * wide
			local top = sheet.Position.Y.Offset
			TestKit.truthy(left >= 0 and left + wide <= size[1], where .. ": across")
			TestKit.truthy(top >= 0 and top + tall <= size[2] - 40, where .. ": down")
			TestKit.truthy(Play.find(sheet, "End").Size.Y.Offset * scale >= 17, where)
			local banner = Play.find(g.player.screen, "BannerPlace")
			local apart = banner.Position.Y.Offset >= top + tall
				or left + wide <= size[1] / 2 - 230 + 1e-3
			TestKit.truthy(apart, where .. ": the announcements are clear of it")
			Play.click(Play.find(sheet, "Skip"))
		end
	end
end

return suite
