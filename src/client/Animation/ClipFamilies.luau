--!strict
--[[
	Generated and extended procedural clip families, layered on top of ClipLibrary's core clips.

	Families (each clip is registered with metadata in INFO):
	  Combo      MeleeHit1..4 at two lower health tiers; the unsuffixed name is full health
	               "MeleeHit2"                 crisp, upright, snappy
	               "MeleeHit2.Mid"             heavier, hunched, tighter guard
	               "MeleeHit2.Low"             ragged, lunging, all-in haymaker, open guard
	  Defense    BlockHit
	  Reaction   HitLight, HitHeavy, Stagger (loop)
	  Shock      ShockSlide, which hands over to ShockStagger
	  Emote      EmoteIgnite, EmoteCheer, EmoteFlare, EmoteRoar; the others are ExpressionClips'
	What a class does its own way is ClassClips', ClassMoves' and PlaceClips'.

	Everything is built from Specs (see PoseBuilder), so the R15 joint set, foot planting, aim and head
	lock are identical to the core clips. No clip uses vibration: weight comes from clean recoil.
]]

local ClassClips = require("./ClassClips")
local ClassMoves = require("./ClassMoves")
local ClipLibrary = require("./ClipLibrary")
local ExpressionClips = require("./ExpressionClips")
local PlaceClips = require("./PlaceClips")
local PoseBuilder = require("./PoseBuilder")

type Spec = PoseBuilder.Spec
type ClipDef = PoseBuilder.ClipDef
type Keyframe = PoseBuilder.Keyframe
type EaseKind = PoseBuilder.EaseKind
type StrikeDef = ClipLibrary.StrikeDef

export type ClipInfo = {
	family: string,
	tier: string?,
	class: string?,
}

export type Tier = "High" | "Mid" | "Low"

local withSpec = PoseBuilder.withSpec
local GUARD = ClipLibrary.GUARD
local GUARD_SPEC = ClipLibrary.GUARD_SPEC
local CLIPS = ClipLibrary.CLIPS
local strikeClip = ClipLibrary.strikeClip
local freeClip = ClipLibrary.freeClip
local frame = ClipLibrary.frame

local ClipFamilies = {}

local INFO: { [string]: ClipInfo } = {}

local function register(name: string, clip: ClipDef, info: ClipInfo)
	assert(CLIPS[name] == nil, "duplicate clip " .. name)
	CLIPS[name] = clip
	INFO[name] = info
end

local function G(over: Spec): Spec
	return withSpec(GUARD_SPEC, over)
end

--------------------------------------------------------------------------------
-- Tag the core clips
--------------------------------------------------------------------------------

local CORE_FAMILIES: { [string]: string } = {
	MeleeHit1 = "Combo",
	MeleeHit2 = "Combo",
	MeleeHit3 = "Combo",
	MeleeHit4 = "Combo",
	DirectionalDash = "Movement",
	DashBack = "Movement",
	DashLeft = "Movement",
	DashRight = "Movement",
	Slide = "Movement",
	LandingStrike = "Combo",
	RingOutFall = "Reaction",
	Jump = "Movement",
	Land = "Movement",
	Block = "Defense",
	EnergyCharge = "Ult",
	Fire1EmberBurst = "Ability",
	Fire2BrawlerRush = "Ability",
	Fire3FlameUpper = "Ability",
}
for name, family in CORE_FAMILIES do
	INFO[name] = { family = family }
end

--------------------------------------------------------------------------------
-- Combo: health tiers
--------------------------------------------------------------------------------

local STRIKER: { [string]: string } =
	{ MeleeHit1 = "L", MeleeHit2 = "R", MeleeHit3 = "L", MeleeHit4 = "R" }

