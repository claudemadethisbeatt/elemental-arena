--!strict
--[[
	The slide, as data: a low glide on the ground that goes on with the speed one came in with, gets a push, and is worn down
	by the floor. Every number is Provisional: nobody has played it. Shared/SlideRules holds the rules, Server/Movement
	drives the body.

	It is not a second dash. A dash (Config/Dash) goes one way at one speed, over in a third of a second; a slide is never
	faster than one, lasts twice as long, bends with the direction held and can be left at any moment by a jump, a strike or
	a guard. What it costs is Config/Stamina.slideCost.
]]

export type SlideConfig = {
	startSpeed: number, -- the pace it is entered at by who comes in slower, studs per second
	pushSpeed: number, -- what the push makes of a standing start, reached after rampSeconds
	carryShare: number, -- how much of the speed brought in comes on top of that
	mostSpeed: number, -- nobody slides faster, whatever was brought in and however steep it goes down
	leastSpeed: number, -- nor slower, uphill
	endSpeed: number, -- what a level floor has left of it at the end: no faster than a walk, so it runs out without a jerk
	rampSeconds: number,
	durationSeconds: number,
	friction: number, -- above 1 the floor takes the most at first
	slopePull: number, -- studs per second gained each second on ground that falls one stud for each stud along it
	slopeFade: number, -- how quickly the floor takes that back, a second
	turnDegreesPerSecond: number, -- how far it bends toward the direction held
	cooldownSeconds: number, -- from the start of the slide
	minClearStuds: number, -- a wall nearer than this ahead refuses it
	forceRampSeconds: number, -- as for a dash: what drives it is bounded to mass * its fastest / this
	-- Leaving it early: a body that rises faster than the ground takes it up, by hopRiseSpeed, has jumped, and keeps some of
	-- the slide in the air. However steep the ground, hopRiseMost is a jump.
	hopRiseSpeed: number,
	hopRiseMost: number,
	hopSpeedMost: number,
	hopCarrySeconds: number,
	strikeCarrySeconds: number, -- a strike out of a slide is carried forward this long, the speed dying away
	guardCarrySeconds: number,
	overshootToleranceStuds: number, -- farther than it was sent plus this, and the server puts the body back
}

local SlideConfig: SlideConfig = {
	startSpeed = 24,
	pushSpeed = 42,
	carryShare = 0.28,
	mostSpeed = 76,
	leastSpeed = 8,
	endSpeed = 18,
	rampSeconds = 0.08,
	durationSeconds = 0.72,
	friction = 1.6,
	slopePull = 90,
	slopeFade = 2,
	turnDegreesPerSecond = 75,
	cooldownSeconds = 1.15,
	minClearStuds = 3,
	forceRampSeconds = 0.05,
	hopRiseSpeed = 14,
	hopRiseMost = 44,
	hopSpeedMost = 36,
	hopCarrySeconds = 0.3,
	strikeCarrySeconds = 0.16,
	guardCarrySeconds = 0.1,
	overshootToleranceStuds = 6,
}

return table.freeze(SlideConfig)
