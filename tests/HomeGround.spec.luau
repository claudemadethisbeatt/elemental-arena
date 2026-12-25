--!strict
-- A charge at home: faster by one number in both of its gifts, wherever the class one plays is at home, from the moment one
-- stands there; and what the screen shows of it is at every moment what the server has.
local Biomes = require("../src/shared/World/Biomes")
local C = require("../src/shared/Config/Energy")
local Energy = require("../src/shared/Energy")
local Engine = require("./support/Engine")
local Homelands = require("../src/shared/Config/Homelands")
local HudPolishModel = require("../src/client/Hud/HudPolishModel")
local Play = require("./support/Play")
local Shrines = require("../src/shared/Config/Shrines")
local TestKit = require("./TestKit")
local WorldShape = require("../src/shared/World/WorldShape")

local suite: TestKit.Suite = {}

local Random = Engine.new().environment.Random
local Vector3 = Engine.roblox.Vector3
local HOME = C.homeChargeFactor
local START = C.chargeStartupSeconds
local CLASSES = { "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" }

local function near(actual: number, expected: number, message: string, within: number?)
	TestKit.truthy(
		math.abs(actual - expected) <= (within or 1e-6),
		string.format("%s: %.4f, not %.4f", message, actual, expected)
	)
end

local function empty(): Energy.Energy
	local energy = Energy.new(C, 0)
	energy.value = 0
	return energy
end

-- What the server would publish of it at `now`.
local function published(energy: Energy.Energy, now: number): Energy.Reading
	local value = Energy.get(energy, C, now)
	local factor, gathered = Energy.charge(energy, C)
	local since = energy.chargingSince
	return {
		value = value,
		at = now,
		gainAt = if since then since + START else nil,
		factor = factor,
		gathered = gathered,
	}
end

suite["every class is at home in three lands that are there, and in none it is at odds with"] = function()
	for _, class in CLASSES do
		local homes = 0
		for biome in Biomes.LIST do
			homes += if Homelands.feeling(class, biome) == "Home" then 1 else 0
		end
		TestKit.equal(homes, 3, class .. ": nobody has more of the valley than another")
	end
	for _, nobody in { "Nobody", nil :: any, 7 :: any } do
		TestKit.equal(Homelands.feeling(nobody, "Caldera"), nil)
	end
	TestKit.truthy(HOME >= 1.25 and HOME <= 2, "noticeable, and no other game")
end

suite["at home both gifts of a charge come faster by the same number, after the same startup, and are full sooner"] = function()
	for _, factor in { 1, HOME } do
		local energy = empty()
		TestKit.truthy(Energy.startCharging(energy, C, 0))
		TestKit.equal(Energy.setFactor(energy, C, 0, factor), factor ~= 1)
		near(Energy.get(energy, C, START), 0, "nothing in the startup")
		near(Energy.get(energy, C, START + 2), 2 * factor * C.chargePerSecond, "energy")
		local full = Energy.fullAt(energy, C) :: number
		near(full, START + C.max / (C.chargePerSecond * factor), "full at")
		near(
			Energy.meterFullAt(energy, C, 10, 100) :: number,
			START + 90 / (C.chargeMeterPerSecond * factor),
			"the meter full at"
		)
		TestKit.truthy(Energy.stopCharging(energy, C, START + 3))
		near(Energy.meterEarned(energy, C), 3 * factor * C.chargeMeterPerSecond, "the meter")
	end
end

suite["over a border in the middle of a charge: nothing given is lost or given twice, and the rest comes at the new pace"] = function()
	local energy = empty()
	Energy.startCharging(energy, C, 0)
	TestKit.falsy(Energy.setFactor(energy, C, 0.5, 1), "no border")
	local before = Energy.get(energy, C, 1.35)
	TestKit.truthy(Energy.setFactor(energy, C, 1.35, HOME), "into home")
	near(Energy.get(energy, C, 1.35), before, "the bar does not move at the border")
	near(Energy.get(energy, C, 2.35), (1 + HOME) * C.chargePerSecond, "a second of each")
	near(
		Energy.fullAt(energy, C) :: number,
		2.35 + (C.max - (1 + HOME) * C.chargePerSecond) / (HOME * C.chargePerSecond),
		"full at the new pace"
	)
	near(
		Energy.meterFullAt(energy, C, 0, 100) :: number,
		2.35 + (100 / C.chargeMeterPerSecond - 1 - HOME) / HOME,
		"and the meter"
	)
	TestKit.truthy(Energy.setFactor(energy, C, 2.35, 1), "and out again")
	near(Energy.get(energy, C, 3.35), (2 + HOME) * C.chargePerSecond, "as before")
	-- a blow that was earlier than the last border, looked at late
	Energy.stopCharging(energy, C, 3.35)
	Energy.stopCharging(energy, C, 1.85)
	near(Energy.meterEarned(energy, C), (1 + HOME / 2) * C.chargeMeterPerSecond, "to that moment")
	near(
		energy.value,
		(1 + HOME / 2) * C.chargePerSecond + 1.5 * C.passivePerSecond,
		"and the rest of the time passive"
	)
	-- a border in the startup, and none for who does not charge
	local early = empty()
	Energy.startCharging(early, C, 0)
	Energy.setFactor(early, C, START / 2, HOME)
	near(Energy.get(early, C, START + 1), HOME * C.chargePerSecond, "only the new pace gave")
	Energy.stopCharging(early, C, START + 1)
	TestKit.falsy(Energy.setFactor(early, C, 5, 1))
	for _, bad in { 0, -1, 0 / 0, math.huge } do
		TestKit.falsy(pcall(Energy.setFactor, early, C, 5, bad), "a pace of " .. bad)
	end
