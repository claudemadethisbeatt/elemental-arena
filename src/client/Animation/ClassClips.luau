--!strict
--[[
	How the Volt Herald, the Rime Warden and the Dawn Templar move: their own four strikes, dash, guard, three abilities,
	Awakening, landing and victory, plus the falls, bows and poses every class shares. The other dashes, the leap, the
	charge and the long Awakenings are in ClassMoves. Each is authored as Specs
	(PoseBuilder), so the thirteen joints, planted feet, aim and head lock are the core library's own.

	A clip named "<Class>.<Clip>" is what "<Clip>" means for that class (ClipFamilies.resolveName), so nothing that plays a
	clip has to know there are classes. The Inferno Brawler has none: its clips are the library's.

	  Volt    upright and side-on, elbows in, weight on the front foot: short snaps that are back before they land
	  Rime    tall and still, open hands, the reach of a spear: every strike is placed, then held
	  Dawn    square and low, both hands on an unseen hilt: the hips turn first and the blade follows
]]

local ClipLibrary = require("./ClipLibrary")
local PoseBuilder = require("./PoseBuilder")

type Spec = PoseBuilder.Spec
type ClipDef = PoseBuilder.ClipDef
type EaseKind = PoseBuilder.EaseKind
type StrikeDef = ClipLibrary.StrikeDef

export type Gait = ClipLibrary.Gait
type Register = (
	name: string,
	clip: ClipDef,
	info: { family: string, class: string?, tier: string? }
) -> ()

local withSpec = PoseBuilder.withSpec
local GUARD_SPEC = ClipLibrary.GUARD_SPEC
local GUARD = ClipLibrary.GUARD
local strikeClip = ClipLibrary.strikeClip
local freeClip = ClipLibrary.freeClip
local frame = ClipLibrary.frame

local ClassClips = {}

local function G(over: Spec): Spec
	return withSpec(GUARD_SPEC, over)
end

local function strike(
	duration: number,
	shape: { number }, -- anticipation, hold, follow-through, as shares of the clip
	coil: Spec,
	impact: Spec,
	followPose: Spec,
	press: number?
): StrikeDef
	return {
		duration = duration,
		ant = shape[1],
		hold = shape[2],
		follow = shape[3],
		press = press,
		coil = G(coil),
		impact = G(impact),
		followPose = G(followPose),
	}
end

local SNAP, PLACED, SWUNG = { 0.2, 0.15, 0.15 }, { 0.24, 0.24, 0.14 }, { 0.28, 0.18, 0.2 }

