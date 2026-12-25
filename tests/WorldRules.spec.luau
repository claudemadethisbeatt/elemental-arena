--!strict
-- The valley's pure rules: impacts, prop stages, the frame-rate guard, presets, launches, the leap, biome light.
local AirJumpRules = require("../src/shared/World/AirJumpRules")
local Biomes = require("../src/shared/World/Biomes")
local CombatLock = require("../src/shared/CombatLock")
local ImpactRules = require("../src/shared/World/ImpactRules")
local LaunchMath = require("../src/shared/World/LaunchMath")
local QualityPresets = require("../src/shared/World/QualityPresets")
local Realms = require("../src/shared/World/Realms")
local Settings = require("../src/shared/Config/Settings")
local TestKit = require("./TestKit")
local WorldConfig = require("../src/shared/World/WorldConfig")
local WorldShape = require("../src/shared/World/WorldShape")
local suite: TestKit.Suite = {}

local function look(change: { [string]: any }): ImpactRules.Snapshot
	local base: { [string]: any } = {
		x = 0,
		y = 3,
		z = 0,
		vx = 0,
		vy = 0,
		vz = 0,
		facingX = 0,
		facingZ = -1,
		grounded = true,
		serverNow = 10,
	}
	for key, value in change do
		base[key] = value
	end
	return base :: any
end

local function expect(steps: { { [string]: any } }, wanted: string, message: string)
	local memory, out = ImpactRules.newMemory(), {}
	for _, change in steps do
		for _, impact in ImpactRules.observe(memory, look(change)) do
			table.insert(out, impact.kind)
		end
	end
	TestKit.equal(table.concat(out, " "), wanted, message)
end

suite["impacts come from changes, once each"] = function()
	expect({ { combatState = "Dashing" } }, "", "a first look proves nothing")
	expect({ {}, { combatState = "Dashing" }, { combatState = "Dashing" } }, "Dash", "one dash")
	expect({
		{},
		{ combatState = "Attacking" },
		{ combatState = "Idle" },
		{ combatState = "Attacking" },
	}, "Strike Strike", "two strikes")
	expect({ {}, { grounded = false, vy = -50 }, {} }, "", "an ordinary landing")
	expect({ {}, { grounded = false, vy = -90 }, {} }, "Slam", "a hard landing")
	expect(
		{ { grounded = false, dropState = "Diving", vy = -135 }, { dropState = "Landed" } },
		"SkyLanding",
		"a sky drop is one landing, not a slam as well"
	)
	expect({ { ultSeq = 1 }, { ultSeq = 2 }, { ultSeq = 2 } }, "Ultimate", "one ultimate")
	expect(
		{ {}, { awakenedUntil = 30 }, { awakenedUntil = 30 }, { awakenedUntil = 5 } },
		"Awaken",
		"one awakening"
	)
end

suite["prop stages and falloff"] = function()
	TestKit.equal(ImpactRules.stage(100, 100, 0.6), 0, "whole")
	TestKit.equal(ImpactRules.stage(60, 100, 0.6), 1, "cracked")
	TestKit.equal(ImpactRules.stage(0, 100, 0.6), 2, "shattered")
	TestKit.equal(ImpactRules.falloff(0, 10), 1, "centre")
	TestKit.equal(ImpactRules.falloff(10, 10), 0, "edge")
	TestKit.equal(ImpactRules.falloff(1, 0), 0, "no radius")
end

suite["the guard steps down after a slow spell, back up after a good one, never above the choice"] = function()
	local guard = QualityPresets.newGuard("High")
	local level = "High"
	for _ = 1, 60 do
		level = QualityPresets.guardStep(guard, 10, "High")
	end
	TestKit.equal(level, "Low", "a long slow spell ends at Low")
	for _ = 1, 300 do
		level = QualityPresets.guardStep(guard, 200, "High")
	end
	TestKit.equal(level, "High", "it climbs back to the choice and stops there")
	guard = QualityPresets.newGuard("High")
	for i = 1, 40 do
		level = QualityPresets.guardStep(guard, if i % 2 == 0 then 10 else 200, "High")
	end
	TestKit.equal(level, "High", "single slow seconds change nothing")
end