end

suite["whatever borders are crossed, and when, the screen shows what the server has"] = function()
	local roll = Random.new(9)
	for _ = 1, 60 do
		local energy = empty()
		local base = roll:NextNumber(0, 60)
		Energy.startCharging(energy, C, 0, true)
		Energy.setFactor(energy, C, 0, if roll:NextNumber() < 0.5 then 1 else HOME)
		local reading, now, factor = published(energy, 0), 0, 1
		for _ = 1, 12 do
			now += roll:NextNumber(0.01, 0.9)
			local shown, meter =
				Energy.predict(C, reading, now), Energy.predictMeter(C, base, 100, reading, now)
			local server = table.clone(energy)
			near(shown, Energy.get(server, C, now), "energy")
			Energy.stopCharging(server, C, now)
			near(meter, math.min(100, base + Energy.meterEarned(server, C)), "meter")
			factor = if factor == 1 then HOME else 1
			if Energy.setFactor(energy, C, now, factor) then
				reading = published(energy, now)
			end
			near(Energy.predict(C, reading, now), shown, "no jump at the border")
			near(Energy.predictMeter(C, base, 100, reading, now), meter, "nor in the meter")
		end
		TestKit.equal(Energy.gathered(published(empty(), 3), 9), 0, "nobody charges")
	end
end

suite["a bar settles on the server's word without a jump back, and shows a price or a gain at once"] = function()
	local settle = HudPolishModel.settle
	TestKit.equal(settle(0.4, 0.6, 1 / 60), 0.6, "a gain")
	TestKit.equal(settle(0.6, 0.45, 1 / 60), 0.45, "a price")
	local shown, last = 0.6, 0.6
	for _ = 1, 120 do
		shown = settle(shown, 0.575, 1 / 60)
		TestKit.truthy(shown <= last and last - shown < 0.001, "it glides")
		last = shown
	end
	TestKit.equal(shown, 0.575, "and arrives")
	TestKit.equal(settle(0.6, 0 / 0, 1 / 60), 0, "nothing said is nothing")
	TestKit.equal(settle(0.6, 0.59, 0 / 0), 0.59)
end

--------------------------------------------------------------------------------
-- In the game
--------------------------------------------------------------------------------

-- A place on the map in a land that is home to `class`, or one that is not.
local function land(class: string, wanted: string?): (any, string)
	for _, shrine in Shrines.LIST do
		local biome = WorldShape.biome(shrine.x, shrine.y, shrine.z)
		if biome ~= "Cavern" and Homelands.feeling(class, biome) == wanted then
			return Vector3.new(shrine.x, 3, shrine.z), biome
		end
	end
	error("no such land for " .. class)
end

suite["the ground under the feet, the class played now, and never in a duel"] = function()
	local g = Play.watched()
	Play.start(g)
	local rule = g.engine.server("HomeGround")
	for _, class in CLASSES do
		g.player:SetAttribute("ClassId", class)
		for biome in Biomes.LIST do
			for _, shrine in Shrines.LIST do
				if WorldShape.biome(shrine.x, shrine.y, shrine.z) == biome then
					local home = Homelands.feeling(class, biome) == "Home"
					local place = Vector3.new(shrine.x, shrine.y, shrine.z)
					TestKit.equal(
						rule.factor(g.player, place),
						if home then HOME else 1,
						class .. " in " .. biome
					)
				end
			end
		end
	end
	-- the server and the client's own light go by one map
	local sky = g.engine.client("World/BiomeController")
	for _, shrine in Shrines.LIST do
		local place = Vector3.new(shrine.x, shrine.y, shrine.z)
		TestKit.equal(sky.at(place), WorldShape.biome(shrine.x, shrine.y, shrine.z), shrine.id)
	end
	g.player:SetAttribute("ClassId", "InfernoBrawler")
	local home = land("InfernoBrawler", "Home")
	TestKit.equal(rule.factor(g.player, home), HOME)
	g.player:SetAttribute("InDuel", true)
	TestKit.equal(rule.factor(g.player, home), 1, "a ring is nobody's home")
end

type Scene = { engine: any, me: any, combat: any, gathering: any, screen: any }
local function scene(): Scene
	local g = Play.watched()
	Play.start(g)
	return {
		engine = g.engine,
		me = g.player,
		combat = g.engine.server("Combat"),
		gathering = g.engine.client("Gathering"),
		screen = g.player.screen,
	}
