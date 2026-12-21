--!strict
-- Network contract, payload validation and rate limiting: the server's first line of defense.

local Contract = require("../src/shared/Net/Contract")
local RateLimiter = require("../src/shared/Net/RateLimiter")
local TestKit = require("./TestKit")

local suite: TestKit.Suite = {}

local validate = assert(Contract.remotes.ActionRequest.validate, "ActionRequest has no validator")

suite["every remote's name matches its key"] = function()
	for key, remote in Contract.remotes do
		TestKit.equal(remote.name, key, "remote name")
	end
end

suite["every client-to-server remote has a validator and a rate limit"] = function()
	for key, remote in Contract.remotes do
		if remote.direction == "ClientToServer" then
			TestKit.truthy(remote.validate ~= nil, key .. " has no validator")
			TestKit.truthy((remote.perSecond or 0) > 0, key .. " has no perSecond")
			TestKit.truthy((remote.burst or 0) >= 1, key .. " has no burst")
		end
	end
end

suite["remote names follow the naming rule, and a server-to-client remote takes no requests"] = function()
	for key, remote in Contract.remotes do
		if remote.direction == "ClientToServer" then
			TestKit.truthy(key:match("Request$") ~= nil, key .. " should end in Request")
		else
			TestKit.truthy(
				key:match("Changed$") ~= nil or key:match("Happened$") ~= nil,
				key .. " should end in Changed or Happened"
			)
			TestKit.truthy(
				remote.validate == nil and remote.perSecond == nil,
				key .. " is server-sent"
			)
		end
	end
end

suite["ActionRequest accepts every known action"] = function()
	for action in Contract.ACTIONS do
		local request: { [string]: unknown } = { action = action, seq = 0 }
		if action == "Ability" then
			request.slot = 1 -- an Ability always names its slot
		end
		TestKit.truthy(validate(request), action .. " rejected")
	end
	TestKit.truthy(validate({ action = "Dash", seq = 2147483647 }), "max seq rejected")
end

suite["ActionRequest rejects malformed payloads"] = function()
	local bad: { [string]: unknown } = {
		number = 5,
		string = "LightAttack",
		empty = {},
		unknownAction = { action = "DealDamage", seq = 1 },
		wrongCase = { action = "lightattack", seq = 1 },
		missingSeq = { action = "Dash" },
		negativeSeq = { action = "Dash", seq = -1 },
		fractionalSeq = { action = "Dash", seq = 1.5 },
		nanSeq = { action = "Dash", seq = 0 / 0 },
		infiniteSeq = { action = "Dash", seq = math.huge },
		hugeSeq = { action = "Dash", seq = 2 ^ 53 },
		stringSeq = { action = "Dash", seq = "1" },
		extraKey = { action = "Dash", seq = 1, damage = 9999 },
		chargeWithAim = { action = "ChargeStart", seq = 1, dx = 0, dz = 1 },
		chargeWithSlot = { action = "ChargeStart", seq = 1, slot = 1 },
		chargeEndWithSlot = { action = "ChargeEnd", seq = 1, slot = 1 },
		arrayPart = { [1] = "Dash", action = "Dash", seq = 1 },
		withMetatable = setmetatable({ action = "Dash", seq = 1 }, {}),
	}
	for name, payload in bad do
		TestKit.falsy(validate(payload), "accepted " .. name)
	end
	TestKit.falsy(validate(nil), "accepted nil")
end

suite["a Dash may carry its aim, as a pair of numbers from -1 to 1"] = function()
	TestKit.truthy(validate({ action = "Dash", seq = 1, dx = 0.5, dz = -1 }), "aim")
	TestKit.truthy(validate({ action = "Dash", seq = 1, dx = 0, dz = 0 }), "zero aim")
	TestKit.truthy(validate({ action = "Dash", seq = 1, dx = -1, dz = 1 }), "the corners")
	TestKit.truthy(validate({ action = "Dash", seq = 1 }), "no aim")
end

suite["an Ability names its slot, 1 to MAX_SLOT, and may carry an aim"] = function()
	TestKit.truthy(validate({ action = "Ability", seq = 1, slot = 1 }), "slot 1")
	TestKit.truthy(validate({ action = "Ability", seq = 1, slot = Contract.MAX_SLOT }), "last slot")
	TestKit.truthy(validate({ action = "Ability", seq = 1, slot = 2, dx = 0.5, dz = -1 }), "aimed")
	TestKit.truthy(validate({ action = "Ability", seq = 1, slot = 1, dx = 0, dz = 0 }), "zero aim")
end

