--!strict
-- The end of a duel in the running game: over the edge and down, the record of it, and what comes after: again, the next
-- opponent, home. And that nothing of one duel is left when the next begins.
local DuelRules = require("../src/shared/DuelRules")
local Engine = require("./support/Engine")
local LandingConfig = require("../src/shared/Config/Landing")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local Timings = require("../src/shared/Config/Timings")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local STEP = 1 / 60
local PAD = Vector3.new(-14, 3, 30)

type Match = { engine: any, a: any, b: any }

-- Two on the pad, taken to the ring, the bell rung.
local function match(): Match
	local g = Play.boot()
	Play.start(g)
	local engine, a = g.engine, g.player
	local b = Play.join(engine, "B", Vector3.new(0, 3, 4))
	a.place(PAD)
	b.place(PAD)
	engine.advance(1.2)
	engine.advance(4)
	return { engine = engine, a = a, b = b }
end

local function duelOf(m: Match): any
	return m.engine.client("Duel/DuelState").get().duels[1]
end

local function down(m: Match, by: any, who: any)
	m.engine.server("Combat").areaHit(by, who.UserId, by.root.Position, 500, 0)
	m.engine.advance(0.4)
end

-- `winner` takes both rounds; stops when the offer is up.
local function finish(m: Match, winner: any, loser: any)
	down(m, winner, loser)
	m.engine.advance(5)
	down(m, winner, loser)
	m.engine.advance(Timings.duelRoundEndMs / 1000 + Timings.duelVictoryMs / 1000 + 0.2)
	TestKit.equal(duelOf(m).phase, "Decision")
end

-- Off the side of the ring and down, as gravity would have it, for `studs`.
local function fall(m: Match, who: any, studs: number, look: (() -> ())?)
	local at, speed, gone = who.root.Position + Vector3.new(45, 0, 0), 0, 0
	while gone < studs do
		speed += 196.2 * STEP
		gone += speed * STEP
		who.place(at - Vector3.new(0, gone, 0), Vector3.new(0, -speed, 0))
		m.engine.advance(STEP)
		if look then
			look()
		end
	end
end

local function sent(engine: any, action: string): number
	local n = 0
	for _, request in engine.requests do
		if request.payload and request.payload.action == action then
			n += 1
		end
	end
	return n
end

suite["what is off the floor: over the rim, or lower than it; never a fighter standing or jumping on it"] = function()
	local r = 34
	for _, on in { { 0, 3, 0 }, { r, 3, 0 }, { 0, 17, r }, { 20, 2, 20 } } do
		TestKit.falsy(DuelRules.isOffFloor(on[1], on[2], on[3], r), table.concat(on, " "))
	end
	for _, off in { { 0, 0.5, 0 }, { r + 3, 3, 0 }, { 0, -40, 0 }, { 30, 3, 30 } } do
		TestKit.truthy(DuelRules.isOffFloor(off[1], off[2], off[3], r), table.concat(off, " "))
	end
end

