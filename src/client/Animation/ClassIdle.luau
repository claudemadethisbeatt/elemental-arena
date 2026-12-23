--!strict
--[[
	How each class stands, pure. Every fighter breathes; how is who they are. `ready` is the stance of a fight; `calm`
	(0 to 1) is how far a fighter who has stood still out of combat has settled into being themselves:

	  Inferno  a boxer between rounds: light on the feet, shoulders rolling, gloves knocked together now and then
	  Volt     a showman waiting for his cue: one hip out, one hand busy at the ribs, a foot tapping three and a rest,
	           and a glance to a side at no moment you would guess
	  Rime     nothing moves that does not have to. Every seven seconds one hand is raised, considered, and put back
	  Dawn     planted, both hands over an upright blade, one long breath after another

	A motion is a sum of smooth waves and bumps of time, so it never snaps, whatever moment it is left at. Leaving is the
	animator's: any clip, step or fall takes the body from exactly where this has it (ProceduralAnimator.beginBlend).
]]

local PoseBuilder = require("./PoseBuilder")

type Spec = PoseBuilder.Spec

export type Life = {
	breath: number, -- radians a second, and degrees of chest
	chest: number,
	bounceRate: number, -- and studs of hip
	bounce: number,
	shiftRate: number, -- from foot to foot, and degrees
	shift: number,
}

local ClassIdle = {}

ClassIdle.SETTLE_SECONDS = 1.4 -- standing still, out of combat, before a fighter begins to settle
ClassIdle.EASE_SECONDS = 0.9 -- how long the settling takes
ClassIdle.LEAVE_SECONDS = 0.1 -- and how long it takes to be gone

local LIVES: { [string]: Life } = {
	InfernoBrawler = {
		breath = 2.7,
		chest = 2.4,
		bounceRate = 3.4,
		bounce = 0.03,
		shiftRate = 1.55,
		shift = 2.5,
	},
	VoltHerald = {
		breath = 3.2,
		chest = 1.6,
		bounceRate = 4.3,
		bounce = 0.015,
		shiftRate = 1.1,
		shift = 1.4,
	},
	RimeWarden = {
		breath = 0.95,
		chest = 0.8,
		bounceRate = 0.9,
		bounce = 0,
		shiftRate = 0.4,
		shift = 0.3,
	},
	DawnTemplar = {
		breath = 1.35,
		chest = 3,
		bounceRate = 1.35,
		bounce = 0.012,
		shiftRate = 0.5,
		shift = 0.6,
	},
}
ClassIdle.LIVES = LIVES

local num = PoseBuilder.num

-- 0, then up to 1 and back within `length` seconds, once in every `period`, beginning at `from`.
local function bump(t: number, period: number, from: number, length: number): number
	local at = (t - from) % period
	if at >= length then
		return 0
	end
	local s = math.sin(at / length * math.pi)
	return s * s
end
ClassIdle.bump = bump

