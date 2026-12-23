--!strict
--[[
	A fighter's pace, pure: which speed its state calls for, and the walk from the speed it has to that one. The server
	applies the result to WalkSpeed; clients see it replicate, and footsteps follow the body's real speed.
]]

local Config = require("./Config/Movement")

local Stride = {}

export type Config = Config.MovementConfig

-- The pace for a combat state. Only a fighter who is doing nothing else sprints.
function Stride.target(config: Config, state: string, sprinting: boolean): number
	if state == "Blocking" then
		return config.guard
	elseif sprinting and state == "Idle" then
		return config.sprint
	end
	return config.walk
end

-- One step of `seconds` from `pace` toward `target`: even, so crossing the whole gap between walk and sprint takes
-- rampMs, and it lands exactly.
function Stride.step(config: Config, pace: number, target: number, seconds: number): number
	local most = (config.sprint - config.walk) * 1000 / config.rampMs * seconds
	if math.abs(target - pace) <= most then
		return target
	end
	return pace + (if target > pace then most else -most)
end

-- Errors on a configuration that could not work.
function Stride.check(config: Config)
	assert(config.guard > 0 and config.guard < config.walk, "a guard must be slower than a walk")
	assert(config.sprint > config.walk, "a sprint must be faster than a walk")
	assert(config.rampMs > 0 and config.rampStepMs > 0, "the ramp must take time")
end

return table.freeze(Stride)
