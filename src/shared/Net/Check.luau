--!strict
--[[
	Small checks for validating untrusted client payloads. Pure.
	Every check returns false (never errors) for any input, including nil, NaN, huge numbers,
	userdata and tables with metatables, because a client can send any of those.
]]

local Check = {}

function Check.isInteger(value: unknown, min: number, max: number): boolean
	return type(value) == "number"
		and value == value
		and value % 1 == 0
		and value >= min
		and value <= max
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
