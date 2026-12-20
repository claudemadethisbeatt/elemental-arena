--!strict
--[[
	The numbers behind combat feedback, pure: how long a hit flashes, how many sparks it throws, how long an
	effect travels, whether a status is still on. The client's Feedback controller only draws; every choice of
	size and timing is here so it can be tested and tuned in one place. All Provisional: nobody has played them.
]]

export type HitLook = {
	flashSeconds: number,
	sparks: number,
}

local FeedbackLook = {}

local function clamp(value: number, low: number, high: number): number
	return math.max(low, math.min(high, value))
end

-- A bigger hit flashes longer and throws more sparks; a blocked one is a small, short flash.
function FeedbackLook.hit(amount: number, blocked: boolean): HitLook
	local sparks = clamp(math.floor(4 + amount * 1.5), 4, 30)
	local flash = clamp(0.08 + amount * 0.01, 0.1, 0.25)
	if blocked then
		return { flashSeconds = flash * 0.6, sparks = math.max(3, sparks // 2) }
	end
	return { flashSeconds = flash, sparks = sparks }
end

-- How long an effect that leaves at `speed` studs per second is on screen over `range` studs.
function FeedbackLook.travelSeconds(range: number, speed: number): number
	assert(speed > 0, "speed must be positive")
	return math.max(0, range) / speed
end

-- Is a status whose `Until` attribute is `untilTime` still on at server time `serverNow`? nil is off.
function FeedbackLook.statusOn(untilTime: unknown, serverNow: number): boolean
	return type(untilTime) == "number" and untilTime > serverNow
end

return table.freeze(FeedbackLook)
