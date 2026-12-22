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
	local foe = g.engine.join("B", Vector3.new(0, 3, 4))
	g.engine.advance(8)
	foe.place(Vector3.new(0, 3, 4))
	g.engine.advance(3)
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
end

suite["a climb: the clock starts at the leaving, a teleport ends it, the summit gives its title once"] = function()
	local engine, player = with()
	local course = Courses[1]
	local function at(spot: any)
		player.place(Vector3.new(spot.x, spot.y + 1, spot.z))
		engine.advance(0.3)
	end
	at(course.from)
	TestKit.equal(player:GetAttribute("RunCourse"), nil, "standing at the start is not running")
	player.place(Vector3.new(0, 20, -210))
	engine.advance(5)
	TestKit.equal(player:GetAttribute("RunCourse"), course.name, "running")
	at(course.to)
	local state = engine.client("Profile").get()
	local best = state.runs.SkybreakClimb
	TestKit.truthy(best > 4800 and best < 6000, "timed by the server: " .. tostring(best))
	TestKit.truthy(table.find(state.titles, "SkyWalker"), "the summit's title")
	at(course.from)
	player.place(Vector3.new(0, 20, -210))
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
