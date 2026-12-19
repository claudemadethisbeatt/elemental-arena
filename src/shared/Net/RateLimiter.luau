--!strict
--[[
	Token-bucket rate limiter, one bucket per key (a player). Pure: the caller passes the time,
	so tests control the clock and the server passes os.clock().
	A bucket holds up to `burst` tokens and refills at `perSecond`. take() spends one token.
]]

export type RateLimiter = {
	take: (key: unknown, now: number) -> boolean,
	forget: (key: unknown) -> (),
}

local RateLimiter = {}

function RateLimiter.new(perSecond: number, burst: number): RateLimiter
	assert(perSecond > 0 and burst >= 1, "RateLimiter needs perSecond > 0 and burst >= 1")
	local buckets: { [unknown]: { tokens: number, at: number } } = {}

	local function take(key: unknown, now: number): boolean
		local bucket = buckets[key]
		if bucket == nil then
			bucket = { tokens = burst, at = now }
			buckets[key] = bucket
		end
		-- max(0, ...) so a clock that goes backwards never mints tokens.
		local elapsed = math.max(0, now - bucket.at)
		bucket.tokens = math.min(burst, bucket.tokens + elapsed * perSecond)
		bucket.at = now
		if bucket.tokens < 1 then
			return false
		end
		bucket.tokens -= 1
		return true
	end

	-- Call when a player leaves, so buckets never outlive their owner.
	local function forget(key: unknown)
		buckets[key] = nil
	end

	return { take = take, forget = forget }
end

return table.freeze(RateLimiter)
