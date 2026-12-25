--!strict
-- The client's small pure models: springs, slots, compass, footsteps, the mix, element tints and rebinding.
local CompassModel = require("../src/client/Hud/CompassModel")
local ElementTint = require("../src/client/Vfx/ElementTint")
local FootstepModel = require("../src/client/Audio/FootstepModel")
local InputConfig = require("../src/shared/Config/Input")
local InputMap = require("../src/shared/InputMap")
local MixerModel = require("../src/client/Audio/MixerModel")
local SfxConfig = require("../src/client/Audio/SfxConfig")
local SlotModel = require("../src/client/Hud/SlotModel")
local Spring = require("../src/client/Hud/Spring")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

suite["a spring arrives, overshoots a little, and is the same at any frame rate"] = function()
	for _, dt in { 1 / 240, 1 / 60, 1 / 15, 0.2 } do
		local s = Spring.new(0)
		local most, time = 0, 0
		while time < 1.5 do
			most = math.max(most, Spring.step(s, 1, 22, 0.6, dt))
			time += dt
		end
		TestKit.truthy(math.abs(s.value - 1) < 0.01, "arrived at dt " .. dt)
		TestKit.truthy(most < 1.35, "never wild: " .. most)
	end
	local s = Spring.new(1)
	Spring.step(s, 0 / 0, 20, 1, 0.1)
	TestKit.equal(s.value, 1, "a NaN target moves nothing")
end

suite["a slot shows the server's cooldown and asks only a hair early"] = function()
	local view = SlotModel.view(110, 8, 106, true)
	TestKit.equal(view.state, "Cooling")
	TestKit.equal(view.fraction, 0.5)
	TestKit.equal(view.label, "4")
	TestKit.equal(SlotModel.view(106.4, 8, 106, true).label, "0.4", "tenths at the end")
	TestKit.equal(SlotModel.view(nil, 8, 106, true).state, "Ready", "never used")
	TestKit.equal(SlotModel.view(90, 8, 106, false).state, "Poor", "not affordable")
	TestKit.equal(SlotModel.view(0 / 0, 8, 106, true).state, "Ready", "junk is no cooldown")
	TestKit.truthy(SlotModel.canAsk(106.05, 106, true), "a hair early")
	TestKit.falsy(SlotModel.canAsk(106.2, 106, true), "too early")
	TestKit.falsy(SlotModel.canAsk(nil, 106, false), "too poor")
end

suite["the compass: ahead is the middle, right is right, and behind is off the bar"] = function()
	TestKit.equal(CompassModel.bearing(0, -1, 0, -5), 0, "north, looking north")
	TestKit.truthy(math.abs(CompassModel.bearing(0, -1, 5, 0) - 90) < 1e-6, "east is right")
	TestKit.truthy(
		math.abs(CompassModel.bearing(1, 0, 0, -5) + 90) < 1e-6,
		"north from east is left"
	)
	local places: { CompassModel.Place } = {
		{ id = "Ahead", kind = "Shrine", x = 0, z = -100, title = "Ahead" },
		{ id = "Behind", kind = "Shrine", x = 0, z = 100, title = "Behind" },
		{ id = "Hidden", kind = "Treasure", x = 0, z = -50, title = "Hidden" },
	}
	local marks = CompassModel.marks(places, 0, 0, 0, -1, function(place)
		return place.kind ~= "Treasure"
	end)
	local seen = {}
	for _, mark in marks do
		seen[mark.id] = mark
	end
	TestKit.truthy(seen.Ahead and math.abs(seen.Ahead.offset) < 1e-6, "ahead in the middle")
	TestKit.equal(seen.Ahead.distance, 100)
	TestKit.equal(seen.Behind, nil, "behind is not on the bar")
	TestKit.equal(seen.Hidden, nil, "and what is not near enough is left out")
	TestKit.truthy(seen.N, "north is there")
end