suite["over the edge: it falls as one who falls, strikes nothing, touches nobody, and the round is the other's"] = function()
	local m = match()
	local engine, a, b = m.engine, m.a, m.b
	local animator = engine.client("Animation/ProceduralAnimator")
	local parts = engine.client("Vfx/FxParts")
	local fell = 0
	fall(m, a, 60, function()
		fell += if animator.isPlaying("RingOutFall") then 1 else 0
	end)
	TestKit.truthy(fell > 20, "the fall has its own pose: " .. fell)
	TestKit.truthy(a.Character:GetAttribute("RingOut"), "the server has said so")
	TestKit.equal(a.Character:GetAttribute("Invulnerable"), true)
	TestKit.truthy(select(2, parts.counts()) > 0, "and it is seen where the floor ends")
	-- at the bottom, hard, with ground under the feet, and a press; and it is the edge that forbids it, not the shelter
	a.Character:SetAttribute("Invulnerable", nil)
	a.place(Vector3.new(0, 3, 60))
	engine.advance(STEP * 2)
	Play.tap(engine, "MouseButton1", "MouseButton1")
	engine.advance(0.1)
	TestKit.equal(sent(engine, "LandingStrike"), 0, "no strike is even asked for")
	TestKit.falsy(engine.server("LandingStrikeService").request(a), "nor given")
	TestKit.equal(a.Character:GetAttribute("CombatLandingReadyAt"), nil)
	TestKit.falsy(animator.isPlaying("RingOutFall"), "down, it stops falling")
	TestKit.equal(b.Character:GetAttribute("CombatHealth"), 100)
	local duel = duelOf(m)
	TestKit.equal(duel.phase, "RoundEnd")
	TestKit.equal(duel.how, "ring")
	TestKit.equal(duel.winner, b.UserId)
	-- the next round: a new body with nothing of that on it, and a hard landing on the ring counts again
	engine.advance(4.6)
	TestKit.equal(duelOf(m).phase, "Fight")
	TestKit.equal(a.Character:GetAttribute("RingOut"), nil)
	TestKit.falsy(a.Character:GetAttribute("Invulnerable"))
	TestKit.falsy(engine.server("DuelService").isOffFloor(a, a.root.Position))
	TestKit.falsy(animator.isPlaying("RingOutFall"))
end

suite["a duel decided over the edge is on both profiles as that, with the name shown, and so after a rejoin"] = function()
	local m = match()
	local engine, a, b = m.engine, m.a, m.b
	for _ = 1, 2 do
		fall(m, a, 40)
		engine.advance(5.2)
	end
	local profile = engine.client("Profile").get()
	local kept = profile.duels[1]
	TestKit.truthy(kept, "recorded")
	TestKit.equal(kept.ring, true)
	TestKit.equal(kept.won, false)
	TestKit.equal(kept.foe, b.DisplayName)
	TestKit.equal(string.find(engine.client("Hud/ProfilePanel").sum(kept), "Ring out", 1, true), 1)
	local schema = engine.shared("ProfileSchema")
	local again = schema.duel(kept)
	TestKit.truthy(again.ring and again.foe == b.DisplayName, "as it is saved and read again")
	local old = table.clone(kept)
	old.ring = nil
	TestKit.equal(schema.duel(old).ring, false, "a save from before that")
end

suite["one asks, the other hears of it; both, and it begins at once, clean"] = function()
	local m = match()
	local engine, a, b = m.engine, m.a, m.b
	finish(m, a, b)
	local offer = Play.find(a.screen, "Offer")
	TestKit.truthy(offer.Visible)
	local word, bar = Play.find(offer, "Word"), Play.find(Play.find(offer, "Time"), "Left")
	TestKit.equal(word.Text, "")
	local full = bar.Size.X.Scale
	engine.request(b, "DuelRequest", { action = "Rematch" })
	engine.advance(1)
	TestKit.equal(word.Text, b.DisplayName .. " wants a rematch")
	TestKit.truthy(bar.Size.X.Scale < full and full <= 1, "the time runs out in sight")
	TestKit.equal(duelOf(m).phase, "Decision", "one is not enough")
	-- something of the last duel still going on
	engine.client("Vfx/SlideFx").begin(a.Character, Vector3.new(1, 0, 0))
	Play.click(Play.find(offer, "Again"))
	engine.advance(0.4)
	local duel = duelOf(m)
	TestKit.equal(duel.phase, "Intro")
	TestKit.equal(duel.round, 1)
	TestKit.equal(duel.winsA + duel.winsB, 0, "from nothing")
	TestKit.falsy(Play.find(a.screen, "Offer").Visible)
	for _, player in { a, b } do
		local character = player.Character
		TestKit.equal(character:GetAttribute("CombatHealth"), 100, "whole")
		TestKit.equal(character:GetAttribute("CombatState"), "Idle")
		TestKit.equal(character:GetAttribute("VictoryAt"), nil)
	end
	engine.advance(1.2)
	TestKit.falsy(engine.client("Vfx/SlideFx").isOn(a.Character))
	TestKit.equal(engine.client("Vfx/EmberTrail").count(), 0)
	TestKit.equal(select(2, engine.client("Vfx/FxParts").counts()), 0, "nothing of it is left")