suite["a slot is rejected unless it is an Ability's integer in range"] = function()
	local bad: { [string]: unknown } = {
		noSlot = { action = "Ability", seq = 1 },
		noSlotWithAim = { action = "Ability", seq = 1, dx = 0, dz = 1 },
		zero = { action = "Ability", seq = 1, slot = 0 },
		negative = { action = "Ability", seq = 1, slot = -1 },
		past = { action = "Ability", seq = 1, slot = Contract.MAX_SLOT + 1 },
		fractional = { action = "Ability", seq = 1, slot = 1.5 },
		nan = { action = "Ability", seq = 1, slot = 0 / 0 },
		infinite = { action = "Ability", seq = 1, slot = math.huge },
		string = { action = "Ability", seq = 1, slot = "1" },
		bool = { action = "Ability", seq = 1, slot = true },
		table = { action = "Ability", seq = 1, slot = { 1 } },
		onDash = { action = "Dash", seq = 1, slot = 1 },
		onAttack = { action = "LightAttack", seq = 1, slot = 1 },
		onBlockStart = { action = "BlockStart", seq = 1, slot = 1 },
		onBlockEnd = { action = "BlockEnd", seq = 1, slot = 1 },
		onAwaken = { action = "Awaken", seq = 1, slot = 1 },
		onDashWithNil = { action = "Dash", seq = 1, slot = 0 },
		aimHalf = { action = "Ability", seq = 1, slot = 1, dx = 0.5 },
		aimTooBig = { action = "Ability", seq = 1, slot = 1, dx = 2, dz = 0 },
		aimNaN = { action = "Ability", seq = 1, slot = 1, dx = 0 / 0, dz = 0 },
		extraKey = { action = "Ability", seq = 1, slot = 1, damage = 5 },
	}
	for name, payload in bad do
		TestKit.falsy(validate(payload), "accepted " .. name)
	end
end

suite["an aim is rejected unless it is a pair on a Dash and in range"] = function()
	local bad: { [string]: unknown } = {
		onlyDx = { action = "Dash", seq = 1, dx = 0.5 },
		onlyDz = { action = "Dash", seq = 1, dz = 0.5 },
		onAttack = { action = "LightAttack", seq = 1, dx = 0, dz = 1 },
		onAbility = { action = "Ability", seq = 1, dx = 0, dz = 1 },
		onBlockStart = { action = "BlockStart", seq = 1, dx = 0, dz = 1 },
		onBlockEnd = { action = "BlockEnd", seq = 1, dx = 0, dz = 1 },
		onAwaken = { action = "Awaken", seq = 1, dx = 0, dz = 1 },
		tooBig = { action = "Dash", seq = 1, dx = 1.01, dz = 0 },
		tooSmall = { action = "Dash", seq = 1, dx = 0, dz = -1.01 },
		huge = { action = "Dash", seq = 1, dx = 1e300, dz = 0 },
		nan = { action = "Dash", seq = 1, dx = 0 / 0, dz = 0 },
		nanDz = { action = "Dash", seq = 1, dx = 0, dz = 0 / 0 },
		infinite = { action = "Dash", seq = 1, dx = math.huge, dz = 0 },
		negativeInfinite = { action = "Dash", seq = 1, dx = 0, dz = -math.huge },
		stringAim = { action = "Dash", seq = 1, dx = "0", dz = 0 },
		tableAim = { action = "Dash", seq = 1, dx = { 0 }, dz = 0 },
		boolAim = { action = "Dash", seq = 1, dx = true, dz = 0 },
		vectorAim = { action = "Dash", seq = 1, dx = vector.create(0, 0, 0), dz = 0 },
		extraKey = { action = "Dash", seq = 1, dx = 0, dz = 0, dy = 1 },
		distance = { action = "Dash", seq = 1, distance = 99 },
	}
	for name, payload in bad do
		TestKit.falsy(validate(payload), "accepted " .. name)
	end
end

suite["rate limiter allows a burst, then refills over time"] = function()
	local limiter = RateLimiter.new(10, 3)
	for i = 1, 3 do
		TestKit.truthy(limiter.take("p", 0), "burst request " .. i)
	end
	TestKit.falsy(limiter.take("p", 0), "4th request in the same instant")
	TestKit.truthy(limiter.take("p", 0.1), "one token after 0.1 s at 10/s")
	TestKit.falsy(limiter.take("p", 0.1), "only one token refilled")
end

suite["rate limiter never exceeds its burst after idling"] = function()
	local limiter = RateLimiter.new(10, 3)
	limiter.take("p", 0)
	local allowed = 0
	for _ = 1, 10 do
		if limiter.take("p", 1000) then
			allowed += 1
		end
	end
	TestKit.equal(allowed, 3, "requests allowed after a long idle")
end

suite["rate limiter keeps players apart and ignores a clock going backwards"] = function()
	local limiter = RateLimiter.new(1, 1)
	TestKit.truthy(limiter.take("a", 10), "a first")
	TestKit.truthy(limiter.take("b", 10), "b is not limited by a")
	TestKit.falsy(limiter.take("a", 5), "backwards clock minted a token")
	TestKit.falsy(limiter.take("a", 6), "refilled before the clock passed its latest time")
	TestKit.truthy(limiter.take("a", 11), "refills once the clock passes its latest time")
end

suite["forget resets a player's bucket"] = function()
	local limiter = RateLimiter.new(1, 1)
	limiter.take("p", 0)
	TestKit.falsy(limiter.take("p", 0), "limited before forget")
	limiter.forget("p")
	TestKit.truthy(limiter.take("p", 0), "fresh bucket after forget")
end

return suite
