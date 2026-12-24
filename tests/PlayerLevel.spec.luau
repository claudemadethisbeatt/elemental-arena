--!strict
local PlayerLevel = require("../src/shared/PlayerLevel")
local TestKit = require("./TestKit")
local UltRules = require("../src/shared/UltRules")

local suite: TestKit.Suite = {}

local function holder(attrs: { [string]: any })
	return {
		GetAttribute = function(_self: any, name: string): any
			return attrs[name]
		end,
		SetAttribute = function(_self: any, name: string, value: any)
			attrs[name] = value
		end,
	}
end

suite["PlayerLevel wins, then Level, then 1"] = function()
	TestKit.equal(PlayerLevel.fromValues(120, 30), 120, "PlayerLevel first")
	TestKit.equal(PlayerLevel.fromValues(nil, 250), 250, "falls back to Level")
	TestKit.equal(PlayerLevel.fromValues(nil, nil), 1, "defaults to 1")
	TestKit.equal(PlayerLevel.fromValues("x", 77), 77, "a bad PlayerLevel is skipped")
	TestKit.equal(PlayerLevel.fromValues(0 / 0, math.huge), 1, "NaN and infinity never count")
	TestKit.equal(PlayerLevel.fromValues(nil, 9999), 1000, "clamped to the maximum")
	TestKit.equal(PlayerLevel.fromValues(nil, -9), 1, "never below 1")
	TestKit.equal(PlayerLevel.fromValues(12.9, nil), 12, "floored")
end

suite["the Studio test case: only Level = 250 is set"] = function()
	-- this is exactly what a test that sets Player:SetAttribute("Level", 250) produced before
	local player = holder({ Level = 250 })
	TestKit.equal(PlayerLevel.get(player), 250)
	TestKit.truthy(PlayerLevel.isPublished(player), "counts as a published level")
	TestKit.equal(PlayerLevel.get(holder({})), 1, "nothing set is level 1")
	TestKit.falsy(PlayerLevel.isPublished(holder({})))
	TestKit.equal(PlayerLevel.get(nil), 1)
end

suite["set writes both attributes with the clamped level"] = function()
	local attrs: { [string]: any } = {}
	local h = holder(attrs)
	TestKit.equal(PlayerLevel.set(h, 100), 100)
	TestKit.equal(attrs.PlayerLevel, 100)
	TestKit.equal(attrs.Level, 100)
	TestKit.equal(PlayerLevel.set(h, 9999), 1000, "/lvl 9999 lands on the max")
	TestKit.equal(attrs.PlayerLevel, 1000)
	TestKit.equal(attrs.Level, 1000)
	TestKit.equal(PlayerLevel.get(h), 1000)
	TestKit.equal(PlayerLevel.set(h, "junk"), 1)
end

suite["level 250 plus a Heavy ult always plans the crimson Domain"] = function()
	for _, h in
		{
			holder({ Level = 250 }),
			holder({ PlayerLevel = 250 }),
			holder({ PlayerLevel = 250, Level = 3 }),
			holder({ PlayerLevel = 9000 }),
		}
	do
		local plan = UltRules.plan("Heavy", PlayerLevel.get(h))
		TestKit.equal(plan.tier, "Domain")
		TestKit.equal(plan.radius, 300, "300-stud domain")
		TestKit.equal(plan.strength, 1)
		TestKit.truthy(plan.duration >= 16, "domain lasts at least 16 s")
		TestKit.truthy(plan.shake > 1.3, "deep rumble")
	end
end

suite["level 100-249 plans sky only, 1-99 local, light never domains"] = function()
	for _, level in { 100, 101, 180, 249 } do
		TestKit.equal(UltRules.plan("Heavy", level).tier, "Sky", "level " .. level)
	end
	for _, level in { 1, 2, 50, 99 } do
		TestKit.equal(UltRules.plan("Heavy", level).tier, "Local", "level " .. level)
	end
	TestKit.equal(UltRules.plan("Heavy", nil).tier, "Local", "no level is level 1")
	TestKit.equal(UltRules.plan("Light", 250).tier, "Sky")
	TestKit.truthy(UltRules.plan("Light", 250).strength < 0.5)
end

return suite
