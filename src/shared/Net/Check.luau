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

-- Plain data a client may hand over to be stored: finite numbers, booleans, short strings and small tables of them, with
-- string keys or a plain list. Bounded in entries and depth, so nothing large or cyclic gets through.
function Check.isPlainData(value: unknown, maxEntries: number, maxDepth: number): boolean
	local left = maxEntries
	local function walk(item: unknown, depth: number): boolean
		if type(item) == "number" then
			return item == item and math.abs(item) < math.huge
		elseif type(item) == "string" then
			return #item <= 64
		elseif type(item) == "boolean" then
			return true
		elseif type(item) ~= "table" or depth <= 0 or getmetatable(item :: any) ~= nil then
			return false
		end
		for key, child in item :: { [unknown]: unknown } do
			left -= 1
			if left < 0 then
				return false
			end
			local okKey = (type(key) == "string" and #key <= 48)
				or (type(key) == "number" and key % 1 == 0 and key >= 1)
			if not okKey or not walk(child, depth - 1) then
				return false
			end
		end
		return true
	end
	return walk(value, maxDepth)
end

return table.freeze(Check)
