--!strict
local AwakeningConfig = require("../src/shared/Config/Awakening")
local EnergyConfig = require("../src/shared/Config/Energy")
local HudFeed = require("../src/shared/HudFeed")
local StylesConfig = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local NAN = 0 / 0

suite["secondsLeft: a future time counts down, anything else is zero"] = function()
	TestKit.equal(HudFeed.secondsLeft(110, 100), 10)
	TestKit.equal(HudFeed.secondsLeft(100, 100), 0, "now")
	TestKit.equal(HudFeed.secondsLeft(90, 100), 0, "past")
	for _, bad in { NAN, math.huge, -math.huge, "110", true, {} } do
		TestKit.equal(HudFeed.secondsLeft(bad, 100), 0, "bad time " .. tostring(bad))
	end
	TestKit.equal(HudFeed.secondsLeft(nil, 100), 0, "absent")
	TestKit.equal(HudFeed.secondsLeft(110, NAN), 0, "bad now")
end

suite["cooldown: ready when absent or past, a wipe against the total otherwise"] = function()
	local absent = HudFeed.cooldown(nil, 100, 4)
	TestKit.truthy(absent.ready, "absent is ready")
	TestKit.equal(absent.fraction, 0)
	TestKit.truthy(HudFeed.cooldown(99, 100, 4).ready, "past is ready")
	local half = HudFeed.cooldown(102, 100, 4)
	TestKit.falsy(half.ready, "running")
	TestKit.equal(half.remaining, 2)
	TestKit.equal(half.fraction, 0.5)
	TestKit.equal(
		HudFeed.cooldown(108, 100, 4).fraction,
		1,
		"longer than the noted total clamps to full"
	)
	TestKit.equal(HudFeed.cooldown(102, 100, nil).fraction, 1, "no total: full wipe")
	TestKit.equal(HudFeed.cooldown(102, 100, 0).fraction, 1, "zero total: full wipe")
	TestKit.equal(HudFeed.cooldown(102, 100, NAN).fraction, 1, "bad total: full wipe")
	TestKit.truthy(HudFeed.cooldown(NAN, 100, 4).ready, "a bad time is ready, not a stuck wipe")
end