type Patch = {
	duration: number?, -- multiplier
	ant: number?,
	hold: number?,
	follow: number?,
	press: number?,
	mul: Spec?, -- multiplies fields that exist
	add: Spec?, -- adds to fields (drop only when the spec already plants its feet)
	-- guard-arm tweaks: swing forward/up, elbow flex, inward tuck (sign handled per side)
	guardX: number?,
	guardE: number?,
	guardIn: number?,
	lean: number?, -- roll toward the striking side (positive = toward it)
}

local function tweakSpec(spec: Spec, patch: Patch, striker: string): Spec
	local out: Spec = table.clone(spec)
	local o = out :: any
	if patch.mul then
		for key, factor in patch.mul :: any do
			if type(o[key]) == "number" then
				o[key] = o[key] * factor
			end
		end
	end
	if patch.add then
		for key, delta in patch.add :: any do
			if key ~= "drop" or o.drop ~= nil then
				o[key] = (o[key] or 0) + delta
			end
		end
	end
	-- the arm that is NOT striking is the guard arm
	local guardIsLeft = striker == "R"
	local ax, ae, az =
		if guardIsLeft then "lax" else "rax",
		if guardIsLeft then "le" else "re",
		if guardIsLeft then "laz" else "raz"
	if patch.guardX then
		o[ax] = (o[ax] or 0) + patch.guardX
	end
	if patch.guardE then
		o[ae] = (o[ae] or 0) + patch.guardE
	end
	if patch.guardIn then
		-- left arm: +Z is inward; right arm: -Z is inward
		o[az] = (o[az] or 0) + (if guardIsLeft then patch.guardIn else -patch.guardIn)
	end
	if patch.lean then
		o.rr = (o.rr or 0) + (if striker == "L" then patch.lean else -patch.lean)
	end
	return out
end

local function patchDef(def: StrikeDef, patch: Patch, striker: string): StrikeDef
	local duration = def.duration * (patch.duration or 1)
	return {
		duration = duration,
		ant = patch.ant or def.ant,
		hold = patch.hold or def.hold,
		follow = patch.follow or def.follow,
		press = patch.press or def.press,
		coil = tweakSpec(def.coil, patch, striker),
		impact = tweakSpec(def.impact, patch, striker),
		followPose = tweakSpec(def.followPose, patch, striker),
	}
end

local TIER_PATCHES: { [string]: Patch } = {
	-- heavier, hunched, tighter guard, a little more lunge
	Mid = {
		duration = 1.08,
		ant = 0.24,
		mul = { oz = 1.1 },
		add = { wp = -5, rp = -2, hp = -3, drop = 0.05 },
		guardX = 6,
		guardE = 10,
		guardIn = 6,
	},
	-- ragged all-in haymakers: huge lunge and torque, body falling into the swing, guard dropped open
	Low = {
		duration = 1.12,
		ant = 0.24,
		hold = 0.18,
		follow = 0.16,
		press = 0.06,
		mul = { oz = 1.45, wy = 1.2, ry = 1.15 },
		add = { wp = -9, rp = -4, hp = -8, drop = -0.02 },
		guardX = -22,
		guardE = -24,
		guardIn = -8,
		lean = 7,
	},
}

local MELEE_DEFS: { [string]: StrikeDef } = ClipLibrary.MELEE_DEFS
for hit, base in MELEE_DEFS do
	for tier, patch in TIER_PATCHES do
		register(
			hit .. "." .. tier,
			strikeClip(patchDef(base, patch, STRIKER[hit])),
			{ family = "Combo", tier = tier }
		)
	end
end

--------------------------------------------------------------------------------
-- Small authoring helpers for the remaining families
--------------------------------------------------------------------------------

ClassMoves.registerAll(register :: any)
PlaceClips.registerAll(register :: any)
ExpressionClips.registerAll(register :: any)
ClassClips.registerAll(register :: any, function(def, hit, tier): StrikeDef
	return patchDef(def, TIER_PATCHES[tier], STRIKER[hit])
end)

type Beat = { any }

