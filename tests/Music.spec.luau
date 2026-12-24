--!strict
-- The music's taste and the ear that listens ahead.
local Engine = require("./support/Engine")
local MusicModel = require("../src/client/Audio/MusicModel")
local PathModel = require("../src/client/Audio/PathModel")
local Play = require("./support/Play")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local Vector3 = Engine.roblox.Vector3

local function facts(changes: { [string]: any }): any
	local out: any = {
		heat = 0,
		inCombat = false,
		inDuel = false,
		sudden = false,
		hype = 0,
		lowHealth = false,
	}
	for name, value in changes do
		out[name] = value
	end
	return out
end

suite["a fight raises it, more blows raise it more, sudden death is all of it, and it rises faster than it falls"] = function()
	TestKit.equal(MusicModel.wanted(facts({ heat = 1, hype = 1 })), 0, "no fight, no battle")
	local calm = MusicModel.wanted(facts({ inCombat = true }))
	local hot = MusicModel.wanted(facts({ inCombat = true, heat = 1 }))
	local duel = MusicModel.wanted(facts({ inDuel = true, heat = 1, hype = 1, lowHealth = true }))
	TestKit.truthy(0 < calm and calm < hot and hot < duel and duel < 1)
	TestKit.equal(MusicModel.wanted(facts({ sudden = true })), 1)
	local up, down = MusicModel.step(0, 1, 0.1), 1 - MusicModel.step(1, 0, 0.1)
	TestKit.truthy(up > down * 3)
	TestKit.equal(MusicModel.step(0.5, 0.5, 1), 0.5)
end

suite["layers hand over, and the drum comes in, quickens and fills up"] = function()
	local rest, fight = MusicModel.layers(0, false), MusicModel.layers(1, false)
	TestKit.truthy(rest.explore == 1 and rest.combat == 0 and rest.sudden == 0)
	TestKit.truthy(fight.explore == 0 and fight.combat == 1)
	TestKit.equal(MusicModel.layers(1, true).sudden, 1)
	TestKit.equal(MusicModel.beat(0.1, false), nil)
	local slow, fast = MusicModel.beat(0.3, false), MusicModel.beat(0.9, false)
	TestKit.truthy((slow :: number) > (fast :: number))
	TestKit.truthy((MusicModel.beat(1, true) :: number) < (fast :: number))
	local function many(intensity: number, sudden: boolean): number
		local n = 0
		for beat = 0, 15 do
			n += if MusicModel.struck(beat, intensity, sudden) then 1 else 0
		end
		return n
	end
	TestKit.truthy(many(0.3, false) < many(0.6, false))
	TestKit.truthy(many(0.6, false) < many(0.9, false))
	TestKit.equal(many(1, true), 16)
end

suite["the look ahead is 150 to 400 ms, and a fall is timed to the ground"] = function()
	TestKit.equal(PathModel.lookMs(0), 150)
	TestKit.equal(PathModel.lookMs(500), 400)
	TestKit.truthy(PathModel.lookMs(20) > 150 and PathModel.lookMs(20) < 400)
	-- 20 studs from rest: t = sqrt(2 h / g)
	local t = PathModel.landsIn(20, 0, 196.2) :: number
	TestKit.truthy(math.abs(t - math.sqrt(40 / 196.2)) < 1e-9)
	TestKit.truthy((PathModel.landsIn(20, -60, 196.2) :: number) < t)
	TestKit.truthy((PathModel.landsIn(20, 60, 196.2) :: number) > t, "still going up")
	TestKit.equal(PathModel.landsIn(-1, -5, 196.2), 0)
	TestKit.equal(PathModel.landsIn(5, 0, 0), nil)
	TestKit.truthy(math.abs(PathModel.landingSpeed(20, 0, 196.2) - math.sqrt(7848)) < 1e-9)
	TestKit.truthy(PathModel.worthBracing("Swing", 4, 5, false))
	TestKit.truthy(PathModel.worthBracing("Swing", 1, 5, true), "about to be parried")
	TestKit.falsy(PathModel.worthBracing("Swing", 1, 5, false))
	TestKit.falsy(PathModel.worthBracing("Cast", nil, 60, true), "too far to matter")
end

suite["in play: one look at a time, music follows a fight, and every bed is silent or playing, never doubled"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, me = g.engine, g.player
	local path = engine.client("Audio/PathAudio")
	local music = engine.client("Audio/MusicDirector")
	local before = path.looks()
	engine.advance(1)
	local looks = path.looks() - before
	TestKit.truthy(looks > 5 and looks <= 21, looks .. " looks in a second")
	TestKit.equal(music.intensity(), 0)
	engine.played = {}
	for _ = 1, 8 do
		me.Character:SetAttribute("InCombatUntil", engine.now() + 5)
		engine.advance(0.5)
	end
	TestKit.truthy(music.intensity() > 0.2, "a fight: " .. music.intensity())
	TestKit.truthy(table.find(engine.played, "MusicDrum"), "the drum")
	engine.advance(14)
	TestKit.equal(music.intensity(), 0, "peace")
	engine.played = {}
	engine.advance(3)
	TestKit.falsy(table.find(engine.played, "MusicDrum"))
	local seen = {}
	for _, sound in engine.game:GetService("SoundService"):GetChildren() do
		if sound:IsA("Sound") then
			TestKit.falsy(seen[sound.Name], sound.Name .. " is there twice")
			seen[sound.Name] = true
		end
	end
	TestKit.truthy(seen.MusicExplore and seen.AmbienceRain)
	TestKit.falsy(
		seen.HaloHum,
		"the halo is the Templar's own loop (Vfx/UltModeFx), not a second one here"
	)
end

suite["low health is said once, not every frame"] = function()
	local g = Play.boot()
	Play.start(g)
	local engine, me = g.engine, g.player
	engine.played = {}
	me.Character:SetAttribute("CombatHealth", 20)
	engine.advance(2)
	local n = 0
	for _, cue in engine.played do
		n += if cue == "LowHealthCue" then 1 else 0
	end
	TestKit.equal(n, 1)
end

return suite