ClassClips.STRIKES = {
	VoltHerald = {
		-- a fencer's touch: the whole body turned edge-on behind two straight fingers, the back hand thrown behind
		MeleeHit1 = strike(0.32, SNAP, {
			drop = 0.34,
			oz = 0.08,
			ry = -46,
			wy = -6,
			wp = 4,
			lax = 66,
			laz = 24,
			le = 140,
			rax = -20,
			raz = 34,
			re = 40,
		}, {
			drop = 0.46,
			oz = -0.75,
			ry = -66,
			wy = -14,
			wp = -4,
			lAimP = 6,
			le = 0,
			rax = -54,
			raz = 46,
			re = 6,
			llx = 58,
			rlx = -38,
		}, {
			drop = 0.34,
			oz = -0.3,
			ry = -50,
			wy = -4,
			lax = 60,
			le = 104,
			rax = -10,
			raz = 34,
			re = 50,
		}),
		-- and the arm that was behind comes round flat, backhand, on a turning heel
		MeleeHit2 = strike(0.34, SNAP, {
			drop = 0.3,
			oz = 0,
			ry = -58,
			wy = -44,
			wp = -4,
			rax = 40,
			raz = -60,
			re = 118,
			lax = 34,
			laz = 20,
			le = 128,
		}, {
			drop = 0.22,
			oz = -0.5,
			ry = 34,
			wy = 26,
			wp = 2,
			wr = -8,
			rax = 86,
			raz = 52,
			re = 4,
			lax = -30,
			laz = -20,
			le = 60,
			llx = 10,
			rlx = 30,
			rlz = 10,
		}, {
			drop = 0.26,
			oz = -0.25,
			ry = 10,
			wy = 14,
			rax = 70,
			raz = 60,
			re = 40,
			lax = 20,
			le = 100,
		}),
		-- a rising elbow off the front foot
		MeleeHit3 = strike(0.38, SNAP, {
			drop = 0.4,
			oz = 0.08,
			wy = 34,
			wp = -18,
			lax = 20,
			laz = -20,
			le = 140,
			rax = 60,
			re = 118,
		}, {
			drop = 0.16,
			oz = -0.6,
			ry = -40,
			wy = -36,
			wp = -4,
			lax = 104,
			laz = -34,
			le = 142,
			rax = 58,
			re = 120,
			llx = 44,
			rlx = -22,
		}, { drop = 0.22, oz = -0.4, wy = -14, lax = 78, laz = -20, le = 120, rax = 56, re = 116 }),
		-- the axe: both fists up, then straight down like a strike of lightning
		MeleeHit4 = strike(0.62, { 0.27, 0.2, 0.15 }, {
			drop = 0.12,
			oz = 0.1,
			ry = 0,
			wp = 14,
			wy = 0,
			hp = 12,
			lax = 168,
			laz = 8,
			le = 50,
			rax = 168,
			raz = -8,
			re = 50,
			llx = 24,
			rlx = -18,
		}, {
			drop = 0.5,
			oz = -0.9,
			ry = 0,
			wp = -36,
			wy = 0,
			hp = 4,
			lax = 46,
			laz = 12,
			le = 8,
			rax = 46,
			raz = -12,
			re = 8,
			llx = 52,
			rlx = -30,
		}, {
			drop = 0.42,
			oz = -0.8,
			ry = -8,
			wp = -26,
			lax = 34,
			laz = 6,
			le = 36,
			rax = 34,
			raz = -6,
			re = 36,
			llx = 44,
			rlx = -24,
		}, 0.03),
		-- one step, body flat to the line, arms trailing like a comet's tail
		DirectionalDash = strike(
			0.36,
			{ 0.14, 0.24, 0.18 },
			{ drop = 0.36, oz = 0.05, rp = -14, wp = -12, lax = -30, le = 40, rax = 70, re = 60 },
			{
				drop = 0.42,
				oz = -1,
				rp = -32,
				ry = -8,
				wp = -14,
				lax = -72,
				laz = -6,
				le = 6,
				rax = 128,
				raz = 4,
				re = 8,
				llx = 62,
				rlx = -46,
			},
			{
				drop = 0.3,
				oz = -0.8,
				rp = -20,
				wp = -10,
				lax = -30,
				le = 40,
				rax = 70,
				re = 60,
				llx = 40,
				rlx = -26,
			}
		),
		-- Arc Lash: a whip off the back shoulder
		Fire1EmberBurst = strike(0.62, { 0.3, 0.16, 0.24 }, {
			drop = 0.3,
			oz = 0.12,
			ry = -34,
			wy = -44,
			wp = 2,
			rax = 118,
			raz = 38,
			re = 118,
			lax = 58,
			le = 60,
		}, {
			drop = 0.32,
			oz = -0.6,
			ry = 22,
			wy = 40,
			wp = -18,
			rAimP = -4,
			rAimY = 14,
			re = 4,
			lax = 20,
			laz = -30,
			le = 70,
			llx = 42,
			rlx = -26,
		}, {
			drop = 0.28,
			oz = -0.5,
			ry = 26,
			wy = 34,
			rax = 22,
			raz = -44,
			re = 30,
			lax = 30,
			le = 80,
		}),
		-- Skybolt Step: gone from the crouch, back in it on the other side
		Fire2BrawlerRush = strike(0.62, { 0.3, 0.22, 0.2 }, {
			drop = 0.62,
			oz = 0.2,
			rp = -18,
			wp = -20,
			lax = -40,
			laz = -20,
			le = 30,
			rax = 20,
			re = 130,
			llx = 44,
			rlx = -30,
		}, {
			drop = 0.36,
			oz = -1.1,
			rp = -26,
			ry = 14,
			wy = 24,
			wp = -14,
			rAimP = 0,
			re = 2,
			lax = -70,
			laz = -10,
			le = 8,
			llx = 64,
			rlx = -48,
		}, {
			drop = 0.5,
			oz = -0.6,
			rp = -12,
			wp = -20,
			rax = 60,
			re = 60,
			lax = -20,
			le = 50,
			llx = 46,
			rlx = -20,
		}),
		-- Thunder Bell: arms wide, then the clap
		Fire3FlameUpper = strike(0.88, { 0.36, 0.22, 0.16 }, {
			drop = 0.14,
			ry = 0,
			wp = 18,
			hp = 14,
			lax = 96,
			laz = -78,
			le = 18,
			rax = 96,
			raz = 78,
			re = 18,
			llz = -10,
			rlz = 10,
		}, {
			drop = 0.46,
			oz = -0.4,
			ry = 0,
			wp = -20,
			hp = 4,
			lAimP = 2,
			lAimY = -6,
			le = 14,
			rAimP = 2,
			rAimY = 6,
			re = 14,
			llx = 34,
			llz = -16,
			rlx = -8,
			rlz = 16,
		}, {
			drop = 0.4,
			oz = -0.3,
			ry = 0,
			wp = -14,
			lax = 70,
			laz = -30,
			le = 40,
			rax = 70,
			raz = 30,
			re = 40,
			llz = -14,
			rlz = 14,
		}, 0.04),
	},
	RimeWarden = {
		-- an open palm set down on the air like a hand on ice, the other folded behind the back
		MeleeHit1 = strike(0.46, PLACED, {
			drop = 0.08,
			oz = 0.05,
			ry = -10,
			wy = 26,
			wp = 6,
			lax = 118,
			laz = -20,
			le = 96,
			rax = -40,
			raz = -10,
			re = 80,
			llx = 12,
			rlx = -4,
		}, {
			drop = 0.14,
			oz = -0.6,
			ry = -22,
			wy = -24,
			wp = 2,
			hp = 2,
			lAimP = -14,
			le = 0,
			rax = -46,
			raz = -14,
			re = 92,
			llx = 34,
			rlx = -20,
		}, {
			drop = 0.12,
			oz = -0.5,
			wy = -14,
			lAimP = -20,
			le = 16,
			rax = -40,
			raz = -10,
			re = 84,
			llx = 28,
			rlx = -14,
		}),
		-- the back hand, low to high
		MeleeHit2 = strike(0.48, PLACED, {
			drop = 0.3,
			oz = 0.08,
			ry = -34,
			wy = -40,
			wp = -12,
			rax = -10,
			raz = 12,
			re = 24,
			lax = 44,
			le = 84,
		}, {
			drop = 0.18,
			oz = -0.6,
			ry = 14,
			wy = 34,
			wp = 0,
			rAimP = 24,
			re = 4,
			lax = 20,
			laz = -18,
			le = 70,
			llx = 40,
			rlx = -30,
		}, {
			drop = 0.2,
			oz = -0.5,
			ry = 10,
			wy = 24,
			rAimP = 34,
			re = 20,
			lax = 24,
			le = 72,
			llx = 34,
			rlx = -22,
		}),
		-- both palms, from the chest
		MeleeHit3 = strike(0.54, PLACED, {
			drop = 0.3,
			oz = 0.12,
			ry = -6,
			wp = -2,
			lax = 40,
			laz = 10,
			le = 134,
			rax = 40,
			raz = -10,
			re = 134,
		}, {
			drop = 0.36,
			oz = -0.75,
			ry = -6,
			wp = -16,
			lAimP = 4,
			lAimY = -4,
			le = 4,
			rAimP = 4,
			rAimY = 4,
			re = 4,
			llx = 48,
			rlx = -30,
		}, {
			drop = 0.3,
			oz = -0.6,
			ry = -8,
			wp = -10,
			lAimP = 0,
			le = 26,
			rAimP = 0,
			re = 26,
			llx = 40,
			rlx = -22,
		}),
		-- a spear thrust with the whole back leg behind it
		MeleeHit4 = strike(0.84, { 0.28, 0.26, 0.14 }, {
			drop = 0.36,
			oz = 0.26,
			ry = -44,
			wy = -36,
			wp = -6,
			rax = 8,
			raz = 14,
			re = 126,
			lAimP = 6,
			le = 10,
			llx = 28,
			rlx = -20,
		}, {
			drop = 0.5,
			oz = -1.15,
			ry = 26,
			wy = 30,
			wp = -22,
			rAimP = 0,
			re = 0,
			lax = -34,
			laz = -26,
			le = 20,
			llx = 62,
			rlx = -48,
		}, {
			drop = 0.42,
			oz = -1,
			ry = 14,
			wy = 18,
			wp = -14,
			rAimP = -6,
			re = 30,
			lax = -10,
			laz = -18,
			le = 40,
			llx = 50,
			rlx = -34,
		}, 0.03),
		-- a glide on the front foot, hands behind
		DirectionalDash = strike(0.48, { 0.16, 0.3, 0.18 }, {
			drop = 0.14,
			oz = 0.05,
			ry = -30,
			wp = 4,
			lax = 20,
			laz = -30,
			le = 30,
			rax = 20,
			raz = 30,
			re = 30,
			llx = 24,
			rlx = -10,
		}, {
			drop = 0.12,
			oz = -0.95,
			rp = -4,
			ry = -52,
			wp = 6,
			wy = 12,
			hp = 4,
			lax = 64,
			laz = -44,
			le = 8,
			rax = -12,
			raz = 78,
			re = 8,
			llx = 34,
			rlx = -44,
		}, {
			drop = 0.14,
			oz = -0.8,
			ry = -44,
			wp = 2,
			lax = 44,
			laz = -34,
			le = 24,
			rax = 6,
			raz = 50,
			re = 24,
			llx = 28,
			rlx = -30,
		}),
		-- Frost Fang: a hand drawn up out of the ground
		Fire1EmberBurst = strike(0.72, { 0.34, 0.22, 0.16 }, {
			drop = 0.56,
			oz = 0.05,
			ry = -10,
			wy = 20,
			wp = -34,
			hp = 0,
			lax = 20,
			le = 6,
			rax = 30,
			re = 90,
			llx = 40,
			rlx = -6,
		}, {
			drop = 0.2,
			oz = -0.45,
			ry = -26,
			wy = -24,
			wp = 2,
			lAimP = 40,
			le = 8,
			rax = 14,
			raz = 18,
			re = 50,
			llx = 38,
			rlx = -20,
		}, { drop = 0.22, oz = -0.35, ry = -22, wy = -14, lAimP = 52, le = 30, rax = 20, re = 60 }),
		-- Glacial Lance: drawn like a bow, thrown like a javelin
		Fire2BrawlerRush = strike(0.8, { 0.38, 0.18, 0.2 }, {
			drop = 0.3,
			oz = 0.24,
			ry = -56,
			wy = -34,
			wp = 8,
			hp = 2,
			rax = 120,
			raz = 24,
			re = 86,
			lAimP = 10,
			le = 4,
			llx = 30,
			rlx = -16,
		}, {
			drop = 0.36,
			oz = -0.8,
			ry = 24,
			wy = 34,
			wp = -24,
			rAimP = 2,
			re = 4,
			lax = -20,
			laz = -30,
			le = 50,
			llx = 52,
			rlx = -40,
		}, {
			drop = 0.32,
			oz = -0.7,
			ry = 26,
			wy = 30,
			wp = -20,
			rax = 24,
			raz = -30,
			re = 26,
			lax = 0,
			laz = -26,
			le = 60,
			llx = 44,
			rlx = -30,
		}),
		-- Shatter Nova: gathered in, then both hands to the floor
		Fire3FlameUpper = strike(1, { 0.38, 0.24, 0.16 }, {
			drop = 0.1,
			ry = 0,
			wp = 8,
			hp = 10,
			lax = 74,
			laz = 26,
			le = 126,
			rax = 74,
			raz = -26,
			re = 126,
			llx = 12,
			rlx = -6,
		}, {
			drop = 0.78,
			oz = -0.2,
			ry = 0,
			wp = -40,
			hp = 6,
			lax = 52,
			laz = -24,
			le = 6,
			rax = 52,
			raz = 24,
			re = 6,
			llx = 48,
			llz = -18,
			rlx = 20,
			rlz = 18,
		}, {
			drop = 0.66,
			oz = -0.2,
			ry = 0,
			wp = -30,
			lax = 44,
			laz = -34,
			le = 20,
			rax = 44,
			raz = 34,
			re = 20,
			llx = 40,
			llz = -16,
			rlx = 16,
			rlz = 16,
		}, 0.03),
	},
	DawnTemplar = {
		-- the hilt from the right hip across to the left
		MeleeHit1 = strike(0.54, SWUNG, {
			drop = 0.34,
			oz = 0.1,
			ry = -34,
			wy = -48,
			wp = -6,
			rax = 30,
			raz = 40,
			re = 40,
			lax = 62,
			laz = 44,
			le = 34,
		}, {
			drop = 0.36,
			oz = -0.5,
			ry = 10,
			wy = 30,
			wp = -14,
			rAimP = 0,
			rAimY = 10,
			re = 10,
			lAimP = -2,
			lAimY = 18,
			le = 20,
			llx = 40,
			llz = -8,
			rlx = -24,
			rlz = 8,
		}, {
			drop = 0.34,
			oz = -0.4,
			ry = 22,
			wy = 52,
			wp = -12,
			rax = 58,
			raz = -48,
			re = 30,
			lax = 34,
			laz = -34,
			le = 40,
			llx = 36,
			rlx = -20,
		}),
		-- and back again
		MeleeHit2 = strike(0.54, SWUNG, {
			drop = 0.36,
			oz = -0.1,
			ry = 20,
			wy = 54,
			wp = -8,
			rax = 58,
			raz = -48,
			re = 36,
			lax = 30,
			laz = -40,
			le = 40,
		}, {
			drop = 0.36,
			oz = -0.6,
			ry = -20,
			wy = -28,
			wp = -14,
			rAimP = 0,
			rAimY = -16,
			re = 16,
			lAimP = 0,
			lAimY = -8,
			le = 12,
			llx = 42,
			llz = -8,
			rlx = -24,
			rlz = 8,
		}, {
			drop = 0.34,
			oz = -0.45,
			ry = -34,
			wy = -50,
			wp = -10,
			rax = 30,
			raz = 44,
			re = 30,
			lax = 58,
			laz = 46,
			le = 34,
			llx = 36,
			rlx = -18,
		}),
		-- straight down from over the crown
		MeleeHit3 = strike(0.62, SWUNG, {
			drop = 0.2,
			oz = 0.12,
			ry = -10,
			wp = 14,
			hp = 8,
			rax = 164,
			raz = -12,
			re = 66,
			lax = 164,
			laz = 12,
			le = 66,
		}, {
			drop = 0.46,
			oz = -0.7,
			ry = -6,
			wp = -28,
			rax = 58,
			raz = -14,
			re = 10,
			lax = 58,
			laz = 14,
			le = 10,
			llx = 48,
			rlx = -28,
		}, {
			drop = 0.44,
			oz = -0.6,
			ry = -8,
			wp = -30,
			rax = 28,
			raz = -10,
			re = 24,
			lax = 28,
			laz = 10,
			le = 24,
			llx = 42,
			rlx = -22,
		}),
		-- the whole body once around behind the blade
		MeleeHit4 = strike(0.98, { 0.32, 0.2, 0.2 }, {
			drop = 0.5,
			oz = 0.2,
			ry = -62,
			wy = -58,
			wp = -14,
			rax = 20,
			raz = 56,
			re = 24,
			lax = 66,
			laz = 52,
			le = 24,
			llx = 34,
			llz = -14,
			rlx = 6,
			rlz = 14,
		}, {
			drop = 0.5,
			oz = -0.85,
			ry = 34,
			wy = 44,
			wp = -18,
			rAimP = -6,
			rAimY = 10,
			re = 6,
			lAimP = -6,
			lAimY = 22,
			le = 14,
			llx = 50,
			llz = -14,
			rlx = -34,
			rlz = 14,
		}, {
			drop = 0.44,
			oz = -0.75,
			ry = 54,
			wy = 58,
			wp = -14,
			rax = 60,
			raz = -58,
			re = 24,
			lax = 24,
			laz = -52,
			le = 34,
			llx = 42,
			llz = -12,
			rlx = -24,
			rlz = 12,
		}, 0.05),
		-- a shoulder charge behind a raised guard
		DirectionalDash = strike(0.52, { 0.22, 0.24, 0.18 }, {
			drop = 0.46,
			oz = 0.1,
			rp = -10,
			wp = -16,
			lax = 70,
			laz = 24,
			le = 110,
			rax = -20,
			re = 50,
			llx = 38,
			rlx = -10,
		}, {
			drop = 0.42,
			oz = -0.75,
			rp = -18,
			ry = 24,
			wp = -18,
			lax = 84,
			laz = 30,
			le = 116,
			rax = -44,
			raz = 18,
			re = 34,
			llx = 50,
			llz = -6,
			rlx = -38,
			rlz = 6,
		}, {
			drop = 0.38,
			oz = -0.7,
			rp = -12,
			ry = 8,
			wp = -14,
			lax = 72,
			laz = 20,
			le = 108,
			rax = -10,
			re = 60,
			llx = 40,
			rlx = -26,
		}),
		-- Dawn Cleave: low guard to high, the arc leaves at the top
		Fire1EmberBurst = strike(0.82, { 0.34, 0.18, 0.2 }, {
			drop = 0.52,
			oz = 0.12,
			ry = -46,
			wy = -40,
			wp = -22,
			rax = -16,
			raz = 30,
			re = 14,
			lax = 30,
			laz = 50,
			le = 20,
			llx = 40,
			rlx = -10,
		}, {
			drop = 0.26,
			oz = -0.7,
			ry = 24,
			wy = 36,
			wp = 2,
			rAimP = 24,
			rAimY = 8,
			re = 6,
			lAimP = 24,
			lAimY = 20,
			le = 14,
			llx = 44,
			rlx = -32,
		}, {
			drop = 0.24,
			oz = -0.6,
			ry = 34,
			wy = 46,
			wp = 6,
			rax = 140,
			raz = -34,
			re = 24,
			lax = 118,
			laz = -40,
			le = 30,
			llx = 36,
			rlx = -24,
		}),
		-- Sun Charge: point first
		Fire2BrawlerRush = strike(0.84, { 0.32, 0.24, 0.18 }, {
			drop = 0.6,
			oz = 0.26,
			rp = -8,
			ry = -40,
			wy = -20,
			wp = -16,
			rax = 20,
			raz = 20,
			re = 100,
			lax = 56,
			laz = 30,
			le = 80,
			llx = 42,
			rlx = -26,
		}, {
			drop = 0.5,
			oz = -1,
			rp = -20,
			ry = 6,
			wy = 6,
			wp = -16,
			rAimP = -2,
			re = 8,
			lAimP = -2,
			lAimY = -8,
			le = 24,
			llx = 58,
			rlx = -46,
		}, {
			drop = 0.46,
			oz = -0.8,
			rp = -12,
			wp = -14,
			rAimP = -10,
			re = 40,
			lAimP = -10,
			lAimY = -8,
			le = 50,
			llx = 46,
			rlx = -30,
		}),
		-- Daybreak Pillar: the blade held up to the sun, then planted
		Fire3FlameUpper = strike(1.16, { 0.42, 0.24, 0.16 }, {
			drop = 0.08,
			oz = 0.05,
			ry = 0,
			wp = 14,
			hp = 26,
			rax = 174,
			raz = -10,
			re = 10,
			lax = 174,
			laz = 10,
			le = 10,
			llx = 10,
			rlx = -6,
		}, {
			drop = 0.66,
			oz = -0.35,
			ry = 0,
			wp = -26,
			hp = 8,
			rax = 46,
			raz = -18,
			re = 34,
			lax = 46,
			laz = 18,
			le = 34,
			llx = 46,
			llz = -10,
			rlx = -20,
			rlz = 10,
		}, {
			drop = 0.6,
			oz = -0.3,
			ry = 0,
			wp = -20,
			hp = 10,
			rax = 44,
			raz = -18,
			re = 40,
			lax = 44,
			laz = 18,
			le = 40,
			llx = 42,
			llz = -10,
			rlx = -16,
			rlz = 10,
		}, 0.02),
	},
} :: { [string]: { [string]: StrikeDef } }

