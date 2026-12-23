--!strict
local AbilityRules = require("../src/shared/AbilityRules")
local Contract = require("../src/shared/Net/Contract")
local TestKit = require("./TestKit")
local UltRules = require("../src/shared/UltRules")

local suite: TestKit.Suite = {}

local validate = assert(Contract.remotes.ActionRequest.validate, "ActionRequest has no validator")

suite["the three abilities keep Developer 1's names and slot order"] = function()
	TestKit.equal(AbilityRules.SPECS[1].name, "Ignition Fist")
	TestKit.equal(AbilityRules.SPECS[2].name, "Crimson Rush")
	TestKit.equal(AbilityRules.SPECS[3].name, "Infernal Roar")
	TestKit.equal(#AbilityRules.SPECS, AbilityRules.MAX_SLOT)
end

suite["only slots 1-3 resolve, and junk slots never do"] = function()
	TestKit.truthy(AbilityRules.spec(1) ~= nil and AbilityRules.spec(3) ~= nil, "valid slots")
	for _, bad in { 0, 4, -1, 1.5, 0 / 0, "1", true } do
		TestKit.equal(AbilityRules.spec(bad), nil, "slot " .. tostring(bad))
	end
	TestKit.equal(AbilityRules.spec(nil), nil)
end

suite["only the Roar shocks its victims into a stance; the fist and the rush knock back"] = function()
	TestKit.falsy(AbilityRules.SPECS[1].shocks, "Ignition Fist")
	TestKit.falsy(AbilityRules.SPECS[2].shocks, "Crimson Rush")
	TestKit.truthy(AbilityRules.SPECS[3].shocks, "Infernal Roar")
	TestKit.truthy(
		AbilityRules.SPECS[3].reach > AbilityRules.SPECS[1].reach * 2,
		"the Roar is the mid-range move"
	)
	TestKit.truthy(
		AbilityRules.SPECS[1].knockback > 0 and AbilityRules.SPECS[2].knockback > 0,
		"melee moves push"
	)
end

suite["showcase scale starts at Lv250 or when awakened, and only grows reach and damage"] = function()
	TestKit.falsy(AbilityRules.isShowcase(249, false))
	TestKit.truthy(AbilityRules.isShowcase(250, false))
	TestKit.truthy(AbilityRules.isShowcase(1, true), "awakened at any level")
	TestKit.falsy(AbilityRules.isShowcase("junk", false))
	local roar = AbilityRules.SPECS[3]
	TestKit.truthy(AbilityRules.reach(roar, true) > AbilityRules.reach(roar, false))
	TestKit.truthy(AbilityRules.damage(roar, 100, true) > AbilityRules.damage(roar, 100, false))
	TestKit.truthy(
		AbilityRules.damage(roar, 250, false) > AbilityRules.damage(roar, 1, false),
		"level helps"
	)
	TestKit.equal(
		AbilityRules.damage(roar, 0 / 0, false),
		roar.damage,
		"NaN level reads as level 1"
	)
end

suite["ActionRequest accepts a slot only on Ability and only 1-3"] = function()
	TestKit.truthy(validate({ action = "Ability", seq = 1, slot = 1 }))
	TestKit.truthy(validate({ action = "Ability", seq = 1, slot = 3 }))
	TestKit.truthy(validate({ action = "LightAttack", seq = 1 }), "no slot is still fine")
	TestKit.falsy(validate({ action = "Ability", seq = 1, slot = 0 }), "slot 0")
	TestKit.falsy(validate({ action = "Ability", seq = 1, slot = 4 }), "slot 4")
	TestKit.falsy(validate({ action = "Ability", seq = 1, slot = 1.5 }), "fractional slot")
	TestKit.falsy(validate({ action = "Ability", seq = 1, slot = "2" }), "string slot")
	TestKit.falsy(validate({ action = "LightAttack", seq = 1, slot = 2 }), "slot on a non-ability")
	TestKit.falsy(validate({ action = "Ability", seq = 1, slot = 1, extra = true }), "unknown key")
end

suite["the awakened window is a sensible length shared by the HUD and the overlay"] = function()
	TestKit.truthy(UltRules.AWAKENED_SECONDS >= 5 and UltRules.AWAKENED_SECONDS <= 60)
end

return suite