-- What a settled fighter does over its own stance: absolute angles, reached as `c` goes to 1.
local GESTURES: { [string]: (t: number, s: Spec, set: (string, number) -> ()) -> () } = {
	InfernoBrawler = function(t, s, set)
		local hop = math.sin(t * 5.4)
		local side = math.sin(t * 2.7)
		local knock = bump(t, 6.4, 2.1, 0.7)
		local neck = bump(t, 9.5, 5.5, 1.6)
		set("drop", 0.27 + 0.055 * hop)
		set("ox", 0.1 * side)
		set("rr", 4.5 * side)
		set("ry", -20 + 5 * side)
		set("wy", 4 - 6 * side)
		set("lax", 46 + 6 * side)
		set("rax", 50 - 6 * side)
		set("laz", -12 + 20 * knock)
		set("raz", 11 - 20 * knock)
		set("le", 94 + 5 * hop + 8 * knock)
		set("re", 94 - 5 * hop + 8 * knock)
		set("hy", 22 * neck * math.sin(t * 2))
		set("hp", num(s.hp) - 8 * neck)
	end,
	VoltHerald = function(t, _, set)
		-- periods that never line up: nobody learns when he looks away
		local left, right = bump(t, 5.3, 1.2, 1.2), bump(t, 7.9, 4.1, 0.9)
		local fidget = math.sin(t * 6.1) * (0.4 + 0.6 * bump(t, 3.7, 0.5, 2))
		local flourish = bump(t, 11.3, 7, 1.5)
		set("drop", 0.1)
		set("rr", 5.5)
		set("ox", -0.1)
		set("ry", -30)
		set("wp", 2 + 3 * flourish)
		set("wr", -6)
		set("lax", 12 + 58 * flourish)
		set("laz", -14 - 40 * flourish)
		set("le", 30)
		set("rax", 34 + 3 * fidget)
		set("raz", 6)
		set("ray", 10 * fidget)
		set("re", 112 + 4 * fidget)
		set("llx", 20)
		set("rlx", -10)
		set("hy", 26 * left - 30 * right)
		set("hp", 4 - 6 * right)
	end,
	RimeWarden = function(t, _, set)
		local raised = bump(t, 7, 3, 3.2)
		set("drop", 0.05)
		set("wp", 0)
		set("ry", -4)
		set("lax", 8)
		set("laz", -7)
		set("le", 22)
		set("rax", 14 + 42 * raised)
		set("raz", 7 - 10 * raised)
		set("ray", -16 * raised)
		set("re", 26 + 84 * raised)
		set("llx", 5)
		set("rlx", -4)
		set("hy", -7 * raised)
		set("hp", 1 - 5 * raised)
	end,
	DawnTemplar = function(t, _, set)
		local breath = math.sin(t * 1.35)
		set("drop", 0.1)
		set("oy", 0.04 * breath)
		set("ry", -2)
		set("wp", 1 + 5 * breath)
		set("lax", 40 + 7 * breath)
		set("laz", 15)
		set("le", 58 - 5 * breath)
		set("rax", 43 + 7 * breath)
		set("raz", -17)
		set("re", 60 - 5 * breath)
		set("llx", 6)
		set("llz", -8)
		set("rlx", 2)
		set("rlz", 8)
		set("hp", -2 + 3 * breath)
	end,
}

-- Volt's foot: three taps and a rest, in degrees of the front ankle.
local function tap(t: number): number
	local beat = t % 2.3
	return if beat < 0.9 then 15 * bump(beat, 0.3, 0, 0.26) else 0
end

--[[
	The stance at time `t`, over `base` (the class's own guard): `lit` is the Awakened weight, 0 to 1, which makes it wider,
	lower and faster of breath; `calm` as above. The second value turns single joints further, in degrees about X.
]]
function ClassIdle.spec(
	class: string,
	base: Spec,
	t: number,
	lit: number,
	calm: number
): (Spec, { [string]: number })
	local life = LIVES[class] or LIVES.InfernoBrawler
	t *= 1 + 0.8 * lit
	local breathe = math.sin(t * life.breath) * life.chest
	local bounce = math.sin(t * life.bounceRate) * life.bounce
	local shift = math.sin(t * life.shiftRate)
	local sway = shift * life.shift
	local out: Spec = PoseBuilder.withSpec(base, {
		drop = num(base.drop) + bounce + 0.08 * lit,
		llz = num(base.llz) - 9 * lit,
		rlz = num(base.rlz) + 9 * lit,
		laz = num(base.laz) - 14 * lit,
		raz = num(base.raz) + 14 * lit,
		ox = sway * 0.024,
		rr = num(base.rr) + sway,
		ry = num(base.ry) + sway,
		wp = num(base.wp) + breathe,
		hp = num(base.hp) + breathe * 0.5,
		lax = num(base.lax) + breathe,
		rax = num(base.rax) + breathe,
		le = num(base.le) + breathe,
		re = num(base.re) - breathe,
		llx = num(base.llx) + sway * 1.4,
		rlx = num(base.rlx) - sway * 1.4,
	})
	local joints: { [string]: number } = {}
	local gesture = GESTURES[class]
	if calm > 0.003 and gesture then
		local c = calm * calm * (3 - 2 * calm)
		local any = out :: any
		gesture(t, base, function(field, value)
			local from = num(any[field])
			any[field] = from + (value - from) * c
		end)
		if class == "VoltHerald" then
			joints.LeftAnkle = tap(t) * c
		end
	end
	return out, joints
end

return ClassIdle
