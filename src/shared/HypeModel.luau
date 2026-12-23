--!strict
--[[
	How loud a crowd is, pure: 0 is a murmur, 1 is on its feet. Every client works it out from the same events, so nobody has
	to send it. Parries, finishers, comebacks and Awakenings lift it; time lets it down.
]]

export type Hype = { value: number, chain: number, lastBy: number? }

local HypeModel = {}

HypeModel.FALL_PER_SECOND = 0.07
local LIFT = table.freeze({
	parry = 0.22,
	guardBreak = 0.2,
	heavy = 0.12,
	hit = 0.035,
	awakened = 0.35,
	clash = 0.4,
	knockout = 1,
	comeback = 0.15, -- a blow landed by somebody with little health left
})

function HypeModel.new(): Hype
	return { value = 0, chain = 0, lastBy = nil }
end

function HypeModel.lift(hype: Hype, kind: string, by: number?)
	local amount = (LIFT :: any)[kind] or 0
	-- the same fighter again and again: a combo builds on itself, up to twice as much
	if by ~= nil and by == hype.lastBy then
		hype.chain = math.min(hype.chain + 1, 6)
	else
		hype.chain = 0
	end
	hype.lastBy = by
	hype.value = math.clamp(hype.value + amount * (1 + hype.chain / 6), 0, 1)
end

function HypeModel.step(hype: Hype, dt: number)
	hype.value = math.max(0, hype.value - HypeModel.FALL_PER_SECOND * dt)
end

return table.freeze(HypeModel)
