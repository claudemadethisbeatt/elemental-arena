--!strict
--[[
	When two attacks meet head on, pure. Two fighters who rush at each other, or loose their heaviest ability at each other,
	within a moment of each other lock instead of trading: both stand, the point where they meet is pushed this way and that
	by whoever answers the prompt faster, and in the end one of them is thrown back. Two rushes are quick and cost nobody
	any health. Two of the heaviest (an ult, a third ability, an Awakened special) take longer, and the loser is hurt.
]]

export type Move = {
	id: number,
	kind: "rush" | "beam",
	at: number, -- seconds
	x: number,
	z: number,
	dx: number, -- unit direction on the ground
	dz: number,
}
export type Clash = {
	a: number,
	b: number,
	kind: string,
	endsAt: number,
	taps: { [number]: number },
}

local ClashRules = {}

ClashRules.RUSH_STUDS = 16 -- how far apart two rushes may begin
ClashRules.BEAM_STUDS = 30
ClashRules.SPAN = 14 -- answers ahead that carry the point all the way to the other fighter
ClashRules.HURT = 14 -- health the loser of a heavy one loses
local FACING = -0.55 -- how opposed the two directions must be: -1 is head on
local TOWARD = 0.6 -- and how well each points at the other
ClashRules.MOST_TAPS_PER_SECOND = 12 -- faster than any thumb: more than this is not counted

function ClashRules.meet(a: Move, b: Move, windowMs: number): boolean
	if a.id == b.id or a.kind ~= b.kind or math.abs(a.at - b.at) * 1000 > windowMs then
		return false
	end
	local gx, gz = b.x - a.x, b.z - a.z
	local gap = math.sqrt(gx * gx + gz * gz)
	if gap < 0.5 then
		return true
	end
	if gap > (if a.kind == "rush" then ClashRules.RUSH_STUDS else ClashRules.BEAM_STUDS) then
		return false
	end
	gx, gz = gx / gap, gz / gap
	return a.dx * b.dx + a.dz * b.dz < FACING
		and a.dx * gx + a.dz * gz > TOWARD
		and -(b.dx * gx + b.dz * gz) > TOWARD
end

function ClashRules.new(a: number, b: number, kind: string, now: number, ms: number): Clash
	return { a = a, b = b, kind = kind, endsAt = now + ms / 1000, taps = { [a] = 0, [b] = 0 } }
end

function ClashRules.tap(clash: Clash, id: number, now: number, ms: number)
	if clash.taps[id] == nil or now > clash.endsAt then
		return
	end
	local passed = math.max(0, now - (clash.endsAt - ms / 1000))
	local most = math.ceil(passed * ClashRules.MOST_TAPS_PER_SECOND) + 1
	clash.taps[id] = math.min(clash.taps[id] + 1, most)
end

-- Where the two are locked: 0 in the middle, 1 at b (a has won), -1 at a.
function ClashRules.lean(clash: Clash): number
	return math.clamp((clash.taps[clash.a] - clash.taps[clash.b]) / ClashRules.SPAN, -1, 1)
end

-- Is it decided before its time? Never before `leastMs`, so nobody misses it.
function ClashRules.decided(clash: Clash, now: number, ms: number, leastMs: number): boolean
	return math.abs(ClashRules.lean(clash)) >= 1 and now >= clash.endsAt - (ms - leastMs) / 1000
end

-- Who threw whom, or nil for a draw (both are pushed apart).
function ClashRules.winner(clash: Clash): number?
	local a, b = clash.taps[clash.a], clash.taps[clash.b]
	if a == b then
		return nil
	end
	return if a > b then clash.a else clash.b
end

return table.freeze(ClashRules)
