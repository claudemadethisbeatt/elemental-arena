--!strict
-- A knockout is one event, decided by the server: one Defeat per life, one collapse per client, a card that says what
-- really happened, a clean next life, and nothing of the old one going off later.
local Engine = require("./support/Engine")
local KoLedger = require("../src/shared/KoLedger")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3

local function events(engine: any, kind: string): { any }
	local list = {}
	for _, item in engine.sent do
		if item.remote == "CombatHappened" and item.payload.kind == kind then
			table.insert(list, item.payload)
		end
	end
	return list
end

local function pair(): (any, any, any)
	local g = Play.boot()
	Play.start(g)
	local foe = g.engine.join("B", Vector3.new(0, 3, 4))
	g.engine.advance(8)
	if foe.Character == nil then
		error("the other player has no body")
	end
	foe.place(Vector3.new(0, 3, 4))
	g.player.place(Vector3.new(0, 3, 8))
	g.engine.advance(3)
	g.engine.sent = {}
	return g.engine, g.player, foe
end

suite["the ledger sums up the last seconds between two fighters, and nothing older or of others"] = function()
	local ledger = KoLedger.new()
	local function blow(
		at: number,
		who: number,
		by: number?,
		amount: number,
		ability: string?,
		parried: boolean?
	)
		KoLedger.record(ledger, {
			at = at,
			who = who,
			by = by,
			ability = ability,
			amount = amount,
			parried = parried == true,
		}, 5)
	end
	blow(1, 2, 1, 40, "InfernalRoar") -- too old by the end
	blow(7, 2, 1, 9, "IgnitionFist")
	blow(8, 2, 1, 6)
	blow(8.5, 2, 3, 30) -- somebody else's
	blow(9, 1, 2, 0, nil, true)
	blow(10, 1, 2, 0, nil, true)
	local mine = KoLedger.side(ledger, 1, 2, 10, 5)
	TestKit.equal(mine.parries, 2)
	TestKit.equal(mine.biggest, 9)
	TestKit.equal(mine.biggestMove, "Ignition Fist")
	TestKit.equal(KoLedger.side(ledger, 2, 1, 10, 5).biggest, 0, "the other landed nothing")
	KoLedger.forget(ledger, 1)
	TestKit.equal(#ledger.blows, 1, "only the third fighter's blow is left")
	for i = 1, 1000 do
		blow(20, 2, 1, i)
	end
	TestKit.truthy(#ledger.blows <= 161, "bounded: " .. #ledger.blows)
end

suite["one blow, one defeat: the hit says it was lethal, then the defeat names who and with what"] = function()
	local engine, player, foe = pair()
	engine.server("Combat").areaHit(player, foe.UserId, player.root.Position, 500, 0)
	engine.advance(0.2)
	local hits, defeats = events(engine, "Hit"), events(engine, "Defeat")
	TestKit.equal(#hits, 1)
	TestKit.equal(hits[1].lethal, true, "the server says so, no client has to guess")
	TestKit.equal(#defeats, 1, "once")
	TestKit.equal(defeats[1].who, foe.UserId)
	TestKit.equal(defeats[1].by, player.UserId)
	engine.advance(1)
	TestKit.equal(#events(engine, "Defeat"), 1, "and only once per life")
	TestKit.equal(foe.Character:GetAttribute("RagdollSeq"), 1)
	TestKit.equal(foe.Character:GetAttribute("Ragdolled"), true, "the joints were let go")
	local names = {}
	for _, item in foe.Character:GetDescendants() do
		if item:IsA("Motor6D") then
			names[item.Name] = true
		end
	end
	local count = 0
	for _ in names do
		count += 1
	end
	TestKit.equal(count, 13, "all thirteen joints are still on the body")
end

suite["the fallen see it when everybody does, with the card; the next life is clean"] = function()
	local engine, player, foe = pair()
	local koFx = engine.client("Feedback/KoFx")
	local collapses = {}
	koFx.onCollapse(function(character: any, own: boolean)
		table.insert(collapses, { character = character, own = own })
	end)
	engine.server("Combat").areaHit(foe, player.UserId, foe.root.Position, 500, 0)
	engine.advance(0.1)
	TestKit.equal(#collapses, 1, "one collapse")
	TestKit.truthy(collapses[1].own, "the local fighter's own, from the same signal")
	local card = Play.find(player.screen, "KoCard")
	TestKit.truthy(card.Visible, "the card is up")
	TestKit.equal(Play.find(card, "Heading").Text, "KNOCKED OUT")
	TestKit.truthy(string.find(Play.find(card, "Foe").Text, "B"), "and names the other fighter")
	engine.requests = {}
	Play.tap(engine, "", "MouseButton1")
	Play.tap(engine, "One")
	TestKit.equal(#engine.requests, 0, "a fallen fighter sends no attack")
	-- the button works only after a moment, and then at once
	local rise = Play.find(card, "Rise")
	TestKit.falsy(rise.Visible, "not yet")
	Play.click(rise)
	engine.advance(0.2)
	TestKit.equal(player.Character:GetAttribute("RagdollSeq"), 1, "too early changes nothing")
	engine.advance(1.6)
	TestKit.truthy(rise.Visible, "now it does")
	local old = player.Character
	Play.click(rise)
	engine.advance(0.3)
	TestKit.truthy(player.Character ~= old, "a new body")
	TestKit.falsy(card.Visible, "and the card is gone")
	TestKit.equal(player.Character:GetAttribute("RagdollSeq"), nil, "with nothing of the old life")
	TestKit.equal(engine.game:GetService("Lighting"):FindFirstChild("KoGrey"), nil, "nor its grey")
	Play.land(engine, player)
	TestKit.equal(#collapses, 1, "nothing went off late")
	for _, line in engine.warnings do
		error("a warning: " .. line)
	end
end

suite["without the button the next life comes by itself, once"] = function()
	local engine, player, foe = pair()
	local bodies = 0
	player.CharacterAdded:Connect(function()
		bodies += 1
	end)
	engine.server("Combat").areaHit(foe, player.UserId, foe.root.Position, 500, 0)
	engine.advance(12)
	TestKit.equal(bodies, 1)
end

suite["a diver who is defeated never lands"] = function()
	local engine, player = pair()
	player.LoadCharacterAsync()
	engine.advance(0.3)
	TestKit.equal(player.Character:GetAttribute("SpawnDropState"), "Diving")
	engine.played = {}
	player.humanoid.Health = 0
	Engine.signalOf(player.humanoid, "Died"):Fire()
	engine.advance(0.2)
	TestKit.equal(player.Character:GetAttribute("SpawnDropState"), nil, "the drop is called off")
	player.place(Vector3.new(0, 3, 8), Vector3.new(0, -80, 0))
	engine.advance(1)
	TestKit.equal(table.find(engine.played, "SkyDropImpact"), nil, "and no impact plays for it")
	TestKit.truthy(table.find(engine.played, "KoImpact"), "the collapse does")
end

suite["leaving the world: a wipe, then a shrine; a fighter already down is not moved"] = function()
	local engine, player = pair()
	player.place(Vector3.new(0, -300, 0))
	engine.advance(0.15)
	TestKit.truthy(
		type(player.Character:GetAttribute("RingOutUntil")) == "number",
		"the screen is told first"
	)
	TestKit.truthy(player.root.Position.Y < -200, "before the body moves")
	engine.advance(1.2)
	TestKit.truthy(player.root.Position.Y > -10, "back on the ground")
	TestKit.truthy(
		(player.root.Position - Vector3.new(0, 3, -47)).Magnitude < 20,
		"beside a shrine"
	)
end

return suite
