--!strict
local AbilityCards = require("../src/shared/AbilityCards")
local StylesConfig = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local NAN = 0 / 0

suite["a Brawler's stack has its three cards and the Awaken card, a Vanguard's has three and none"] = function()
	local brawler = AbilityCards.stack("inferno_brawler")
	TestKit.equal(brawler.styleId, "inferno_brawler")
	TestKit.equal(#brawler.cards, 3)
	TestKit.truthy(brawler.awaken, "a Brawler can awaken")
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

suite["a new character keeps nothing of the last one's style until its own is published"] = function()
	TestKit.equal(
		AbilityCards.settle(nil, "inferno_brawler", true),
		nil,
		"a respawn as another style must not show the Brawler's AWAKEN tile meanwhile"
	)
	TestKit.equal(
		AbilityCards.settle("tidal_vanguard", "inferno_brawler", true),
		"tidal_vanguard",
		"its own style, once published"
	)
	TestKit.equal(
		AbilityCards.settle(nil, "inferno_brawler", false),
		"inferno_brawler",
		"the same character keeps its tiles while the attribute is missing"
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

suite["the Duo's stack has its two cards and no AWAKEN tile"] = function()
	local duo = AbilityCards.stack("duo")
	TestKit.equal(#duo.cards, 2)
	TestKit.falsy(duo.awaken, "nothing to awaken")
end

suite["unavailable: defeated and stunned dim every tile, any other or a malformed state does not"] = function()
	TestKit.truthy(AbilityCards.unavailable("Dead"), "defeated")
	TestKit.truthy(AbilityCards.unavailable("Stunned"), "stunned")
	for _, state in { "Idle", "Casting", "Blocking", "Charging", "dead", "", 3, NAN, {} } do
		TestKit.falsy(AbilityCards.unavailable(state), "state " .. tostring(state))
	end
	TestKit.falsy(AbilityCards.unavailable(nil), "not replicated yet")
end

return suite
