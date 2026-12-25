--!strict
-- Minutes of mixed play in one go: classes, lands, trails, gestures, Awakenings, travel, defeats and lessons.
local Census = require("./support/Census")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3

suite["minutes of everything there is to do, class after class and land after land: the pools fill, and nothing else grows"] = function()
	local g = Play.watched({ raw = true, studio = true })
	Play.start(g)
	local engine, me = g.engine, g.player
	local profiles, combat = engine.server("ProfileService"), engine.server("Combat")
	local foe = Play.join(engine, "Foe", Vector3.new(0, 3, 4))
	profiles.previewLevel(me, 1000)
	profiles.previewLevel(foe, 1000)
	local lands = {
		Vector3.new(0, 3, 8),
		Vector3.new(150, 3, 150),
		Vector3.new(-386, 3, 20),
		Vector3.new(344, 3, -416),
		Vector3.new(-50, 3, 60),
	}
	local classes = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }
	local trails = { "Petals", "Ink", "Stardust", "Comet" }
	local gestures = { "stretch", "clap", "sit", "throne" }
	local sheet = Play.find(me.screen, "Lessons")
	local function round(i: number)
		-- shifts by one each time the classes have gone round, so that in the end every class has done each of them
		local act = (i + i // 4) % 4
		local at = lands[i % #lands + 1]
		profiles.setClass(me, classes[i % 4 + 1])
		profiles.setClass(foe, classes[(i + 1) % 4 + 1])
		profiles.wear(me, "trail", trails[i % 4 + 1])
		engine.workspace.CurrentCamera.CFrame = Engine.roblox.CFrame.new(at + Vector3.new(0, 6, 14))
		Play.go(engine, me, at)
		Play.go(engine, foe, at + Vector3.new(3, 0, 0))
		engine.advance(1.2)
		engine.request(me, "HubRequest", { action = "Emote", id = gestures[i % 4 + 1] })
		engine.advance(1)
		for _, key in { "", "", "Q", "C", "One", "Two" } do
			Play.tap(engine, key, if key == "" then "MouseButton1" else nil)
			engine.advance(0.7)
		end
		if act == 0 then
			combat.debugRefill(me)
			engine.advance(0.1)
			Play.tap(engine, "G")
			engine.advance(5)
		elseif act == 1 then
			Play.tap(engine, "N")
			engine.advance(0.5)
			Play.tap(engine, "N")
			engine.advance(0.4)
		elseif act == 2 then
			combat.areaHit(me, foe.UserId, me.root.Position, 500, 0)
			engine.advance(5)
		else
			-- the lessons, begun and left
			engine.client("Hud/Hud").teach(true, false)
			engine.advance(1)
			TestKit.truthy(sheet.Visible)
			Play.click(Play.find(sheet, "End"))
		end
		engine.advance(2)
	end
	-- twenty rounds: every class does each of the four things, and every land is visited
	for i = 1, 20 do
		round(i)
	end
	engine.advance(20)
	local connections, things = Engine.connectionSources(), Census.take(engine)
	for i = 1, 20 do
		round(i)
	end
	engine.advance(20)
	TestKit.equal(Census.grown(connections, Engine.connectionSources(), 2), "", "connections")
	TestKit.equal(Census.grown(things, Census.take(engine), 8), "", "instances")
end

return suite
