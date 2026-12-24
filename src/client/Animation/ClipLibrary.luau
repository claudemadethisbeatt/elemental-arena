--!strict
--[[
	Base procedural clip library: the guard stance, CombatIdle / RunBlend generators and the hand-tuned
	core clips (melee combo, dashes, block, jump, land, charge, Inferno abilities, Awakening).
	Generated families (health tiers, styles, reactions, class moves) live in ClipFamilies.luau.
]]

local ClassIdle = require("./ClassIdle")
local PoseBuilder = require("./PoseBuilder")

export type Pose = PoseBuilder.Pose
export type Spec = PoseBuilder.Spec
export type ClipDef = PoseBuilder.ClipDef
export type Keyframe = PoseBuilder.Keyframe
export type EaseKind = PoseBuilder.EaseKind

local build = PoseBuilder.build
local withSpec = PoseBuilder.withSpec
local lerpSpec = PoseBuilder.lerpSpec

local SNAP_SECONDS = 0.045 -- ~2.7 frames @ 60 Hz

local ClipLibrary = {}

--------------------------------------------------------------------------------
-- Stance, CombatIdle and RunBlend
--------------------------------------------------------------------------------

-- Orthodox brawler stance (left side lead): knees bent, torso angled ~20 degrees, chin tucked,
-- guard hands by the jaw and ribs. Every clip starts and ends here, so clip -> idle never T-poses.
local GUARD_SPEC: Spec = {
	drop = 0.24,
	rp = -3,
	ry = -24,
	wp = -11,
	wy = 4,
	hp = -3,
	lax = 50,
	laz = -12,
	le = 88,
	rax = 58,
	raz = 11,
	re = 88,
	llx = 30,
	llz = -3,
	rlx = -6,
	rlz = 3,
}

local GUARD: Pose = build(GUARD_SPEC)

-- Airborne pose blended over the stance/run while the Humanoid is in freefall
local FALL: Pose = build({
	air = true,
	oy = 0.05,
	rp = -4,
	ry = -14,
	wp = -6,
	hp = 2,
	lax = 40,
	laz = -40,
	le = 40,
	rax = 30,
	raz = 40,
	re = 50,
	llx = -12,
	lk = 40,
	rlx = 20,
	rk = 58,
})

-- Standing: the class's guard, alive the way that class is (Animation/ClassIdle). `e` (0..1) is the Awakened weight, `calm`
-- (0..1) how far a fighter left in peace has settled.
local function computeCombatIdlePose(
	t: number,
	e: number,
	stance: Spec?,
	class: string?,
	calm: number?,
	style: string? -- another way to settle than the class's own (Animation/ClassIdle)
): Pose
	local base = if stance then withSpec(GUARD_SPEC, stance) else GUARD_SPEC
	local spec, joints = ClassIdle.spec(class or "InfernoBrawler", base, t, e, calm or 0, style)
	local pose = build(spec)
	for key, degrees in joints do
		pose[key] = pose[key] * CFrame.Angles(degrees * PoseBuilder.RAD, 0, 0)
	end
	return pose
end

-- Aggressive forward sprint: ~25 degrees of lean, opposing arm pump, torso twist synced to stride
-- `gait` is a class's own way of running (ClassClips.GAITS); without one it is the Brawler's.
-- How a body goes on its feet: a class's own (ClassClips.GAITS and WALKS), or the Brawler's run.
export type Gait = {
	lean: number, -- degrees of forward lean at a full run
	pump: number, -- arm swing
	twist: number, -- of the torso with the stride
	stride: number, -- thigh swing
	bounce: number, -- studs the hips rise and fall
	elbow: number, -- how bent the arms are carried
	arm: number, -- how far forward, and how far from the body
	wide: number,
	sway: number, -- the hips over the foot that stands
}
local RUN: Gait = {
	lean = 17,
	pump = 62,
	twist = 20,
	stride = 44,
	bounce = 0.22,
	elbow = 98,
	arm = 8,
	wide = 6,
	sway = 0,
}