-- Sequence from the stance: { time, spec, ease } beats, settling back into GUARD at `duration`.
local function seq(duration: number, beats: { Beat }): ClipDef
	local frames: { Keyframe } = { { time = 0, pose = GUARD, ease = nil } }
	for _, beat in beats do
		table.insert(frames, frame(beat[1] :: number, beat[2] :: Spec, beat[3] :: EaseKind?))
	end
	table.insert(frames, { time = duration, pose = GUARD, ease = "settle" })
	return freeClip(duration, frames)
end

-- Looping sequence: beats after `loopStart` repeat; the last beat should match the first loop beat.
local function loopSeq(duration: number, loopStart: number, beats: { Beat }): ClipDef
	local frames: { Keyframe } = { { time = 0, pose = GUARD, ease = nil } }
	for _, beat in beats do
		table.insert(frames, frame(beat[1] :: number, beat[2] :: Spec, beat[3] :: EaseKind?))
	end
	return { duration = duration, looped = true, loopStart = loopStart, keyframes = frames }
end

local BRACE = ClipLibrary.BRACE_SPEC

--------------------------------------------------------------------------------
-- Defense
--------------------------------------------------------------------------------

register(
	"BlockHit",
	seq(0.3, {
		{ 0.0, BRACE, "smooth" },
		{
			0.05,
			withSpec(
				BRACE,
				{ oz = 0.2, rp = 4, wp = -9, hp = -3, drop = 0.46, lax = 78, rax = 78 }
			),
			"snap",
		},
		{ 0.13, withSpec(BRACE, { oz = 0.1, drop = 0.42 }), "hold" },
	}),
	{ family = "Defense" }
)

--------------------------------------------------------------------------------
-- Hit reactions
--------------------------------------------------------------------------------

register(
	"HitLight",
	seq(0.32, {
		{
			0.05,
			G({
				drop = 0.28,
				oz = 0.22,
				rp = 3,
				ry = -18,
				wp = 8,
				hp = 16,
				lax = 40,
				laz = -20,
				le = 80,
				rax = 34,
				raz = 20,
				re = 90,
			}),
			"snap",
		},
		{ 0.12, G({ drop = 0.26, oz = 0.18, rp = 2, wp = 5, hp = 10 }), "hold" },
	}),
	{ family = "Reaction" }
)

register(
	"HitHeavy",
	seq(0.6, {
		{
			0.07,
			G({
				drop = 0.34,
				oz = 0.5,
				rp = 9,
				ry = -10,
				wp = 20,
				hp = 22,
				lax = 18,
				laz = -50,
				le = 44,
				rax = 18,
				raz = 50,
				re = 44,
				llx = 12,
				rlx = 30,
			}),
			"snap",
		},
		{
			0.22,
			G({
				drop = 0.3,
				oz = 0.6,
				rp = 11,
				ry = -6,
				wp = 24,
				hp = 24,
				lax = 10,
				laz = -58,
				le = 30,
				rax = 10,
				raz = 58,
				re = 30,
				llx = 8,
				rlx = 34,
			}),
			"hold",
		},
		{
			0.42,
			G({
				drop = 0.32,
				oz = 0.28,
				rp = 2,
				wp = 4,
				hp = 6,
				lax = 50,
				laz = -22,
				le = 70,
				rax = 46,
				raz = 22,
				re = 76,
			}),
			"follow",
		},
	}),
	{ family = "Reaction" }
)

-- Dizzy, slow sway: large slow roll/yaw only, no vibration
do
	local function swayPose(side: number): Spec
		return G({
			drop = 0.34,
			rp = 4,
			ry = side * 10,
			rr = side * 6,
			wp = 6,
			wr = -side * 5,
			hp = 10,
			lax = 18,
			laz = -26,
			le = 46,
			rax = 14,
			raz = 26,
			re = 52,
		})
	end
	register(
		"Stagger",
		loopSeq(1.6, 0.0, {
			{ 0.0, swayPose(1), "smooth" },
			{ 0.8, swayPose(-1), "smooth" },
			{ 1.6, swayPose(1), "smooth" },
		}),
		{ family = "Reaction" }
	)
