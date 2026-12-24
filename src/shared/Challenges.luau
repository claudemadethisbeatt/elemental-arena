--!strict
--[[
	Things to practise, pure: each is a short pattern in the stream of a fighter's own events. Each is worth XP once to each
	class, for good (Server/StatsService judges it): a first milestone of learning to fight, not work to come back to. An id
	is saved in profiles: never rename or reuse one.
]]

local Presentation = require("./Presentation")

export type Challenge = { id: string, name: string }
export type Progress = {
	done: { [string]: boolean },
	parries: number,
	chain: number, -- how far into dash, one to four, first ability
	chainAt: number,
	parriedAt: number,
	hits: number,
}

local Challenges = {}

Challenges.LIST = table.freeze({
	{ id = "Wall", name = "Parry three blows in a row" },
	{ id = "Chain", name = "Dash, all four strikes, first ability" },
	{ id = "Answer", name = "Parry, then land a blow within a second" },
	{ id = "Breaker", name = "Break a guard" },
	{ id = "Untouched", name = "Land eight blows without being hit" },
}) :: { Challenge }
Challenges.XP = 150

local CHAIN_GAP = 2.2 -- seconds between two links
local ANSWER = 1

function Challenges.new(): Progress
	return { done = {}, parries = 0, chain = 0, chainAt = 0, parriedAt = -math.huge, hits = 0 }
end

local function chain(progress: Progress, link: number, now: number): boolean
	if link == 1 then
		progress.chain, progress.chainAt = 1, now
	elseif progress.chain == link - 1 and now - progress.chainAt <= CHAIN_GAP then
		progress.chain, progress.chainAt = link, now
	elseif progress.chain ~= link then
		progress.chain = 0
	end
	return progress.chain == 6
end

-- Feed one event. Returns the place in LIST of a challenge that was completed just now, or nil.
function Challenges.feed(
	progress: Progress,
	event: Presentation.Event,
	me: number,
	now: number
): number?
	local finished: string? = nil
	if event.kind == "Dash" and event.who == me then
		chain(progress, 1, now)
	elseif event.kind == "Swing" and event.who == me then
		chain(progress, 1 + (event.stage :: number), now)
	elseif event.kind == "Cast" and event.who == me then
		if chain(progress, 6, now) then
			finished = "Chain"
		end
	elseif event.kind == "Hit" and event.by ~= nil then
		if event.who == me then
			if event.guard == "Parry" then
				progress.parries += 1
				progress.parriedAt = now
				if progress.parries >= 3 then
					finished = "Wall"
				end
			elseif (event.amount :: number) > 0 then
				progress.parries, progress.hits = 0, 0
			end
		elseif event.by == me then
			if event.guard == "Break" then
				finished = "Breaker"
			elseif (event.amount :: number) > 0 and not event.blocked then
				progress.hits += 1
				if now - progress.parriedAt <= ANSWER then
					finished = "Answer"
				elseif progress.hits >= 8 then
					finished = "Untouched"
				end
			end
		end
	end
	if finished and not progress.done[finished] then
		progress.done[finished] = true
		for i, challenge in Challenges.LIST do
			if challenge.id == finished then
				return i
			end
		end
	end
	return nil
end

return table.freeze(Challenges)