-- `haste` 0 to 1 goes from the `walk` to the run; without a walk it is a run.
local function computeRunPose(
	phase: number,
	amp: number,
	gait: Gait?,
	walk: Gait?,
	haste: number?
): Pose
	local s, c = math.sin(phase), math.cos(phase)
	local run = gait or RUN
	local slow, h = walk or run, haste or 1
	local function of(name: string): number
		local from, to = (slow :: any)[name], (run :: any)[name]
		return from + (to - from) * h
	end
	local lean, pump, twist, stride = of("lean"), of("pump"), of("twist"), of("stride")
	local bounce, elbow, arm, wide = of("bounce"), of("elbow"), of("arm"), of("wide")
	return build({
		air = true,
		oy = -(0.06 + bounce * s * s) * amp,
		rp = -8 * (0.35 + 0.65 * h) * amp,
		ry = -s * 9 * amp,
		rr = -s * of("sway") * amp,
		wp = -lean * amp,
		wy = s * twist * amp,
		hp = 0,
		lax = arm - s * pump * amp,
		laz = wide,
		le = elbow + s * 16,
		rax = arm + s * pump * amp,
		raz = -wide,
		re = elbow - s * 16,
		llx = 6 + s * stride * amp,
		llz = -2,
		lk = 14 + math.max(0, c) * 82 * amp,
		rlx = 6 - s * stride * amp,
		rlz = 2,
		rk = 14 + math.max(0, -c) * 82 * amp,
	})
end

--------------------------------------------------------------------------------
-- Clip construction
--------------------------------------------------------------------------------

local function frame(time: number, spec: Spec, ease: EaseKind?): Keyframe
	return { time = time, pose = build(spec), ease = ease }
end

export type StrikeDef = {
	duration: number,
	ant: number, -- anticipation fraction of the clip
	hold: number, -- held impact fraction
	follow: number, -- follow-through fraction (settle gets whatever remains)
	coil: Spec,
	impact: Spec,
	followPose: Spec,
	press: number?, -- extra overshoot during the hold (smooth push, never a shake)
}

local OVERSHOOT = 1.07

local function strikeClip(def: StrikeDef): ClipDef
	local d = def.duration
	local snapFraction = SNAP_SECONDS / d
	local tCoil = def.ant * d
	local tImpact = tCoil + SNAP_SECONDS
	local tHoldEnd = tImpact + def.hold * d
	local tFollow = tHoldEnd + def.follow * d

	local holdSpec = lerpSpec(GUARD_SPEC, def.impact, OVERSHOOT + (def.press or 0))
	local frames: { Keyframe } = {
		{ time = 0, pose = GUARD, ease = nil },
		frame(tCoil, def.coil, "windup"),
		frame(tImpact, def.impact, "snap"),
	}
	table.insert(frames, frame(tHoldEnd, holdSpec, "hold"))
	table.insert(frames, frame(tFollow, def.followPose, "follow"))
	table.insert(frames, { time = d, pose = GUARD, ease = "settle" })

	return {
		duration = d,
		looped = false,
		loopStart = 0,
		keyframes = frames,
		phases = {
			anticipation = def.ant,
			snap = snapFraction,
			hold = def.hold,
			follow = def.follow,
			settle = 1 - def.ant - snapFraction - def.hold - def.follow,
		},
	}
end

local function freeClip(duration: number, frames: { Keyframe }): ClipDef
	return { duration = duration, looped = false, loopStart = 0, keyframes = frames }
end

local CLIPS: { [string]: ClipDef } = {}

