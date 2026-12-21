--!strict

local HeaderLook = require("../src/client/Hud/HeaderLook")
local HudMotion = require("../src/client/Hud/HudMotion")
local HudStyle = require("../src/client/Hud/HudStyle")
local TestKit = require("./TestKit")

local MOTION = HudStyle.MOTION

local suite: TestKit.Suite = {}

suite["the bar turns to danger only under the low-health share"] = function()
	TestKit.truthy(HeaderLook.low(HudStyle.LOW_HEALTH - 0.01), "just under")
	TestKit.falsy(HeaderLook.low(HudStyle.LOW_HEALTH), "at the share")
	TestKit.falsy(HeaderLook.low(1), "full")
	TestKit.truthy(HeaderLook.low(0), "empty")
end

suite["a hit holds the ghost at the old value for the drain delay, then it eases down to the fill"] = function()
	local ghost = HeaderLook.stepGhost(HeaderLook.newGhost(1), 0.6, 0)
	TestKit.equal(ghost.shown, 1, "held at the old value on the hit")
	ghost = HeaderLook.stepGhost(ghost, 0.6, MOTION.DRAIN_DELAY / 2)
	TestKit.equal(ghost.shown, 1, "still held halfway through the delay")
	ghost = HeaderLook.stepGhost(ghost, 0.6, MOTION.DRAIN_DELAY / 2)
	ghost = HeaderLook.stepGhost(ghost, 0.6, 0.05)
	TestKit.truthy(ghost.shown < 1 and ghost.shown > 0.6, "easing after the delay")
	for _ = 1, 60 do
		ghost = HeaderLook.stepGhost(ghost, 0.6, 0.05)
	end
	TestKit.equal(ghost.shown, 0.6, "settles on the fill")
end

suite["a second hit restarts the wait and keeps the higher ghost"] = function()
	local ghost = HeaderLook.stepGhost(HeaderLook.newGhost(1), 0.8, 0)
	ghost = HeaderLook.stepGhost(ghost, 0.8, MOTION.DRAIN_DELAY + 0.1)
	local before = ghost.shown
	ghost = HeaderLook.stepGhost(ghost, 0.5, 0)
	TestKit.equal(ghost.shown, math.max(before, 0.8), "not below where it was")
	TestKit.equal(ghost.hold, MOTION.DRAIN_DELAY, "wait restarted")
end

suite["healing snaps the ghost up to the fill"] = function()
	local ghost = HeaderLook.newGhost(0.3)
	ghost = HeaderLook.stepGhost(ghost, 0.9, 0.016)
	TestKit.equal(ghost.shown, 0.9, "snapped up")
	TestKit.equal(ghost.hold, 0, "no wait")
end

suite["bad input never moves the ghost or leaves the 0..1 range"] = function()
	local ghost = HeaderLook.stepGhost(HeaderLook.newGhost(0.5), 0 / 0, 0.1)
	TestKit.equal(ghost.shown, 0.5, "NaN target keeps the last")
	ghost = HeaderLook.stepGhost(HeaderLook.newGhost(1), 0.2, math.huge)
	TestKit.equal(ghost.shown, 1, "infinite time step does not drain")
	TestKit.equal(HeaderLook.newGhost(5).shown, 1, "clamped high")
	TestKit.equal(HeaderLook.newGhost(0 / 0).shown, 0, "NaN start")
end

suite["the hit nudge is whole pixels, starts at its size and is gone after the fast beat"] = function()
	TestKit.equal(HeaderLook.nudge(0), math.round(2 * MOTION.INTENSITY), "full at the hit")
	TestKit.equal(HeaderLook.nudge(MOTION.FAST), 0, "gone at the end")
	TestKit.equal(HeaderLook.nudge(-1), 0, "nothing before")
	TestKit.equal(HeaderLook.nudge(0 / 0), 0, "nothing for NaN")
	local mid = HeaderLook.nudge(MOTION.FAST / 2)
	TestKit.equal(mid, math.floor(mid), "whole pixels")
end

suite["the state tag is the state's word, lit for every known state but idle"] = function()
	local idle = HeaderLook.stateTag("Idle")
	TestKit.equal(idle.text, "IDLE", "idle word")
	TestKit.falsy(idle.active, "idle is not lit")
	local attacking = HeaderLook.stateTag("Attacking")
	TestKit.equal(attacking.text, "ATTACKING", "attacking word")
	TestKit.truthy(attacking.active, "attacking is lit")
	TestKit.truthy(HeaderLook.stateTag("Dead").active, "defeated is lit")
	TestKit.equal(HeaderLook.stateTag(nil).text, "--", "missing reads --")
	for _, bad: unknown in { "Flying", 3 } :: { unknown } do
		local tag = HeaderLook.stateTag(bad)
		TestKit.equal(tag.text, "--", "unknown reads --")
		TestKit.falsy(tag.active, "unknown is not lit")
	end