local function gait(numbers: { number }): Gait
	return {
		lean = numbers[1],
		pump = numbers[2],
		twist = numbers[3],
		stride = numbers[4],
		bounce = numbers[5],
		elbow = numbers[6],
		arm = numbers[7],
		wide = numbers[8],
		sway = numbers[9],
	}
end
-- lean, pump, twist, stride, bounce, elbow, arm, wide, sway. A sprint is one of these, and an ordinary pace one of WALKS.
ClassClips.GAITS = {
	InfernoBrawler = gait({ 19, 64, 20, 46, 0.22, 98, 8, 6, 0 }), -- shoulders first, fists pumping
	VoltHerald = gait({ 30, 30, 12, 54, 0.1, 40, -46, 22, 0 }), -- bent low, both arms left behind
	RimeWarden = gait({ 13, 30, 9, 44, 0.08, 54, 4, 14, 0 }), -- hardly a movement above the hips
	DawnTemplar = gait({ 11, 32, 34, 38, 0.28, 92, 30, 2, 2 }), -- a charge behind the forward shoulder
} :: { [string]: Gait }
ClassClips.WALKS = {
	InfernoBrawler = gait({ 7, 38, 20, 38, 0.1, 26, -4, 24, 8 }), -- a swagger, the arms out
	VoltHerald = gait({ 12, 26, 8, 44, 0.05, 74, 12, 4, 2 }), -- on the balls of the feet
	RimeWarden = gait({ 0, 9, 3, 34, 0.02, 14, 2, 9, 1 }), -- a glide, the head level
	DawnTemplar = gait({ -4, 10, 8, 32, 0.14, 66, 20, -2, 2 }), -- a march, both hands before the body
} :: { [string]: Gait }