-- M1: snappy lead jab. Shoulder pops forward as the waist unwinds -48 -> -44 degrees.
local MELEE1: StrikeDef = {
	duration = 0.42,
	ant = 0.21,
	hold = 0.17,
	follow = 0.16,
	coil = withSpec(GUARD_SPEC, {
		drop = 0.34,
		oz = 0.1,
		rp = -6,
		ry = -14,
		wp = -15,
		wy = 48,
		hp = -2,
		lax = 24,
		laz = -4,
		le = 120,
		rax = 52,
		raz = 6,
		re = 120,
		llx = 24,
		rlx = -12,
	}),
	impact = withSpec(GUARD_SPEC, {
		drop = 0.3,
		oz = -0.55,
		rp = -8,
		ry = -6,
		wp = -22,
		wy = -44,
		hp = -5,
		lAimP = 5,
		le = 3,
		rax = 56,
		raz = 8,
		re = 118,
		llx = 42,
		rlx = -20,
	}),
	followPose = withSpec(GUARD_SPEC, {
		drop = 0.27,
		oz = -0.45,
		rp = -6,
		ry = -12,
		wp = -17,
		wy = -30,
		lAimP = -8,
		lAimY = 4,
		le = 48,
		rax = 54,
		raz = 8,
		re = 116,
		llx = 38,
		rlx = -16,
	}),
}
CLIPS.MeleeHit1 = strikeClip(MELEE1)

-- M2: heavy rear cross. Hips and waist whip from the right (-28/-46) through to the left (+20/+42).
local MELEE2: StrikeDef = {
	duration = 0.48,
	ant = 0.23,
	hold = 0.18,
	follow = 0.17,
	coil = withSpec(GUARD_SPEC, {
		drop = 0.42,
		oz = 0.14,
		rp = -5,
		ry = -28,
		wp = -12,
		wy = -46,
		hp = 0,
		rax = -14,
		raz = -6,
		re = 122,
		lax = 56,
		laz = -8,
		le = 104,
		llx = 20,
		rlx = -26,
	}),
	impact = withSpec(GUARD_SPEC, {
		drop = 0.36,
		oz = -0.65,
		rp = -9,
		ry = 20,
		wp = -24,
		wy = 42,
		hp = -5,
		rAimP = 4,
		re = 3,
		lax = 54,
		laz = -10,
		le = 112,
		llx = 38,
		rlx = -26,
	}),
	followPose = withSpec(GUARD_SPEC, {
		drop = 0.31,
		oz = -0.55,
		rp = -7,
		ry = 12,
		wp = -19,
		wy = 24,
		rAimP = -4,
		rAimY = -6,
		re = 52,
		lax = 52,
		laz = -10,
		le = 110,
		llx = 36,
		rlx = -22,
	}),
}
CLIPS.MeleeHit2 = strikeClip(MELEE2)

-- M3: wide left hook / haymaker. Huge torque: waist +58 (cocked) to -52 (whipped through), arm stays
-- abducted so the fist sweeps a long arc across the target.
local MELEE3: StrikeDef = {
	duration = 0.54,
	ant = 0.24,
	hold = 0.18,
	follow = 0.17,
	coil = withSpec(GUARD_SPEC, {
		drop = 0.4,
		oz = 0.1,
		rp = -6,
		ry = -6,
		rr = 4,
		wp = -12,
		wy = 58,
		wr = 6,
		hp = -2,
		lax = 30,
		lay = -5,
		laz = -84,
		le = 96,
		rax = 56,
		raz = 8,
		re = 114,
		llx = 26,
		rlx = -14,
	}),
	impact = withSpec(GUARD_SPEC, {
		drop = 0.34,
		oz = -0.45,
		rp = -9,
		ry = -14,
		rr = -3,
		wp = -22,
		wy = -52,
		wr = -6,
		hp = -4,
		lax = 34,
		lay = -35,
		laz = -84,
		le = 26,
		rax = 58,
		raz = 8,
		re = 114,
		llx = 44,
		rlx = -22,
	}),
	followPose = withSpec(GUARD_SPEC, {
		drop = 0.3,
		oz = -0.38,
		rp = -7,
		ry = -10,
		wp = -18,
		wy = -34,
		lax = 20,
		lay = -52,
		laz = -78,
		le = 58,
		rax = 54,
		raz = 8,
		re = 112,
		llx = 40,
		rlx = -18,
	}),
}
CLIPS.MeleeHit3 = strikeClip(MELEE3)

