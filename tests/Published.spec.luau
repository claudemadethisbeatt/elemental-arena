--!strict
local Published = require("../src/shared/Published")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local function written(record: Published.Record, name: string, value: unknown): boolean
	local changed = Published.changed(record, name, value)
	if changed then
		Published.remember(record, name, value)
	end
	return changed
end

suite["the first publish always writes"] = function()
	local r = Published.new()
	TestKit.truthy(written(r, "CombatHealth", 100), "first number")
	TestKit.truthy(written(r, "CombatState", "Idle"), "first string")
end

suite["the same value again is not written"] = function()
	local r = Published.new()
	written(r, "CombatHealth", 100)
	TestKit.falsy(written(r, "CombatHealth", 100), "unchanged number")
	written(r, "CombatState", "Idle")
	TestKit.falsy(written(r, "CombatState", "Idle"), "unchanged string")
end

suite["a different value is written, then not again"] = function()
	local r = Published.new()
	written(r, "CombatHealth", 100)
	TestKit.truthy(written(r, "CombatHealth", 94), "changed")
	TestKit.falsy(written(r, "CombatHealth", 94), "repeat of the new value")
	TestKit.truthy(written(r, "CombatHealth", 100), "back to the old value")
end

suite["a cleared value is written once and told apart from never written"] = function()
	local r = Published.new()
	TestKit.truthy(written(r, "CombatDashDirection", nil), "first nil")
	TestKit.falsy(written(r, "CombatDashDirection", nil), "nil again")
	TestKit.truthy(written(r, "CombatDashDirection", 1), "a value after nil")
	TestKit.truthy(written(r, "CombatDashDirection", nil), "cleared after a value")
	TestKit.falsy(written(r, "CombatDashDirection", nil), "cleared again")
end

suite["a value and a table are never equal to the cleared marker"] = function()
	local r = Published.new()
	written(r, "x", nil)
	TestKit.truthy(written(r, "x", {}), "a new table is a change")
end

suite["names are independent"] = function()
	local r = Published.new()
	written(r, "A", 1)
	TestKit.truthy(written(r, "B", 1), "B is new")
	TestKit.falsy(written(r, "A", 1), "A unchanged")
end

suite["NaN is written once, infinity compares as a number"] = function()
	local r = Published.new()
	TestKit.truthy(written(r, "n", 0 / 0), "first NaN")
	TestKit.falsy(written(r, "n", 0 / 0), "NaN again")
	TestKit.truthy(written(r, "n", 5), "NaN to a number")
	TestKit.truthy(written(r, "i", math.huge), "first infinity")
	TestKit.falsy(written(r, "i", math.huge), "infinity again")
	TestKit.truthy(written(r, "i", -math.huge), "other infinity")
end

suite["a write that was not remembered is tried again"] = function()
	local r = Published.new()
	TestKit.truthy(Published.changed(r, "h", 100), "first")
	TestKit.truthy(Published.changed(r, "h", 100), "still changed: never remembered")
end

suite["records do not share state"] = function()
	local a, b = Published.new(), Published.new()
	written(a, "h", 100)
	TestKit.truthy(written(b, "h", 100), "a new life writes everything")
end

return suite
