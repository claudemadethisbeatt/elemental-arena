--!strict
-- Life at the shrine: friendly bouts, the training floor, the gong, gestures, spectating, and crowds that stay inside their
-- numbers.
local Challenges = require("../src/shared/Challenges")
local Engine = require("./support/Engine")
local HypeModel = require("../src/shared/HypeModel")
local Play = require("./support/Play")
local SmallWorld = require("./support/SmallWorld")
local SparRules = require("../src/shared/SparRules")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3

suite["a bout: two in the ring, two yes, a count, and out of the chalk is lost"] = function()
	local spar = SparRules.new()
	TestKit.falsy(SparRules.step(spar, { 1 }, 0), "one alone is nothing")
	TestKit.truthy(SparRules.step(spar, { 1, 2, 3 }, 1))
	TestKit.equal(spar.phase, "Asked")
	TestKit.falsy(SparRules.accept(spar, 3), "the third only watches")
	TestKit.truthy(SparRules.accept(spar, 1))
	TestKit.falsy(SparRules.step(spar, { 1, 2, 3 }, 1.2), "one yes is not enough")
	SparRules.accept(spar, 2)
	SparRules.step(spar, { 1, 2, 3 }, 1.3)
	TestKit.equal(spar.phase, "Count")
	SparRules.step(spar, { 1, 2 }, 1.3 + SparRules.COUNT_MS / 1000)
	TestKit.equal(spar.phase, "Fight")
	SparRules.step(spar, { 2, 3 }, 9)
	TestKit.equal(spar.phase, "Done")
	TestKit.equal(spar.winner, 2)
	SparRules.step(spar, { 2, 3 }, 9 + SparRules.DONE_MS / 1000)
	TestKit.equal(spar.phase, "Open", "and the ring is free again")
	SparRules.step(spar, { 2, 3 }, 20)
	SparRules.step(spar, { 3 }, 21)
	TestKit.equal(spar.phase, "Open", "walking off before the bell is no loss")
end

suite["the crowd: a parry lifts it, a combo lifts it more each time, time lets it down, and it has a ceiling"] = function()
	local hype = HypeModel.new()
	HypeModel.lift(hype, "hit", 1)
	local one = hype.value
	HypeModel.lift(hype, "hit", 1)
	TestKit.truthy(hype.value - one > one, "the second of a combo counts for more")
	for _ = 1, 20 do
		HypeModel.lift(hype, "parry", 2)
	end
	TestKit.equal(hype.value, 1)
	HypeModel.step(hype, 5)
	TestKit.truthy(math.abs(hype.value - 0.65) < 1e-6)
	HypeModel.lift(hype, "nonsense", 1)
	TestKit.truthy(math.abs(hype.value - 0.65) < 1e-6, "an unknown thing is nothing")
	HypeModel.step(hype, 100)
	TestKit.equal(hype.value, 0)
end

suite["the practice list ticks exactly what was done, once"] = function()
	local progress = Challenges.new()
	local function feed(event: any, now: number): string?
		local index = Challenges.feed(progress, event, 1, now)
		return if index then Challenges.LIST[index].id else nil
	end
	local function parry(now: number): string?
		return feed(
			{ kind = "Hit", who = 1, by = 2, amount = 0, blocked = true, guard = "Parry" },
			now
		)
	end
	parry(1)
	parry(2)
	feed({ kind = "Hit", who = 1, by = 2, amount = 6, blocked = false }, 3)
	TestKit.equal(parry(4), nil, "a blow in between begins the count again")
	TestKit.equal(parry(5), nil)
	TestKit.equal(parry(6), "Wall")
	TestKit.equal(parry(7), nil, "once")
	TestKit.equal(
		feed({ kind = "Hit", who = 2, by = 1, amount = 6, blocked = false }, 7.5),
		"Answer"
	)
	local function link(event: any, now: number): string?
		event.who = 1
		return feed(event, now)
	end
	link({ kind = "Dash", dx = 1, dz = 0 }, 20)
	for i = 1, 4 do
		TestKit.equal(link({ kind = "Swing", stage = i }, 20 + i * 0.4), nil)
	end
	TestKit.equal(link({ kind = "Cast", ability = "IgnitionFist" }, 22), "Chain")
	link({ kind = "Dash", dx = 1, dz = 0 }, 30)
	link({ kind = "Swing", stage = 2 }, 30.3)
	TestKit.equal(
		link({ kind = "Cast", ability = "IgnitionFist" }, 31),
		nil,
		"not with links missing"
	)
