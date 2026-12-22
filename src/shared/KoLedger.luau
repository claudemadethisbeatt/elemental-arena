--!strict
--[[
	What the last seconds of a fight were, pure: every landed blow and parry of the last `windowMs`, and from them the
	card shown after a knockout (parries landed, the biggest hit, the move that ended it). Server/KoService feeds it from
	Combat's own events, so the card can only say what the server decided.
]]

local AbilitiesConfig = require("./Config/Abilities")

export type Blow = {
	at: number, -- seconds, any one clock
	who: number, -- the fighter it landed on
	by: number?, -- nil: damage over time, a fall
	ability: string?,
	amount: number,
	parried: boolean, -- `who` parried it
}
export type Side = { parries: number, biggest: number, biggestMove: string? }
export type Ledger = { blows: { Blow } }

local KoLedger = {}

local MOST = 160 -- entries kept whatever the clock says, so a long brawl cannot grow it

function KoLedger.new(): Ledger
	return { blows = {} }
end

local function prune(ledger: Ledger, now: number, window: number)
	local blows = ledger.blows
	local drop = 0
	while blows[drop + 1] and (now - blows[drop + 1].at > window or #blows - drop > MOST) do
		drop += 1
	end
	if drop > 0 then
		table.move(blows, drop + 1, #blows + drop, 1)
	end
end

function KoLedger.record(ledger: Ledger, blow: Blow, windowSeconds: number)
	table.insert(ledger.blows, blow)
	prune(ledger, blow.at, windowSeconds)
end

-- What players read for a move. nil is a blow of the light combo.
function KoLedger.moveName(ability: string?): string
	if ability == nil then
		return "Light combo"
	end
	local def = AbilitiesConfig.defs[ability]
	return if def then def.displayName else ability
end

-- What `id` did to `foe` within the window. Without a foe: what it did to anyone.
function KoLedger.side(
	ledger: Ledger,
	id: number,
	foe: number?,
	now: number,
	windowSeconds: number
): Side
	local side: Side = { parries = 0, biggest = 0, biggestMove = nil }
	for _, blow in ledger.blows do
		if now - blow.at > windowSeconds then
			continue
		end
		if blow.parried then
			if blow.who == id and (foe == nil or blow.by == foe) then
				side.parries += 1
			end
		elseif blow.by == id and (foe == nil or blow.who == foe) and blow.amount > side.biggest then
			side.biggest = blow.amount
			side.biggestMove = KoLedger.moveName(blow.ability)
		end
	end
	return side
end

-- Everything that concerns a fighter who left or began a new life.
function KoLedger.forget(ledger: Ledger, id: number)
	local kept: { Blow } = {}
	for _, blow in ledger.blows do
		if blow.who ~= id and blow.by ~= id then
			table.insert(kept, blow)
		end
	end
	ledger.blows = kept
end

return table.freeze(KoLedger)