suite["presets only ever grow, and the settings panel offers exactly these"] = function()
	local last: any = nil
	for _, name in QualityPresets.ORDER do
		local preset = QualityPresets.get(name) :: any
		if last then
			for field, value in preset do
				if type(value) == "number" and field ~= "shadowSoftness" then
					TestKit.truthy(value >= last[field], name .. "." .. field)
				end
			end
		end
		last = preset
	end
	TestKit.equal(
		table.concat(Settings.byKey.graphics.options :: { string }, " "),
		table.concat(QualityPresets.ORDER, " "),
		"the choices"
	)
end

suite["a launch lands where it aims and clears its arc"] = function()
	for _, aim in { { 40, 20, -8 }, { -36, 6, 30 }, { 0, -10, 50 } } do
		local plan = LaunchMath.solve(aim[1], aim[2], aim[3], 9, 196.2)
		local x, y, z = LaunchMath.at(plan, plan.flight, 196.2)
		TestKit.truthy(
			math.abs(x - aim[1]) + math.abs(y - aim[2]) + math.abs(z - aim[3]) < 0.01,
			"lands on target"
		)
		local top = -math.huge
		for i = 0, 100 do
			local _, height = LaunchMath.at(plan, plan.flight * i / 100, 196.2)
			top = math.max(top, height)
		end
		TestKit.truthy(math.abs(top - math.max(aim[2], 0) - 9) < 0.2, "rises by its arc")
	end
end

suite["the leap turns all speed toward the held way, keeps a rise, and is bounded"] = function()
	local x, y, z = AirJumpRules.velocity(30, -40, 0, 0, -1, 20, 53)
	TestKit.truthy(math.abs(x) < 1e-6 and z < -25, "turned to the held direction")
	TestKit.equal(y, 53 * AirJumpRules.JUMP_SCALE, "the fall is cancelled")
	x, y, z = AirJumpRules.velocity(0, 90, 0, 0, 0, 20, 53)
	TestKit.equal(y, 90, "a stronger rise is kept")
	TestKit.equal(x + z, 0, "and nothing sideways out of nothing")
	x, y, z = AirJumpRules.velocity(400, 0, 300, 0, 0, 20, 53)
	TestKit.truthy(math.sqrt(x * x + z * z) <= AirJumpRules.MAX_FLAT_SPEED + 1e-6, "bounded")
end

suite["every biome keeps the lighting guide's bounds, and every realm has one"] = function()
	local limits = Biomes.LIMITS
	for name, entry in Biomes.LIST do
		local mood = entry.mood
		TestKit.truthy(mood.bloom <= limits.bloomMost, name .. " bloom")
		TestKit.truthy(mood.bloomThreshold >= limits.bloomThresholdLeast, name .. " threshold")
		TestKit.truthy(
			mood.clock >= limits.clockLeast and mood.clock <= limits.clockMost,
			name .. " clock"
		)
		TestKit.truthy(mood.exposure <= limits.exposureMost, name .. " exposure")
		TestKit.truthy(mood.density <= limits.densityMost, name .. " density")
	end
	for x = -900, 900, 60 do
		for z = -900, 900, 60 do
			local realm = WorldShape.realm(x, z)
			TestKit.truthy(Biomes.LIST[realm], "no light for " .. realm)
		end
	end
end