-- Loops and single gestures, as { seconds, spec, ease } beats from the stance and (unless looped) back to it.
type Beat = { any }

local function seq(duration: number, beats: { Beat }, loopStart: number?): ClipDef
	local frames: { PoseBuilder.Keyframe } = { { time = 0, pose = GUARD, ease = nil } }
	for _, beat in beats do
		table.insert(frames, frame(beat[1] :: number, beat[2] :: Spec, beat[3] :: EaseKind?))
	end
	if loopStart then
		return { duration = duration, looped = true, loopStart = loopStart, keyframes = frames }
	end
	table.insert(frames, { time = duration, pose = GUARD, ease = "settle" })
	return freeClip(duration, frames)
end

ClassClips.seq = seq

local function guardLoop(brace: Spec): ClipDef
	local breath = withSpec(brace, { wp = (brace.wp or 0) - 2, drop = (brace.drop or 0) + 0.05 })
	return seq(1, {
		{ 0.07, withSpec(brace, { drop = (brace.drop or 0) + 0.08 }), "snap" },
		{ 0.16, brace, "settle" },
		{ 0.58, breath, "smooth" },
		{ 1, brace, "smooth" },
	}, 0.16)
end

-- A held pose at the end of a fight: reached, breathed in, and let go again.
local function victory(up: Spec, held: Spec): ClipDef
	return seq(2.6, {
		{ 0.34, up, "windup" },
		{ 0.62, held, "snap" },
		{ 1.3, withSpec(held, { wp = (held.wp or 0) + 3, hp = (held.hp or 0) + 3 }), "smooth" },
		{ 2.1, held, "smooth" },
	})
