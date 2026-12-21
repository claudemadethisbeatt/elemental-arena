--!strict
local TestKit = require("./TestKit")
local UltRules = require("../src/shared/UltRules")

local suite: TestKit.Suite = {}

suite["the cutscene is 9 s and ends exactly 1 s before the beam stops at 10 s"] = function()
	TestKit.equal(UltRules.CUTSCENE_SECONDS, 9.0)
	TestKit.equal(UltRules.BEAM_STOP_SECONDS, 10.0)
	TestKit.equal(
		UltRules.BEAM_STOP_SECONDS - UltRules.CUTSCENE_SECONDS,
		1.0,
		"the last second of beam after the cutscene"
	)
end

suite["a Heavy beam is released at the charge time, stands, and finishes fading at exactly 10 s"] = function()
	local release = UltRules.chargeSeconds("Heavy")
	for _, tier in { "Local", "Sky", "Domain" } do
		local t: UltRules.Tier = if tier == "Domain"
			then "Domain"
			elseif tier == "Sky" then "Sky"
			else "Local"
		local hold = UltRules.beamHoldSeconds("Heavy", t)
		TestKit.truthy(hold > 0, "beam stands for a while at " .. tier)
		TestKit.truthy(
			math.abs(release + hold + UltRules.BEAM_FADE_SECONDS - UltRules.BEAM_STOP_SECONDS)
				< 1e-9,
			"release + hold + fade = 10 s at " .. tier
		)
	end
	TestKit.truthy(
		release > 1 and release < UltRules.CUTSCENE_SECONDS - 2,
		"the release leaves room for the pull-back"
	)
end

suite["the beam never runs for the whole 25 s Awakening"] = function()
	TestKit.truthy(UltRules.BEAM_STOP_SECONDS < UltRules.AWAKENED_SECONDS / 2)
	TestKit.equal(UltRules.AWAKENED_SECONDS, 25)
end

suite["the Level 250 Domain sky is timed to the whole Awakening, and only Heavy opens it"] = function()
	TestKit.equal(UltRules.durationSeconds("Heavy", 250), UltRules.AWAKENED_SECONDS)
	TestKit.equal(UltRules.plan("Heavy", 250).duration, UltRules.AWAKENED_SECONDS)
	TestKit.truthy(
		UltRules.durationSeconds("Heavy", 249) < UltRules.AWAKENED_SECONDS,
		"Sky tier is shorter"
	)
	TestKit.truthy(
		UltRules.durationSeconds("Light", 250) < UltRules.AWAKENED_SECONDS,
		"Light never opens a Domain"
	)
end

suite["Light ults keep their short single-burst timing"] = function()
	TestKit.equal(UltRules.chargeSeconds("Light"), 0.25)
	TestKit.equal(UltRules.beamHoldSeconds("Light", "Sky"), 0.9)
end

suite["the shockwave still reaches victims only after the (longer) charge, later with distance"] = function()
	TestKit.equal(UltRules.shockDelay("Heavy", 0), UltRules.chargeSeconds("Heavy"))
	TestKit.truthy(UltRules.shockDelay("Heavy", 100) > UltRules.shockDelay("Heavy", 0))
end

return suite
