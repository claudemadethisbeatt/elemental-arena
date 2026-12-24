--!strict
--[[
	The landing strike, as data: a hard landing, and the light attack pressed right after it. Every number is Provisional:
	nobody has played it. None of them knows a level, a class or a rank. Shared/LandingRules holds the rules.

	What counts as hard. An ordinary jump rises 7.2 studs and lands at 53 studs a second. A second jump in the air,
	pressed near the top of the first, lands at about 75 after 14 studs. The line lies between them, so nobody strikes the
	ground by accident, and on flat ground it takes two jumps and a press.
]]

export type LandingConfig = {
	minFallSpeed: number, -- studs a second, downward, somewhere on the way
	staleSpeed: number, -- the server sees a body some hundredths of a second late: how much of its last speed it may miss
	minDropStuds: number, -- from the highest point to where the feet stop
	windowMs: number, -- after touchdown: a strike pressed within it is the landing's
	latencyMs: number, -- the server hears of a landing and of a press by different ways, so it allows this much more
	waitMs: number, -- a press the server hears before the landing waits this long for it
	radius: number,
	heightStuds: number, -- above or below the blow: a fighter who jumps is over it
	damage: number,
	stunMs: number,
	pushStuds: number,
	activeMs: number, -- the fighter is Attacking for this long, then recovers: the price of a miss
	recoveryMs: number,
	cooldownMs: number,
	maxTargets: number,
}

local Landing: LandingConfig = {
	minFallSpeed = 66,
	staleSpeed = 14,
	minDropStuds = 10.5,
	windowMs = 280,
	latencyMs = 220,
	waitMs = 250,
	radius = 12,
	heightStuds = 4.5,
	damage = 10,
	stunMs = 450,
	pushStuds = 5,
	activeMs = 140,
	recoveryMs = 360,
	cooldownMs = 5000,
	maxTargets = 6,
}

return table.freeze(Landing)
