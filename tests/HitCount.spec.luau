--!strict

local HitCount = require("../src/shared/HitCount")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local ME = 101
local FOE = 202
local OTHER = 303

local function hit(who: number, by: number?, blocked: boolean?): any
	return { kind = "Hit", who = who, by = by, amount = 10, blocked = blocked == true }
end

-- `n` confirmed hits by the local fighter on FOE, `step` seconds apart from `from`; returns the last hit's time.
local function land(state: HitCount.State, n: number, from: number, step: number): number
	local at = from
	for index = 1, n do
		at = from + (index - 1) * step
		TestKit.truthy(HitCount.register(state, hit(FOE, ME), ME, at), "a confirmed hit counts")
	end
	return at
end

suite["one hit is not shown; the second shows the count as two digits"] = function()
	local state = HitCount.new()
	TestKit.falsy(HitCount.view(state, 0).visible, "nothing before any hit")
	land(state, 1, 0, 0)
	TestKit.falsy(HitCount.view(state, 0.1).visible, "one hit is not a combo")
	land(state, 1, 0.5, 0)
	local view = HitCount.view(state, 0.5)
	TestKit.truthy(view.visible, "two hits show")
	TestKit.equal(view.text, "02")
	TestKit.equal(view.tier, 1, "plain")
	TestKit.equal(view.fade, 0, "not fading while it runs")
end

suite["a blocked hit, another attacker's hit and a non-hit event do not count"] = function()
	local state = HitCount.new()
	land(state, 2, 0, 0.2)
	TestKit.falsy(HitCount.register(state, hit(FOE, ME, true), ME, 0.4), "blocked")
	TestKit.falsy(HitCount.register(state, hit(FOE, OTHER), ME, 0.5), "someone else's hit")
	TestKit.falsy(HitCount.register(state, hit(FOE, nil), ME, 0.6), "a hit with no attacker")
	TestKit.falsy(
		HitCount.register(state, { kind = "Swing", who = ME, stage = 1 } :: any, ME, 0.7),
		"a swing is not a hit"
	)
	TestKit.falsy(
		HitCount.register(state, { kind = "Cast", who = ME, ability = "Fireball" } :: any, ME, 0.8),
		"a cast is not a hit"
	)
	TestKit.equal(HitCount.view(state, 0.8).text, "02", "still two")
end

suite["malformed events and bad clocks change nothing"] = function()
	local state = HitCount.new()
	land(state, 2, 0, 0.2)
	TestKit.falsy(HitCount.register(state, nil :: any, ME, 0.3), "a nil event")
	local bad: { any } = {
		"Hit",
		42,
		{},
		{ kind = "Hit", by = ME, amount = 5, blocked = false },
		{ kind = "Hit", who = FOE, by = ME, amount = 5 },
		{ kind = "Hit", who = FOE, by = ME, amount = 5, blocked = "no" },
		{ kind = "Hit", who = 0 / 0, by = ME, amount = 5, blocked = false },
		{ kind = "Hit", who = math.huge, by = ME, amount = 5, blocked = false },
		{ kind = "Hit", who = FOE + 0.5, by = ME, amount = 5, blocked = false },
		{ kind = "Hit", who = FOE, by = ME, blocked = false },
		{ kind = "Hit", who = FOE, by = ME, amount = 0 / 0, blocked = false },
		{ kind = "Hit", who = FOE, by = ME, amount = math.huge, blocked = false },
		{ kind = "Hit", who = FOE, by = ME, amount = -3, blocked = false },
		{ kind = "Hit", who = FOE, by = ME, amount = 0, blocked = false },
	}
	for index = 1, #bad do
		TestKit.falsy(HitCount.register(state, bad[index], ME, 0.3), "malformed event " .. index)
	end
	TestKit.falsy(HitCount.register(state, hit(FOE, ME), ME, 0 / 0), "a NaN clock")
	TestKit.falsy(HitCount.register(state, hit(FOE, ME), ME, math.huge), "an infinite clock")
	TestKit.equal(state.count, 2, "nothing counted")
	TestKit.falsy(HitCount.view(state, 0 / 0).visible, "a NaN clock shows nothing")
	-- An unblocked hit on me with a NaN clock must not break the combo either.
	HitCount.register(state, hit(ME, FOE), ME, 0 / 0)
	TestKit.equal(HitCount.view(state, 0.4).fade, 0, "still running")
end

suite["a hit on a Studio dummy (a negative id) counts"] = function()
	local state = HitCount.new()
	TestKit.truthy(
		HitCount.register(
			state,
			{ kind = "Hit", who = -1, by = ME, amount = 8, blocked = false },
			ME,
			0
		),
		"a dummy's id is negative"
	)
	TestKit.equal(state.count, 1, "counted")
end