end

--------------------------------------------------------------------------------
-- Knocked off balance: a parried attacker slides, a broken guard staggers (Feedback/GuardFx)
--------------------------------------------------------------------------------

do
	-- Wide, low, hips dropped, torso driven into the blast, forearms crossed over the face. The stance
	-- solver keeps both soles on the ground, so the feet look planted hard.
	-- (Left arm Z+ = inward, right arm Z- = inward: the forearms cross in front of the face.)
	local brace = G({
		drop = 0.8,
		rp = -14,
		ry = -6,
		wp = -32,
		wy = 4,
		hp = -14,
		lax = 96,
		laz = 34,
		le = 132,
		rax = 96,
		raz = -34,
		re = 132,
		llx = 44,
		llz = -36,
		rlx = -16,
		rlz = 36,
	})
	-- Driven backwards, but leaning INTO the wave, heels dug in, forearms over the face
	register(
		"ShockSlide",
		seq(1.0, {
			{
				0.1,
				withSpec(brace, { drop = 0.62, oz = 0.5, wp = -26, rp = -10, llx = 30, rlx = 34 }),
				"snap",
			},
			{
				0.55,
				withSpec(brace, { drop = 0.76, oz = 0.75, wp = -30, rp = -12, llx = 36, rlx = 40 }),
				"hold",
			},
			{
				0.82,
				withSpec(brace, {
					drop = 0.54,
					oz = 0.25,
					wp = -14,
					lax = 78,
					laz = 8,
					rax = 78,
					raz = -8,
					le = 110,
					re = 110,
				}),
				"follow",
			},
		}),
		{ family = "Shock" }
	)

	register(
		"ShockStagger",
		seq(0.75, {
			{
				0.1,
				G({
					drop = 0.2,
					oz = 0.3,
					rp = 8,
					ry = -4,
					wp = 14,
					hp = 16,
					lax = 10,
					laz = -60,
					le = 24,
					rax = 24,
					raz = 40,
					re = 40,
					llx = -12,
					lk = 10,
					rlx = 36,
					rk = 60,
					air = true,
					oy = -0.1,
				}),
				"snap",
			},
			{
				0.38,
				G({
					drop = 0.4,
					oz = 0.12,
					rp = -4,
					wp = -6,
					hp = 2,
					lax = 44,
					laz = -26,
					le = 72,
					rax = 40,
					raz = 26,
					re = 80,
					llx = 20,
					rlx = -14,
				}),
				"follow",
			},
		}),
		{ family = "Shock" }
	)
end

--------------------------------------------------------------------------------
-- Inferno Awakening cutscene pose and four of the gestures
--------------------------------------------------------------------------------