-- M4: finisher rising uppercut-lunge. Squash (deep sink, rear arm low) -> stretch (legs drive, body
-- launches forward and up), extra long hold, longest recovery.
local MELEE4: StrikeDef = {
	duration = 0.8,
	ant = 0.25,
	hold = 0.2,
	follow = 0.16,
	press = 0.05,
	coil = withSpec(GUARD_SPEC, {
		drop = 0.45,
		oz = 0.22,
		rp = -12,
		ry = -30,
		rr = -6,
		wp = -22,
		wy = -48,
		hp = -2,
		rax = -22,
		raz = -6,
		re = 84,
		lax = 76,
		laz = 12,
		le = 122,
		llx = 34,
		rlx = -16,
	}),
	impact = withSpec(GUARD_SPEC, {
		drop = 0.2,
		oz = -1.05,
		rp = -12,
		ry = 26,
		rr = 5,
		wp = -8,
		wy = 40,
		hp = 6,
		rAimP = 62,
		re = 6,
		lax = 40,
		laz = 14,
		le = 134,
		llx = 44,
		rlx = -32,
	}),
	followPose = withSpec(GUARD_SPEC, {
		drop = 0.3,
		oz = -0.95,
		rp = -8,
		ry = 12,
		wp = -14,
		wy = 18,
		rAimP = 44,
		rAimY = -4,
		re = 40,
		lax = 50,
		le = 130,
		llx = 38,
		rlx = -24,
	}),
}
CLIPS.MeleeHit4 = strikeClip(MELEE4)

-- Dash: low squat, explosive forward launch with both arms swept back, long gliding stretch
CLIPS.DirectionalDash = strikeClip({
	duration = 0.46,
	ant = 0.2,
	hold = 0.16,
	follow = 0.16,
	coil = withSpec(GUARD_SPEC, {
		drop = 0.44,
		oz = 0.12,
		rp = -16,
		ry = 0,
		wp = -18,
		wy = 0,
		hp = -4,
		lax = -48,
		laz = -8,
		le = 30,
		rax = -48,
		raz = 8,
		re = 30,
		llx = 36,
		rlx = -14,
	}),
	impact = withSpec(GUARD_SPEC, {
		drop = 0.36,
		oz = -0.7,
		rp = -24,
		ry = 0,
		wp = -14,
		wy = 0,
		hp = -6,
		lax = -64,
		laz = -12,
		le = 18,
		rax = -60,
		raz = 12,
		re = 18,
		llx = 48,
		rlx = -34,
	}),
	followPose = withSpec(GUARD_SPEC, {
		drop = 0.32,
		oz = -0.8,
		rp = -20,
		ry = -8,
		wp = -12,
		wy = 4,
		hp = -4,
		lax = -42,
		laz = -10,
		le = 40,
		rax = -36,
		raz = 10,
		re = 40,
		llx = 40,
		rlx = -28,
	}),
})

-- Directional dashes. DirectionalDash is forward; the others are chosen with dashClipFor().
local function dashVariant(coil: Spec, impact: Spec, followPose: Spec): ClipDef
	return strikeClip({
		duration = 0.46,
		ant = 0.2,
		hold = 0.16,
		follow = 0.16,
		coil = withSpec(GUARD_SPEC, coil),
		impact = withSpec(GUARD_SPEC, impact),
		followPose = withSpec(GUARD_SPEC, followPose),
	})
end

-- Back: coil, then a retreating hop: torso leans back, legs drive away, guard stays up
CLIPS.DashBack = dashVariant(
	{ drop = 0.42, oz = -0.1, rp = -6, wp = -14, llx = 20, rlx = -14 },
	{ drop = 0.34, oz = 0.8, rp = 8, ry = -18, wp = 3, hp = -2, llx = -18, rlx = -34 },
	{ drop = 0.3, oz = 0.9, rp = 6, ry = -20, wp = -5, llx = -12, rlx = -26 }
)
-- Right/Left: low side skid, body leaning into the direction, lead leg wide, trailing leg pushing
CLIPS.DashRight = dashVariant(
	{ drop = 0.44, ox = 0.1, rr = 4, rp = -6, wp = -12, llz = -6, rlz = 8 },
	{ drop = 0.36, ox = 0.85, rr = -12, rp = -8, ry = -30, wp = -14, llz = -24, rlz = 34 },
	{ drop = 0.32, ox = 0.95, rr = -9, rp = -7, ry = -28, wp = -12, llz = -20, rlz = 28 }
)
CLIPS.DashLeft = dashVariant(
	{ drop = 0.44, ox = -0.1, rr = -4, rp = -6, wp = -12, llz = -8, rlz = 6 },
	{ drop = 0.36, ox = -0.85, rr = 12, rp = -8, ry = -14, wp = -14, llz = -34, rlz = 24 },
	{ drop = 0.32, ox = -0.95, rr = 9, rp = -7, ry = -16, wp = -12, llz = -28, rlz = 20 }
)