end

-- What the server has, read by letting go of nothing: the published value brought up to now by its own arithmetic.
local function meterOf(s: Scene): number
	return s.gathering.meter(s.me.Character)
end

local function gain(s: Scene, seconds: number): number
	local before = meterOf(s)
	s.engine.advance(seconds)
	return (meterOf(s) - before) / seconds
end

suite["R on home ground fills half as fast again, says so, and quickens all that shows it; elsewhere nothing is said"] = function()
	local pulses: { [string]: number } = {}
	local hums: { [string]: number } = {}
	for _, wanted in { "Home", "Other" } do
		local s = scene()
		Play.go(s.engine, s.me, (land("InfernoBrawler", if wanted == "Home" then "Home" else nil)))
		-- the ring that closes on the fighter, once for each pulse
		local parts = s.engine.client("Vfx/FxParts")
		local show, rings = parts.show, 0
		parts.show = function(what: any): any
			rings += if what.shape == "Cylinder" and what.ease == "in" then 1 else 0
			return show(what)
		end
		s.engine.advance(1)
		local factor = if wanted == "Home" then HOME else 1
		local mark = Play.find(s.screen, "HomeGround")
		TestKit.falsy(mark.Visible, "nothing before the charge")
		local key = Play.press(s.engine, "R")
		s.engine.advance(START + 0.2)
		TestKit.equal(s.gathering.factor(s.me.Character), factor)
		TestKit.equal(mark.Visible, wanted == "Home", "said where it counts")
		near(gain(s, 2), factor * C.chargeMeterPerSecond, wanted .. ": the meter", 0.01)
		local heat = s.gathering.heat(s.me.Character)
		near(heat, 2.2 * factor / 5, wanted .. ": what shows it", 0.03)
		local hum = nil :: any
		for _, thing in s.me.Character:GetDescendants() do
			if thing.Name == "ChargeLoop" or (thing:IsA("Sound") and thing.Looped) then
				hum = thing
			end
		end
		TestKit.truthy(hum, "a hum")
		hums[wanted], pulses[wanted] = hum.PlaybackSpeed, rings
		local shown = meterOf(s)
		Play.release(s.engine, key)
		s.engine.advance(0.4)
		local given = s.me.Character:GetAttribute("CombatAwakeningMeter")
		TestKit.truthy(given >= shown - 1.01 and given <= shown + 2, given .. " after " .. shown)
		TestKit.equal(s.gathering.factor(s.me.Character), nil, "over")
		TestKit.falsy(mark.Visible, "and gone with the charge")
	end
	TestKit.truthy(hums.Home > hums.Other + 0.03, "the hum is higher for it")
	TestKit.truthy(
		pulses.Home >= pulses.Other * 1.4,
		pulses.Home .. " pulses against " .. pulses.Other
	)
end

suite["carried over a border, or into another class, a charge goes on at the new pace and the bars never step back"] = function()
	local s = scene()
	local home, other = land("InfernoBrawler", "Home"), land("InfernoBrawler", nil)
	Play.go(s.engine, s.me, other)
	-- something to fill
	for _, key in { "One", "Two", "Three" } do
		Play.tap(s.engine, key)
		s.engine.advance(2.5)
	end
	Play.go(s.engine, s.me, other)
	local bar = Play.find(s.screen, "EnergyBar")
	local fill = Play.find(bar, "Fill")
	Play.press(s.engine, "R")
	s.engine.advance(START + 0.1)
	local lastBar, lastMeter = fill.Size.X.Scale, meterOf(s)
	local function watch(seconds: number)
		for _ = 1, math.round(seconds * 60) do
			s.engine.advance(1 / 60)
			local now, meter = fill.Size.X.Scale, meterOf(s)
			TestKit.truthy(now >= lastBar - 1e-9 and now - lastBar < 0.012, "the bar: " .. now)
			TestKit.truthy(meter >= lastMeter - 1e-9 and meter - lastMeter < 0.25, "the meter")
			lastBar, lastMeter = now, meter
		end
		TestKit.equal(s.me.Character:GetAttribute("CombatState"), "Charging", "it goes on")
	end
	watch(0.6)
	TestKit.equal(s.gathering.factor(s.me.Character), 1)
	s.me.place(home)
	watch(0.3)
	TestKit.equal(s.gathering.factor(s.me.Character), HOME, "within a third of a second")
	watch(0.5)
	s.me.place(other)
	watch(0.3)
	TestKit.equal(s.gathering.factor(s.me.Character), 1)
	s.me.place(home)
	watch(0.3)
	-- a class that is not at home here, and back: at once
	s.engine.server("ProfileService").setClass(s.me, "RimeWarden")
	TestKit.equal(s.gathering.factor(s.me.Character), 1, "another class, another home")
	watch(0.2)
	s.engine.server("ProfileService").setClass(s.me, "InfernoBrawler")
	TestKit.equal(s.gathering.factor(s.me.Character), HOME, "and back")
	watch(0.2)
end

return suite
