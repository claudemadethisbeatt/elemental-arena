--!strict
--[[
	What fighting is worth, pure. XP opens looks and titles and nothing else, but it still must not be farmed: beating the
	same player again within WINDOW is worth half as much each time, down to nothing.
]]

export type Ledger = { [number]: { times: number, lastAt: number } }

local XpRules = {}

XpRules.KO = 40
XpRules.DUEL_WIN = 240
XpRules.DUEL_LOSS = 90 -- for playing it out
local WINDOW = 900 -- seconds

function XpRules.new(): Ledger
	return {}
end

function XpRules.reward(ledger: Ledger, foe: number, base: number, now: number): number
	local entry = ledger[foe]
	if entry == nil or now - entry.lastAt > WINDOW then
		entry = { times = 0, lastAt = now }
		ledger[foe] = entry
	end
	local amount = math.floor(base / 2 ^ entry.times)
	entry.times += 1
	entry.lastAt = now
	return if amount < base / 16 then 0 else amount
end

return table.freeze(XpRules)