suite["cards come from the style's loadout, with the awakened names and the energy costs"] = function()
	local brawler = HudFeed.cards("inferno_brawler")
	TestKit.equal(#brawler, 3)
	TestKit.equal(brawler[1].name, "Ignition Fist")
	TestKit.equal(brawler[2].name, "Crimson Rush")
	TestKit.equal(brawler[3].name, "Infernal Roar")
	TestKit.equal(brawler[1].awakenedName, "Breaker Fist")
	TestKit.equal(brawler[2].awakenedName, "Rebound Rush")
	TestKit.equal(brawler[3].awakenedName, "Hook Roar")
	for slot, expected in { { "IgnitionFist", 15 }, { "CrimsonRush", 20 }, { "InfernalRoar", 30 } } do
		TestKit.equal(brawler[slot].slot, slot)
		TestKit.equal(brawler[slot].id, expected[1], "slot " .. slot .. " id")
		TestKit.equal(brawler[slot].cost, expected[2], "slot " .. slot .. " cost")
	end
	local vanguard = HudFeed.cards("tidal_vanguard")
	TestKit.equal(#vanguard, 3)
	TestKit.equal(vanguard[1].name, "Tidal Lance")
	TestKit.equal(vanguard[2].name, "Current Shift")
	TestKit.equal(vanguard[3].name, "Crushing Wave")
	for slot, expected in { { "TidalLance", 12 }, { "CurrentShift", 20 }, { "CrushingWave", 30 } } do
		TestKit.equal(vanguard[slot].id, expected[1], "slot " .. slot .. " id")
		TestKit.equal(vanguard[slot].cost, expected[2], "slot " .. slot .. " cost")
		TestKit.equal(vanguard[slot].awakenedName, nil, expected[1] .. " has no awakened form")
	end
end

suite["an unknown or missing style is the default style"] = function()
	local default = HudFeed.cards(StylesConfig.default)
	for _, style in { "nope", "", 5, true, {} } do
		local cards = HudFeed.cards(style)
		TestKit.equal(#cards, #default, "cards for " .. tostring(style))
		TestKit.equal(cards[1].id, default[1].id)
	end
	TestKit.equal(HudFeed.cards(nil)[1].id, default[1].id, "nil")
	TestKit.truthy(HudFeed.canAwaken(nil), "the default style can awaken")
end

suite["only a style with an awakened form can awaken"] = function()
	TestKit.truthy(HudFeed.canAwaken("inferno_brawler"))
	TestKit.falsy(HudFeed.canAwaken("tidal_vanguard"))
	TestKit.falsy(HudFeed.canAwaken("duo"))
end

suite["awakening: ready only at the full meter, active while its time runs, then the meter again"] = function()
	local max = AwakeningConfig.meterMax
	local charging = HudFeed.awakening("inferno_brawler", max - 10, nil, 100)
	TestKit.equal(charging.state, "charging", "one step short is not ready")
	TestKit.truthy(charging.available, "a Brawler has the meter")
	TestKit.equal(charging.meterFraction, (max - 10) / max)
	local ready = HudFeed.awakening("inferno_brawler", max, nil, 100)
	TestKit.equal(ready.state, "ready")
	TestKit.equal(ready.meterFraction, 1)
	-- The old design gated at 75 percent: that must not be ready.
	TestKit.equal(
		HudFeed.awakening("inferno_brawler", max * 0.75, nil, 100).state,
		"charging",
		"75 is not ready"
	)
	local active =
		HudFeed.awakening("inferno_brawler", 0, 100 + AwakeningConfig.durationSeconds / 2, 100)
	TestKit.equal(active.state, "active")
	TestKit.equal(active.secondsLeft, AwakeningConfig.durationSeconds / 2)
	TestKit.equal(active.fractionLeft, 0.5)
	-- The until attribute is cleared at the next write, so a past value is common: it is over, not active.
	local over = HudFeed.awakening("inferno_brawler", max, 99, 100)
	TestKit.equal(over.state, "ready", "past until with a full meter is ready again")
	TestKit.equal(over.secondsLeft, 0)
	TestKit.equal(over.fractionLeft, 0)
end

suite["awakening: bad values show an empty meter, and a Vanguard has none"] = function()
	for _, bad in { NAN, math.huge, -5, "100", true } do
		local view = HudFeed.awakening("inferno_brawler", bad, nil, 100)
		TestKit.equal(view.state, "charging", "meter " .. tostring(bad))
		TestKit.equal(view.meterFraction, 0, "meter " .. tostring(bad))
	end
	TestKit.equal(HudFeed.awakening("inferno_brawler", NAN, nil, 100).meterFraction, 0)
	TestKit.equal(HudFeed.awakening("inferno_brawler", -5, nil, 100).meterFraction, 0)
	TestKit.falsy(HudFeed.awakening("tidal_vanguard", AwakeningConfig.meterMax, nil, 100).available)
	-- A longer remaining time than the whole Awakening cannot draw more than a full bar.
	TestKit.equal(HudFeed.awakening("inferno_brawler", 0, 100 + 999, 100).fractionLeft, 1)
end

suite["energy: the published value plus regeneration, charging from the charge time"] = function()
	local now = 200
	local still = HudFeed.energy(50, now, nil, now)
	TestKit.equal(still.value, 50)
	TestKit.equal(still.fraction, 50 / EnergyConfig.max)
	TestKit.falsy(still.charging)
	local later = HudFeed.energy(50, now, nil, now + 2)
	TestKit.equal(later.value, math.min(EnergyConfig.max, 50 + 2 * EnergyConfig.passivePerSecond))
	local startup = HudFeed.energy(10, now, now + 0.35, now + 0.2)
	TestKit.equal(startup.value, 10, "nothing comes in during the charge startup")
	TestKit.truthy(startup.charging, "it is charging all the same")
	local charging = HudFeed.energy(10, now, now, now + 1)
	TestKit.truthy(charging.charging, "a charge time means charging")
	TestKit.equal(charging.value, math.min(EnergyConfig.max, 10 + EnergyConfig.chargePerSecond))
	TestKit.equal(
		HudFeed.energy(EnergyConfig.max, now, nil, now + 100).value,
		EnergyConfig.max,
		"capped at max"
	)
	for _, bad in { NAN, "50", true } do
		TestKit.equal(HudFeed.energy(bad, now, nil, now).value, 0, "bad value " .. tostring(bad))
	end
	TestKit.equal(HudFeed.energy(nil, nil, nil, now).value, 0, "nothing published yet")
end

suite["affordable dims a card only below its cost"] = function()
	TestKit.truthy(HudFeed.affordable(12, 12), "exactly enough")
	TestKit.falsy(HudFeed.affordable(11.9, 12))
	TestKit.truthy(HudFeed.affordable(0, 0), "a free ability")
end

suite["statuses lists what is on, longest first, and ignores past and malformed times"] = function()
	local times: { [string]: unknown } = { Burning = 103, Soaked = 105 }
	local read = function(kind: string): unknown
		return times[kind]
	end
	local on = HudFeed.statuses(read, 100)
	TestKit.equal(#on, 2)
	TestKit.equal(on[1].kind, "Soaked", "longest first")
	TestKit.equal(on[1].secondsLeft, 5)
	TestKit.equal(on[1].color, "#1E6FD9", "Soaked is the Water element's blue")
	TestKit.equal(on[1].fraction, 1, "more left than one application clamps to full")
	TestKit.equal(on[2].kind, "Burning")
	TestKit.equal(on[2].color, "#FF6A1A", "Burning is the Fire element's orange")
	TestKit.equal(on[2].fraction, 1, "3 s left of a 3 s status is full")
	times.Burning = 101.5
	TestKit.equal(HudFeed.statuses(read, 100)[2].fraction, 0.5, "1.5 s left of 3 s")
	times.Burning = 103
	times.Soaked = 99
	TestKit.equal(#HudFeed.statuses(read, 100), 1, "a status that ran out is off")
	times.Burning = NAN
	TestKit.equal(#HudFeed.statuses(read, 100), 0, "a malformed time is off")
	times.Burning = 110
	times.Soaked = 110
	local tie = HudFeed.statuses(read, 100)
	TestKit.equal(tie[1].kind, "Burning", "a tie is ordered by name")
	TestKit.equal(#HudFeed.statuses(function()
		return nil
	end, 100), 0, "nothing published")
end

suite["combo pips follow the style's own combo"] = function()
	local brawler = StylesConfig.defs.inferno_brawler.combo
	local vanguard = StylesConfig.defs.tidal_vanguard.combo
	TestKit.equal(HudFeed.combo("inferno_brawler", 1, 100, 100).total, #brawler.stages)
	TestKit.equal(HudFeed.combo("tidal_vanguard", 1, 100, 100).total, #vanguard.stages)
	TestKit.truthy(
		#brawler.stages ~= #vanguard.stages,
		"the two styles differ, so a fixed pip count would be wrong"
	)
	TestKit.equal(HudFeed.combo("inferno_brawler", 2, 100, 100.1).lit, 2, "lit during the swing")
	local first = brawler.stages[1]
	local end1 = 100 + first.startupSeconds + first.activeSeconds
	TestKit.equal(
		HudFeed.combo("inferno_brawler", 1, 100, end1 + brawler.continueWindowSeconds - 0.01).lit,
		1,
		"still alive in the window"
	)
	TestKit.equal(
		HudFeed.combo("inferno_brawler", 1, 100, end1 + brawler.continueWindowSeconds + 0.01).lit,
		0,
		"window over"
	)
	local last = #brawler.stages
	local lastDef = brawler.stages[last]
	local endLast = 100 + lastDef.startupSeconds + lastDef.activeSeconds
	TestKit.equal(
		HudFeed.combo("inferno_brawler", last, 100, endLast + lastDef.recoverySeconds - 0.01).lit,
		last,
		"the finisher stays lit through its recovery"
	)
	TestKit.equal(
		HudFeed.combo("inferno_brawler", last, 100, endLast + lastDef.recoverySeconds + 0.01).lit,
		0,
		"then goes dark"
	)
end

suite["combo pips use the style's own timings"] = function()
	-- The Vanguard's first swing is a little slower than the Brawler's, so at the same moment one is dark and the other lit.
	TestKit.equal(HudFeed.combo("inferno_brawler", 1, 100, 100.76).lit, 0)
	TestKit.equal(HudFeed.combo("tidal_vanguard", 1, 100, 100.76).lit, 1)
	local vanguard = StylesConfig.defs.tidal_vanguard.combo
	local last = #vanguard.stages
	TestKit.equal(
		HudFeed.combo("tidal_vanguard", last, 100, 100.5).lit,
		last,
		"the Vanguard's finisher"
	)
	TestKit.equal(
		HudFeed.combo("tidal_vanguard", last + 1, 100, 100).lit,
		0,
		"the Brawler's fourth stage is not the Vanguard's"
	)
end

suite["combo pips: a stage outside the combo or a bad time lights nothing"] = function()
	for _, stage in { 0, -1, 99, 2.9, 1.5, NAN, "2", true } do
		TestKit.equal(
			HudFeed.combo("inferno_brawler", stage, 100, 100).lit,
			0,
			"stage " .. tostring(stage)
		)
	end
	TestKit.equal(HudFeed.combo("inferno_brawler", 1, NAN, 100).lit, 0, "bad swing time")
	TestKit.equal(HudFeed.combo("inferno_brawler", 1, nil, 100).lit, 0, "no swing yet")
	TestKit.equal(HudFeed.combo("inferno_brawler", 1, 100, NAN).lit, 0, "bad now")
end

suite["binding labels come from Config/Input"] = function()
	TestKit.equal(HudFeed.bindingLabel("LightAttack"), "M1")
	TestKit.equal(HudFeed.bindingLabel("Dash"), "Q")
	TestKit.equal(HudFeed.bindingLabel("Block"), "F")
	TestKit.equal(HudFeed.bindingLabel("Awaken"), "G")
	TestKit.equal(HudFeed.bindingLabel("Charge"), "R")
	TestKit.equal(HudFeed.bindingLabel("Ability1"), "1")
	TestKit.equal(HudFeed.bindingLabel("Ability2"), "2")
	TestKit.equal(HudFeed.bindingLabel("Ability3"), "3")
	TestKit.equal(HudFeed.bindingLabel("NoSuchAction"), nil)
end

suite["awakening look: charging, ready only at the full meter, then Awakened for the config's time"] = function()
	local max = AwakeningConfig.meterMax
	local half = HudFeed.awakeningLook("inferno_brawler", max / 2, nil, 100)
	TestKit.truthy(half.visible, "a Brawler has the meter")
	TestKit.equal(half.state, "charging")
	TestKit.equal(half.fill, 0.5)
	TestKit.equal(half.valueText, "50 / 100")
	TestKit.equal(half.statusText, "AWAKENING")
	TestKit.falsy(half.urgent, "a filling meter is not urgent")
	local short = HudFeed.awakeningLook("inferno_brawler", max - 10, nil, 100)
	TestKit.equal(short.statusText, "AWAKENING", "one step short is not ready")
	TestKit.equal(
		HudFeed.awakeningLook("inferno_brawler", max * 0.75, nil, 100).statusText,
		"AWAKENING",
		"75 is not ready"
	)
	local ready = HudFeed.awakeningLook("inferno_brawler", max, nil, 100)
	TestKit.equal(ready.state, "ready")
	TestKit.equal(ready.statusText, "AWAKENING READY", "no key: the AWAKEN tile shows it")
	TestKit.equal(ready.valueText, "100 / 100")
	TestKit.equal(ready.fill, 1)
	local active =
		HudFeed.awakeningLook("inferno_brawler", 0, 100 + AwakeningConfig.durationSeconds, 100)
	TestKit.equal(active.state, "active")
	TestKit.equal(active.fill, 1, "the cells start full")
	TestKit.equal(active.statusText, "AWAKENED")
	TestKit.equal(active.valueText, string.format("%.1fs", AwakeningConfig.durationSeconds))
	TestKit.falsy(active.urgent, "a fresh Awakening is not urgent")
	TestKit.equal(
		HudFeed.awakeningLook("inferno_brawler", 0, 100 + AwakeningConfig.durationSeconds / 2, 100).fill,
		0.5,
		"the cells drain with the time left"
	)
end
suite["awakening look: the last stretch is urgent, an ended Awakening is not"] = function()
	local last = HudFeed.awakeningLook("inferno_brawler", 0, 101, 100)
	TestKit.truthy(last.urgent, "one second left")
	TestKit.equal(last.valueText, "1.0s")
	TestKit.falsy(
		HudFeed.awakeningLook("inferno_brawler", 0, 100 + AwakeningConfig.durationSeconds - 1, 100).urgent,
		"just started"
	)
	local over = HudFeed.awakeningLook("inferno_brawler", 0, 99, 100)
	TestKit.equal(over.state, "charging", "a past time is over")
	TestKit.falsy(over.urgent, "an ended Awakening is not urgent")
	TestKit.equal(over.fill, 0, "back to the meter, empty")
end
suite["awakening look: a style that cannot awaken, or none yet, draws nothing"] = function()
	local max = AwakeningConfig.meterMax
	for _, style in { "tidal_vanguard", "duo", "nope", "", 5, true } do
		local look = HudFeed.awakeningLook(style, max, 100 + 10, 100)
		TestKit.falsy(look.visible, "style " .. tostring(style))
		TestKit.equal(look.statusText, "", "style " .. tostring(style))
		TestKit.equal(look.fill, 0, "style " .. tostring(style))
	end
	TestKit.falsy(
		HudFeed.awakeningLook(nil, max, nil, 100).visible,
		"the style has not replicated: wait, do not guess the default"
	)
end
suite["awakening look: a missing or bad meter is an empty bar and dashes, never a number"] = function()
	local max = AwakeningConfig.meterMax
	for _, bad in { NAN, math.huge, -math.huge, "50", true } do
		local look = HudFeed.awakeningLook("inferno_brawler", bad, nil, 100)
		TestKit.truthy(look.visible, "meter " .. tostring(bad))
		TestKit.equal(look.fill, 0, "meter " .. tostring(bad))
		TestKit.equal(look.valueText, "-- / 100", "meter " .. tostring(bad))
		TestKit.equal(look.statusText, "AWAKENING", "meter " .. tostring(bad))
		TestKit.equal(look.state, "charging", "meter " .. tostring(bad))
	end
	local none = HudFeed.awakeningLook("inferno_brawler", nil, nil, 100)
	TestKit.equal(none.valueText, "-- / 100", "not published yet")
	TestKit.equal(
		HudFeed.awakeningLook("inferno_brawler", -30, nil, 100).valueText,
		"0 / 100",
		"below empty"
	)
	TestKit.equal(
		HudFeed.awakeningLook("inferno_brawler", max + 50, nil, 100).valueText,
		"100 / 100",
		"above full"
	)
	TestKit.equal(
		HudFeed.awakeningLook("inferno_brawler", 29, nil, 100).valueText,
		"29 / 100",
		"the whole meter, not a fraction of it"
	)
	local active = HudFeed.awakeningLook("inferno_brawler", NAN, 110, 100)
	TestKit.equal(active.state, "active", "a bad meter does not hide an Awakening")
	TestKit.equal(active.valueText, "10.0s")
	TestKit.equal(
		HudFeed.awakeningLook("inferno_brawler", max, nil, NAN).state,
		"ready",
		"a bad clock is not an active Awakening"
	)
end
suite["approach: eases toward the target by the same share at any frame rate"] = function()
	TestKit.equal(HudFeed.approach(0.2, 0.8, 0), 0.2, "no time, no movement")
	local one = HudFeed.approach(0, 1, 0.1)
	TestKit.truthy(one > 0 and one < 1, "partway")
	local twoHalves = HudFeed.approach(HudFeed.approach(0, 1, 0.05), 1, 0.05)
	TestKit.truthy(math.abs(one - twoHalves) < 1e-9, "two half frames equal one frame")
	TestKit.truthy(HudFeed.approach(1, 0, 0.1) < 1, "and downward")
	TestKit.equal(HudFeed.approach(0, 1, 1000), 1, "a long frame arrives, never overshoots")
	TestKit.equal(HudFeed.approach(0.9996, 1, 0.001), 1, "close enough snaps")
	TestKit.equal(HudFeed.approach(0.3, 0.8, -1), 0.3, "time does not run backwards")
	TestKit.equal(HudFeed.approach(0.3, 0.8, NAN), 0.3, "a bad time step leaves it")
	TestKit.equal(HudFeed.approach(NAN, 0.8, 0.1), 0.8, "a bad bar starts at the target")
	TestKit.equal(HudFeed.approach(0.3, NAN, 0.1), 0, "a bad target is empty")
end
suite["cost ticks: one per distinct cost the bar can pay, cheapest first"] = function()
	local ticks = HudFeed.costTicks({ 30, 12, 30, 20 })
	TestKit.equal(#ticks, 3, "30 appears once")
	TestKit.equal(ticks[1].cost, 12)
	TestKit.equal(ticks[2].cost, 20)
	TestKit.equal(ticks[3].cost, 30)
	TestKit.equal(ticks[1].fraction, 12 / EnergyConfig.max)
	TestKit.equal(
		#HudFeed.costTicks({ 0, -5, NAN, math.huge, EnergyConfig.max + 1 }),
		0,
		"free, negative, bad and unpayable costs have no mark"
	)
	local top = HudFeed.costTicks({ EnergyConfig.max })
	TestKit.equal(top[1].fraction, 1, "a cost of the whole bar sits at its end")
	TestKit.equal(#HudFeed.costTicks({}), 0)
end
suite["energy look: marks at each ability's cost, for the style's own loadout"] = function()
	local brawler = HudFeed.energyLook("inferno_brawler", 50, 200, nil, 200)
	TestKit.equal(#brawler.ticks, 3)
	for index, cost in { 15, 20, 30 } do
		TestKit.equal(brawler.ticks[index].cost, cost, "brawler tick " .. index)
		TestKit.equal(brawler.ticks[index].fraction, cost / EnergyConfig.max)
	end
	local vanguard = HudFeed.energyLook("tidal_vanguard", 50, 200, nil, 200)
	for index, cost in { 12, 20, 30 } do
		TestKit.equal(vanguard.ticks[index].cost, cost, "vanguard tick " .. index)
	end
	TestKit.equal(
		#HudFeed.energyLook("duo", 50, 200, nil, 200).ticks,
		0,
		"the duo's abilities are free"
	)
	TestKit.equal(
		#HudFeed.energyLook(nil, 50, 200, nil, 200).ticks,
		0,
		"no style yet, no guessed marks"
	)
	TestKit.equal(#HudFeed.energyLook("nope", 50, 200, nil, 200).ticks, 0)
end
suite["energy look: whole points that never read higher than the energy, gold only while charging"] = function()
	local now = 200
	local look = HudFeed.energyLook("inferno_brawler", 14.9, now, nil, now)
	TestKit.truthy(look.known)
	TestKit.equal(look.text, "14 / 100", "14.9 reads 14: 15 would promise an ability it cannot pay")
	TestKit.falsy(HudFeed.affordable(look.value, 15), "14.9 does not pay 15")
	TestKit.truthy(math.abs(look.fraction - 0.149) < 1e-9, "14.9 of 100")
	TestKit.equal(HudFeed.energyLook("inferno_brawler", 15, now, nil, now).text, "15 / 100")
	TestKit.falsy(look.charging, "no charge time, no gold")
	local startup = HudFeed.energyLook("inferno_brawler", 10, now, now + 0.35, now + 0.1)
	TestKit.truthy(startup.charging, "charging from the press, before energy comes in")
	TestKit.equal(startup.text, "10 / 100")
	local charging = HudFeed.energyLook("inferno_brawler", 10, now, now, now + 2)
	TestKit.equal(charging.value, 10 + 2 * EnergyConfig.chargePerSecond)
	TestKit.equal(charging.text, "40 / 100")
	local full = HudFeed.energyLook("inferno_brawler", 90, now, nil, now + 1000)
	TestKit.equal(full.text, "100 / 100", "capped at the bar")
	TestKit.equal(full.fraction, 1)
end
suite["energy look: nothing published, or a bad value, is an empty bar and dashes"] = function()
	local now = 200
	for _, bad in { NAN, math.huge, -math.huge, "50", true } do
		local look = HudFeed.energyLook("inferno_brawler", bad, now, now, now)
		TestKit.falsy(look.known, "value " .. tostring(bad))
		TestKit.equal(look.text, "--", "value " .. tostring(bad))
		TestKit.equal(look.fraction, 0, "value " .. tostring(bad))
		TestKit.falsy(look.charging, "no gold on an empty bar: value " .. tostring(bad))
		TestKit.equal(#look.ticks, 3, "the costs are config, not a published value")
	end
	TestKit.falsy(HudFeed.energyLook("inferno_brawler", nil, nil, nil, now).known)
	TestKit.falsy(HudFeed.energyLook("inferno_brawler", 50, nil, nil, now).known, "no time")
	TestKit.falsy(HudFeed.energyLook("inferno_brawler", 50, NAN, nil, now).known, "bad time")
	TestKit.falsy(HudFeed.energyLook("inferno_brawler", 50, now, nil, NAN).known, "bad clock")
	TestKit.equal(
		HudFeed.energyLook("inferno_brawler", -10, now, nil, now).text,
		"0 / 100",
		"below empty"
	)
	TestKit.equal(
		HudFeed.energyLook("tidal_vanguard", NAN, now, nil, now).text,
		"--",
		"the Vanguard too"
	)
end
suite["a style's HUD color is the element most of its abilities have"] = function()
	TestKit.equal(HudFeed.element("inferno_brawler"), "Fire", "Brawler")
	TestKit.equal(HudFeed.element("tidal_vanguard"), "Water", "Vanguard")
	TestKit.equal(HudFeed.element("duo"), "Fire", "a tie goes to the first slot's")
	TestKit.equal(
		HudFeed.element("nope"),
		HudFeed.element(nil),
		"an unknown style is the default style's"
	)
end

suite["the Awakening gauge has a cell per published step, filled cell by cell"] = function()
	TestKit.equal(HudFeed.AWAKENING_CELLS, 10, "100 in steps of 10")
	TestKit.equal(HudFeed.cellShare(0.6, 6, 10), 1, "60 lights the sixth cell")
	TestKit.equal(HudFeed.cellShare(0.6, 7, 10), 0, "and not the seventh")
	TestKit.truthy(
		math.abs(HudFeed.cellShare(0.65, 7, 10) - 0.5) < 1e-9,
		"65 lights half the seventh"
	)
	TestKit.equal(HudFeed.cellShare(1, 10, 10), 1, "full lights the last")
	TestKit.equal(HudFeed.cellShare(0, 1, 10), 0, "empty lights none")
	TestKit.equal(HudFeed.cellShare(0 / 0, 1, 10), 0, "a bad fill lights none")
	TestKit.equal(HudFeed.cellShare(2, 1, 10), 1, "an overfull bar is full, not more")
end

suite["a style's energy cost marks are worked out once, not every frame"] = function()
	local first = HudFeed.energyLook("inferno_brawler", 50, 100, nil, 100).ticks
	local again = HudFeed.energyLook("inferno_brawler", 70, 100, nil, 101).ticks
	TestKit.equal(first, again, "the same marks, not a new table each frame")
	TestKit.truthy(table.isfrozen(first), "and nobody can change them")
	TestKit.truthy(
		HudFeed.energyLook("tidal_vanguard", 50, 100, nil, 100).ticks ~= first,
		"per style"
	)
	TestKit.equal(#first, 3, "the Brawler's three costs")
end

return suite
