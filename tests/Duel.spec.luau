--!strict
-- Duels and clashes: the rules on their own, then a whole duel in the running game, from the pad to the rematch.
local ClashRules = require("../src/shared/ClashRules")
local DuelRules = require("../src/shared/DuelRules")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local TIMING: DuelRules.Timing = {
	introMs = 3000,
	roundIntroMs = 1000,
	roundEndMs = 2000,
	victoryMs = 3000,
	decisionMs = 5000,
	suddenMs = 60000,
	shrinkMs = 20000,
	tradeMs = 200,
}

-- Run the rules from `from` to `until_`, and say what happened.
local function run(duel: DuelRules.Duel, from: number, until_: number): string
	local said = {}
	local now = from
	while now <= until_ do
		local event = DuelRules.step(duel, now, TIMING)
		while event do
			table.insert(said, event)
			event = DuelRules.step(duel, now, TIMING)
		end
		now += 0.05
	end
	return table.concat(said, " ")
end

suite["best of three: rounds, a victory, an offer, and over when nobody takes it"] = function()
	local duel = DuelRules.new(1, 2, TIMING, 0)
	TestKit.equal(run(duel, 0, 3.1), "fight")
	DuelRules.fell(duel, 2, "ko", 10)
	TestKit.equal(run(duel, 10, 13.5), "roundEnd begin fight")
	TestKit.equal(duel.wins[1], 1)
	DuelRules.fell(duel, 1, "ring", 20)
	TestKit.equal(run(duel, 20, 23.5), "roundEnd begin fight")
	DuelRules.fell(duel, 2, "ko", 30)
	TestKit.equal(run(duel, 30, 40.5), "roundEnd victory decision over")
	TestKit.equal(duel.winner, 1)
	TestKit.equal(duel.wins[1], 2)
end

suite["two who fall together both fell, and one who falls after the bell did not"] = function()
	local duel = DuelRules.new(1, 2, TIMING, 0)
	run(duel, 0, 3.1)
	DuelRules.fell(duel, 1, "ko", 10)
	DuelRules.fell(duel, 2, "ko", 10.1)
	run(duel, 10.1, 10.4)
	TestKit.equal(duel.phase, "RoundEnd")
	TestKit.equal(duel.winner, nil, "nobody's round")
	TestKit.equal(duel.wins[1] + duel.wins[2], 0)
	DuelRules.fell(duel, 1, "ko", 11)
	TestKit.equal(next(duel.down), nil, "a fall outside the fight counts for nothing")
end

suite["whoever leaves loses; both have to want a rematch"] = function()
	local duel = DuelRules.new(1, 2, TIMING, 0)
	TestKit.equal(DuelRules.left(duel, 1, 1, TIMING), "victory")
	TestKit.equal(duel.winner, 2)
	TestKit.equal(run(duel, 1, 9), "over", "no offer after that")
	duel = DuelRules.new(1, 2, TIMING, 0)
	TestKit.falsy(DuelRules.again(duel, 1), "not before the end")
	run(duel, 0, 3.1)
	for i = 1, 2 do
		DuelRules.fell(duel, 2, "ko", i * 10)
		run(duel, i * 10, i * 10 + 5.2)
	end
	run(duel, 25.2, 26)
	TestKit.equal(duel.phase, "Decision")
	TestKit.truthy(DuelRules.again(duel, 1))
	TestKit.equal(DuelRules.step(duel, 26, TIMING), nil, "one is not enough")
	TestKit.falsy(DuelRules.again(duel, 9), "nobody else has a say")
	DuelRules.again(duel, 2)
	TestKit.equal(DuelRules.step(duel, 26.1, TIMING), "rematch")
	TestKit.equal(duel.wins[1], 0)
	TestKit.equal(run(duel, 26.1, 29.3), "fight")
end

