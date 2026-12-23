--!strict
--[[
	Two players in the open world, outside any duel: whoever has pressed PLAY and landed can hurt and be hurt, both ways, in
	their first life and in every later one; whoever is still behind the start menu cannot.

	The bodies load in the order Roblox documents (tests/support/Engine): CharacterAdded fires BEFORE the body is in the
	Workspace and on its spawn. A dive begun at that moment ended at once and never landed: its fighter stayed "Diving",
	untouchable for ten seconds, and its clicks were taken for drop-in blasts for the rest of that life.
]]
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local FIELD = Vector3.new(200, 3, 100) -- far from the shrine, the pads and the rings
local PAD = Vector3.new(-14, 3, 30)

local seq = 0

-- `by` stands before `to`, faces them and strikes once: with a real click when it is the local player, else with the
-- request that client would send. Returns the health it took.
local function strike(engine: any, by: any, to: any): number
	Play.go(engine, to, FIELD + Vector3.new(0, 0, -4))
	by.Character:SetAttribute("TeleportedAt", engine.now())
	by.place(FIELD, nil, Vector3.new(0, 0, -1))
	engine.advance(0.3)
	local before = to.Character:GetAttribute("CombatHealth")
	if by == engine.players[1] then
		Play.tap(engine, "", "MouseButton1")
	else
		seq += 1
		engine.request(by, "ActionRequest", { action = "LightAttack", seq = seq })
	end
	engine.advance(1.4)
	return before - to.Character:GetAttribute("CombatHealth")
end

local function bothWays(engine: any, a: any, b: any, when: string)
	for _, player in { a, b } do
		TestKit.equal(
			player.Character:GetAttribute("SpawnDropState"),
			"Landed",
			player.Name .. " has landed, " .. when
		)
		TestKit.falsy(
			player.Character:GetAttribute("Invulnerable"),
			player.Name .. " can be hurt, " .. when
		)
	end
	TestKit.truthy(strike(engine, a, b) > 0, "the first hurts the second, " .. when)
	TestKit.truthy(strike(engine, b, a) > 0, "the second hurts the first, " .. when)
end

local function pair(): (any, any, any)
	local g = Play.boot()
	Play.start(g)
	local b = Play.join(g.engine, "B", Vector3.new(0, 3, 4))
	g.engine.advance(1)
	return g.engine, g.player, b
end

suite["two who pressed PLAY and landed hurt each other in the open world, both ways"] = function()
	local engine, a, b = pair()
	bothWays(engine, a, b, "in the first life")
end

suite["and still after a duel: the bodies they come home in land like the first"] = function()
	local engine, a, b = pair()
	for _, player in { a, b } do
		Play.go(engine, player, PAD)
	end
	engine.advance(5)
	TestKit.equal(a:GetAttribute("InDuel"), true, "in the duel")
	for _ = 1, 2 do
		engine.server("Combat").areaHit(a, b.UserId, a.root.Position, 500, 0)
		engine.advance(6)
	end
	engine.advance(12)
	TestKit.equal(a:GetAttribute("InDuel"), nil, "and out of it")
	Play.land(engine, a)
	Play.land(engine, b)
	bothWays(engine, a, b, "after a duel")
end

suite["and after a knockout in the open"] = function()
	local engine, a, b = pair()
	engine.server("Combat").areaHit(a, b.UserId, a.root.Position, 500, 0)
	engine.advance(8)
	Play.land(engine, b)
	engine.server("Combat").areaHit(b, a.UserId, b.root.Position, 500, 0)
	engine.advance(8)
	Play.land(engine, a)
	bothWays(engine, a, b, "after a knockout each")
end

suite["PLAY pressed before there is a body: it dives when it comes, over its spawn, and lands"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine = g.engine
	local respawn = engine.server("Respawn")
	local b = engine.join("B", nil)
	respawn.hold(b)
	if b.Character then
		b.CharacterRemoving:Fire(b.Character)
		engine.destroyBody(b.Character)
		b.Character = nil
	end
	engine.advance(0.6)
	engine.request(b, "SkyDropRequest", nil)
	engine.advance(0.2)
	respawn.release(b)
	respawn.now(b)
	engine.advance(0.2)
	TestKit.equal(b.Character:GetAttribute("SpawnDropState"), "Diving")
	TestKit.truthy(b.root.Position.Y > 100, "in the sky: " .. tostring(b.root.Position))
	TestKit.truthy(math.abs(b.root.Position.Z - 26) < 1, "over the spawn")
	Play.land(engine, b)
	bothWays(engine, g.player, b, "after an early PLAY")
end

suite["whoever is still behind the start menu cannot be hurt, and hurts nobody"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine = g.engine
	local b = engine.join("B", nil)
	engine.advance(6)
	TestKit.equal(b.Character:GetAttribute("Invulnerable"), true, "sheltered")
	TestKit.equal(strike(engine, g.player, b), 0, "no blow reaches them")
	TestKit.equal(strike(engine, b, g.player), 0, "and theirs reach nobody")
end

return suite