end

suite["the fill eases toward the value at any frame rate and snaps when close"] = function()
	local once = HeaderLook.ease(1, 0.5, 0.1)
	TestKit.truthy(once < 1 and once > 0.5, "part of the way")
	local twice = HeaderLook.ease(HeaderLook.ease(1, 0.5, 0.05), 0.5, 0.05)
	TestKit.truthy(math.abs(once - twice) < 1e-9, "two half frames are one frame")
	TestKit.equal(HeaderLook.ease(0.5002, 0.5, 0.016), 0.5, "snaps when close")
	TestKit.equal(HeaderLook.ease(0.4, 0 / 0, 0.1), 0.4, "a bad target keeps it")
	TestKit.equal(HeaderLook.ease(0 / 0, 0.7, 0.1), 0.7, "a bad drawn value starts at the target")
	TestKit.equal(HeaderLook.ease(0.4, 0.9, 0 / 0), 0.4, "a bad time step does not move it")
	TestKit.equal(HeaderLook.ease(0.4, 0.9, -1), 0.4, "nor does a negative one")
end

suite["the fill is the health color at its end and deeper at its start"] = function()
	local deep, bright = HeaderLook.fillColors(0.8)
	TestKit.equal(bright, HudMotion.healthColor(0.8), "end is the health color")
	TestKit.truthy(
		HudStyle.contrast(deep, HudStyle.COLOR.BG) < HudStyle.contrast(bright, HudStyle.COLOR.BG),
		"start is darker"
	)
	local _, low = HeaderLook.fillColors(0.1)
	TestKit.equal(low, HudStyle.HEALTH.LOW, "low health is red")
end

suite["the health number counts with the fill, is exact at rest and never 0 while alive"] = function()
	TestKit.equal(HeaderLook.shownHealth(0.55, 0.55, 55, 100), 55, "exact at rest")
	TestKit.equal(HeaderLook.shownHealth(0.8, 0.55, 55, 100), 80, "on the way down")
	TestKit.equal(HeaderLook.shownHealth(0.55, 0.9, 90, 100), 55, "on the way up, no 56")
	TestKit.equal(HeaderLook.shownHealth(0.001, 0.004, 1, 100), 1, "a sliver reads 1")
	TestKit.equal(HeaderLook.shownHealth(0, 0.5, 50, 100), 1, "never 0 while alive")
	TestKit.equal(HeaderLook.shownHealth(0, 0, 0, 100), 0, "defeated and drained")
	TestKit.equal(HeaderLook.shownHealth(0.4, 0, 0, 100), 40, "counts down to defeat")
	TestKit.equal(HeaderLook.shownHealth(1.2, 0.5, 50, 100), 100, "never past the maximum")
	TestKit.equal(HeaderLook.shownHealth(0 / 0, 0.5, 50, 100), 50, "a bad drawn value is exact")
end

suite["the identity chip's gradient sways slowly, a little and in steps"] = function()
	local lowest, highest, last = 0, 0, HeaderLook.chipDrift(0)
	for frame = 1, 600 do
		local drift = HeaderLook.chipDrift(frame / 60)
		lowest, highest = math.min(lowest, drift), math.max(highest, drift)
		TestKit.truthy(math.abs(drift - last) <= 0.0101, "no jump")
		TestKit.truthy(math.abs(drift * 100 - math.round(drift * 100)) < 1e-9, "stepped")
		last = drift
	end
	TestKit.truthy(highest > 0 and lowest < 0, "both ways")
	TestKit.truthy(highest <= 0.2 and lowest >= -0.2, "a little")
	TestKit.equal(HeaderLook.chipDrift(0 / 0), 0, "nothing for a bad clock")
end

suite["the ghost shows after a hit but hides behind a fill that is still growing"] = function()
	local hit = HeaderLook.stepGhost(HeaderLook.newGhost(1), 0.6, 0)
	TestKit.equal(HeaderLook.ghostDrawn(hit, 0.9), 1, "held at the old value past the fill")
	local healed = HeaderLook.stepGhost(HeaderLook.newGhost(0.3), 0.9, 0.016)
	TestKit.equal(HeaderLook.ghostDrawn(healed, 0.5), 0.5, "no red past an easing fill")
	TestKit.equal(HeaderLook.ghostDrawn(healed, 0.9), 0.9, "settled with the fill")