-- Slide: down over a bent back leg with the front one out ahead, leaning away from where it goes; then a low tremble for
-- as long as it lasts (loopStart skips the way down). One hand trails near the floor, the other stays up.
-- `low` is the pose it settles in.
function ClipLibrary.slideClip(low: Spec): ClipDef
	local deep = withSpec(low, { drop = (low.drop or 0) + 0.08, wp = (low.wp or 0) - 4 })
	local ride = withSpec(low, { drop = (low.drop or 0) - 0.04, rr = (low.rr or 0) + 2 })
	return {
		duration = 0.56,
		looped = true,
		loopStart = 0.2,
		keyframes = {
			{ time = 0, pose = GUARD, ease = nil },
			frame(0.09, deep, "snap"),
			frame(0.2, low, "settle"),
			frame(0.38, ride, "smooth"),
			frame(0.56, low, "smooth"),
		},
	}
end
do
	local low: Spec = withSpec(GUARD_SPEC, {
		drop = 0.98,
		oz = 0.25,
		rp = 14,
		ry = -34,
		rr = -6,
		wp = -20,
		wy = 14,
		hp = 6,
		lax = 58,
		laz = 18,
		le = 104,
		rax = -46,
		raz = 30,
		re = 22,
		llx = 62,
		llz = -6,
		rlx = -30,
		rlz = 10,
	})
	CLIPS.Slide = ClipLibrary.slideClip(low)
end

-- Block: snap into a wide low crossed-forearm brace, then a slow breathing loop (loopStart skips the intro)
do
	local brace: Spec = withSpec(GUARD_SPEC, {
		drop = 0.38,
		rp = -6,
		ry = -14,
		wp = -16,
		wy = 6,
		hp = -6,
		lax = 66,
		laz = 30,
		le = 122,
		rax = 66,
		raz = -30,
		re = 122,
		llx = 28,
		llz = -8,
		rlx = -14,
		rlz = 8,
	})
	ClipLibrary.BRACE_SPEC = brace
	local tight = withSpec(brace, { drop = 0.44, lax = 74, rax = 74, le = 130, re = 130, wp = -19 })
	local exhale = withSpec(brace, { drop = 0.44, wp = -18, lax = 64, rax = 64 })
	CLIPS.Block = {
		duration = 1.0,
		looped = true,
		loopStart = 0.16,
		keyframes = {
			{ time = 0, pose = GUARD, ease = nil },
			frame(0.06, tight, "snap"),
			frame(0.16, brace, "settle"),
			frame(0.58, exhale, "smooth"),
			frame(1.0, brace, "smooth"),
		},
	}
end