suite["footsteps: each ground has its own voice, a sprint is heavier, and none of it is shrill"] = function()
	local voices: { [string]: string } = {}
	for surface, voice in FootstepModel.VOICES do
		local key = voice.pitch .. "/" .. voice.volume
		TestKit.equal(voices[key], nil, surface .. " sounds like " .. tostring(voices[key]))
		voices[key] = surface
		local walk = FootstepModel.voice(surface, 20, 0, true)
		local sprint = FootstepModel.voice(surface, 29, 0, true)
		TestKit.truthy(sprint.volume > walk.volume, surface .. ": a sprint is heavier")
		TestKit.truthy(sprint.pitch < 1.7, surface .. " is not shrill")
	end
	for material, wanted in
		{
			WoodPlanks = "Wood",
			CorrodedMetal = "Metal",
			Mud = "Mud",
			Sand = "Sand",
			Snow = "Snow",
			LeafyGrass = "Grass",
			Granite = "Stone",
			Glass = "Glass",
			Ice = "Glass",
			Nonsense = "Stone",
		}
	do
		TestKit.equal(FootstepModel.surface(material, false), wanted, material)
	end
	TestKit.equal(FootstepModel.surface("Sand", true), "Water", "wet sand is water")
	TestKit.equal(FootstepModel.surface("Slate", false, "Flats"), "Glass", "the glass flats")
	TestKit.equal(FootstepModel.surface("Sand", false, "Flats"), "Sand", "but not its dust")
	-- steps a second: a guard's short ones, a jog, a run. Hardly slower for who goes slowly: a leg reaches two studs, and a
	-- foot that took longer over nine would have to slide or to float
	for speed, wanted in { [9] = 3.2, [20] = 3.9, [29] = 4.5 } do
		local rate = 1 / FootstepModel.beat(speed)
		TestKit.truthy(
			math.abs(rate - wanted) < 0.15,
			string.format("%d studs/s: %.2f steps a second", speed, rate)
		)
	end
	for _, speed in { 4, 9, 20, 29, 40, 60 } do
		TestKit.truthy(FootstepModel.beat(speed) > 0.2, speed .. " studs/s is no rattle")
	end
	-- each is over, its fade with it, before the next foot comes down
	for cue, speed in { Footstep = 20, SprintStep = 29 } do
		local pool = SfxConfig.POOLS[cue]
		local over = ((pool.trimMs :: number) + SfxConfig.TRIM_FADE_MS) / 1000
		TestKit.truthy(
			over < FootstepModel.beat(speed),
			string.format("%s lasts %.2f s of %.2f", cue, over, FootstepModel.beat(speed))
		)
		TestKit.truthy(SfxConfig.SOUNDS[cue].volume <= 0.22, cue .. " stays in the background")
		TestKit.truthy(SfxConfig.SOUNDS[cue].pitchJitter <= 0.05, cue .. " does not chirp")
	end
	TestKit.truthy(
		FootstepModel.landing(80) > FootstepModel.landing(30),
		"a longer fall lands heavier"
	)
	-- the feet take turns
	TestKit.equal(
		FootstepModel.plant(math.pi / 2 + 0.01) % 2,
		0,
		"left, where its thigh is forward"
	)
	TestKit.equal(FootstepModel.plant(math.pi * 1.5 + 0.01) % 2, 1, "right, half a turn on")
end

suite["footsteps: every other foot that comes down is heard, and only those, at any speed and frame rate"] = function()
	for _, fps in { 30, 60, 144 } do
		for _, speed in { 6, 9, 20, 25, 29, 40 } do
			local phase, last, heardAt = 0, nil :: number?, -math.huge
			local plants, heard, closest = 0, 0, math.huge
			local seconds = 20
			for frame = 1, seconds * fps do
				local now = frame / fps
				phase += FootstepModel.turning(speed) / fps
				local plant = FootstepModel.plant(phase)
				if last and plant ~= last then
					plants += 1
					if FootstepModel.heard(plants) then
						closest = math.min(closest, now - heardAt)
						heardAt = now
						heard += 1
					end
				end
				last = plant
			end
			local where = string.format("%d studs/s at %d frames", speed, fps)
			TestKit.equal(heard, math.floor(plants / 2), where)
			TestKit.truthy(
				math.abs(heard / seconds - 0.5 / FootstepModel.beat(speed)) < 0.1,
				where .. ": " .. heard / seconds .. " a second"
			)
			TestKit.truthy(closest > 0.38, where .. ": two within " .. closest)
		end
	end
	for count = 1, 9 do
		TestKit.truthy(FootstepModel.heard(count) ~= FootstepModel.heard(count + 1), "turn about")
	end
