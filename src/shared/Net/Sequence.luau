--!strict
--[[
	Per-player sequence gate for client requests. Pure: the caller passes the time, so tests control
	the clock and the server passes os.clock().

	A request is accepted when its seq is greater than the last accepted one. That drops duplicates,
	replays and anything that arrives late, in any order. The gate also guarantees a legitimate
	player is never locked out for good: a player whose counter fell behind (a bug, a restart of the
	client script) is accepted again after `resyncSeconds` with no accepted request, and the baseline
	restarts from that request. The worst case is therefore a bounded lockout.

	Accepting a seq only says the request is not a duplicate or stale. Whether the action may run
	is still decided against the fighter's state, so a replay accepted after a resync is the
	player's own old intent and no stronger than a fresh request (and still rate limited).
]]

export type Gate = {
	accept: (key: unknown, seq: number, now: number) -> boolean,
	forget: (key: unknown) -> (),
}

local Sequence = {}

local function isFinite(value: number): boolean
	return value == value and value ~= math.huge and value ~= -math.huge
end

function Sequence.new(resyncSeconds: number): Gate
	assert(isFinite(resyncSeconds) and resyncSeconds > 0, "Sequence needs resyncSeconds > 0")
	local states: { [unknown]: { last: number, at: number } } = {}

	local function accept(key: unknown, seq: number, now: number): boolean
		assert(isFinite(seq) and seq >= 0, "seq must be a finite number >= 0")
		assert(isFinite(now), "now must be a finite number")
		local state = states[key]
		if state == nil then
			states[key] = { last = seq, at = now }
			return true
		end
		-- A clock that goes backwards never opens a resync: elapsed is negative then.
		if seq > state.last or now - state.at >= resyncSeconds then
			state.last = seq
			state.at = math.max(state.at, now)
			return true
		end
		return false
	end

	-- Call when a player leaves, so state never outlives its owner.
	local function forget(key: unknown)
		states[key] = nil
	end

	return { accept = accept, forget = forget }
end

return table.freeze(Sequence)