-- Jump: crouch, explosive extension, tuck, land back in stance
do
	local crouch = withSpec(GUARD_SPEC, {
		drop = 0.46,
		rp = -8,
		ry = 0,
		wp = -20,
		wy = 0,
		hp = 0,
		lax = -30,
		laz = -6,
		le = 26,
		rax = -30,
		raz = 6,
		re = 26,
		llx = 34,
		rlx = 30,
	})
	local launch: Spec = {
		air = true,
		oy = 0.14,
		rp = 2,
		ry = -8,
		wp = 6,
		hp = 6,
		lax = 130,
		laz = -18,
		le = 20,
		rax = 130,
		raz = 18,
		re = 20,
		llx = -6,
		lk = 8,
		rlx = -10,
		rk = 8,
	}
	local tuck: Spec = {
		air = true,
		oy = 0,
		rp = -4,
		ry = -10,
		wp = -12,
		hp = 0,
		lax = 64,
		laz = -22,
		le = 60,
		rax = 64,
		raz = 22,
		re = 60,
		llx = 44,
		lk = 76,
		rlx = 26,
		rk = 56,
	}
	CLIPS.Jump = freeClip(0.5, {
		{ time = 0, pose = GUARD, ease = nil },
		frame(0.08, crouch, "windup"),
		frame(0.16, launch, "snap"),
		frame(0.3, tuck, "follow"),
		{ time = 0.5, pose = GUARD, ease = "settle" },
	})
end

-- Land: absorb the impact with a deep squat and out-stretched arms, then recover
CLIPS.Land = freeClip(0.32, {
	{ time = 0, pose = GUARD, ease = nil },
	frame(
		0.06,
		withSpec(GUARD_SPEC, {
			drop = 0.52,
			rp = -9,
			ry = -10,
			wp = -24,
			hp = -2,
			lax = 40,
			laz = -34,
			le = 70,
			rax = 40,
			raz = 34,
			re = 70,
			llx = 40,
			llz = -10,
			rlx = 34,
			rlz = 10,
		}),
		"snap"
	),
	frame(
		0.14,
		withSpec(GUARD_SPEC, { drop = 0.46, wp = -20, llz = -8, rlz = 8, llx = 36, rlx = 28 }),
		"hold"
	),
	{ time = 0.32, pose = GUARD, ease = "settle" },
})

-- A hard landing driven on into the ground: down on one knee behind the right fist, held there a moment, and up.
do
	local down: Spec = withSpec(GUARD_SPEC, {
		drop = 1.04,
		oz = -0.3,
		rp = -16,
		ry = 16,
		wp = -46,
		wy = 14,
		hp = 10,
		rAimP = -74,
		re = 4,
		lax = -34,
		laz = 40,
		le = 30,
		llx = 62,
		llz = -8,
		rlx = -34,
		rlz = 10,
	})
	CLIPS.LandingStrike = freeClip(0.5, {
		{ time = 0, pose = GUARD, ease = nil },
		frame(0.05, down, "snap"),
		frame(0.24, withSpec(down, { drop = 0.98, wp = -42 }), "hold"),
		{ time = 0.5, pose = GUARD, ease = "settle" },
	})
end

-- Over the edge of a ring: thrown back, arms and legs looking for something to hold (looped until there is ground).
do
	local back: Spec = {
		air = true,
		rp = 34,
		ry = -10,
		rr = 8,
		wp = 12,
		wy = -10,
		hp = 12,
		lax = 138,
		laz = 46,
		le = 26,
		rax = 96,
		raz = -58,
		re = 40,
		llx = 58,
		lk = 34,
		rlx = 12,
		rk = 62,
	}
	local over: Spec = withSpec(back, {
		rr = -8,
		wy = 12,
		lax = 92,
		laz = 60,
		le = 44,
		rax = 142,
		raz = -44,
		re = 22,
		llx = 16,
		lk = 66,
		rlx = 54,
		rk = 30,
	})
	CLIPS.RingOutFall = {
		duration = 0.88,
		looped = true,
		loopStart = 0.2,
		keyframes = {
			{ time = 0, pose = GUARD, ease = nil },
			frame(0.2, back, "snap"),
			frame(0.54, over, "smooth"),
			frame(0.88, back, "smooth"),
		},
	}
end