suite["a long round closes in, and never to nothing"] = function()
	local duel = DuelRules.new(1, 2, TIMING, 0)
	run(duel, 0, 3.1)
	TestKit.equal(DuelRules.ring(duel, 60, TIMING), 1)
	TestKit.falsy(DuelRules.isSudden(duel, 60, TIMING))
	TestKit.truthy(DuelRules.isSudden(duel, 64, TIMING))
	local half = DuelRules.ring(duel, 73, TIMING)
	TestKit.truthy(half < 0.75 and half > 0.6, "half way: " .. half)
	TestKit.truthy(math.abs(DuelRules.ring(duel, 500, TIMING) - DuelRules.SMALLEST) < 1e-9)
end

suite["a clash: head on and at once, not side by side, not late; the faster hand wins, a script does not"] = function()
	local function move(id: number, x: number, dx: number, at: number, kind: string?): any
		return { id = id, kind = kind or "rush", at = at, x = x, z = 0, dx = dx, dz = 0 }
	end
	TestKit.truthy(ClashRules.meet(move(1, 0, 1, 5), move(2, 10, -1, 5.1), 240), "head on")
	TestKit.falsy(ClashRules.meet(move(1, 0, 1, 5), move(2, 10, 1, 5.1), 240), "the same way")
	TestKit.falsy(
		ClashRules.meet(move(1, 0, -1, 5), move(2, 10, 1, 5.1), 240),
		"away from each other"
	)
	TestKit.falsy(ClashRules.meet(move(1, 0, 1, 5), move(2, 10, -1, 5.5), 240), "too late")
	TestKit.falsy(ClashRules.meet(move(1, 0, 1, 5), move(2, 40, -1, 5.1), 240), "too far")
	TestKit.falsy(
		ClashRules.meet(move(1, 0, 1, 5), move(2, 10, -1, 5.1, "beam"), 240),
		"a rush and a beam"
	)
	local clash = ClashRules.new(1, 2, "rush", 10, 1500)
	for i = 1, 200 do
		ClashRules.tap(clash, 1, 10 + i * 0.002, 1500) -- five hundred a second
	end
	for i = 1, 12 do
		ClashRules.tap(clash, 2, 10 + i * 0.11, 1500)
	end
	TestKit.equal(
		ClashRules.winner(clash),
		2,
		"taps no thumb can make are not counted: " .. clash.taps[1]
	)
	ClashRules.tap(clash, 1, 20, 1500)
	TestKit.truthy(clash.taps[1] <= 7, "nor any after the end")
end