end

suite["a hit flashes only for a loss, longer and brighter for a big one"] = function()
	for _, none in { 0, -0.1, 0 / 0 } do
		TestKit.equal(HeaderLook.flash(none).strength, 0, "no flash for " .. tostring(none))
	end
	local small, big = HeaderLook.flash(0.02), HeaderLook.flash(0.4)
	TestKit.truthy(small.strength > 0, "a small hit flashes")
	TestKit.truthy(big.strength > small.strength, "a big hit is brighter")
	TestKit.truthy(big.duration > small.duration, "and longer")
	TestKit.truthy(small.duration >= MOTION.FAST, "never shorter than the fast beat")
	TestKit.equal(big.duration, HudStyle.LIFE.GLOW, "a big hit lasts a glow")
	TestKit.truthy(big.strength < 1, "never a solid white")
	TestKit.truthy(HeaderLook.flashAlpha(big, big.duration * 0.3) > 0, "visible while it lasts")
	TestKit.equal(HeaderLook.flashAlpha(big, big.duration), 0, "gone at the end")
	TestKit.equal(HeaderLook.flashAlpha(HeaderLook.flash(0), 0.05), 0, "nothing without a hit")
end

suite["a heal's glint sweeps the fill once, left to right, brightest in the middle"] = function()
	local early, middle, late =
		HeaderLook.glint(0.05), HeaderLook.glint(0.2), HeaderLook.glint(0.35)
	assert(early and middle and late, "the glint runs for its sweep")
	TestKit.truthy(early.at < middle.at and middle.at < late.at, "left to right")
	TestKit.truthy(
		middle.alpha > early.alpha and middle.alpha > late.alpha,
		"brightest in the middle"
	)
	TestKit.truthy(middle.alpha < 1, "soft")
	TestKit.equal(HeaderLook.glint(0.4), nil, "over after its sweep")
	TestKit.equal(HeaderLook.glint(-0.1), nil, "nothing before it")
	TestKit.equal(HeaderLook.glint(math.huge), nil, "nothing long after")
	TestKit.equal(HeaderLook.glint(0 / 0), nil, "nothing for NaN")
end

suite["the heartbeat beats once a second only under the low-health share, small and stepped"] = function()
	local low = HudStyle.LOW_HEALTH / 2
	local peak, still = 0, false
	for step = 0, 99 do
		local t = step / 100
		local beat = HeaderLook.heartbeat(t, low)
		peak = math.max(peak, beat)
		if beat == 0 then
			still = true
		end
		TestKit.truthy(math.abs(beat * 40 - math.round(beat * 40)) < 1e-9, "stepped at " .. t)
		TestKit.equal(HeaderLook.heartbeat(t + 1, low), beat, "the same a second later")
	end
	TestKit.truthy(peak > 0, "it beats")
	TestKit.truthy(peak <= 0.25, "a small lightening, not a flash")
	TestKit.truthy(still, "still between beats")
	for step = 0, 99 do
		local t = step / 100
		TestKit.equal(HeaderLook.heartbeat(t, HudStyle.LOW_HEALTH), 0, "nothing at the share")
		TestKit.equal(HeaderLook.heartbeat(t, 0), 0, "nothing when defeated")
	end
	TestKit.equal(HeaderLook.heartbeat(0 / 0, low), 0, "nothing for a bad clock")
	TestKit.equal(HeaderLook.heartbeat(0.1, 0 / 0), 0, "nothing for a bad share")
end

suite["the state tag fades and slides in over the base beat, then settles"] = function()
	local start = HeaderLook.tagIn(0)
	TestKit.equal(start.fade, 1, "unseen at the change")
	TestKit.truthy(start.offset < 0, "starts to the left")
	local mid = HeaderLook.tagIn(MOTION.BASE / 2)
	TestKit.truthy(mid.fade > 0 and mid.fade < 1, "fading in")
	TestKit.equal(mid.offset, math.floor(mid.offset), "whole pixels")
	local settled = HeaderLook.tagIn(MOTION.BASE)
	TestKit.equal(settled.fade, 0, "settled")
	TestKit.equal(settled.offset, 0, "in place")
	TestKit.equal(HeaderLook.tagIn(0 / 0).fade, 0, "NaN is settled")
end

