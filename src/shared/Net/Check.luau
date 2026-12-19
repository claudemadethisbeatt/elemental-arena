--!strict
--[[
	Small checks for validating untrusted client payloads. Pure.
	They run on the value the server receives AFTER Roblox deserializes it (metatables are already
	stripped, and mixed or non-string table keys may already be converted or dropped). They still
	reject metatables, mixed tables, NaN, infinity and wrong types defensively, and never error.
]]

local Check = {}

function Check.isInteger(value: unknown, min: number, max: number): boolean
	return type(value) == "number"
		and value == value
		and value % 1 == 0
		and value >= min
		and value <= max
end

-- A finite number (not NaN, not infinite) from min to max.
function Check.isNumber(value: unknown, min: number, max: number): boolean
	return type(value) == "number" and value == value and value >= min and value <= max
end

function Check.isOneOf(value: unknown, allowed: { [string]: boolean }): boolean
	return type(value) == "string" and allowed[value] == true
end

-- A plain table with only the listed string keys (all optional). Rejects metatables,
-- array parts, non-string keys and unknown keys.
function Check.hasOnlyKeys(value: unknown, keys: { [string]: boolean }): boolean
	if type(value) ~= "table" or getmetatable(value :: any) ~= nil then
		return false
	end
	for key in value :: { [unknown]: unknown } do
		if type(key) ~= "string" or keys[key] ~= true then
			return false
		end
	end
	return true
end

return table.freeze(Check)
