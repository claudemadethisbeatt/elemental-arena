--!strict
-- What keeps a long session cheap: one owner for things that end together, rings that reuse, a guard that thins decoration
-- before anything a fighter needs to see, and light that follows the preset.
local Cleanup = require("../src/shared/Cleanup")
local Engine = require("./support/Engine")
local Play = require("./support/Play")
local QualityPresets = require("../src/shared/World/QualityPresets")
local Ring = require("../src/client/Vfx/Ring")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3

suite["a cleanup ends everything once, newest first, and can be used again"] = function()
	local lifetime = Cleanup.new()
	local said = {}
	local own = lifetime.add({
		Disconnect = function()
			table.insert(said, "table")
		end,
	})
	TestKit.truthy(own.Disconnect, "add gives the thing back")
	lifetime.add(function()
		table.insert(said, "function")
	end)
	TestKit.equal(lifetime.count(), 2)
	lifetime.clean()
	lifetime.clean()
	TestKit.equal(table.concat(said, " "), "function table")
	lifetime.add(function()
		lifetime.add(function() end) -- adding while it ends belongs to the next round
	end)
	lifetime.clean()
	TestKit.equal(lifetime.count(), 1)
end

suite["a ring makes no more than its number, takes the oldest back, and shrinks with the preset"] = function()
	local most, dropped = 3, 0
	local ring = Ring.new(function()
		return most
	end, function(index)
		return { index = index }
	end, function()
		dropped += 1
	end)
	local first = ring.take()
	ring.take()
	ring.take()
	TestKit.equal(ring.take(), first)
	TestKit.equal(ring.made(), 3)
	most = 1
	for _ = 1, 5 do
		TestKit.equal(ring.take().index, 1)
	end
	most = 0
	TestKit.truthy(ring.take(), "never nothing")
	ring.clear()
	TestKit.equal(dropped, 3)
	TestKit.equal(ring.made(), 0)
end

suite["the guard thins decoration twice before it touches the preset, and gives back in the other order"] = function()
	local guard = QualityPresets.newGuard("High")
	local seen = {}
	for _ = 1, 6 do
		local name = QualityPresets.guardStep(guard, 20, "High")
		table.insert(seen, name .. guard.relief)
	end
	TestKit.equal(table.concat(seen, " "), "High0 High1 High1 High2 High2 Medium2")
	local back = {}
	for i = 1, 90 do
		local name = QualityPresets.guardStep(guard, 60, "High")
		if i % 30 == 0 then
			table.insert(back, name .. guard.relief)
		end
	end
	TestKit.equal(table.concat(back, " "), "High2 High1 High0")
end

suite["a hundred blows make no more numbers, cracks or ghosts than one ring holds"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine, me = g.engine, g.player
	local numbers = engine.client("Vfx/DamageNumbers")
	local ground = engine.client("Vfx/GroundFx")
	local ghosts = engine.client("Vfx/Afterimage")
	local at = me.root.Position
	local function count(name: string): number
		local n = 0
		for _, item in engine.workspace:GetDescendants() do
			n += if item.Name == name then 1 else 0
		end
		return n
	end
	for i = 1, 100 do
		numbers.show(at, i, i % 4 + 1, false, engine.client("Hud/Palette").GOLD)
		ground.crack(at, 1 + i % 3, nil)
		ghosts.snap(me.Character, engine.client("Hud/Palette").GOLD, 0.3)
		engine.advance(0.02)
	end
	TestKit.equal(count("DamageNumber"), numbers.MOST)
	TestKit.equal(count("Scorch"), 8 * 3)
	TestKit.truthy(count("Crack") <= 8 * 14)
	TestKit.truthy(count("Fx") <= engine.client("Vfx/FxParts").MOST, count("Fx") .. " effect parts")
	TestKit.equal(count("Ghost"), 0, "ghosts are of the shared ring")
end

suite["light follows the preset: water, rims and runes, none on Low"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine = g.engine
	local graphics, glow = engine.client("World/Graphics"), engine.client("World/Glow")
	local terrain = engine.workspace.Terrain
	engine.workspace.CurrentCamera.CFrame =
		Engine.roblox.CFrame.new(g.player.root.Position + Vector3.new(0, 4, 14))
	graphics.setPreset("Ultra")
	engine.advance(0.5)
	local shiny = terrain.WaterReflectance
	TestKit.equal(glow.lit(), 1, "one fighter, one rim")
	graphics.setPreset("Low")
	engine.advance(0.5)
	TestKit.truthy(terrain.WaterReflectance < shiny)
	TestKit.equal(glow.lit(), 0)
end

suite["when the world goes, its loop goes with it"] = function()
	local g = Play.watched()
	Play.start(g)
	local engine = g.engine
	local path = '"src/client/World"]'
	local function loops(): number
		local n = 0
		for source, count in Engine.connectionSources() do
			n += if string.find(source, path, 1, true) then count else 0
		end
		return n
	end
	local before = loops()
	TestKit.truthy(before > 0)
	engine.client("World").stop()
	engine.advance(0.2)
	TestKit.truthy(loops() < before)
	engine.client("World").stop() -- again is nothing
end

return suite
