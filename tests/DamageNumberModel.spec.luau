--!strict

local DamageNumberModel = require("../src/client/Hud/DamageNumberModel")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local ME = 101
local FOE = 202
local OTHER = 303

local function hit(who: number, by: number?, amount: number, blocked: boolean?): any
	return { kind = "Hit", who = who, by = by, amount = amount, blocked = blocked == true }
end

suite["only hits the local fighter dealt or took get a number, in their tone"] = function()
	local dealt = DamageNumberModel.label(hit(FOE, ME, 12.4), ME)
	TestKit.truthy(dealt ~= nil, "dealt")
	TestKit.equal((dealt :: any).text, "12", "a whole number")
	TestKit.equal((dealt :: any).tone, "dealt")
	TestKit.equal((dealt :: any).who, FOE, "over the one hit")
	local taken = DamageNumberModel.label(hit(ME, FOE, 7.6), ME)
	TestKit.equal((taken :: any).text, "8")
	TestKit.equal((taken :: any).tone, "taken")
	TestKit.equal((taken :: any).who, ME)
	TestKit.equal((DamageNumberModel.label(hit(ME, ME, 5), ME) :: any).tone, "taken", "own hit")
	TestKit.equal(DamageNumberModel.label(hit(FOE, OTHER, 30), ME), nil, "someone else's fight")
	TestKit.equal(DamageNumberModel.label(hit(FOE, nil, 30), ME), nil, "no attacker, not me")
end

suite["dealt damage from BIG_HIT (after rounding) is big; damage taken never is"] = function()
	local function tone(who: number, by: number, amount: number): string
		return (DamageNumberModel.label(hit(who, by, amount), ME) :: any).tone
	end
	TestKit.equal(DamageNumberModel.BIG_HIT, 25)
	TestKit.equal(tone(FOE, ME, 25), "big", "at the line")
	TestKit.equal(tone(FOE, ME, 24.6), "big", "rounds up to the line")
	TestKit.equal(tone(FOE, ME, 24.4), "dealt", "rounds down below it")
	TestKit.equal(tone(FOE, ME, 80), "big")
	TestKit.equal(tone(ME, FOE, 80), "taken", "a big hit taken")
	TestKit.equal(tone(ME, ME, 80), "taken", "a big hit of their own")
end

suite["a blocked hit says BLOCK either way; a hit of nothing says nothing"] = function()
	local mine = DamageNumberModel.label(hit(FOE, ME, 0, true), ME)
	TestKit.equal((mine :: any).text, "B L O C K")
	TestKit.equal((mine :: any).tone, "block")
	TestKit.equal((DamageNumberModel.label(hit(ME, FOE, 2, true), ME) :: any).tone, "block")
	TestKit.equal(
		(DamageNumberModel.label(hit(FOE, ME, 40, true), ME) :: any).tone,
		"block",
		"big but blocked"
	)
	TestKit.equal(DamageNumberModel.label(hit(FOE, ME, 0), ME), nil, "zero")
	TestKit.equal(DamageNumberModel.label(hit(FOE, ME, 0.4), ME), nil, "rounds to zero")
	TestKit.equal(DamageNumberModel.label(hit(FOE, ME, -5), ME), nil, "negative")
end

suite["malformed events get no number"] = function()
	local bad: { any } = {
		"Hit",
		{},
		{ kind = "Swing", who = ME, stage = 1 },
		{ kind = "Hit", by = ME, amount = 5, blocked = false },
		{ kind = "Hit", who = FOE, by = ME, amount = 5 },
		{ kind = "Hit", who = FOE, by = ME, amount = 0 / 0, blocked = false },
		{ kind = "Hit", who = FOE, by = ME, amount = math.huge, blocked = false },
		{ kind = "Hit", who = FOE, by = ME, amount = "9", blocked = false },
		{ kind = "Hit", who = 0 / 0, by = ME, amount = 5, blocked = false },
	}
	TestKit.equal(DamageNumberModel.label(nil :: any, ME), nil, "nil")
	for index, event in bad do
		TestKit.equal(DamageNumberModel.label(event, ME), nil, "malformed " .. index)
	end
end

suite["slots go round the pool, oldest first"] = function()
	local state = DamageNumberModel.new()
	local seen: { number } = {}
	for index = 1, DamageNumberModel.POOL + 2 do
		-- A second apart, so the rate bound never bites.
		seen[index] = DamageNumberModel.admit(state, index) :: number
	end
	for index = 1, DamageNumberModel.POOL do
		TestKit.equal(seen[index], index, "slot " .. index)
	end
	TestKit.equal(seen[DamageNumberModel.POOL + 1], 1, "the oldest is reused first")
	TestKit.equal(seen[DamageNumberModel.POOL + 2], 2)
end

suite["at most PER_SECOND numbers start in any one second"] = function()
	local state = DamageNumberModel.new()
	for index = 1, DamageNumberModel.PER_SECOND do
		TestKit.truthy(
			DamageNumberModel.admit(state, 10 + index * 0.01) ~= nil,
			"admitted " .. index
		)
	end
	TestKit.equal(DamageNumberModel.admit(state, 10.5), nil, "one too many in the second")
	TestKit.equal(DamageNumberModel.admit(state, 10.99), nil, "still inside the second")
	TestKit.truthy(DamageNumberModel.admit(state, 11.02) ~= nil, "the first one left the window")
	TestKit.truthy(#state.recent <= DamageNumberModel.PER_SECOND, "the window stays bounded")
	TestKit.equal(DamageNumberModel.admit(state, 0 / 0), nil, "a NaN clock admits nothing")
end

suite["a number rises, fades and ends within its life"] = function()
	local start = DamageNumberModel.motion(0)
	TestKit.truthy(start.alive, "alive at the start")
	TestKit.equal(start.rise, 0)
	TestKit.equal(start.fade, 0)
	TestKit.equal(start.pop, 0)
	local early = DamageNumberModel.motion(DamageNumberModel.LIFE * 0.3)
	TestKit.equal(early.fade, 0, "solid early on")
	TestKit.equal(early.pop, 1, "the pop is over")
	local late = DamageNumberModel.motion(DamageNumberModel.LIFE * 0.9)
	TestKit.truthy(late.fade > 0.5 and late.fade < 1, "fading late")
	TestKit.truthy(late.rise > early.rise, "still rising")
	TestKit.falsy(DamageNumberModel.motion(DamageNumberModel.LIFE).alive, "over at its life")
	TestKit.falsy(DamageNumberModel.motion(-0.1).alive, "not before it starts")
	TestKit.falsy(DamageNumberModel.motion(0 / 0).alive, "NaN")
end

return suite
