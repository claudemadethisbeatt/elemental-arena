--!strict
--[[
	The slide, as data: a low glide on the ground that starts fast and is worn down by the floor. Every number is
	Provisional: nobody has played it. Shared/SlideRules holds the rules, Server/Movement drives the body.

	It is not a second dash. A dash (Config/Dash) goes one way at one speed, over in a third of a second; a slide is a good
	deal slower at its fastest, lasts twice as long, bends with the direction held and can be left at any moment by a jump,
	a strike or a guard. What it costs is Config/Stamina.slideCost.
]]

export type SlideConfig = {
	startSpeed: number, -- the pace it is entered at, studs per second
	peakSpeed: number, -- reached after rampSeconds
	endSpeed: number, -- what the floor has left of it at the end: no faster than a walk, so it runs out without a jerk
	rampSeconds: number,
	durationSeconds: number,
	friction: number, -- above 1 the floor takes the most at first
	turnDegreesPerSecond: number, -- how far it bends toward the direction held
	cooldownSeconds: number, -- from the start of the slide
	minClearStuds: number, -- a wall nearer than this ahead refuses it
	forceRampSeconds: number, -- as for a dash: what drives it is bounded to mass * peakSpeed / this
	-- Leaving it early: a body that rises faster than hopRiseSpeed has jumped, and keeps some of the slide in the air.
	hopRiseSpeed: number,
	hopSpeedMost: number,
	hopCarrySeconds: number,
	strikeCarrySeconds: number, -- a strike out of a slide is carried forward this long, the speed dying away
	guardCarrySeconds: number,
	overshootToleranceStuds: number, -- farther than it was sent plus this, and the server puts the body back
}

local SlideConfig: SlideConfig = {
	startSpeed = 24,
	peakSpeed = 50,
	endSpeed = 18,
	rampSeconds = 0.08,
	durationSeconds = 0.72,
	friction = 1.6,
	turnDegreesPerSecond = 75,
	cooldownSeconds = 1.15,
	minClearStuds = 3,
	forceRampSeconds = 0.05,
	hopRiseSpeed = 14,
	hopSpeedMost = 36,
	hopCarrySeconds = 0.3,
	strikeCarrySeconds = 0.16,
	guardCarrySeconds = 0.1,
	overshootToleranceStuds = 6,
}

return table.freeze(SlideConfig)
