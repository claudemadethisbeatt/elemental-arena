--!strict
--[[
	Changing class in the open, and two attacks locking: both take the fighters' hands off the game for a while, so both
	must always give them back, whatever happens in between.
]]
local ClashRules = require("../src/shared/ClashRules")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local Timings = require("../src/shared/Config/Timings")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FIELD = Vector3.new(200, 3, 100)

local function pair(): (any, any, any)
	local g = Play.boot({ raw = true, studio = true })
	Play.start(g)
	local b = Play.join(g.engine, "B", FIELD + Vector3.new(0, 0, -12))
	Play.go(g.engine, g.player, FIELD)
	g.engine.advance(1)
	return g.engine, g.player, b
end

local function free(player: any, when: string)
	TestKit.falsy(player.Character:GetAttribute("Invulnerable"), "can be hurt " .. when)
	TestKit.truthy(player.humanoid.WalkSpeed > 0, "can walk " .. when)
end

suite["a class changes in a scene: gone, changed while nobody sees, back, and free"] = function()
	local engine, a, b = pair()
	local fx = engine.client("Vfx/SwapFx")
	local combat = engine.server("Combat")
	for _, class in { "VoltHerald", "RimeWarden", "DawnTemplar", "InfernoBrawler" } do
		engine.advance(3.2)
		local before = a:GetAttribute("ClassId")
		engine.request(a, "ClassRequest", { classId = class })
		engine.advance(0.1)
		local body = a.Character
		TestKit.equal(body:GetAttribute("SwapPhase"), "Exit", class)
		TestKit.equal(a:GetAttribute("ClassId"), before, "not yet")
		TestKit.truthy(fx.isHidden(body), "gone from sight")
		-- no use as a way to hit or to be missed
		TestKit.equal(
			combat.dash(a, { action = "Dash", seq = 0, dx = 1, dz = 0 }),
			false,
			"no dash"
		)
		TestKit.equal(combat.lightAttack(a), false, "no blow")
		TestKit.equal(combat.areaHit(b, a.UserId, FIELD, 20, 0.5), 0, "and none taken")
		engine.advance(Timings.swapExitMs / 1000)
		TestKit.equal(a:GetAttribute("ClassId"), class, "changed in the middle")
		TestKit.equal(body:GetAttribute("SwapPhase"), "Enter")
		engine.advance(Timings.swapEnterMs / 1000 + 0.1)
		TestKit.equal(body:GetAttribute("SwapPhase"), nil, "over")
		TestKit.falsy(fx.isHidden(body), "and seen again")
		free(a, "as " .. class)
	end
end

