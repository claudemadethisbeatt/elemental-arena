--!strict
--[[
	Remembers what was last written to each published attribute, so the writer can skip an unchanged
	one. A record belongs to whatever it describes (one combat entry) and goes with it; nothing here
	holds state of its own. nil means "cleared" and is told apart from "never written": the first
	publish always writes, even a nil.
]]

export type Record = { [string]: unknown }

local Published = {}

-- Stands for a cleared (nil) value, because a table cannot hold nil.
local CLEARED = table.freeze({})

function Published.new(): Record
	return {}
end

-- True when `value` is not what `name` last held. NaN counts as equal to itself, so a broken number
-- is written once, not on every call.
function Published.changed(record: Record, name: string, value: unknown): boolean
	local last = record[name]
	if last == nil then
		return true -- never written
	end
	if value == nil then
		return last ~= CLEARED
	end
	return last ~= value and not (value ~= value and last ~= last)
end

-- Called after the write, so a write that did not happen is tried again on the next publish.
function Published.remember(record: Record, name: string, value: unknown)
	record[name] = if value == nil then CLEARED else value
end

return Published