suite["the window drains over the gap, then the combo fades and hides"] = function()
	local state = HitCount.new()
	local last = land(state, 3, 0, 0.3)
	TestKit.equal(HitCount.view(state, last).window, 1, "full at the hit")
	local half = HitCount.view(state, last + HitCount.GAP / 2)
	TestKit.truthy(math.abs(half.window - 0.5) < 1e-9, "half way through the gap")
	TestKit.equal(half.fade, 0, "not fading yet")
	local fading = HitCount.view(state, last + HitCount.GAP + HitCount.FADE / 2)
	TestKit.truthy(fading.visible, "still shown while fading")
	TestKit.equal(fading.text, "03", "the last count stays while it fades")
	TestKit.equal(fading.window, 0, "no window left")
	TestKit.truthy(math.abs(fading.fade - 0.5) < 1e-9, "half faded")
	TestKit.falsy(
		HitCount.view(state, last + HitCount.GAP + HitCount.FADE + 1e-6).visible,
		"gone once faded"
	)
end

suite["a hit after the gap starts a new combo at one"] = function()
	local state = HitCount.new()
	local last = land(state, 4, 0, 0.3)
	land(state, 1, last + HitCount.GAP + 0.01, 0)
	TestKit.equal(state.count, 1, "a fresh combo")
	TestKit.falsy(HitCount.view(state, last + HitCount.GAP + 0.02).visible, "one hit hides it")
	-- Just inside the gap it keeps going.
	local again = HitCount.new()
	local at = land(again, 2, 0, HitCount.GAP - 0.01)
	TestKit.equal(again.count, 2, "inside the gap the combo goes on")
	TestKit.equal(HitCount.view(again, at).text, "02")
end

suite["an unblocked hit on the local fighter ends the combo; a blocked one does not"] = function()
	local state = HitCount.new()
	land(state, 3, 0, 0.2)
	TestKit.falsy(HitCount.register(state, hit(ME, FOE, true), ME, 0.5), "blocked: no count")
	TestKit.equal(HitCount.view(state, 0.5).fade, 0, "a blocked hit on me keeps the combo")
	HitCount.register(state, hit(ME, FOE), ME, 0.6)
	local view = HitCount.view(state, 0.6 + HitCount.FADE / 2)
	TestKit.truthy(view.visible and view.fade > 0, "fading from the hit on me")
	TestKit.falsy(HitCount.view(state, 0.6 + HitCount.FADE).visible, "gone after the fade")
	land(state, 1, 0.7, 0)
	TestKit.equal(state.count, 1, "the next hit starts over")
end

suite["finish ends a running combo once, and leaves an ended one alone"] = function()
	local state = HitCount.new()
	land(state, 5, 0, 0.2)
	HitCount.finish(state, 1)
	TestKit.equal(state.brokenAt, 1, "broken at the death")
	HitCount.finish(state, 1.2)
	TestKit.equal(state.brokenAt, 1, "a second finish does not restart the fade")
	local ended = HitCount.new()
	local last = land(ended, 2, 0, 0.1)
	HitCount.finish(ended, last + HitCount.GAP + 1)
	TestKit.equal(ended.brokenAt, nil, "an expired combo stays expired")
	HitCount.finish(ended, 0 / 0)
	TestKit.equal(ended.brokenAt, nil, "a NaN clock is ignored")
end

suite["tiers rise at 5 and 10 hits; the pop restarts on each hit"] = function()
	local state = HitCount.new()
	local tiers: { [number]: number } = {}
	for index = 1, 12 do
		local at = index * 0.1
		land(state, 1, at, 0)
		local view = HitCount.view(state, at)
		if index >= HitCount.MIN_SHOWN then
			TestKit.equal(view.pop, 0, "the pop starts at the hit")
		end
		tiers[index] = view.tier
	end
	TestKit.equal(tiers[4], 1, "4 hits plain")
	TestKit.equal(tiers[5], 2, "5 hits COMBO")
	TestKit.equal(tiers[9], 2, "9 hits COMBO")
	TestKit.equal(tiers[10], 3, "10 hits the stronger COMBO")
	TestKit.equal(tiers[12], 3)
	local settled = HitCount.view(state, 12 * 0.1 + HitCount.POP + 1e-9)
	TestKit.equal(settled.pop, 1, "settled a POP later")
end

suite["a hit flashes and tilts, and both settle by the end of the pop"] = function()
	local flash, tilt = HitCount.reaction(0)
	TestKit.equal(flash, 1, "brightest at the hit")
	TestKit.equal(tilt, 1, "leaning most at the hit")
	flash, tilt = HitCount.reaction(2 / 3)
	TestKit.equal(flash, 0, "the flash is brief")
	TestKit.truthy(tilt < 0 and tilt > -0.5, "a smaller swing back")
	for _, rest in { 1, 2, -0.1, 0 / 0 } do
		flash, tilt = HitCount.reaction(rest)
		TestKit.equal(flash, 0, "no flash at " .. tostring(rest))
		TestKit.equal(tilt, 0, "level at " .. tostring(rest))
	end
end

suite["a huge count is capped at 99 in the text, not in the count"] = function()
	local state = HitCount.new()
	land(state, 150, 0, 0.01)
	TestKit.equal(state.count, 150, "the count keeps going")
	TestKit.equal(HitCount.view(state, 1.49).text, "99", "the text stops at 99")
	TestKit.equal(HitCount.text(7), "07")
	TestKit.equal(HitCount.text(-3), "00", "never negative")
end

return suite
