--!strict
local AbilityCards = require("../src/shared/AbilityCards")
local AwakeningConfig = require("../src/shared/Config/Awakening")
local StylesConfig = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local NAN = 0 / 0

suite["a Brawler's stack has its three cards and the Awaken card, a Vanguard's has three and none"] = function()
	local brawler = AbilityCards.stack("inferno_brawler")
	TestKit.equal(brawler.styleId, "inferno_brawler")
	TestKit.equal(#brawler.cards, 3)
	TestKit.truthy(brawler.awaken, "a Brawler can awaken")
	TestKit.equal(brawler.awakenName, AwakeningConfig.cast.displayName)
	local vanguard = AbilityCards.stack("tidal_vanguard")
	TestKit.equal(vanguard.styleId, "tidal_vanguard")
	TestKit.equal(#vanguard.cards, 3)
	TestKit.falsy(vanguard.awaken, "a Vanguard has no Awaken card, so no empty slot")
	for slot = 1, 3 do
		TestKit.truthy(
			brawler.cards[slot].id ~= vanguard.cards[slot].id,
			"slot " .. slot .. " is a different ability"
		)
		TestKit.equal(
			vanguard.cards[slot].awakenedName,
			nil,
			"a Vanguard card has no awakened name"
		)
	end
end

suite["settle keeps what is shown until a real style is published, and draws nothing before one"] = function()
	TestKit.equal(
		AbilityCards.settle("tidal_vanguard", "inferno_brawler"),
		"tidal_vanguard",
		"a real style wins"
	)
	TestKit.equal(
		AbilityCards.settle(nil, "tidal_vanguard"),
		"tidal_vanguard",
		"not replicated yet: keep it"
	)
	TestKit.equal(
		AbilityCards.settle("nope", "tidal_vanguard"),
		"tidal_vanguard",
		"unknown: keep it"
	)
	TestKit.equal(
		AbilityCards.settle(42, "inferno_brawler"),
		"inferno_brawler",
		"malformed: keep it"
	)
	TestKit.equal(
		AbilityCards.settle(nil, nil),
		nil,
		"before the first real style, nothing, not the default"
	)
	TestKit.equal(
		AbilityCards.settle("nope", nil),
		nil,
		"an unknown style is not the default either"
	)
end

suite["a style switch changes the key, so the widget rebuilds, and the same style does not"] = function()
	TestKit.equal(
		AbilityCards.styleKey("inferno_brawler"),
		"inferno_brawler",
		"a known style is its own key"
	)
	TestKit.equal(
		AbilityCards.styleKey("tidal_vanguard"),
		"tidal_vanguard",
		"so is every other known one"
	)
	TestKit.truthy(
		AbilityCards.styleKey("inferno_brawler") ~= AbilityCards.styleKey("tidal_vanguard"),
		"a switch is a new key"
	)
end

suite["an unknown, missing or malformed style is the default style"] = function()
	for _, style in { "nope", "", 5, true, {}, NAN } do
		TestKit.equal(
			AbilityCards.styleKey(style),
			StylesConfig.default,
			"style " .. tostring(style)
		)
	end
	TestKit.equal(AbilityCards.styleKey(nil), StylesConfig.default, "not replicated yet")
	TestKit.equal(AbilityCards.stack(nil).styleId, StylesConfig.default)
	TestKit.equal(
		#AbilityCards.stack("nope").cards,
		#AbilityCards.stack(StylesConfig.default).cards
	)
end

suite["note: the total is what was left when the published time changed, and it stays put as time passes"] = function()
	local first = AbilityCards.note(nil, 108, 100)
	TestKit.equal(first.total, 8, "8 s left when it arrived")
	local later = AbilityCards.note(first, 108, 104)
	TestKit.equal(later, first, "an unchanged time keeps the note")
	TestKit.equal(later.total, 8, "the total does not shrink with the clock")
	local again = AbilityCards.note(later, 115, 110)
	TestKit.equal(again.total, 5, "a new time is a new total")
end

suite["note: an absent, past or malformed time is ready, and a late first sight starts from what is left"] = function()
	TestKit.equal(AbilityCards.note(nil, nil, 100).total, nil, "absent")
	TestKit.equal(AbilityCards.note(nil, 99, 100).total, nil, "past")
	TestKit.equal(AbilityCards.note(nil, 100, 100).total, nil, "now")
	for _, bad in { NAN, math.huge, "108", true, {} } do
		local note = AbilityCards.note(nil, bad, 100)
		TestKit.equal(note.total, nil, "bad time " .. tostring(bad))
		TestKit.equal(note.readyAt, nil, "bad time " .. tostring(bad) .. " is noted as absent")
	end
	TestKit.equal(AbilityCards.note(nil, 108, NAN).total, nil, "a bad clock notes no total")
	local running = AbilityCards.note(nil, 108, 100)
	local cleared = AbilityCards.note(running, nil, 101)
	TestKit.equal(cleared.total, nil, "a new life clears the attribute: ready, no stale total")
	TestKit.equal(AbilityCards.note(cleared, nil, 102), cleared, "still absent: unchanged")
end

suite["pulse: a card that changes between ready and not pulses, a first look does not"] = function()
	local fresh = AbilityCards.newPulse()
	local seenOnCooldown = AbilityCards.stepPulse(fresh, true, 100)
	local scale, burst = AbilityCards.pulseView(seenOnCooldown, 100)
	TestKit.equal(scale, 1, "first sight: no pop")
	TestKit.equal(burst, 0, "first sight: no flare")
	local seenReady = AbilityCards.stepPulse(AbilityCards.newPulse(), false, 100)
	TestKit.equal(
		select(2, AbilityCards.pulseView(seenReady, 100)),
		0,
		"first sight ready: no flare"
	)

	local cast = AbilityCards.stepPulse(seenReady, true, 100)
	local castScale, castBurst = AbilityCards.pulseView(cast, 100)
	TestKit.truthy(castBurst > 0.99, "a cast flares at once")
	TestKit.truthy(castScale > 1.4, "and pops the key")
	local readyAgain = AbilityCards.stepPulse(cast, false, 105)
	local _, readyBurst = AbilityCards.pulseView(readyAgain, 105)
	TestKit.truthy(readyBurst > 0.99, "a cooldown coming off flares")
end

suite["pulse: it settles back, and nothing changes without a change of state"] = function()
	local ready = AbilityCards.stepPulse(AbilityCards.newPulse(), false, 100)
	local cast = AbilityCards.stepPulse(ready, true, 100)
	TestKit.equal(AbilityCards.stepPulse(cast, true, 103), cast, "still on cooldown: unchanged")
	local halfScale, halfBurst = AbilityCards.pulseView(cast, 100.14)
	TestKit.truthy(math.abs(halfBurst - 0.5) < 1e-6, "half way through the cast pulse")
	TestKit.truthy(halfScale > 1 and halfScale < 1.45, "the pop is settling")
	local endScale, endBurst = AbilityCards.pulseView(cast, 101)
	TestKit.equal(endScale, 1, "back to normal size")
	TestKit.equal(endBurst, 0, "no flare")
	local beforeScale = AbilityCards.pulseView(cast, 99)
	TestKit.truthy(beforeScale <= 1.45, "a clock behind the pulse cannot over-pop")
end

suite["pulse: a bad clock starts and draws nothing"] = function()
	local ready = AbilityCards.stepPulse(AbilityCards.newPulse(), false, 100)
	local cast = AbilityCards.stepPulse(ready, true, NAN)
	local scale, burst = AbilityCards.pulseView(cast, 100)
	TestKit.equal(scale, 1, "no pulse was started")
	TestKit.equal(burst, 0)
	local liveScale, liveBurst =
		AbilityCards.pulseView(AbilityCards.stepPulse(ready, true, 100), NAN)
	TestKit.equal(liveScale, 1, "a bad clock draws no pulse")
	TestKit.equal(liveBurst, 0)
end

return suite
