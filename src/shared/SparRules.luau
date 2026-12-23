--!strict
--[[
	A friendly bout inside a chalk ring, pure. Two stand in the ring, both say yes, three counts, and then whoever is knocked
	out or steps over the chalk has lost. Nothing is kept of it: no score, no XP. A third in the ring is only watching.
]]

export type Spar = {
	phase: "Open" | "Asked" | "Count" | "Fight" | "Done",
	a: number?,
	b: number?,
	yes: { [number]: boolean },
	since: number,
	winner: number?,
}

local SparRules = {}

SparRules.COUNT_MS = 2400
SparRules.DONE_MS = 3000

function SparRules.new(): Spar
	return { phase = "Open", a = nil, b = nil, yes = {}, since = 0, winner = nil }
end

local function reset(spar: Spar, now: number)
	spar.phase, spar.a, spar.b, spar.winner, spar.since = "Open", nil, nil, nil, now
	table.clear(spar.yes)
end

-- `inside` are the fighters standing in the ring, in a steady order. Returns whether anything changed.
function SparRules.step(spar: Spar, inside: { number }, now: number): boolean
	local function has(id: number?): boolean
		return id ~= nil and table.find(inside, id) ~= nil
	end
	if spar.phase == "Open" then
		if #inside >= 2 then
			spar.phase, spar.a, spar.b, spar.since = "Asked", inside[1], inside[2], now
			return true
		end
		return false
	end
	if spar.phase == "Asked" then
		if not (has(spar.a) and has(spar.b)) then
			reset(spar, now)
			return true
		end
		if spar.yes[spar.a :: number] and spar.yes[spar.b :: number] then
			spar.phase, spar.since = "Count", now
			return true
		end
		return false
	end
	if spar.phase == "Count" or spar.phase == "Fight" then
		local a, b = has(spar.a), has(spar.b)
		if spar.phase == "Count" and not (a and b) then
			reset(spar, now) -- walking off before the bell is no loss
			return true
		end
		if not a or not b then
			spar.winner = if a then spar.a elseif b then spar.b else nil
			spar.phase, spar.since = "Done", now
			return true
		end
		if spar.phase == "Count" and (now - spar.since) * 1000 >= SparRules.COUNT_MS then
			spar.phase, spar.since = "Fight", now
			return true
		end
		return false
	end
	if (now - spar.since) * 1000 >= SparRules.DONE_MS then
		reset(spar, now)
		return true
	end
	return false
end

-- Say yes. Only the two who were asked can.
function SparRules.accept(spar: Spar, id: number): boolean
	if spar.phase ~= "Asked" or (id ~= spar.a and id ~= spar.b) or spar.yes[id] then
		return false
	end
	spar.yes[id] = true
	return true
end

return table.freeze(SparRules)