-- Elemental Energy charge (looped): low brace, fists clenched at the hips, heaving chest and a
-- slow pulsing power build. loopStart skips the gather-in on repeat.
do
	local gather = withSpec(GUARD_SPEC, {
		drop = 0.4,
		rp = -8,
		ry = -8,
		wp = -22,
		wy = 0,
		hp = -10,
		lax = 14,
		laz = 12,
		le = 112,
		rax = 14,
		raz = -12,
		re = 112,
		llx = 34,
		llz = -12,
		rlx = 22,
		rlz = 12,
	})
	local function pulse(sign: number): Spec
		return withSpec(gather, {
			drop = 0.4 + sign * 0.03,
			wp = -22 + sign * 3,
			hp = -10 + sign * 5,
			wr = sign * 0.6,
			lax = 14 + sign * 6,
			rax = 14 + sign * 6,
			laz = 12 - sign * 5,
			raz = -12 + sign * 5,
		})
	end
	CLIPS.EnergyCharge = {
		duration = 1.0,
		looped = true,
		loopStart = 0.22,
		keyframes = {
			{ time = 0, pose = GUARD, ease = nil },
			frame(0.22, gather, "windup"),
			frame(0.46, pulse(1), "smooth"),
			frame(0.72, pulse(-1), "smooth"),
			frame(1.0, pulse(1), "smooth"),
		},
	}
end

-- Ignition Fist: rear fist raised high behind, explosive lance forward, blast recoil
CLIPS.Fire1EmberBurst = strikeClip({
	duration = 0.95,
	ant = 0.25,
	hold = 0.18,
	follow = 0.17,
	press = 0.03,
	coil = withSpec(GUARD_SPEC, {
		drop = 0.45,
		oz = 0.14,
		rp = -6,
		ry = -36,
		wp = 6,
		wy = -46,
		hp = -2,
		rax = 160,
		raz = -10,
		re = 92,
		lAimP = 8,
		le = 26,
		llx = 34,
		rlx = -6,
	}),
	impact = withSpec(GUARD_SPEC, {
		drop = 0.34,
		oz = -0.95,
		rp = -13,
		ry = 24,
		wp = -30,
		wy = 36,
		hp = -6,
		rAimP = 0,
		re = 2,
		lax = -26,
		laz = 18,
		le = 76,
		llx = 50,
		rlx = -30,
	}),
	followPose = withSpec(GUARD_SPEC, {
		drop = 0.26,
		oz = -0.4,
		rp = 4,
		ry = 8,
		wp = 12,
		wy = 6,
		hp = -8,
		rax = 40,
		raz = -16,
		re = 90,
		lax = 30,
		laz = 8,
		le = 82,
		llx = 32,
		rlx = -12,
	}),
})

-- Crimson Rush: low aggressive preparation (flames gather behind), then a rapid shoulder-first
-- charge: torso turned side-on, lead shoulder driven forward, head tucked, trailing arm thrown back
CLIPS.Fire2BrawlerRush = strikeClip({
	duration = 1.0,
	ant = 0.24,
	hold = 0.19,
	follow = 0.22,
	press = 0.03,
	coil = withSpec(GUARD_SPEC, {
		drop = 0.8,
		oz = 0.25,
		rp = -22,
		ry = 18,
		wp = -26,
		wy = 14,
		hp = -4,
		lax = -46,
		laz = -30,
		le = 24,
		rax = -52,
		raz = 30,
		re = 22,
		llx = 40,
		llz = -14,
		rlx = -34,
		rlz = 14,
	}),
	impact = withSpec(GUARD_SPEC, {
		drop = 0.62,
		oz = -0.9,
		rp = -32,
		ry = 58,
		wp = -22,
		wy = 24,
		hp = -26,
		lax = 38,
		laz = -20,
		le = 112,
		rax = -62,
		raz = 36,
		re = 18,
		llx = 56,
		llz = -10,
		rlx = -44,
		rlz = 8,
	}),
	followPose = withSpec(GUARD_SPEC, {
		drop = 0.5,
		oz = -0.5,
		rp = -14,
		ry = 22,
		wp = -12,
		wy = 8,
		hp = -10,
		lax = 34,
		laz = -12,
		le = 84,
		rax = 28,
		raz = -16,
		re = 80,
		llx = 30,
		rlx = -14,
	}),
})