do
	-- Crouched one-fist ground slam: fist raised, driven into the dirt, head down in the glow, then the
	-- head snaps up and the arms flare as the power lights
	local slam = G({
		drop = 0.95,
		oz = -0.2,
		rp = -22,
		wp = -38,
		hp = -34,
		lax = -30,
		laz = -34,
		le = 54,
		rax = 24,
		raz = -6,
		re = 8,
		llx = 62,
		llz = -26,
		rlx = -38,
		rlz = 22,
	})
	register(
		"AwakeningSlam",
		seq(2.0, {
			{
				0.08,
				withSpec(slam, { rax = 150, re = 70, wp = -18, hp = -10, drop = 0.7 }),
				"windup",
			},
			{ 0.2, slam, "snap" },
			{ 0.66, withSpec(slam, { hp = -38, wp = -42 }), "hold" },
			{
				0.84,
				G({
					drop = 0.4,
					rp = 6,
					wp = 20,
					hp = 26,
					lax = 6,
					laz = -66,
					le = 40,
					rax = 6,
					raz = 66,
					re = 40,
					llx = 22,
					llz = -26,
					rlx = 12,
					rlz = 26,
				}),
				"snap",
			},
			{
				1.5,
				G({
					drop = 0.34,
					wp = 14,
					hp = 16,
					lax = 10,
					laz = -52,
					le = 54,
					rax = 10,
					raz = 52,
					re = 54,
				}),
				"smooth",
			},
		}),
		{ family = "Ult" }
	)

	-- Fist-ignite smirk: arms wide, then both fists smacked together in front of the chest, a small nod
	local fists = G({
		drop = 0.3,
		wp = -6,
		hp = -12,
		lax = 78,
		laz = 22,
		le = 112,
		rax = 78,
		raz = -22,
		re = 112,
		llx = 20,
		llz = -14,
		rlx = 14,
		rlz = 14,
	})
	register(
		"EmoteIgnite",
		seq(1.7, {
			{
				0.22,
				G({
					drop = 0.3,
					wp = 6,
					hp = 6,
					lax = 30,
					laz = -74,
					le = 70,
					rax = 30,
					raz = 74,
					re = 70,
					llx = 20,
					llz = -22,
					rlx = 14,
					rlz = 22,
				}),
				"windup",
			},
			{ 0.38, fists, "snap" },
			{ 1.2, withSpec(fists, { hp = -4, wp = -2 }), "hold" },
		}),
		{ family = "Emote" }
	)

	-- Both arms up, twice, on the toes for the second
	local up = G({
		drop = 0.06,
		wp = 8,
		hp = 12,
		lax = 166,
		laz = -18,
		le = 14,
		rax = 172,
		raz = 14,
		re = 10,
		llx = 10,
		rlx = -6,
	})
	register(
		"EmoteCheer",
		seq(1.7, {
			{
				0.18,
				G({ drop = 0.42, wp = -14, lax = 60, le = 120, rax = 60, re = 120 }),
				"windup",
			},
			{ 0.32, up, "snap" },
			{ 0.62, withSpec(up, { drop = 0.3, wp = -2, le = 60, re = 60 }), "settle" },
			{ 0.8, withSpec(up, { wp = 12, hp = 16 }), "snap" },
			{ 1.25, up, "hold" },
		}),
		{ family = "Emote" }
	)
	-- One arm straight up with something in the hand, the other shading the eyes to watch it go
	local aloft = G({
		drop = 0.08,
		ry = 12,
		wp = 6,
		hp = 26,
		rax = 178,
		raz = 6,
		re = 2,
		lax = 112,
		laz = 16,
		le = 118,
		llx = 12,
		rlx = -10,
	})
	register(
		"EmoteFlare",
		seq(2.2, {
			{
				0.24,
				G({ drop = 0.34, ry = -16, wp = -10, rax = 20, re = 60, lax = 30, le = 40 }),
				"windup",
			},
			{ 0.4, aloft, "snap" },
			{ 1.7, withSpec(aloft, { hp = 38, wp = 9 }), "smooth" },
		}),
		{ family = "Emote" }
	)

	-- Dragon roar flex: chest out, head back, arms flexed high and wide, held while the wing and aura flare
	local flex = G({
		drop = 0.5,
		wp = 28,
		hp = 24,
		lax = 24,
		laz = -78,
		le = 132,
		rax = 24,
		raz = 78,
		re = 132,
		llx = 26,
		llz = -30,
		rlx = 16,
		rlz = 30,
	})
	register(
		"EmoteRoar",
		seq(2.4, {
			{
				0.2,
				G({
					drop = 0.7,
					wp = -22,
					hp = -8,
					lax = -10,
					laz = -30,
					le = 90,
					rax = -10,
					raz = 30,
					re = 90,
					llx = 26,
					llz = -24,
					rlx = 16,
					rlz = 24,
				}),
				"windup",
			},
			{ 0.42, flex, "snap" },
			{ 1.8, withSpec(flex, { wp = 32, hp = 28 }), "hold" },
		}),
		{ family = "Emote" }
	)
