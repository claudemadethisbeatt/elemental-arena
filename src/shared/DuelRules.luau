--!strict
--[[
	One duel, pure: two fighters, best of three rounds, from the walk-in to the last bow. It owns no player and no part; it
	is told who fell, who left and what time it is, and answers with what has to happen (Server/DuelService does it).

	  Intro -> Fight -> RoundEnd -> Intro ... -> Victory -> Decision -> Over (or Intro again, for a rematch)

	Two who fall within `tradeMs` of each other both fell: nobody takes the round and it is fought again. A round that lasts
	longer than `suddenMs` closes in: the ring shrinks, and outside it a fighter burns.
]]

export type Timing = {
	introMs: number, -- the first walk-in, with its shot
	roundIntroMs: number, -- the shorter one before the next round
	roundEndMs: number,
	victoryMs: number,
	decisionMs: number,
	suddenMs: number,
	shrinkMs: number,
	tradeMs: number,
}
export type Phase = "Intro" | "Fight" | "RoundEnd" | "Victory" | "Decision" | "Over"
export type Duel = {
	a: number,
	b: number,
	wins: { [number]: number },
	phase: Phase,
	since: number, -- when this phase began, seconds
	endsAt: number, -- when it ends by itself; math.huge for a fight
	round: number,
	startedAt: number, -- the first bell
	down: { [number]: { at: number, how: string } },
	winner: number?, -- of the round, then of the duel
	how: string?, -- "ko", "ring" or "left"
	ready: { [number]: boolean },
}
export type Event =
	"begin" -- both to their marks, whole again
	| "fight"
	| "roundEnd"
	| "victory"
	| "decision"
	| "rematch"
	| "over"

local DuelRules = {}

DuelRules.NEEDED = 2
DuelRules.SMALLEST = 0.32 -- of the ring's radius, once it has closed

local function to(duel: Duel, phase: Phase, now: number, ms: number)
	duel.phase = phase
	duel.since = now
	duel.endsAt = now + ms / 1000
end

function DuelRules.new(a: number, b: number, timing: Timing, now: number): Duel
	local duel: Duel = {
		a = a,
		b = b,
		wins = { [a] = 0, [b] = 0 },
		phase = "Intro",
		since = now,
		endsAt = 0,
		round = 1,
		startedAt = now + timing.introMs / 1000,
		down = {},
		winner = nil,
		how = nil,
		ready = {},
	}
	to(duel, "Intro", now, timing.introMs)
	return duel
end

function DuelRules.other(duel: Duel, id: number): number
	return if id == duel.a then duel.b else duel.a
end

-- `id` is out of this round: knocked out, or over the edge. Counted once, and only while fighting. Returns whether it was
-- counted.
function DuelRules.fell(duel: Duel, id: number, how: string, now: number): boolean
	if duel.phase == "Fight" and (id == duel.a or id == duel.b) and duel.down[id] == nil then
		duel.down[id] = { at = now, how = how }
		return true
	end
	return false
end

-- `id` left the server or gave up: the other wins the duel, whatever the score.
function DuelRules.left(duel: Duel, id: number, now: number, timing: Timing): Event?
	if duel.phase == "Over" then
		return nil
	end
	if duel.phase == "Victory" or duel.phase == "Decision" then
		to(duel, "Over", now, 0)
		return "over"
	end
	duel.winner = DuelRules.other(duel, id)
	duel.how = "left"
	to(duel, "Victory", now, timing.victoryMs)
	return "victory"
end

-- Ask for another. Both have to.
function DuelRules.again(duel: Duel, id: number): boolean
	if duel.phase ~= "Decision" or (id ~= duel.a and id ~= duel.b) then
		return false
	end
	duel.ready[id] = true
	return true
end

local function decide(duel: Duel, now: number, timing: Timing): Event?
	local a, b = duel.down[duel.a], duel.down[duel.b]
	if not a and not b then
		return nil
	end
	local first = math.min(if a then a.at else math.huge, if b then b.at else math.huge)
	if now - first < timing.tradeMs / 1000 and not (a and b) then
		return nil -- the other may still fall with it
	end
	if a and b and math.abs(a.at - b.at) <= timing.tradeMs / 1000 then
		duel.winner, duel.how = nil, "trade"
	else
		local loser = if a and (not b or a.at < b.at) then duel.a else duel.b
		duel.winner = DuelRules.other(duel, loser)
		duel.how = (duel.down[loser] :: any).how
		duel.wins[duel.winner :: number] += 1
	end
	table.clear(duel.down)
	to(duel, "RoundEnd", now, timing.roundEndMs)
	return "roundEnd"
end

-- Bring the duel up to `now`. At most one event at a time: call again until it returns nil.
function DuelRules.step(duel: Duel, now: number, timing: Timing): Event?
	if duel.phase == "Fight" then
		return decide(duel, now, timing)
	end
	if duel.phase == "Decision" and duel.ready[duel.a] and duel.ready[duel.b] then
		duel.wins = { [duel.a] = 0, [duel.b] = 0 }
		duel.round = 1
		duel.winner, duel.how = nil, nil
		duel.ready = {}
		to(duel, "Intro", now, timing.introMs)
		duel.startedAt = duel.endsAt
		return "rematch"
	end
	if now < duel.endsAt or duel.phase == "Over" then
		return nil
	end
	if duel.phase == "Intro" then
		to(duel, "Fight", now, 0)
		duel.endsAt = math.huge
		return "fight"
	elseif duel.phase == "RoundEnd" then
		local winner = duel.winner
		if winner and duel.wins[winner] >= DuelRules.NEEDED then
			to(duel, "Victory", now, timing.victoryMs)
			return "victory"
		end
		duel.round += 1
		duel.winner, duel.how = nil, nil
		to(duel, "Intro", now, timing.roundIntroMs)
		return "begin"
	elseif duel.phase == "Victory" then
		if duel.how == "left" then
			to(duel, "Over", now, 0)
			return "over"
		end
		to(duel, "Decision", now, timing.decisionMs)
		return "decision"
	end
	to(duel, "Over", now, 0)
	return "over"
end

-- Has a body left the floor of a ring? `x`, `y`, `z`: the middle of the body from the middle of the floor. A fighter on
-- their feet has it some three studs up; one that is no higher than the floor itself is on the way down.
function DuelRules.isOffFloor(x: number, y: number, z: number, radius: number): boolean
	return y < 1 or x * x + z * z > (radius + 2) * (radius + 2)
end

-- How much of the ring is left, 1 down to SMALLEST.
function DuelRules.ring(duel: Duel, now: number, timing: Timing): number
	if duel.phase ~= "Fight" then
		return 1
	end
	local over = (now - duel.since) * 1000 - timing.suddenMs
	if over <= 0 then
		return 1
	end
	local gone = math.min(1, over / timing.shrinkMs)
	return 1 - (1 - DuelRules.SMALLEST) * gone
end

function DuelRules.isSudden(duel: Duel, now: number, timing: Timing): boolean
	return duel.phase == "Fight" and (now - duel.since) * 1000 > timing.suddenMs
end

return table.freeze(DuelRules)