suite["in a fight a change is refused, and the player is told for how long"] = function()
	local engine, a = pair()
	a.Character:SetAttribute("InCombatUntil", engine.now() + 4.2)
	engine.sent = {}
	engine.request(a, "ClassRequest", { classId = "VoltHerald" })
	engine.advance(0.1)
	local refused = engine.take("ClassRefusalHappened")
	TestKit.equal(#refused, 1)
	TestKit.equal(refused[1].reason, "In combat: 5 s")
	TestKit.equal(a.Character:GetAttribute("SwapPhase"), nil)
	TestKit.falsy(a.Character:GetAttribute("Invulnerable"), "no shelter for asking")
	engine.advance(0.4)
	TestKit.equal(Play.find(a.screen, "Banner"):FindFirstChild("Line").Text, "In combat: 5 s")
end

suite["a fighter who leaves the server or loses the body mid-change leaves nothing behind"] = function()
	local engine, a = pair()
	engine.request(a, "ClassRequest", { classId = "VoltHerald" })
	engine.advance(0.1)
	a.humanoid.Health = 0
	engine.advance(0.8)
	TestKit.equal(a:GetAttribute("ClassId"), "VoltHerald", "the choice stands")
	engine.advance(8)
	Play.land(engine, a, FIELD)
	free(a, "in the next life")
	TestKit.falsy(engine.client("Vfx/SwapFx").isHidden(a.Character))
end

suite["the tug: answers move the point, a script's do not, and a rout is over early but not at once"] = function()
	local clash = ClashRules.new(1, 2, "beam", 0, 3000)
	TestKit.equal(ClashRules.lean(clash), 0)
	for i = 1, 60 do
		ClashRules.tap(clash, 1, i * 0.01, 3000)
	end
	TestKit.truthy(ClashRules.lean(clash) < 0.75, "a script is held to a thumb's pace")
	for i = 1, 30 do
		ClashRules.tap(clash, 1, 0.6 + i * 0.1, 3000)
	end
	TestKit.equal(ClashRules.lean(clash), 1)
	TestKit.falsy(ClashRules.decided(clash, 1.1, 3000, 1200), "not before anybody saw it")
	TestKit.truthy(ClashRules.decided(clash, 1.3, 3000, 1200))
	TestKit.equal(ClashRules.winner(clash), 1)
end

-- Both loose the heaviest of their kit at each other.
local function lock(engine: any, a: any, b: any)
	a.place(FIELD, nil, Vector3.new(0, 0, -1))
	b.place(FIELD + Vector3.new(0, 0, -12), nil, Vector3.new(0, 0, 1))
	engine.advance(0.3)
	engine.sent = {}
	local combat = engine.server("Combat")
	combat.ability(a, { action = "Ability", seq = 0, slot = 3, dx = 0, dz = -1 })
	combat.ability(b, { action = "Ability", seq = 0, slot = 3, dx = 0, dz = 1 })
	engine.advance(0.1)
	TestKit.truthy(engine.server("ClashService").isClashing(a.UserId), "locked")
	TestKit.equal(a.humanoid.WalkSpeed, 0, "held")
end

suite["two of the heaviest lock for seconds, the point moves on every screen, and the loser is hurt and thrown"] = function()
	local engine, a, b = pair()
	lock(engine, a, b)
	TestKit.truthy(Play.find(a.screen, "ClashPrompt").Visible, "asked")
	-- the button held is an answer too
	local held = Play.press(engine, "", "MouseButton1")
	engine.advance(1)
	Play.release(engine, held)
	local tugs = 0
	for _, told in engine.take("ClashHappened") do
		if told.phase == "tug" then
			tugs += 1
			local mine = told.lean * (if told.a == a.UserId then 1 else -1)
			TestKit.truthy(mine > 0 and mine <= 1, "toward the other: " .. mine)
		end
	end
	TestKit.truthy(tugs >= 3 and tugs <= 12, tugs .. " times in a second")
	engine.advance(2.2)
	TestKit.falsy(engine.server("ClashService").isClashing(a.UserId), "over")
	TestKit.equal(b.Character:GetAttribute("CombatHealth"), 100 - ClashRules.HURT)
	TestKit.equal(a.Character:GetAttribute("CombatHealth"), 100)
	TestKit.falsy(Play.find(a.screen, "ClashPrompt").Visible)
	engine.advance(2)
	free(a, "after winning")
	free(b, "after losing")
end

suite["one of the two leaves, or falls, in the middle: the other is free at once"] = function()
	for _, how in { "leaves", "falls" } do
		local engine, a, b = pair()
		lock(engine, a, b)
		engine.advance(0.5)
		if how == "leaves" then
			engine.leave(b)
		else
			b.humanoid.Health = 0
		end
		engine.advance(0.3)
		TestKit.falsy(engine.server("ClashService").isClashing(a.UserId), how)
		free(a, "when the other " .. how)
		TestKit.falsy(Play.find(a.screen, "ClashPrompt").Visible, "and not asked any more")
	end
end

suite["nothing that stops the eye covers the middle of the screen or touches the picture's colour"] = function()
	local engine, a = pair()
	local cinema = engine.client("Vfx/Cinema")
	local lighting = engine.game:GetService("Lighting")
	local before = {}
	for _, item in lighting:GetDescendants() do
		if item:IsA("ColorCorrectionEffect") then
			before[item] =
				{ item.Brightness, item.Contrast, item.Saturation, item.TintColor, item.Enabled }
		end
	end
	cinema.impact()
	cinema.zoom(1)
	cinema.finish(nil)
	engine.advance(0.04)
	for _, item in lighting:GetDescendants() do
		if item:IsA("ColorCorrectionEffect") then
			local was = before[item]
			TestKit.truthy(was, "no new grading: " .. item.Name)
			TestKit.equal(item.Brightness, was[1])
			TestKit.equal(item.Saturation, was[3])
		end
	end
	local rim = Play.find(a.screen, "ElementalRim")
	TestKit.truthy(rim and rim.Enabled, "the edges close")
	for _, strip in rim:GetChildren() do
		if strip:IsA("Frame") then
			local size = strip.Size
			TestKit.truthy(math.min(size.X.Scale, size.Y.Scale) <= 0.18, "an edge and no more")
		end
	end
	engine.advance(1.5)
	TestKit.falsy(rim.Enabled, "and open again")
end

return suite