end

--------------------------------------------------------------------------------
-- Sky-drop spawn: the one-foot-down dive and the one-foot-planted landing
--------------------------------------------------------------------------------

do
	-- One-foot-down dive, an upright body falling feet first toward the landing spot:
	--   lead leg (right)   nearly straight and a touch forward, toes pointed, braced for the ground
	--   trail leg (left)   thigh high, knee folded to 122 degrees, tucked across the body
	--   torso / head       leaning back and a little to the side, the head looking down at the landing
	--   arms               right arm trails back and down as a counterweight, left reaches out and forward
	local dive = {
		air = true,
		oy = 0,
		rp = 8,
		ry = -8,
		rr = 4,
		wp = 6,
		wr = 3,
		hp = -32,
		rlx = 14,
		rlz = 3,
		rk = 8,
		ran = -30,
		llx = 78,
		llz = 8,
		lk = 122,
		lan = 20,
		rax = -48,
		raz = 14,
		re = 22,
		lax = 55,
		laz = -62,
		le = 12,
	}
	register(
		"SkyDive",
		loopSeq(1.2, 0.1, {
			{ 0.1, withSpec(dive, { rr = 6, lax = 50, rax = -52, lk = 126 }), "smooth" },
			{ 0.7, withSpec(dive, { rr = 2, lax = 60, rax = -44, lk = 118, llx = 82 }), "smooth" },
			{ 1.2, withSpec(dive, { rr = 6, lax = 50, rax = -52, lk = 126 }), "smooth" },
		}),
		{ family = "Spawn" }
	)

	-- Touchdown: the lead (right) foot plants hard, the other knee drops behind it, the left fist
	-- braces the ground and the right arm flares back; the body absorbs deeper first, then settles
	local land = {
		air = true,
		oy = -0.85,
		rp = -14,
		ry = 10,
		wp = -34,
		hp = 40,
		lax = 62,
		laz = -8,
		le = 14,
		rax = -36,
		raz = 40,
		re = 24,
		llx = -34,
		lk = 104,
		rlx = 88,
		rk = 96,
	}
	register("SuperheroLanding", {
		duration = 1.8,
		looped = false,
		loopStart = 0,
		keyframes = {
			-- starts exactly on the dive pose, so the snap into the crouch has no pop
			{ time = 0, pose = PoseBuilder.build(dive), ease = nil },
			-- the absorb goes deeper than the resting crouch, then the weight settles into it
			frame(0.06, withSpec(land, { oy = -1.15, wp = -42, hp = 8, lax = 72 }), "snap"),
			frame(0.24, land, "settle"),
			-- held planted, breathing once under the weight, before it lets go
			frame(0.7, withSpec(land, { oy = -0.95, wp = -36, hp = 42 }), "hold"),
			frame(1.15, withSpec(land, { oy = -0.9, hp = 44 }), "hold"),
			{ time = 1.8, pose = GUARD, ease = "settle" },
		},
		phases = { anticipation = 0.0, snap = 0.035, hold = 0.52, follow = 0.0, settle = 0.36 },
	}, { family = "Spawn" })
end

--------------------------------------------------------------------------------
-- Classes: stance patches (idle + locomotion personality)
--------------------------------------------------------------------------------

local CLASS_STANCES: { [string]: Spec } = {
	InfernoBrawler = {},
	VoltHerald = {
		drop = 0.24,
		ry = -26,
		wp = -10,
		lax = 58,
		laz = -12,
		le = 88,
		rax = 20,
		raz = 14,
		re = 62,
		llx = 28,
		rlx = -20,
	},
	RimeWarden = {
		drop = 0.12,
		ry = -8,
		wp = -3,
		hp = 1,
		lax = 34,
		le = 78,
		rax = 48,
		re = 104,
		llx = 10,
		rlx = -8,
	},
	DawnTemplar = {
		drop = 0.14,
		ry = -12,
		wp = -5,
		lax = 62,
		laz = -6,
		le = 74,
		rax = 40,
		raz = 6,
		re = 92,
		llx = 14,
		rlx = -10,
	},
}

