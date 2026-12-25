--!strict
-- The orange trail and the slide's own: behind the body and low, cheap on every preset, and over when the move is.
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local QualityPresets = require("../src/shared/World/QualityPresets")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3
local AHEAD = Vector3.new(1, 0, 0)
local WOODS = Vector3.new(150, 3, 150) -- a land that is nothing to any class (World/Affinities)
local MOST = 34 -- parts one dash may light at once: a fight has many

-- Every pooled part that is lit now.
local function lit(engine: any): { any }
	local list = {}
	local folder = engine.workspace:FindFirstChild("ElementalFxParts")
	for _, part in if folder then folder:GetChildren() else {} do
		if part.Transparency < 1 then
			table.insert(list, part)
		end
	end
	return list
end

local function made(engine: any): number
	return #engine.workspace:GetDescendants()
end

-- Carry the body along at `speed` for `seconds`, and look at every frame.
local function carry(g: any, speed: number, seconds: number, look: (root: any) -> ()?)
	for _ = 1, seconds * 60 do
		g.player.place(g.player.root.Position + AHEAD * (speed / 60), AHEAD * speed)
		g.engine.advance(1 / 60)
		if look then
			look(g.player.root)
		end
	end
end

suite["behind the body, below its shoulders, few, and gone soon after: on every preset"] = function()
	for _, name in QualityPresets.ORDER do
		local g = Play.watched()
		Play.start(g)
		local engine = g.engine
		engine.client("World/Graphics").setPreset(name)
		engine.client("Vfx/IdleFx").clearAll()
		engine.advance(3)
		local trail, parts = engine.client("Vfx/EmberTrail"), engine.client("Vfx/FxParts")
		TestKit.equal(select(2, parts.counts()), 0, "a quiet start")
		trail.run(g.player.Character, AHEAD, 0.32)
		local most = 0
		carry(g, 70, 0.32, function(root)
			local shown = lit(engine)
			most = math.max(most, #shown)
			for _, part in shown do
				local off = part.CFrame.Position - root.Position
				TestKit.truthy(off.X < 0.2, name .. ": nothing ahead of the body, " .. off.X)
				TestKit.truthy(off.Y < 1.7, name .. ": nor over its shoulders, " .. off.Y)
			end
		end)
		TestKit.truthy(most >= 4, name .. ": it is there, " .. most)
		TestKit.truthy(most <= MOST, name .. ": and it is few, " .. most)
		engine.advance(0.05)
		TestKit.equal(trail.count(), 0, name .. ": it ends with the move")
		engine.advance(0.8)
		TestKit.equal(select(2, parts.counts()), 0, name .. ": and is gone")
	end
end

suite["dash after dash makes nothing new, and a strained frame rate keeps the ribbon and drops the rest"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine = g.engine
	engine.client("Vfx/IdleFx").clearAll()
	local trail, quality = engine.client("Vfx/EmberTrail"), engine.client("World/Quality")
	local parts = engine.client("Vfx/FxParts")
	local function dash(): number
		local most = 0
		trail.run(g.player.Character, AHEAD, 0.32)
		carry(g, 70, 0.32, function()
			most = math.max(most, select(2, parts.counts()))
		end)
		engine.advance(1)
		return most
	end
	local full = 0
	for _ = 1, 40 do
		full = math.max(full, dash())
	end
	local before = made(engine)
	for _ = 1, 20 do
		dash()
	end
	TestKit.truthy(made(engine) <= before, "it lives off its pools")
	quality.relief = 2
	local thin = dash()
	TestKit.truthy(full > 4 and thin <= 3, "only the push is left: " .. thin .. " of " .. full)
	local beams = engine.client("Vfx/BeamFx")
	trail.run(g.player.Character, AHEAD, 0.32)
	carry(g, 70, 0.2)
	TestKit.truthy((beams.counts()) > 0, "but the ribbon stays")
	quality.relief = 0
end

suite["each class leaves its own slide behind it, low on the ground, and only while the server says so"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, me = g.engine, g.player.Character
	engine.client("Vfx/IdleFx").clearAll()
	engine.advance(2)
	local parts = engine.client("Vfx/FxParts")
	local fx = engine.client("Vfx/SlideFx")
	local colours: { [string]: boolean } = {}
	for _, class in { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" } do
		g.player:SetAttribute("ClassId", class)
		Play.go(engine, g.player, WOODS)
		engine.advance(1.5)
		-- every part looked at below must be the slide's own
		TestKit.equal(select(2, parts.counts()), 0, class .. ": nothing else is lit")
		me:SetAttribute("CombatState", "Sliding")
		fx.begin(me, AHEAD)
		local seen = 0
		carry(g, 40, 0.4, function(root)
			for _, part in lit(engine) do
				seen += 1
				local off = part.CFrame.Position - root.Position
				TestKit.truthy(off.X < 0.3 and off.Y < 0.6, class .. ": low and behind")
				if off.Y < -1 then
					colours[class .. tostring(part.Color)] = true
				end
			end
		end)
		TestKit.truthy(seen > 0, class .. " leaves something")
		TestKit.truthy(fx.isOn(me))
		me:SetAttribute("CombatState", "Attacking")
		engine.advance(0.05)
		TestKit.falsy(fx.isOn(me), class .. ": the word is gone and so is the trail")
		me:SetAttribute("CombatState", "Idle")
	end
	local kinds = 0
	for _ in colours do
		kinds += 1
	end
	TestKit.truthy(kinds >= 4, "four looks, not one recoloured: " .. kinds)
end

return suite