end

suite["the floor's dummy gives back the strikes it was shown, for whoever recorded them, until they leave"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, player = g.engine, g.player
	Play.go(engine, player, Vector3.new(-50, 3, 60))
	local dojo = SmallWorld.tagged(engine, "ValleyDojo")[1]
	TestKit.truthy(Play.find(player.screen, "Dojo").Visible, "the recorder is offered here")
	Play.click(Play.find(player.screen, "DojoRecord"))
	engine.advance(0.2)
	TestKit.equal(dojo:GetAttribute("Mode"), "Recording")
	for _ = 1, 2 do
		Play.tap(engine, "", "MouseButton1")
		engine.advance(0.8)
	end
	engine.sent = {}
	engine.advance(4)
	TestKit.equal(dojo:GetAttribute("Mode"), "Playing")
	TestKit.equal(dojo:GetAttribute("Strikes"), 2)
	local swings = 0
	for _, item in engine.take("CombatHappened") do
		if item.kind == "Swing" and item.who < 0 then
			swings += 1
		end
	end
	TestKit.truthy(swings >= 2, "the dummy swung " .. swings .. " times")
	Play.go(engine, player, Vector3.new(0, 3, 8))
	engine.advance(1)
	TestKit.equal(dojo:GetAttribute("Mode"), "Idle", "nobody there: it rests")
	engine.sent = {}
	engine.advance(6)
	for _, item in engine.take("CombatHappened") do
		TestKit.falsy(item.kind == "Swing", "and stays at rest")
	end
end

suite["a gong answers a strike, and not again at once; a gesture is seen, and refused in a fight"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, player = g.engine, g.player
	local gong
	for _, model in SmallWorld.tagged(engine, "ValleyChime") do
		if model:GetAttribute("Kind") == "Gong" then
			gong = model
		end
	end
	Play.go(engine, player, Vector3.new(-20, 3, 65))
	engine.played = {}
	Play.tap(engine, "", "MouseButton1")
	engine.advance(0.4)
	local first = gong:GetAttribute("RungAt")
	TestKit.truthy(first, "it rang")
	TestKit.truthy(table.find(engine.played, "HubGong"), "and was heard")
	engine.advance(0.6)
	Play.tap(engine, "", "MouseButton1")
	engine.advance(0.4)
	TestKit.equal(gong:GetAttribute("RungAt"), first, "it is still ringing")
	engine.advance(2)
	Play.tap(engine, "H")
	engine.advance(0.1)
	Play.click(Play.find(Play.find(player.screen, "Emotes"), "Bow"))
	engine.advance(0.2)
	TestKit.equal(player.Character:GetAttribute("Emote"), "bow")
	TestKit.equal(player.Character:GetAttribute("EmoteSeq"), 1)
	player.Character:SetAttribute("InCombatUntil", engine.now() + 5)
	engine.advance(1.2)
	engine.request(player, "HubRequest", { action = "Emote", id = "flex" })
	engine.request(player, "HubRequest", { action = "Emote", id = "backflip" })
	TestKit.equal(
		player.Character:GetAttribute("EmoteSeq"),
		1,
		"not in a fight, and not one there is not"
	)
end

suite["watching a duel: a view beside the ring that ends with it; the crowd stays inside its number"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, me = g.engine, g.player
	local a = Play.join(engine, "B", Vector3.new(0, 3, 4))
	local b = Play.join(engine, "C", Vector3.new(4, 3, 4))
	for _, player in { a, b } do
		player.place(Vector3.new(-14, 3, 30))
	end
	engine.advance(1.5)
	TestKit.equal(#engine.client("Duel/DuelState").get().duels, 1)
	Play.tap(engine, "K")
	engine.advance(1)
	local shots = engine.client("Duel/DuelShots")
	TestKit.truthy(shots.isWatching())
	local eye = engine.workspace.CurrentCamera.CFrame.Position
	TestKit.truthy(eye.Y > 600, "up at the arena: " .. tostring(eye))
	TestKit.truthy(Play.find(me.screen, "DuelBoard").Visible, "with the scoreboard")
	local seated = engine.client("World/CrowdFx").counts()
	TestKit.truthy(seated > 0 and seated <= 55, seated .. " on the stands")
	Play.click(Play.find(me.screen, "LeaveWatch"))
	engine.advance(0.3)
	TestKit.falsy(shots.isWatching(), "enough")
	Play.tap(engine, "K")
	engine.advance(0.3)
	engine.leave(a)
	engine.leave(b)
	engine.advance(6)
	TestKit.falsy(shots.isWatching(), "over is over")
	TestKit.equal(me:GetAttribute("InDuel"), nil)
	for _, line in engine.warnings do
		error("a warning: " .. line)
	end
end

suite["the gallery: a watcher sees the fighters' plates, may only cheer, stays where they are put, and gets home"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, me = g.engine, g.player
	local CFrame = Engine.roblox.CFrame
	local rims = engine.server("RimService")
	local a = Play.join(engine, "B", Vector3.new(0, 3, 4))
	local b = Play.join(engine, "C", Vector3.new(4, 3, 4))
	for _, player in { a, b } do
		player.place(Vector3.new(-14, 3, 30))
	end
	engine.advance(1.5)
	local centre = engine.server("DuelService").running()[1]
	TestKit.truthy(centre, "somebody fights")
	local gallery = Engine.roblox.Instance.new("Model")
	gallery.Name = "Gallery"
	gallery:SetAttribute("Frame", CFrame.new(centre + Vector3.new(0, 12, 50)))
	gallery:SetAttribute("Width", 25)
	gallery.Parent = engine.workspace
	gallery:AddTag("ValleyRim")
	rims.adopt(engine.workspace)
	local home = me.root.Position
	Play.tap(engine, "K")
	engine.advance(1)
	TestKit.truthy(rims.isWatching(me), "taken there")
	TestKit.truthy(
		(me.root.Position - (centre + Vector3.new(0, 12, 50))).Magnitude < 14,
		"to the parapet"
	)
	TestKit.equal(engine.client("Duel/RimFx").count(), 2, "a plate over each of the two")
	-- nothing leaves the gallery, and nothing reaches it
	local combat = engine.server("Combat")
	TestKit.equal(combat.lightAttack(me), false)
	TestKit.equal(combat.dash(me, { action = "Dash", seq = 0, dx = 1, dz = 0 }), false)
	TestKit.equal(combat.areaHit(a, me.UserId, centre, 50, 1), 0)
	engine.request(me, "HubRequest", { action = "Emote", id = "cheer" })
	engine.advance(0.1)
	TestKit.equal(me.Character:GetAttribute("Emote"), "cheer", "but one may cheer")
	-- a client that walks its own body into the ring
	me.place(centre + Vector3.new(0, 3, 0))
	engine.advance(0.7)
	TestKit.truthy((me.root.Position - centre).Magnitude > 40, "is put back")
	-- a duelist sees no plates
	TestKit.equal(rims.join(a), false, "one who fights is no spectator")
	Play.tap(engine, "K")
	engine.advance(0.5)
	TestKit.falsy(rims.isWatching(me), "home on the same key")
	TestKit.truthy((me.root.Position - home).Magnitude < 3, "where they stood")
	TestKit.falsy(me.Character:GetAttribute("Invulnerable"), "and like anybody else again")
	TestKit.equal(engine.client("Duel/RimFx").count(), 0)
	-- and by itself when the duel is over
	engine.advance(1)
	Play.tap(engine, "K")
	engine.advance(1)
	TestKit.truthy(rims.isWatching(me))
	engine.leave(a)
	engine.leave(b)
	engine.advance(16)
	TestKit.falsy(rims.isWatching(me), "over is over")
end

return suite