--------------------------------------------------------------------------------
-- Names, resolution, registry queries
--------------------------------------------------------------------------------

export type Context = {
	tier: Tier,
	class: string,
}

-- The clip a name stands for here: a class's own of that name, and of a strike the one for the fighter's health.
function ClipFamilies.resolveName(name: string, ctx: Context?): string
	if ctx then
		local own = ctx.class .. "." .. name
		if CLIPS[own] then
			local hurt = own .. "." .. ctx.tier
			return if CLIPS[hurt] then hurt else own
		end
	end
	if ctx and ctx.tier ~= "High" and STRIKER[name] then
		return name .. "." .. ctx.tier
	end
	return name
end

function ClipFamilies.resolve(name: string, ctx: Context?): (ClipDef?, string)
	local resolved = ClipFamilies.resolveName(name, ctx)
	return CLIPS[resolved], resolved
end

function ClipFamilies.hasClip(name: string): boolean
	return CLIPS[name] ~= nil
end

function ClipFamilies.getInfo(name: string): ClipInfo?
	return INFO[name]
end

-- Sorted names of every registered clip
function ClipFamilies.getClipNames(): { string }
	local out: { string } = {}
	for name in CLIPS do
		table.insert(out, name)
	end
	table.sort(out)
	return out
end

function ClipFamilies.countByFamily(): { [string]: number }
	local counts: { [string]: number } = {}
	for name in CLIPS do
		local info = INFO[name]
		local family = if info then info.family else "Untagged"
		counts[family] = (counts[family] or 0) + 1
	end
	return counts
end

-- Health fraction -> tier, with a small hysteresis so a hit at the threshold cannot flicker the tier.
function ClipFamilies.tierForHealth(fraction: number, current: Tier?): Tier
	local f = math.clamp(fraction, 0, 1)
	local pad = 0.03
	local midLine, lowLine = 0.66, 0.33
	if current == "Mid" then
		midLine += pad
		lowLine -= pad
	elseif current == "Low" then
		lowLine += pad
	elseif current == "High" then
		midLine -= pad
	end
	if f <= lowLine then
		return "Low"
	elseif f <= midLine then
		return "Mid"
	end
	return "High"
end

function ClipFamilies.getStancePatch(class: string): Spec?
	return CLASS_STANCES[class]
end

-- Picks the dash clip from the move direction in character space (x = right, z = back).
function ClipFamilies.dashClipFor(localX: number, localZ: number): string
	if math.abs(localX) < 0.1 and math.abs(localZ) < 0.1 then
		return "DirectionalDash"
	end
	if math.abs(localZ) >= math.abs(localX) then
		return if localZ < 0 then "DirectionalDash" else "DashBack"
	end
	return if localX > 0 then "DashRight" else "DashLeft"
end

function ClipFamilies.getGait(class: string): ClassClips.Gait?
	return ClassClips.GAITS[class]
end

function ClipFamilies.getWalk(class: string): ClassClips.Gait?
	return ClassClips.WALKS[class]
end

local STROLL, HASTE = 21, 27 -- studs a second: up to one a fighter walks, from the other it runs

-- How much of a run the pace is, 0 to 1.
function ClipFamilies.haste(speed: number): number
	return math.clamp((speed - STROLL) / (HASTE - STROLL), 0, 1)
end

function ClipFamilies.hasClass(class: string): boolean
	return CLASS_STANCES[class] ~= nil
end

ClipFamilies.CLIPS = CLIPS
-- A finished clip may hand over to a follow-up instead of dropping to idle
ClipFamilies.CHAINS = { ShockSlide = "ShockStagger" } :: { [string]: string }

return ClipFamilies