end

suite["ten in a row leave nothing behind: no part, no sound held, no body, no edge twice"] = function()
	local m = match()
	local engine, a, b = m.engine, m.a, m.b
	local controller = engine.client("Audio/SfxController")
	local edges = engine.client("Duel/EdgeFx")
	local parts, loops, strips = 0, 0, 0
	-- everything in the world but the damage numbers, which are a fixed ring that is still filling
	local function made(): number
		local numbers = engine.workspace:FindFirstChild("ElementalDamageNumbers")
		return #engine.workspace:GetDescendants()
			- (if numbers then #numbers:GetDescendants() else 0)
	end
	for i = 1, 10 do
		finish(m, a, b)
		engine.request(a, "DuelRequest", { action = "Rematch" })
		engine.request(b, "DuelRequest", { action = "Rematch" })
		engine.advance(4.2)
		TestKit.equal(duelOf(m).phase, "Fight", "duel " .. i)
		if i == 5 then
			parts, loops = made(), controller.getLoopCount()
			strips = select(2, edges.counts())
		end
	end
	TestKit.truthy(math.abs(made() - parts) <= 4, "parts: " .. made() .. " after " .. parts)
	TestKit.truthy(controller.getLoopCount() <= loops, "held sounds")
	TestKit.equal(select(2, edges.counts()), strips, "edges")
end

suite["no: he goes home, she is told, and both are free; nobody answers: the same when the time is out"] = function()
	for _, way in { "Leave", "timeout", "gone" } do
		local m = match()
		local engine, a, b = m.engine, m.a, m.b
		finish(m, a, b)
		engine.request(a, "DuelRequest", { action = "Rematch" })
		engine.advance(0.2)
		if way == "Leave" then
			engine.request(b, "DuelRequest", { action = "Leave" })
		elseif way == "gone" then
			engine.leave(b)
		else
			engine.advance(Timings.duelDecisionMs / 1000)
		end
		engine.advance(0.3)
		TestKit.equal(duelOf(m), nil, way .. ": it is over")
		TestKit.equal(Play.find(a.screen, "Call").Text, "NO REMATCH", way)
		TestKit.falsy(Play.find(a.screen, "Offer").Visible, way)
		TestKit.equal(a:GetAttribute("InDuel"), nil, way)
		TestKit.equal(a:GetAttribute("Queued"), nil, way .. ": and waits for nobody")
		TestKit.equal(
			(engine.client("Duel/EdgeFx").counts()),
			0,
			way .. ": the ring's edge is dark"
		)
		engine.advance(4)
		TestKit.truthy(a.root.Position.Y < 400, way .. ": in the valley")
	end
end

suite["on to the next: waiting without a pad, from wherever one is, until matched or told to stop"] = function()
	local m = match()
	local engine, a, b = m.engine, m.a, m.b
	engine.request(a, "DuelRequest", { action = "Requeue" })
	engine.advance(0.2)
	TestKit.equal(duelOf(m).phase, "Fight", "it is no way out of a duel")
	TestKit.equal(a:GetAttribute("QuickQueue"), nil)
	finish(m, a, b)
	Play.click(Play.find(Play.find(a.screen, "Offer"), "Next"))
	engine.advance(0.3)
	TestKit.equal(duelOf(m), nil)
	TestKit.equal(a:GetAttribute("QuickQueue"), true)
	Play.land(engine, a, Vector3.new(60, 3, -60))
	engine.advance(1)
	TestKit.equal(a:GetAttribute("Queued"), true, "far from any pad")
	TestKit.truthy(Play.find(a.screen, "StopWaiting").Visible)
	Play.click(Play.find(a.screen, "StopWaiting"))
	engine.advance(0.4)
	TestKit.equal(a:GetAttribute("Queued"), nil, "enough")
	TestKit.falsy(Play.find(a.screen, "StopWaiting").Visible)
	engine.request(a, "DuelRequest", { action = "Requeue" })
	engine.advance(0.3)
	TestKit.equal(a:GetAttribute("Queued"), nil, "only from the end of a duel")
	-- and the other way: somebody waits like that, and somebody steps on a pad
	local c = Play.join(engine, "C", Vector3.new(0, 3, 4))
	Play.land(engine, b, Vector3.new(0, 3, 4))
	Play.go(engine, a, PAD)
	b.place(PAD)
	engine.advance(6)
	TestKit.equal(duelOf(m).phase, "Fight")
	finish(m, a, b)
	engine.request(b, "DuelRequest", { action = "Requeue" })
	engine.advance(0.5)
	Play.land(engine, b, Vector3.new(0, 3, 20))
	engine.advance(1)
	Play.go(engine, c, PAD)
	engine.advance(1)
	TestKit.truthy(duelOf(m), "matched")
	TestKit.equal(b:GetAttribute("InDuel"), true)
	TestKit.equal(b:GetAttribute("QuickQueue"), nil, "and waits no more")
	TestKit.truthy(LandingConfig.windowMs > 0)
end

suite["the edge of every ring is lit just where the floor ends, the holes too, and only while a duel is on"] = function()
	local g = Play.boot()
	local engine = g.engine
	local home = Engine.roblox.Instance.new("Folder")
	home.Parent = engine.workspace
	engine.server("World/Builder/Kit").begin(Vector3.zero)
	engine.server("World/Builder/Zones/Arenas").build(home)
	local edges = engine.client("Duel/EdgeFx")
	local rings = 0
	for _, model in home:GetDescendants() do
		if model:IsA("Model") and model:GetAttribute("Radius") then
			rings += 1
			local centre, radius = model:GetAttribute("Centre"), model:GetAttribute("Radius")
			local quarters: { [string]: boolean } = {}
			local lines = edges.outline(model)
			TestKit.truthy(
				#lines >= 12 and #lines < edges.MOST,
				model.Name .. ": " .. #lines .. " strips, all of them within the budget"
			)
			for _, line in lines do
				local off = line.frame.Position - centre
				TestKit.truthy(
					(off * Vector3.new(1, 0, 1)).Magnitude < radius + 4 and math.abs(off.Y) < 1,
					"on the floor"
				)
				quarters[(if off.X > 0 then "e" else "w") .. (if off.Z > 0 then "s" else "n")] =
					true
			end
			local n = 0
			for _ in quarters do
				n += 1
			end
			TestKit.equal(n, 4, model.Name .. ": all the way round")
		end
	end
	TestKit.equal(rings, 4)
end

suite["the valley is drawn in for a duel, slowly, never the ring itself, and comes out again after"] = function()
	local m = match()
	local engine = m.engine
	local quality = engine.client("World/Quality")
	TestKit.equal(quality.duel, 1)
	TestKit.truthy(quality.reach(400) < 400 * 0.6, "nearer: " .. quality.reach(400))
	TestKit.equal(quality.reach(80), 80, "what is near stays")
	TestKit.truthy(quality.reach(150) >= quality.DUEL_LEAST)
	finish(m, m.a, m.b)
	engine.request(m.a, "DuelRequest", { action = "Leave" })
	engine.advance(0.4)
	TestKit.truthy(quality.duel > 0 and quality.duel < 1, "not at a stroke: " .. quality.duel)
	engine.advance(2)
	TestKit.equal(quality.duel, 0)
	TestKit.equal(quality.reach(400), 400)
end

return suite
