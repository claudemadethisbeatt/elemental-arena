--!strict
--[[
	Milliseconds. New timings are written in ms (Config/Timings, or a config table's own `...Ms` field) and turned
	into the seconds Roblox takes here, at the moment they are used: `task.wait(Ms.seconds(Timings.warpFadeMs))`.
	tests/Timings.spec refuses a bare number of seconds in the modules that follow this rule.
]]

local Ms = {}

function Ms.seconds(ms: number): number
	return ms / 1000
end

function Ms.from(seconds: number): number
	return seconds * 1000
end

return table.freeze(Ms)