suite["a realm is set down whole: by whole terrain cells, level places as high as they were drawn, water and cave with them"] = function()
	TestKit.equal(Realms.DROP % 4, 0, "down by whole cells")
	for realm, place in Realms.PLACE do
		TestKit.equal(place.x % 4 + place.z % 4, 0, realm .. " is off the terrain's grid")
		TestKit.truthy(math.abs(place.x) + math.abs(place.z) >= 96, realm .. " was moved outward")
	end
	local function stands(realm: string, x: number, z: number, y: number, what: string)
		local place = Realms.PLACE[realm]
		local ground = WorldShape.height(x + place.x, z + place.z)
		TestKit.truthy(math.abs(ground - (y - Realms.DROP)) < 0.01, what .. " is at " .. ground)
		TestKit.equal(WorldShape.realm(x + place.x, z + place.z), realm, what .. " is in its realm")
	end
	for i, tor in Realms.TORS do
		stands("Moor", tor.x, tor.z, tor.top, "tor " .. i)
	end
	stands("Mere", Realms.ISLES[1].x, Realms.ISLES[1].z, Realms.ISLES[1].top, "the pagoda's island")
	stands("Vale", Realms.GREEN.x, Realms.GREEN.z, Realms.GREEN.top, "the green")
	stands("Flats", Realms.CRATER.x, Realms.CRATER.z, Realms.CRATER.floor, "the crater")
	stands("Skybreak", 0, -330, 93.5, "the duel court")
	stands("Frost", Realms.LAKE.x, Realms.LAKE.z, Realms.LAKE.level, "the frozen lake")
	stands("Dunes", Realms.TEMPLE.x, Realms.TEMPLE.z, Realms.TEMPLE.floor - 1, "the buried court")
	for name, middle in WorldShape.CORNERS do
		TestKit.equal(WorldShape.realm(middle.x, middle.z), name, "its middle is its own")
	end
	for _, pool in WorldShape.POOLS do
		TestKit.equal(WorldShape.waterLevel(pool.x, pool.z), pool.level, pool.name)
		TestKit.truthy(pool.level < 0, pool.name .. " lies under the shrine")
	end
	local cave = WorldShape.CAVE
	TestKit.truthy(WorldShape.inCave(cave.x, cave.floor + 3, cave.z), "in the cavern")
	TestKit.falsy(WorldShape.inCave(cave.x, cave.floor + Realms.DROP, cave.z), "not over it")
	TestKit.truthy(WorldShape.height(cave.x, cave.z) > cave.roof, "with a roof on it")
end

suite["whoever falls out of the world has fallen past all of its ground"] = function()
	local lowest = math.huge
	for x = -WorldShape.EXTENT, WorldShape.EXTENT, 8 do
		for z = -WorldShape.EXTENT, WorldShape.EXTENT, 8 do
			lowest = math.min(lowest, WorldShape.height(x, z))
		end
	end
	TestKit.truthy(lowest < -50, "the valley is deep: " .. lowest)
	TestKit.truthy(WorldConfig.VOID_Y < lowest - 40, "the void begins below it")
	TestKit.truthy(WorldConfig.VOID_Y * WorldConfig.DEEP < lowest - 5, "and the fall's wind")
end

suite["a blend between any two biomes is even: it starts at one, ends at the other, never overshoots"] = function()
	local names = {}
	for name in Biomes.LIST do
		table.insert(names, name)
	end
	table.sort(names)
	for i, name in names do
		local from = Biomes.get(name).mood
		local to = Biomes.get(names[i % #names + 1]).mood
		local last = Biomes.blend(from, to, 0)
		TestKit.equal(last.brightness, from.brightness, "starts where it was")
		for step = 1, 90 do -- 90 frames of a 1.8 s blend at 50 fps
			local now = Biomes.blend(from, to, Biomes.ease(step / 90))
			TestKit.truthy(math.abs(now.brightness - last.brightness) < 0.05, "no visible jump")
			TestKit.truthy(math.abs(now.exposure - last.exposure) < 0.005, "no exposure jump")
			TestKit.truthy(now.bloom <= Biomes.LIMITS.bloomMost, "no bloom spike on the way")
			last = now
		end
		TestKit.equal(last.density, to.density, "ends where it goes")
	end
end

suite["the combat lock: every reason, and freedom when there is none"] = function()
	local free = { now = 100, alive = true, combatState = "Idle" } :: CombatLock.Facts
	TestKit.equal(CombatLock.reason(free), nil, "free")
	local function with(change: { [string]: any }): CombatLock.Facts
		local facts: any = table.clone(free)
		for key, value in change do
			facts[key] = value
		end
		return facts
	end
	for _, change in
		{
			{ alive = false },
			{ dropState = "Diving" },
			{ awakeningUntil = 101 },
			{ domain = true },
			{ untilTime = 100.5 },
			{ combatState = "Attacking" },
			{ combatState = "Blocking" },
		} :: { { [string]: any } }
	do
		local name = next(change)
		TestKit.truthy(CombatLock.reason(with(change)), tostring(name) .. " locks")
	end
	TestKit.equal(CombatLock.reason(with({ untilTime = 99 })), nil, "an old blow does not")
	TestKit.equal(
		CombatLock.reason(with({ awakeningUntil = 99 })),
		nil,
		"a past Awakening does not"
	)
	TestKit.equal(CombatLock.leftMs(with({ untilTime = 101.5 })), 1500, "the countdown is in ms")
end

return suite