end

-- A landing: straight from the dive, deep, held, and up into the stance.
local function landing(dive: Spec, deep: Spec, held: Spec): ClipDef
	return {
		duration = 1.8,
		looped = false,
		loopStart = 0,
		keyframes = {
			{ time = 0, pose = PoseBuilder.build(dive), ease = nil },
			frame(0.06, deep, "snap"),
			frame(0.24, held, "settle"),
			frame(1.05, withSpec(held, { hp = (held.hp or 0) + 4 }), "hold"),
			{ time = 1.8, pose = GUARD, ease = "settle" },
		},
		phases = { anticipation = 0, snap = 0.035, hold = 0.54, follow = 0, settle = 0.4 },
	}
end

function ClassClips.registerAll(
	register: Register,
	patchForTier: (StrikeDef, string, string) -> StrikeDef
)
	for class, strikes in ClassClips.STRIKES do
		for name, def in strikes do
			register(class .. "." .. name, strikeClip(def), { family = "Class", class = class })
			-- a hurt fighter swings differently, in every class (ClipFamilies' health tiers)
			if string.sub(name, 1, 8) == "MeleeHit" then
				for _, tier in { "Mid", "Low" } do
					register(
						class .. "." .. name .. "." .. tier,
						strikeClip(patchForTier(def, name, tier)),
						{ family = "Class", class = class, tier = tier }
					)
				end
			end
		end
	end

	local function own(class: string, name: string, clip: ClipDef)
		register(class .. "." .. name, clip, { family = "Class", class = class })
	end

	-- Blows taken: `low` is the moment it lands, `back` what is left of it
	local function recoil(class: string, name: string, seconds: number, low: Spec, back: Spec)
		own(
			class,
			name,
			seq(seconds, {
				{ 0.06, G(low), "snap" },
				{ seconds * 0.4, G(back), "hold" },
			})
		)
	end
	-- Volt gives way sideways and is already on the other foot; a heavy one spins him half about
	recoil("VoltHerald", "HitLight", 0.28, {
		drop = 0.12,
		ox = -0.34,
		ry = 44,
		rr = 18,
		wp = 8,
		wr = 14,
		hp = 10,
		lax = -46,
		laz = 58,
		le = 14,
		rax = 66,
		raz = 52,
		re = 34,
		llx = 40,
		rlx = -30,
	}, { drop = 0.24, ox = -0.24, ry = 20, rr = 10, lax = -20, laz = 40, le = 30, rax = 60 })
	recoil("VoltHerald", "HitHeavy", 0.56, {
		drop = 0.3,
		ox = -0.4,
		oz = 0.5,
		ry = 96,
		rr = 16,
		wp = 8,
		wy = 30,
		hp = 12,
		lax = -44,
		laz = 60,
		le = 12,
		rax = 76,
		raz = 58,
		re = 16,
		llx = 40,
		rlx = -34,
	}, { drop = 0.62, oz = 0.6, ry = 50, rr = 4, wp = -26, lax = -30, laz = 44, rax = 62, re = 40 })
	-- Rime takes it standing: the head goes round and comes back; a heavy one slides her away, upright, a hand to the ribs
	recoil("RimeWarden", "HitLight", 0.32, {
		drop = 0.08,
		oz = 0.1,
		ry = -8,
		wp = 3,
		wy = -10,
		hy = 46,
		hp = 6,
		lax = 14,
		laz = 12,
		le = 20,
		rax = 20,
		raz = -10,
		re = 30,
	}, { drop = 0.1, oz = 0.08, hy = 20, hp = 2, lax = 16, le = 24, rax = 24, re = 40 })
	recoil("RimeWarden", "HitHeavy", 0.64, {
		drop = 0.22,
		oz = 0.9,
		rp = 6,
		ry = -34,
		wp = 12,
		hp = -8,
		lax = 58,
		laz = -34,
		le = 118,
		rax = -24,
		raz = 30,
		re = 14,
		llx = 44,
		rlx = -30,
	}, {
		drop = 0.3,
		oz = 1.05,
		ry = -30,
		wp = -8,
		hp = -14,
		lax = 56,
		laz = -34,
		le = 124,
		rax = -16,
		re = 20,
		llx = 40,
		rlx = -28,
	})
	-- Dawn turns the shoulder to it and does not give an inch; a heavy one drives him down behind the unseen shield
	recoil("DawnTemplar", "HitLight", 0.34, {
		drop = 0.4,
		oz = 0.06,
		ry = 42,
		wp = -10,
		wy = 16,
		hp = -10,
		lax = 74,
		laz = 30,
		le = 104,
		rax = 20,
		raz = 24,
		re = 70,
		llx = 40,
		rlx = -26,
	}, { drop = 0.34, ry = 30, wp = -6, lax = 70, laz = 26, le = 100 })
	recoil("DawnTemplar", "HitHeavy", 0.7, {
		drop = 0.92,
		oz = 0.3,
		rp = -4,
		ry = 34,
		wp = -34,
		hp = -20,
		lax = 96,
		laz = 34,
		le = 84,
		rax = -20,
		raz = 30,
		re = 30,
		llx = 60,
		rlx = -36,
	}, {
		drop = 0.98,
		oz = 0.34,
		ry = 26,
		wp = -28,
		hp = 6,
		lax = 84,
		laz = 30,
		le = 92,
		rax = -8,
		re = 44,
		llx = 62,
		rlx = -38,
	})
	-- and a blow on the guard: each gives from the guard it holds, and comes back to it
	local function give(class: string, brace: Spec, struck: Spec)
		own(
			class,
			"BlockHit",
			seq(0.3, {
				{ 0, G(brace), "smooth" },
				{ 0.05, withSpec(G(brace), struck), "snap" },
				{ 0.13, G(brace), "hold" },
			})
		)
	end
	give(
		"VoltHerald",
		{ drop = 0.3, ry = -40, wp = -10, lax = 92, laz = 20, le = 128, rax = 50, re = 128 },
		{ ox = -0.24, rr = 10, ry = -22, drop = 0.42, lax = 78, wp = 2 }
	)
	give(
		"RimeWarden",
		{ drop = 0.2, ry = -20, wp = -4, lAimP = 8, le = 30, rax = 40, raz = -20, re = 110 },
		{ oz = 0.3, ry = -8, wp = 6, lAimP = 20, le = 62, hp = -6 }
	)
	give("DawnTemplar", {
		drop = 0.52,
		ry = 22,
		wy = 20,
		wp = -8,
		lax = 88,
		laz = 26,
		le = 92,
		rax = 52,
		raz = 34,
		re = 64,
	}, { oz = 0.12, drop = 0.66, ry = 34, wp = -18, lax = 98, le = 112 })

	-- Guards
	own(
		"VoltHerald",
		"Block",
		guardLoop(G({
			drop = 0.3,
			ry = -40,
			wp = -10,
			lax = 92,
			laz = 20,
			le = 128,
			rax = 50,
			raz = -6,
			re = 128,
			llx = 34,
			rlx = -20,
		}))
	)
	own(
		"RimeWarden",
		"Block",
		guardLoop(G({
			drop = 0.2,
			ry = -20,
			wp = -4,
			lAimP = 8,
			le = 30,
			rax = 40,
			raz = -20,
			re = 110,
			llx = 30,
			rlx = -16,
		}))
	)
	own(
		"DawnTemplar",
		"Block",
		guardLoop(G({
			drop = 0.52,
			ry = 22,
			wy = 20,
			wp = -8,
			hp = -8,
			lax = 88,
			laz = 26,
			le = 92,
			rax = 52,
			raz = 34,
			re = 64,
			llx = 46,
			llz = -10,
			rlx = -26,
			rlz = 14,
		}))
	)

	-- Slides
	own(
		"VoltHerald",
		"Slide", -- edge-on and upright, all of it on the front foot, the back arm thrown out behind
		ClipLibrary.slideClip(G({
			drop = 0.72,
			oz = -0.2,
			ry = -62,
			rr = 5,
			wp = -6,
			wy = -8,
			lax = 74,
			laz = 14,
			le = 60,
			rax = -58,
			raz = 44,
			re = 8,
			llx = 40,
			rlx = -52,
			rlz = 8,
		}))
	)
	own(
		"RimeWarden",
		"Slide", -- hardly bent, a glide, open hands held low to either side
		ClipLibrary.slideClip(G({
			drop = 0.56,
			ry = -16,
			rp = 6,
			wp = -2,
			hp = 2,
			lax = 18,
			laz = 46,
			le = 24,
			rax = -10,
			raz = -46,
			re = 24,
			llx = 46,
			rlx = -22,
		}))
	)
	own(
		"DawnTemplar",
		"Slide", -- down on the back knee, square behind the forward arm, the unseen blade trailing
		ClipLibrary.slideClip(G({
			drop = 1.02,
			ry = 18,
			wp = -14,
			wy = 12,
			hp = -4,
			lax = 84,
			laz = 34,
			le = 96,
			rax = -34,
			raz = 40,
			re = 14,
			llx = 66,
			llz = -8,
			rlx = -40,
			rlz = 12,
		}))
	)

	-- Hard landings driven into the ground
	local function slam(low: Spec): ClipDef
		return seq(0.5, {
			{ 0.05, G(low), "snap" },
			{ 0.24, withSpec(G(low), { drop = (low.drop or 0) - 0.06 }), "hold" },
		})
	end
	own(
		"VoltHerald",
		"LandingStrike", -- a heel, driven straight down, the body turned off it and already rising
		slam({
			drop = 0.6,
			ry = -48,
			rr = -6,
			wp = -12,
			wy = -10,
			hp = 8,
			lax = 40,
			laz = 58,
			le = 50,
			rax = -50,
			raz = 52,
			re = 20,
			llx = 34,
			rlx = -30,
		})
	)
	own(
		"RimeWarden",
		"LandingStrike", -- both open palms pressed to the floor, the back long and level
		slam({
			drop = 0.94,
			rp = -10,
			ry = 0,
			wp = -50,
			wy = 0,
			hp = 14,
			lAimP = -58,
			le = 6,
			rAimP = -58,
			re = 6,
			llx = 58,
			rlx = -20,
		})
	)
	own(
		"DawnTemplar",
		"LandingStrike", -- the unseen blade planted in front, both hands on it, one knee down
		slam({
			drop = 1.04,
			rp = -4,
			ry = 0,
			wp = -20,
			wy = 0,
			hp = -8,
			lax = 62,
			laz = -20,
			le = 48,
			rax = 62,
			raz = 20,
			re = 48,
			llx = 64,
			rlx = -38,
		})
	)

	-- Awakenings: each class's own way of letting go
	own(
		"VoltHerald",
		"AwakeningSlam",
		seq(1.5, {
			{
				0.3,
				G({
					drop = 0.7,
					wp = -34,
					hp = -10,
					lax = 40,
					le = 130,
					rax = 40,
					re = 130,
					llx = 44,
					rlx = 20,
				}),
				"windup",
			},
			{
				0.46,
				{
					air = true,
					oy = 0.7,
					wp = 18,
					hp = 30,
					lax = 60,
					laz = -86,
					le = 4,
					rax = 60,
					raz = 86,
					re = 4,
					llx = 10,
					lk = 24,
					rlx = -20,
					rk = 50,
				},
				"snap",
			},
			{
				0.95,
				{
					air = true,
					oy = 0.76,
					wp = 22,
					hp = 36,
					lax = 70,
					laz = -92,
					le = 0,
					rax = 70,
					raz = 92,
					re = 0,
					llx = 6,
					lk = 30,
					rlx = -24,
					rk = 56,
				},
				"hold",
			},
			{
				1.12,
				G({
					drop = 0.5,
					wp = -20,
					lax = 20,
					laz = -30,
					le = 40,
					rax = 20,
					raz = 30,
					re = 40,
					llz = -14,
					rlz = 14,
				}),
				"snap",
			},
		})
	)
	own(
		"RimeWarden",
		"AwakeningSlam",
		seq(1.6, {
			{
				0.4,
				G({
					drop = 0.04,
					ry = 0,
					wp = 4,
					hp = -14,
					lax = 60,
					laz = 36,
					le = 120,
					rax = 60,
					raz = -36,
					re = 120,
					llx = 6,
					rlx = -4,
				}),
				"windup",
			},
			{
				0.62,
				G({
					drop = 0.02,
					ry = 0,
					wp = 14,
					hp = 26,
					lax = 30,
					laz = -60,
					le = 16,
					rax = 30,
					raz = 60,
					re = 16,
					llx = 8,
					rlx = -6,
				}),
				"snap",
			},
			{
				1.2,
				G({
					drop = 0.02,
					ry = 0,
					wp = 16,
					hp = 30,
					lax = 34,
					laz = -70,
					le = 10,
					rax = 34,
					raz = 70,
					re = 10,
					llx = 8,
					rlx = -6,
				}),
				"hold",
			},
		})
	)
	own(
		"DawnTemplar",
		"AwakeningSlam",
		seq(1.7, {
			{
				0.42,
				G({
					drop = 0.9,
					ry = 0,
					wp = -30,
					hp = -20,
					rax = 60,
					raz = -20,
					re = 60,
					lax = 60,
					laz = 20,
					le = 60,
					llx = 70,
					rlx = -10,
				}),
				"windup",
			},
			{
				0.66,
				G({
					drop = 0.1,
					ry = 0,
					wp = 12,
					hp = 32,
					rax = 178,
					raz = -6,
					re = 4,
					lax = 178,
					laz = 6,
					le = 4,
					llx = 16,
					rlx = -10,
				}),
				"snap",
			},
			{
				1.25,
				G({
					drop = 0.08,
					ry = 0,
					wp = 14,
					hp = 34,
					rax = 176,
					raz = -8,
					re = 2,
					lax = 176,
					laz = 8,
					le = 2,
					llx = 16,
					rlx = -10,
				}),
				"hold",
			},
		})
	)

	-- Landings (the Brawler's one-knee landing is the library's SuperheroLanding, untouched)
	local straight: Spec = {
		air = true,
		rp = -10,
		wp = -8,
		hp = 20,
		lax = 20,
		laz = -30,
		le = 20,
		rax = 20,
		raz = 30,
		re = 20,
		llx = 24,
		lk = 40,
		rlx = -10,
		rk = 40,
	}
	own(
		"VoltHerald",
		"SuperheroLanding",
		landing(
			straight,
			G({
				drop = 0.86,
				ry = -30,
				wp = -30,
				hp = 10,
				lax = 60,
				laz = -8,
				le = 4,
				rax = -50,
				raz = 20,
				re = 10,
				llx = 62,
				rlx = -20,
			}),
			G({
				drop = 0.7,
				ry = -30,
				wp = -22,
				hp = 14,
				lax = 52,
				laz = -10,
				le = 10,
				rax = -44,
				raz = 22,
				re = 14,
				llx = 54,
				rlx = -18,
			})
		)
	)
	own(
		"RimeWarden",
		"SuperheroLanding",
		landing(
			straight,
			G({
				drop = 0.66,
				ry = 0,
				wp = -22,
				hp = 6,
				lax = 30,
				laz = -44,
				le = 10,
				rax = 30,
				raz = 44,
				re = 10,
				llx = 40,
				llz = -14,
				rlx = 34,
				rlz = 14,
			}),
			G({
				drop = 0.46,
				ry = 0,
				wp = -14,
				hp = 10,
				lax = 24,
				laz = -38,
				le = 16,
				rax = 24,
				raz = 38,
				re = 16,
				llx = 30,
				llz = -12,
				rlx = 26,
				rlz = 12,
			})
		)
	)
	own(
		"DawnTemplar",
		"SuperheroLanding",
		landing(
			straight,
			G({
				drop = 0.94,
				ry = 0,
				wp = -34,
				hp = 8,
				rax = 44,
				raz = -16,
				re = 20,
				lax = 44,
				laz = 16,
				le = 20,
				llx = 66,
				llz = -8,
				rlx = -30,
				rlz = 8,
			}),
			G({
				drop = 0.8,
				ry = 0,
				wp = -24,
				hp = 14,
				rax = 44,
				raz = -16,
				re = 34,
				lax = 44,
				laz = 16,
				le = 34,
				llx = 58,
				llz = -8,
				rlx = -24,
				rlz = 8,
			})
		)
	)

	-- Victories
	register(
		"InfernoBrawler.Victory",
		victory(
			G({
				drop = 0.6,
				wp = -26,
				hp = -8,
				lax = 20,
				le = 120,
				rax = 20,
				re = 120,
				llx = 40,
				rlx = 10,
			}),
			G({
				drop = 0.12,
				ry = -10,
				wp = 8,
				hp = 16,
				rax = 170,
				raz = 6,
				re = 16,
				lax = -10,
				laz = -22,
				le = 100,
				llx = 18,
				llz = -10,
				rlx = -4,
				rlz = 10,
			})
		),
		{ family = "Class", class = "InfernoBrawler" }
	)
	own(
		"VoltHerald",
		"Victory",
		victory(
			G({ drop = 0.3, ry = -50, wp = -10, lax = 60, le = 130, rax = 60, re = 130 }),
			G({
				drop = 0.1,
				ry = -36,
				wp = 4,
				hp = 8,
				lAimP = 60,
				lAimY = 24,
				le = 0,
				rax = 30,
				raz = 20,
				re = 128,
				llx = 20,
				rlx = -22,
			})
		)
	)
	own(
		"RimeWarden",
		"Victory",
		victory(
			G({
				drop = 0.1,
				ry = 0,
				wp = -4,
				hp = -10,
				lax = 60,
				laz = 30,
				le = 110,
				rax = 60,
				raz = -30,
				re = 110,
			}),
			G({
				drop = 0.02,
				ry = 14,
				wp = 4,
				hp = 10,
				lax = -16,
				laz = 26,
				le = 74,
				rax = -16,
				raz = -26,
				re = 74,
				llx = 6,
				rlx = -4,
			})
		)
	)
	own(
		"DawnTemplar",
		"Victory",
		victory(
			G({
				drop = 0.2,
				ry = 0,
				wp = 8,
				hp = 20,
				rax = 170,
				raz = -8,
				re = 10,
				lax = 170,
				laz = 8,
				le = 10,
			}),
			G({
				drop = 0.16,
				ry = 0,
				wp = -2,
				hp = 10,
				rax = 48,
				raz = -20,
				re = 46,
				lax = 48,
				laz = 20,
				le = 46,
				llx = 14,
				llz = -14,
				rlx = 6,
				rlz = 14,
			})
		)
	)

	-- Everybody's: falls that levels unlock (Config/Cosmetics), and the pre-round gestures
	local function shared(name: string, clip: ClipDef, family: string)
		register(name, clip, { family = family })
	end
	local function fall(from: Spec, to: Spec): ClipDef
		return {
			duration = 1.2,
			looped = true,
			loopStart = 0.2,
			keyframes = {
				{ time = 0, pose = ClipLibrary.FALL, ease = nil },
				frame(0.2, from, "snap"),
				frame(0.7, to, "smooth"),
				frame(1.2, from, "smooth"),
			},
		}
	end
	local dive: Spec = {
		air = true,
		rp = -78,
		wp = -4,
		hp = 60,
		lax = -14,
		laz = -12,
		le = 4,
		rax = -14,
		raz = 12,
		re = 4,
		llx = -6,
		lk = 8,
		rlx = -2,
		rk = 4,
	}
	shared("FallFreefall", fall(dive, withSpec(dive, { laz = -18, raz = 18, wr = 3 })), "Spawn")
	local tuck: Spec = {
		air = true,
		rp = -40,
		ry = -60,
		wp = -40,
		hp = 10,
		lax = 70,
		laz = 16,
		le = 120,
		rax = 70,
		raz = -16,
		re = 120,
		llx = 80,
		lk = 110,
		rlx = 74,
		rk = 104,
	}
	shared("FallMeteor", {
		duration = 0.9,
		looped = true,
		loopStart = 0.18,
		keyframes = {
			{ time = 0, pose = ClipLibrary.FALL, ease = nil },
			frame(0.18, tuck, "snap"),
			frame(0.36, withSpec(tuck, { ry = 60 }), "smooth"),
			frame(0.54, withSpec(tuck, { ry = 170 }), "smooth"),
			frame(0.72, withSpec(tuck, { ry = -160 }), "smooth"),
			frame(0.9, tuck, "smooth"),
		},
	}, "Spawn")
	local glide: Spec = {
		air = true,
		rp = -26,
		wp = 10,
		hp = 24,
		lax = 34,
		laz = -82,
		le = 10,
		rax = 34,
		raz = 82,
		re = 10,
		llx = -10,
		lk = 10,
		rlx = 26,
		rk = 60,
	}
	shared(
		"FallSovereign",
		fall(glide, withSpec(glide, { rp = -22, laz = -76, raz = 76, wr = -3 })),
		"Spawn"
	)
	shared(
		"EmoteBow",
		seq(1.7, {
			{
				0.35,
				G({
					drop = 0.04,
					ry = 0,
					wp = 0,
					lax = 6,
					laz = -6,
					le = 8,
					rax = 6,
					raz = 6,
					re = 8,
					llx = 4,
					rlx = 0,
					hp = 4,
				}),
				"smooth",
			},
			{
				0.8,
				G({
					drop = 0.04,
					ry = 0,
					rp = -14,
					wp = -44,
					hp = -36,
					lax = 10,
					laz = -6,
					le = 8,
					rax = 10,
					raz = 6,
					re = 8,
					llx = 4,
					rlx = 0,
				}),
				"smooth",
			},
			{
				1.2,
				G({
					drop = 0.04,
					ry = 0,
					rp = -14,
					wp = -46,
					hp = -38,
					lax = 10,
					laz = -6,
					le = 8,
					rax = 10,
					raz = 6,
					re = 8,
					llx = 4,
					rlx = 0,
				}),
				"hold",
			},
		}),
		"Emote"
	)
	shared(
		"EmoteFlex",
		seq(1.9, {
			{
				0.3,
				G({
					drop = 0.3,
					ry = 0,
					wp = -18,
					lax = 30,
					laz = -20,
					le = 90,
					rax = 30,
					raz = 20,
					re = 90,
				}),
				"windup",
			},
			{
				0.55,
				G({
					drop = 0.12,
					ry = 0,
					wp = 8,
					hp = 10,
					lax = 90,
					laz = -80,
					le = 128,
					rax = 90,
					raz = 80,
					re = 128,
					llz = -12,
					rlz = 12,
				}),
				"snap",
			},
			{
				1.35,
				G({
					drop = 0.12,
					ry = 0,
					wp = 10,
					hp = 12,
					lax = 94,
					laz = -82,
					le = 136,
					rax = 94,
					raz = 82,
					re = 136,
					llz = -12,
					rlz = 12,
				}),
				"hold",
			},
		}),
		"Emote"
	)
end

return ClassClips