end

suite["the mix: sliders are gains, one blow does not duck, an exchange does, and it comes back"] = function()
	local buses = MixerModel.buses({ master = 100, sfx = 50, ui = 0, ambience = 100, music = 200 })
	TestKit.equal(buses.Master, 1)
	TestKit.equal(buses.SFX, 0.25)
	TestKit.equal(buses.UI, 0)
	TestKit.equal(buses.Music, 1, "clamped")
	local heat = MixerModel.heat(0, false)
	TestKit.equal(MixerModel.wanted(heat, false), 0, "a single jab")
	heat = MixerModel.heat(MixerModel.heat(heat, false), true)
	TestKit.truthy(MixerModel.wanted(heat, false) > 0.8, "an exchange")
	TestKit.truthy(MixerModel.wanted(0, true) > 0.8, "an Awakening by itself")
	local duck, down = 0, 0
	while duck < 1 do
		duck = MixerModel.duck(duck, 1, 0.01, 90, 900)
		down += 10
	end
	TestKit.truthy(down <= 100, "down in " .. down .. " ms")
	local up = 0
	while duck > 0 do
		duck = MixerModel.duck(duck, 0, 0.01, 90, 900)
		up += 10
	end
	TestKit.truthy(up >= 890 and up <= 920, "back in " .. up .. " ms")
	TestKit.truthy(MixerModel.cutoff(1) < 2000 and MixerModel.cutoff(0) == 20000, "dulled, not cut")
	TestKit.equal(MixerModel.cool(1, 10, 2500), 0, "heat goes")
end

suite["element tints: fire's tones take their roles; smoke, steel and steam keep their colour"] = function()
	local function role(r: number, g: number, b: number): string?
		return (ElementTint.role(r / 255, g / 255, b / 255))
	end
	TestKit.equal(role(255, 244, 214), "core", "white-hot")
	TestKit.equal(role(255, 122, 30), "glow", "orange")
	TestKit.equal(role(255, 205, 80), "glow", "gold")
	TestKit.equal(role(196, 28, 34), "accent", "crimson")
	TestKit.equal(role(46, 20, 18), nil, "smoke")
	TestKit.equal(role(255, 255, 255), nil, "pure white")
	TestKit.equal(role(120, 126, 134), nil, "steel")
	TestKit.equal(role(90, 200, 240), nil, "already cool")
end

suite["rebinding: the new key works, the old one does not, and nobody shares one"] = function()
	local own = { Dash = "Keyboard:C", Block = "Keyboard:Q" }
	local map = InputMap.new(InputMap.rebound(InputConfig, own))
	TestKit.equal(map.resolve("Keyboard", "C"), "Dash")
	TestKit.equal(map.resolve("Keyboard", "Q"), "Block", "the dash's old key now guards")
	TestKit.equal(map.resolve("Keyboard", "F"), nil, "the guard's old key is free")
	TestKit.equal((map.inputFor("Dash") :: any).code, "C")
	-- a key taken from an action that kept its default leaves that action without one
	map = InputMap.new(InputMap.rebound(InputConfig, { Dash = "Keyboard:F" }))
	TestKit.equal(map.resolve("Keyboard", "F"), "Dash")
	TestKit.equal(map.inputFor("Block"), nil, "the guard lost its key, visibly")
	map = InputMap.new(InputMap.rebound(InputConfig, {}))
	TestKit.equal(map.resolve("Keyboard", "Q"), "Dash", "and nothing changes without a change")
	TestKit.truthy(map.isUi("Travel") and not map.isUi("Dash"), "menus are the client's own")
end

return suite