-- Infernal Roar: the chest swells and the head tips back as the breath is drawn in, then the whole body
-- lunges into a long screaming hold: feet planted wide, fists clenched down and back, head thrust out
CLIPS.Fire3FlameUpper = strikeClip({
	duration = 1.3,
	ant = 0.22,
	hold = 0.18,
	follow = 0.26,
	press = 0.04,
	coil = withSpec(GUARD_SPEC, {
		drop = 0.55,
		rp = 4,
		wp = 26,
		hp = 22,
		lax = -28,
		laz = -54,
		le = 52,
		rax = -28,
		raz = 54,
		re = 52,
		llx = 20,
		llz = -26,
		rlx = 12,
		rlz = 26,
	}),
	impact = withSpec(GUARD_SPEC, {
		drop = 0.66,
		oz = -0.3,
		rp = -16,
		wp = -24,
		hp = 6,
		lax = -34,
		laz = -34,
		le = 26,
		rax = -34,
		raz = 34,
		re = 26,
		llx = 30,
		llz = -34,
		rlx = 10,
		rlz = 34,
	}),
	followPose = withSpec(GUARD_SPEC, {
		drop = 0.6,
		oz = -0.2,
		rp = -12,
		wp = -20,
		hp = 10,
		lax = -30,
		laz = -38,
		le = 30,
		rax = -30,
		raz = 38,
		re = 30,
		llx = 28,
		llz = -32,
		rlx = 10,
		rlz = 32,
	}),
})

-- Awakening: deep crouch, rise into a hover, arms thrown skyward, slow sway, release
do
	local crouch = withSpec(GUARD_SPEC, {
		drop = 0.64,
		rp = -10,
		ry = 0,
		wp = -34,
		wy = 0,
		hp = -16,
		lax = 60,
		laz = 14,
		le = 110,
		rax = 60,
		raz = -14,
		re = 110,
		llx = 40,
		llz = -14,
		rlx = 36,
		rlz = 14,
	})
	local rise: Spec = {
		air = true,
		oy = 0.62,
		rp = 4,
		ry = 0,
		wp = 22,
		hp = 40,
		lax = 158,
		laz = -34,
		le = 12,
		rax = 158,
		raz = 34,
		re = 12,
		llx = -6,
		llz = -10,
		lk = 30,
		rlx = -14,
		rlz = 10,
		rk = 42,
	}
	local sway = withSpec(rise, { oy = 0.68, wr = 1.5, laz = -52, raz = 52, lax = 150, rax = 150 })
	local sway2 = withSpec(sway, { oy = 0.66, wr = -1.5 })
	CLIPS.Awakening = freeClip(1.25, {
		{ time = 0, pose = GUARD, ease = nil },
		frame(0.28, crouch, "windup"),
		frame(0.52, rise, "snap"),
		frame(0.72, sway, "follow"),
		frame(0.86, sway2, "hold"),
		{ time = 1.25, pose = GUARD, ease = "settle" },
	})
end

-- Player-facing names used in design docs and the task list
local CLIP_ALIASES: { [string]: string } = {
	Dash = "DirectionalDash",
	IgnitionFist = "Fire1EmberBurst",
	CrimsonRush = "Fire2BrawlerRush",
	InfernalRoar = "Fire3FlameUpper",
}

ClipLibrary.CLIPS = CLIPS
ClipLibrary.MELEE_DEFS =
	{ MeleeHit1 = MELEE1, MeleeHit2 = MELEE2, MeleeHit3 = MELEE3, MeleeHit4 = MELEE4 }
ClipLibrary.OVERSHOOT = OVERSHOOT
ClipLibrary.ALIASES = CLIP_ALIASES
ClipLibrary.GUARD_SPEC = GUARD_SPEC
ClipLibrary.GUARD = GUARD
ClipLibrary.FALL = FALL
ClipLibrary.SNAP_SECONDS = SNAP_SECONDS
ClipLibrary.computeCombatIdlePose = computeCombatIdlePose
ClipLibrary.computeRunPose = computeRunPose
ClipLibrary.strikeClip = strikeClip
ClipLibrary.freeClip = freeClip
ClipLibrary.frame = frame

return ClipLibrary