suite["awakened while the published end is still ahead of the server clock"] = function()
	TestKit.truthy(HeaderLook.awakened(110, 100), "ahead")
	TestKit.falsy(HeaderLook.awakened(100, 100), "at the end")
	TestKit.falsy(HeaderLook.awakened(90, 100), "past")
	TestKit.falsy(HeaderLook.awakened(nil, 100), "missing")
	TestKit.falsy(HeaderLook.awakened("soon", 100), "malformed")
	TestKit.falsy(HeaderLook.awakened(0 / 0, 100), "NaN")
	TestKit.falsy(HeaderLook.awakened(math.huge, 100), "infinite")
end

suite["the awakened accent breathes a little and is gone when not awakened"] = function()
	TestKit.equal(HeaderLook.awakenGlow(0, 0.3), 0, "nothing when not awakened")
	TestKit.equal(HeaderLook.awakenGlow(0 / 0, 0.3), 0, "nothing for NaN")
	local lowest, highest = 1, 0
	for step = 0, 32 do
		local glow = HeaderLook.awakenGlow(1, step * MOTION.READY_PERIOD / 32)
		lowest, highest = math.min(lowest, glow), math.max(highest, glow)
		TestKit.truthy(math.abs(glow * 20 - math.round(glow * 20)) < 1e-9, "stepped")
	end
	TestKit.equal(highest, 1, "full at the top of the breath")
	TestKit.truthy(lowest < 1, "it breathes")
	TestKit.truthy(lowest >= 0.65, "only a little")
	TestKit.truthy(HeaderLook.awakenGlow(0.5, 0) < HeaderLook.awakenGlow(1, 0), "eases in")
end

suite["the identity chip runs deep to highlight at rest and deepens and heats when awakened"] = function()
	local fire = HudStyle.ACCENT.Fire
	local left, middle, right = HeaderLook.chipColors(fire, 0)
	TestKit.equal(left, fire.deep, "rest: deep on the left")
	TestKit.equal(middle, fire.base, "rest: base in the middle")
	TestKit.equal(right, fire.highlight, "rest: highlight on the right")
	local _, hotMiddle, hotRight = HeaderLook.chipColors(fire, 1)
	TestKit.equal(hotRight, fire.hot, "awakened: hot on the right")
	TestKit.truthy(hotMiddle ~= fire.base, "awakened: the middle deepens")
	local _, _, badRight = HeaderLook.chipColors(fire, 0 / 0)
	TestKit.equal(badRight, fire.highlight, "NaN glow is at rest")
	-- INK names the style on it, so every stop stays readable under ink, at rest and awakened, for every element.
	for element, accent in HudStyle.ACCENT do
		for _, glow in { 0, 1 } do
			for index, stop in { HeaderLook.chipColors(accent, glow) } do
				TestKit.truthy(
					HudStyle.contrast(stop, HudStyle.COLOR.INK) >= 4.5,
					`{element} stop {index} at glow {glow} reads under ink`
				)
			end
		end
	end
end

suite["a status chip keeps ink readable on both fills and shows the spent time paler"] = function()
	for _, color in { "#FF6A1A", "#1E6FD9", "#000000" } do
		local fill, spent = HeaderLook.statusFill(color)
		TestKit.truthy(HudStyle.contrast(fill, HudStyle.COLOR.INK) >= 4.5, color .. " fill reads")
		TestKit.truthy(HudStyle.contrast(spent, HudStyle.COLOR.INK) >= 4.5, color .. " spent reads")
		TestKit.truthy(spent ~= fill, color .. " the drain shows")
	end
	TestKit.equal(
		(HeaderLook.statusFill("#FF6A1A")),
		"#FF6A1A",
		"a readable color is kept as it is"
	)
	TestKit.truthy((HeaderLook.statusFill("#1E6FD9")) ~= "#1E6FD9", "a dark color is lightened")
end

suite["only the newest lit pip pops, and it settles back to its size"] = function()
	TestKit.equal(HeaderLook.newPip(1, 2), 2, "the newest pip")
	TestKit.equal(HeaderLook.newPip(0, 3), 3, "a jump pops the newest only")
	TestKit.equal(HeaderLook.newPip(3, 0), nil, "a combo ending pops nothing")
	TestKit.equal(HeaderLook.newPip(2, 2), nil, "no change, no pop")
	TestKit.equal(HeaderLook.pipScale(0), 1, "starts at its size")
	TestKit.truthy(HeaderLook.pipScale(HudStyle.LIFE.POP * 0.15) > 1, "grows")
	TestKit.equal(HeaderLook.pipScale(HudStyle.LIFE.POP), 1, "back to its size")
	TestKit.equal(HeaderLook.pipScale(0 / 0), 1, "NaN is its size")
end

return suite
