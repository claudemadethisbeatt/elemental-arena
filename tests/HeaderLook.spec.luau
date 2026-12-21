--!strict

local HeaderLook = require("../src/client/Hud/HeaderLook")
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

return suite