suite["nobody is taken into a duel from behind the start menu, only once they have pressed PLAY and landed"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, a = g.engine, g.player
	local pad = Vector3.new(-14, 3, 30)
	local b = engine.join("B", pad)
	engine.advance(8)
	Play.go(engine, a, pad)
	b.place(pad)
	engine.advance(2)
	TestKit.equal(b.Character:GetAttribute("Invulnerable"), true, "still sheltered")
	TestKit.equal(#engine.client("Duel/DuelState").get().duels, 0, "no duel from the menu")
	TestKit.equal(b:GetAttribute("Queued"), nil)
	TestKit.equal(a:GetAttribute("Queued"), true, "whoever plays may wait there")
	engine.request(b, "SkyDropRequest", nil)
	engine.advance(0.3)
	Play.land(engine, b, pad)
	engine.advance(1)
	TestKit.equal(#engine.client("Duel/DuelState").get().duels, 1, "and then they are")
end

-- Two players in the running game, both on the duel pad.
local function match(): (any, any, any)
	local g = Play.boot()
	Play.start(g)
	local engine, a = g.engine, g.player
	local b = Play.join(engine, "B", Vector3.new(0, 3, 4))
	for _, player in { a, b } do
		player.place(Vector3.new(-14, 3, 30))
	end
	engine.advance(1.2)
	return engine, a, b
end

local function down(engine: any, by: any, who: any)
	engine.server("Combat").areaHit(by, who.UserId, by.root.Position, 500, 0)
	engine.advance(0.4)
end

suite["from the pad to the arena, whole and still until the bell, and nothing else can pull them out"] = function()
	local engine, a, b = match()
	TestKit.equal(a:GetAttribute("InDuel"), true, "taken")
	TestKit.truthy(a.root.Position.Y > 600 and b.root.Position.Y > 600, "to the arena")
	TestKit.truthy((a.root.Position - b.root.Position).Magnitude > 20, "each on their own mark")
	TestKit.equal(a.Character:GetAttribute("SpawnDropState"), nil, "without a drop")
	TestKit.equal(a.humanoid.WalkSpeed, 0, "still")
	local combat = engine.server("Combat")
	TestKit.falsy(combat.lightAttack(a), "and nobody strikes before the bell")
	engine.advance(4)
	TestKit.truthy(a.humanoid.WalkSpeed > 0, "the bell")
	local before = a:GetAttribute("ClassId")
	engine.request(a, "ClassRequest", { classId = "VoltHerald" })
	engine.advance(0.3)
	TestKit.equal(a:GetAttribute("ClassId"), before, "no other class now")
	local board = engine.client("Hud/DuelHud").state()
	TestKit.equal(#board.duels, 1, "everybody hears of it")
	TestKit.equal(board.duels[1].phase, "Fight")
end

suite["a whole duel: two rounds, the wins and the XP, a rematch, a ring out, and home with a drop"] = function()
	local engine, a, b = match()
	engine.advance(4)
	down(engine, a, b)
	engine.advance(5)
	TestKit.truthy(
		b.humanoid.Health > 0 and b.root.Position.Y > 600,
		"up again for the second round"
	)
	down(engine, a, b)
	engine.advance(2.6)
	TestKit.truthy(a.Character:GetAttribute("VictoryAt"), "the winner's moment")
	local state = engine.client("Profile").get()
	TestKit.equal(state.stats.duelWins, 1)
	TestKit.truthy(state.stats.fastestWinMs > 3000, "timed")
	TestKit.truthy(state.xp >= 240, "paid")
	TestKit.equal(a:GetAttribute("Streak"), 1)
	engine.advance(3.6)
	engine.request(a, "DuelRequest", { action = "Rematch" })
	engine.request(b, "DuelRequest", { action = "Rematch" })
	engine.advance(0.5)
	local duel = engine.client("Hud/DuelHud").state().duels[1]
	TestKit.equal(duel.phase, "Intro", "again at once")
	TestKit.equal(math.max(duel.rivalA, duel.rivalB), 1, "and the score between them is kept")
	engine.advance(4)
	for _ = 1, 2 do
		a.place(a.root.Position - Vector3.new(0, 40, 0))
		engine.advance(5.5)
	end
	TestKit.truthy(
		table.find(engine.server("ProfileService").titlesOf(b), "RingOut"),
		"over the edge is a win"
	)
	TestKit.truthy(
		table.find(engine.server("ProfileService").titlesOf(b), "RunItBack"),
		"in a rematch asked for after a loss"
	)
	TestKit.equal(a:GetAttribute("Streak"), 0, "the streak is broken")
	engine.advance(16)
	TestKit.equal(a:GetAttribute("InDuel"), nil, "over")
	TestKit.truthy(a.root.Position.Y < 400, "back in the valley")
	TestKit.equal(#engine.client("Hud/DuelHud").state().duels, 0)
	for _, line in engine.warnings do
		error("a warning: " .. line)
	end
end

suite["one of them leaves the server: the other wins at once and gets home"] = function()
	local engine, a, b = match()
	engine.advance(4)
	engine.leave(b)
	engine.advance(0.5)
	TestKit.equal(a:GetAttribute("Streak"), 1)
	TestKit.equal(engine.client("Profile").get().stats.fastestWinMs, 0, "but it is no record")
	engine.advance(5)
	TestKit.equal(a:GetAttribute("InDuel"), nil)
	down(engine, a, a)
	engine.advance(8)
	TestKit.truthy(a.humanoid.Health > 0, "and respawns are ordinary again")
end

suite["past the minute the ring closes and burns whoever stands outside it"] = function()
	local engine, a = match()
	engine.advance(4)
	local mark = a.root.Position
	engine.advance(80)
	TestKit.truthy(a.Character:GetAttribute("CombatHealth") < 100, "burnt at the edge")
	TestKit.truthy(mark.Y > 600)
end

suite["two rushes meet: both held, nobody hurt, the slower one thrown"] = function()
	local engine, a, b = match()
	engine.advance(4)
	local combat = engine.server("Combat")
	local middle = (a.root.Position + b.root.Position) / 2
	a.place(middle + Vector3.new(0, 0, 5), nil)
	b.place(middle + Vector3.new(0, 0, -5), nil)
	engine.sent = {}
	combat.dash(a, { action = "Dash", seq = 0, dx = 0, dz = -1 })
	combat.dash(b, { action = "Dash", seq = 0, dx = 0, dz = 1 })
	engine.advance(0.1)
	local begun = engine.take("ClashHappened")
	TestKit.equal(#begun, 1)
	TestKit.equal(begun[1].phase, "begin")
	TestKit.equal(a.Character:GetAttribute("Invulnerable"), true)
	local prompt = Play.find(a.screen, "ClashPrompt")
	TestKit.truthy(prompt.Visible, "and asked for an answer")
	for _ = 1, 6 do
		Play.tap(engine, "", "MouseButton1")
		engine.advance(0.1)
	end
	engine.advance(1.2)
	local told = engine.take("ClashHappened")
	local over = told[#told]
	TestKit.equal(over.phase, "end", "how it stands in between, and then the end")
	TestKit.equal(over.winner, a.UserId)
	TestKit.equal(b.Character:GetAttribute("CombatState"), "Stunned", "thrown")
	TestKit.equal(b.Character:GetAttribute("CombatHealth"), 100, "but not hurt")
	engine.advance(1)
	TestKit.equal(a.Character:GetAttribute("Invulnerable"), false)
	TestKit.truthy(a.humanoid.WalkSpeed > 0, "and free again")
end

suite["a finished duel is on both profiles, each from its own side, and a rematch is another"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, player = g.engine, g.player
	local foe = Play.join(engine, "B", Vector3.new(0, 3, 4))
	foe.DisplayName = "Rival"
	local pad = Vector3.new(-14, 3, 30)
	Play.go(engine, player, pad)
	Play.go(engine, foe, pad)
	engine.advance(5.2)
	local combat = engine.server("Combat")
	local stats = engine.shared("Presentation")
	-- two parries inside the round
	for _ = 1, 2 do
		for _, observer in combat.observers() do
			observer(stats.hit(player.UserId, foe.UserId, nil, 0, true, "Parry"))
		end
	end
	engine.advance(2)
	for round = 1, 2 do
		combat.areaHit(player, foe.UserId, player.root.Position, 500, 0)
		engine.advance(if round == 1 then 5.6 else 3)
	end
	local mine = engine.client("Profile").get().duels
	TestKit.equal(#mine, 1, "one duel, not one round")
	local duel = mine[1]
	TestKit.truthy(duel.won and not duel.left)
	TestKit.equal(duel.foe, "Rival")
	TestKit.equal(duel.foeClass, foe:GetAttribute("ClassId"))
	TestKit.equal(duel.parries, 2, "only what happened in it")
	TestKit.truthy(
		duel.fastestKoMs > 0 and duel.fastestKoMs < 4000,
		"the quicker of the two rounds: " .. duel.fastestKoMs
	)
	local theirs = engine.take("ProfileChanged", foe)
	local last = theirs[#theirs].duels[1]
	TestKit.falsy(last.won, "the other side of it")
	TestKit.equal(last.fastestKoMs, 0)
	-- again, and this time the other gives up
	engine.advance(3.5)
	engine.request(player, "DuelRequest", { action = "Rematch" })
	engine.request(foe, "DuelRequest", { action = "Rematch" })
	engine.advance(6)
	engine.request(foe, "DuelRequest", { action = "Leave" })
	engine.advance(0.5)
	mine = engine.client("Profile").get().duels
	TestKit.equal(#mine, 2, "the rematch is its own")
	TestKit.truthy(mine[1].left and mine[1].won, "they left")
	TestKit.equal(mine[1].parries, 0, "counted anew")
end

return suite
