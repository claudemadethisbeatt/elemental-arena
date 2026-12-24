--!strict
--[[
	Everything a fighter can say without a word: the signature emotes, the poses after a win and the ways into the ring that
	levels open (Shared/Config/Expression names each clip). Authored as Specs like every other clip (PoseBuilder), written
	as words: "rax 150  re 44" is { rax = 150, re = 44 }. "arms 40 -20 30" is both arms, the right the mirror of the left
	(lax, laz, le), and "wide 9" both legs out to their sides by as much (llz, rlz).

	None of them loops. A dance is its steps written out a few times over: it ends by itself, so nobody is ever left in one, and
	whatever their fighter does next takes the body from exactly where it is (Duel/EmoteFx). A clip moves joints only: the body
	itself stays where the server has it, however high the figure floats.
]]

local ClassClips = require("./ClassClips")
local ClipLibrary = require("./ClipLibrary")
local PlaceClips = require("./PlaceClips")
local PoseBuilder = require("./PoseBuilder")

type Spec = PoseBuilder.Spec
type Beat = { any } -- time, Spec, ease

local ExpressionClips = {}

local seq = ClassClips.seq

local FIELDS: { [string]: boolean } = {}
for _, words in
	{
		"drop ox oy oz rp ry rr wp wy wr hp hy",
		"lax lay laz le lAimP lAimY rax ray raz re rAimP rAimY",
		"llx llz lk lan rlx rlz rk ran",
	}
do
	for word in string.gmatch(words, "%a+") do
		FIELDS[word] = true
	end
end

local function read(words: string): Spec
	local out: { [string]: number } = {}
	for field_, rest_ in string.gmatch(words, "(%a+) ([%-%.%d ]+)") do
		local field, rest = field_ :: string, rest_ :: string
		local values: { number } = {}
		for value in string.gmatch(rest, "%S+") do
			table.insert(values, tonumber(value) :: number)
		end
		if field == "arms" and #values == 3 then
			out.lax, out.laz, out.le = values[1], values[2], values[3]
			out.rax, out.raz, out.re = values[1], -values[2], values[3]
		elseif field == "wide" and #values == 1 then
			out.llz, out.rlz = -values[1], values[1]
		else
			assert(FIELDS[field] and #values == 1, "not a pose: " .. field .. " " .. rest)
			out[field] = values[1]
		end
	end
	return out :: any
end

-- That pose, but for these words.
local function but(spec: Spec, words: string): Spec
	return PoseBuilder.withSpec(spec, read(words))
end

-- At ease, and in the guard.
local function easy(words: string): Spec
	return PlaceClips.easy(read(words))
end
local function G(words: string): Spec
	return but(ClipLibrary.GUARD_SPEC, words)
end

-- The same beats `times` over, `period` seconds apart, the first at `from`.
local function again(from: number, period: number, times: number, beats: { Beat }): { Beat }
	local out: { Beat } = {}
	for i = 0, times - 1 do
		for _, beat in beats do
			table.insert(out, { from + i * period + beat[1], beat[2], beat[3] })
		end
	end
	return out
end

-- The beats of a list in which some places are themselves lists of beats (`again`).
local function flat(beats: { Beat }): { Beat }
	local out: { Beat } = {}
	for _, beat in beats do
		if type(beat[1]) == "table" then
			table.move(beat, 1, #beat, #out + 1, out)
		else
			table.insert(out, beat)
		end
	end
	return out
end

-- Turned by `yaw` as a whole, face and all.
local function facing(spec: Spec, yaw: number): Spec
	return PoseBuilder.withSpec(spec, { ry = yaw, hy = yaw })
end

-- Off the feet: the knees and the height of the hips are said outright.
local function set(words: string): Spec
	local arms: Spec = { air = true, oy = 0, wp = 0, hp = 0, lax = 6, laz = -10, le = 14 }
	arms.rax, arms.raz, arms.re = 6, 10, 14
	return but(arms, words)
end

-- One knee on the ground, the other foot flat.
local KNEELING = set("oy -1  wp -4  hp 2  llx 84  lk 92  llz -4  rlx -8  rk 84  rlz 4  ran -30")
-- On the ground, the knees drawn up and an arm over each.
local SEATED = set("oy -1.5  wp -6  llx 118  llz -10  lk 98  rlx 112  rlz 12  rk 88  arms 74 -4 24")
-- In the air, the legs folded under.
local FOLDED = set("llx 74  llz -44  lk 124  rlx 80  rlz 44  rk 130")

type Register = (name: string, clip: any, info: { family: string }) -> ()

local function emotes(act: (name: string, seconds: number, beats: { Beat }) -> ())
	local raised = easy("rax 150  raz 26  re 44  hp 6  hy 4  wp 3  rr 2")
	act("EmoteWave", 2.1, {
		{ 0.28, raised, "snap" },
		again(0.28, 0.36, 4, {
			{ 0.18, but(raised, "raz 4  re 30"), "smooth" },
			{ 0.36, but(raised, "raz 38  re 40"), "smooth" },
		}),
	})
	local saluting = easy(
		"drop 0.02  wp 5  hp 6  rax 104  raz 44  re 132  lax -4  laz -4  le 4  wide 1  llx 0  rlx 0"
	)
	act("EmoteSalute", 1.9, {
		{ 0.24, but(saluting, "rax 60  raz 20  re 90  wp 0"), "windup" },
		{ 0.36, saluting, "snap" },
		{ 1.25, but(saluting, "hp 8"), "hold" },
		{ 1.45, but(saluting, "rax 70  raz 30  re 40  wp 2"), "snap" },
	})
	-- one hand out, the fingers called in twice
	local calling =
		G("drop 0.3  ry 30  wp 2  hp 6  rAimP 4  rAimY 6  re 20  lax 10  laz -26  le 96")
	local called = but(calling, "re 74  hp 12")
	act("EmoteBeckon", 2, {
		{ 0.3, calling, "snap" },
		{ 0.62, called, "smooth" },
		{ 0.86, calling, "smooth" },
		{ 1.12, called, "smooth" },
		{ 1.5, but(calling, "re 40  hp 9  hy -10"), "smooth" },
	})
	local apart = easy("wp 3  hp 4  hy 10  arms 62 -16 66")
	local met = but(apart, "laz 26  raz -26  hp 1")
	act("EmoteClap", 3, {
		{ 0.4, apart, "smooth" },
		again(0.4, 0.62, 3, {
			{ 0.12, met, "snap" },
			{ 0.62, apart, "smooth" },
		}),
		{ 2.5, but(apart, "hy -8"), "smooth" },
	})
	local puzzled = easy("wp 2  wr 3  hp 6  hy 14  arms 34 -48 88")
	act("EmoteShrug", 1.8, {
		{ 0.26, but(puzzled, "laz -20  raz 20  drop 0.16"), "windup" },
		{ 0.42, puzzled, "snap" },
		{ 1.1, but(puzzled, "hy -10  wr -3"), "smooth" },
	})
	local bent = easy("drop 0.24  wp -26  hp -14  lax 34  laz 34  le 96  rax 30  raz -34  re 100")
	act("EmoteLaugh", 2.7, {
		{ 0.3, easy("wp 16  hp 26  arms 20 -30 60"), "snap" },
		{ 0.62, bent, "smooth" },
		again(0.62, 0.26, 5, {
			{ 0.13, but(bent, "wp -20  hp -8  drop 0.18"), "smooth" },
			{ 0.26, bent, "smooth" },
		}),
		{ 2.3, easy("wp 4  hp 8  rax 90  raz -14  re 118"), "smooth" },
	})
	local long = easy("drop 0  wp 12  hp 22  arms 172 10 18")
	act("EmoteStretch", 3.6, {
		{ 0.6, long, "smooth" },
		{ 1.2, but(long, "wr 20  rr 4  hp 14"), "smooth" },
		{ 1.9, but(long, "wr -20  rr -4  hp 14"), "smooth" },
		{ 2.4, but(long, "wp 16  hp 26"), "smooth" },
		{ 2.9, easy("drop 0.12  wp -8  hp -6  lax 0  rax 0"), "smooth" },
	})
	act("EmoteSit", 9.5, {
		{ 0.55, KNEELING, "smooth" },
		{ 1.05, SEATED, "settle" },
		{ 3, but(SEATED, "wp -1  hy 18  hp 6"), "smooth" },
		{ 5, but(SEATED, "wp 8  hp 14  arms -36 -18 4"), "smooth" },
		{ 7.2, but(SEATED, "wp 9  hy -16  hp 12  arms -36 -18 4"), "smooth" },
		{ 8.4, SEATED, "smooth" },
		{ 8.95, KNEELING, "smooth" },
	})
	local guard = G("")
	local jab = G("ry -34  wy -10  lAimP 2  le 0  oz -0.2")
	local cross = G("ry 22  wy 34  rAimP 2  re 0  oz -0.3  llx 40")
	act("EmoteShadowbox", 3.1, {
		{ 0.2, but(guard, "drop 0.4"), "windup" },
		{ 0.32, jab, "snap" },
		{ 0.52, guard, "smooth" },
		{ 0.62, jab, "snap" },
		{ 0.8, but(guard, "wy -26"), "smooth" },
		{ 0.92, cross, "snap" },
		{ 1.2, but(guard, "drop 0.8  wr 14  ox 0.3"), "smooth" },
		{ 1.5, but(guard, "drop 0.8  wr -14  ox -0.3"), "smooth" },
		{ 1.72, but(guard, "drop 0.5  wy 34"), "windup" },
		{ 1.86, G("drop 0.1  wy -30  ry -20  lax 118  laz -4  le 100  wp 6"), "snap" },
		{ 2.2, guard, "smooth" },
		{ 2.5, but(guard, "hp 10  lax 40  rax 84  raz -16  re 128"), "snap" },
	})
	local chin = easy("wp -2  hp -8  hy 12  rax 74  raz -16  re 132  lax 44  laz 34  le 92")
	act("EmotePonder", 4, {
		{ 0.6, chin, "smooth" },
		{ 1.5, but(chin, "hp 12  hy -14  rr 3"), "smooth" },
		{ 2.4, but(chin, "hp 14  hy 16  rr -2"), "smooth" },
		{ 2.9, but(chin, "hp 4  hy 0"), "smooth" },
		{ 3.1, easy("hp 8  wp 4  rax 128  raz 18  re 62"), "snap" },
		{ 3.5, easy("hp 9  wp 4  rax 134  raz 18  re 56"), "hold" },
	})
	local bowed = but(KNEELING, "wp -20  hp -26  rax 48  raz -22  re 100  lax 40  laz 6  le 60")
	act("EmoteKneel", 4.2, {
		{ 0.6, but(bowed, "wp -8  hp 0"), "smooth" },
		{ 1.1, bowed, "smooth" },
		{ 2.9, but(bowed, "wp -22  hp -28"), "smooth" },
		{ 3.5, but(bowed, "wp 0  hp 12"), "smooth" },
	})
	-- hips one way, shoulders the other, a hand up on every second beat
	local left = easy(
		"drop 0.34  ox 0.22  rr 7  wr -14  ry 12  hy 10  hp 6  lax 60  laz -30  le 104  rax -8  raz 24  re 60  llx 14  rlx -4  wide 10"
	)
	local right = easy(
		"drop 0.34  ox -0.22  rr -7  wr 14  ry -12  hy -10  hp 6  lax -8  laz -24  le 60  rax 60  raz 30  re 104  llx -4  rlx 14  wide 10"
	)
	local up = "drop 0.1  hp 12"
	act("EmoteGroove", 7.4, {
		again(0.3, 0.5, 6, {
			{ 0, left, "smooth" },
			{ 0.25, right, "smooth" },
		}),
		again(3.3, 0.8, 4, {
			{ 0, but(but(left, up), "lax 150  laz -20  le 30"), "snap" },
			{ 0.2, left, "smooth" },
			{ 0.4, but(but(right, up), "rax 150  raz 20  re 30"), "snap" },
			{ 0.6, right, "smooth" },
		}),
		{ 6.7, easy("hp 14  wp 6  arms 30 -70 20"), "snap" },
	})
	local plank =
		set("oy -0.92  rp -74  hp -30  arms 78 -10 2  llx -68  lk 0  lan 40  rlx -68  rk 0  ran 40")
	local low = but(plank, "oy -1.3  rp -84  arms 8 -34 116  llx -80  rlx -80")
	act("EmotePushups", 6.4, {
		{ 0.4, but(KNEELING, "wp -50  lax 70  le 10  rax 70  re 10"), "smooth" },
		{ 0.8, plank, "smooth" },
		again(0.8, 0.86, 5, {
			{ 0.42, low, "smooth" },
			{ 0.86, plank, "snap" },
		}),
		{ 5.55, but(KNEELING, "wp -40  lax 60  le 10  rax 60  re 10"), "smooth" },
		{ 5.95, easy("hp 10  wp 6  arms 24 -26 70"), "snap" },
	})
	local afloat = but(FOLDED, "oy -0.55  wp 3  hp -4  arms 34 -26 40")
	act("EmoteStillness", 9, {
		{ 0.9, but(KNEELING, "oy -0.8  wp 2"), "smooth" },
		{ 1.9, afloat, "settle" },
		{ 3.4, but(afloat, "oy -0.42  wp 5"), "smooth" },
		{ 4.9, but(afloat, "oy -0.58  wp 2"), "smooth" },
		{ 6.4, but(afloat, "oy -0.42  wp 5"), "smooth" },
		{ 7.6, but(afloat, "oy -0.6  hp 4"), "smooth" },
		{ 8.3, but(KNEELING, "oy -0.7"), "smooth" },
	})
	-- step, together, turn; the arms go round each other
	local stepLeft = easy(
		"drop 0.14  ox 0.3  rr -4  hy 16  hp 6  lax 70  laz 12  le 96  rax 88  raz -12  re 96  llz -20  rlz 4"
	)
	local stepRight = easy(
		"drop 0.14  ox -0.3  rr 4  hy -16  hp 6  lax 88  laz 12  le 96  rax 70  raz -12  re 96  llz -4  rlz 20"
	)
	local close = easy("drop 0.3  hp 2  arms 78 12 100  wide 3")
	local spun = easy("drop 0.04  wp 6  lax 160  laz -8  le 20  rax 20  raz 30  re 90  wide 2")
	act("EmoteTwoStep", 8, {
		again(0.3, 1.2, 3, {
			{ 0, stepLeft, "snap" },
			{ 0.3, close, "smooth" },
			{ 0.6, stepRight, "snap" },
			{ 0.9, close, "smooth" },
		}),
		{ 4, facing(spun, 0), "snap" },
		{ 4.18, facing(spun, 120), "smooth" },
		{ 4.36, facing(spun, -120), "smooth" },
		{ 4.54, facing(spun, 0), "smooth" },
		again(4.8, 1.2, 2, {
			{ 0, stepRight, "snap" },
			{ 0.3, close, "smooth" },
			{ 0.6, stepLeft, "snap" },
			{ 0.9, close, "smooth" },
		}),
		{ 7.3, but(spun, "hp 14  laz -30"), "snap" },
	})
	local wide = easy("drop 0.02  wp 5  arms 90 -78 12  llx 0  rlx 30  rlz 2  llz -2")
	act("EmoteWhirl", 3.2, {
		{
			0.3,
			easy("drop 0.36  ry -40  hy -10  wy -20  lax 60  laz 30  le 60  rax 30  raz 50"),
			"windup",
		},
		again(0.3, 0.42, 4, {
			{ 0.14, facing(wide, 120), "smooth" },
			{ 0.28, facing(wide, -120), "smooth" },
			{ 0.42, facing(wide, 0), "smooth" },
		}),
		{
			2.25,
			easy(
				"drop 0.4  ry 20  hp 8  lax 20  laz -60  le 20  rax 150  raz 10  re 10  llx 34  rlx -24"
			),
			"snap",
		},
		{
			2.8,
			easy(
				"drop 0.36  ry 20  hp 12  lax 20  laz -60  le 20  rax 156  raz 10  re 10  llx 34  rlx -24"
			),
			"hold",
		},
	})
	local lying = set(
		"oy -1.36  rp 84  wp 2  hp 84  arms 160 -40 118  llx 88  lk 6  lan -30  rlx 122  rk 76  ran -10"
	)
	act("EmoteNap", 10.5, {
		{ 0.6, KNEELING, "smooth" },
		{ 1.1, SEATED, "smooth" },
		{ 1.8, lying, "settle" },
		{ 3.4, but(lying, "wp 5"), "smooth" },
		{ 5, but(lying, "wp 1  rlx 116"), "smooth" },
		{ 6.6, but(lying, "wp 5  rlx 122"), "smooth" },
		{ 8.3, but(lying, "wp 1"), "smooth" },
		{ 9.1, SEATED, "smooth" },
		{ 9.8, KNEELING, "smooth" },
	})
	-- a seat nobody else can see: one leg over the other, the chin on a fist
	local throned = set(
		"oy -0.82  rp 6  wp 4  hp -4  hy 6  llx 88  lk 92  llz -8  rlx 104  rk 72  rlz -14  lax 34  laz -30  le 62  rax 58  raz 2  re 128"
	)
	act("EmoteThrone", 8, {
		{ 0.4, easy("drop 0.3  wp -6  hp 8  lax -20  laz -40  rax -20  raz 40"), "smooth" },
		{ 0.95, throned, "settle" },
		{ 2.4, but(throned, "hy 22  hp 2"), "smooth" },
		{ 4.2, but(throned, "hy -18  hp -2  rax 54"), "smooth" },
		{ 6, but(throned, "hy 0  hp 6  rax 40  raz 30  re 84"), "smooth" },
		{ 7.2, but(throned, "hp 2"), "smooth" },
	})

	-- Inferno: an ember thrown from hand to hand until it is a flame; and burnt out, then lit again
	local toss = easy("ry 0  wp -2  hp -10  arms 48 -24 76  drop 0.2  wide 9")
	act("EmoteStoke", 3.4, {
		{ 0.35, toss, "smooth" },
		again(0.35, 0.5, 3, {
			{ 0.12, but(toss, "lax 68  le 64  hy 12  hp 2"), "snap" },
			{ 0.25, toss, "smooth" },
			{ 0.37, but(toss, "rax 68  re 64  hy -12  hp 2"), "snap" },
			{ 0.5, toss, "smooth" },
		}),
		{ 2.1, but(toss, "drop 0.4  wp -14  laz 24  raz -24"), "windup" },
		{ 2.26, easy("drop 0.16  wp 10  hp 20  arms 120 -50 40  wide 14"), "snap" },
		{ 2.9, easy("drop 0.16  wp 12  hp 22  arms 126 -54 40  wide 14"), "hold" },
	})
	local spent = but(KNEELING, "wp -34  hp -40  arms 20 -6 20")
	act("EmoteRekindle", 5, {
		{ 0.7, spent, "smooth" },
		{ 1.7, but(spent, "wp -38  hp -44"), "smooth" },
		{ 2.3, but(spent, "wp -20  hp -10  rax 40  re 110  raz -10"), "smooth" },
		{ 2.7, but(spent, "wp -30  hp -20  oy -1.1"), "windup" },
		{ 2.88, easy("drop 0.02  wp 18  hp 28  arms 60 -84 14  wide 14"), "snap" },
		{ 4, easy("drop 0.02  wp 20  hp 30  arms 70 -88 10  wide 14"), "hold" },
	})

	-- Volt: a baton in the hand and an orchestra of nobody; and a bow, called back for one more
	local baton = easy("ry -14  wp 4  hp 6  rax 96  raz 14  re 66  lax 70  laz -30  le 70")
	act("EmoteConduct", 4, {
		{ 0.3, but(baton, "rax 128  re 60"), "smooth" },
		{ 0.55, but(baton, "rax 116  re 74"), "smooth" },
		again(0.55, 0.72, 3, {
			{ 0.18, but(baton, "rax 70  raz 2  re 40  hp 0"), "snap" },
			{ 0.4, but(baton, "rax 90  raz 44  lax 92  laz -58  hy -16"), "smooth" },
			{ 0.72, but(baton, "rax 126  raz 8  lax 60  hy 12"), "smooth" },
		}),
		{ 2.95, but(baton, "arms 60 20 100  wp -10  drop 0.3"), "windup" },
		{ 3.1, but(baton, "arms 100 -70 8  wp 10  hp 18"), "snap" },
		{ 3.55, but(baton, "arms 104 -72 6  wp 12  hp 20"), "hold" },
	})
	local swept = easy(
		"ry 0  drop 0.36  rp -8  wp -38  hp -20  lax 34  laz 30  le 84  rax -30  raz 50  re 10  llx 34  rlx -20"
	)
	act("EmoteEncore", 5, {
		{ 0.5, swept, "smooth" },
		{ 1.1, but(swept, "wp -42"), "hold" },
		{ 1.6, easy("ry 150  hy 150  lax 20  le 30  rax 20  re 30  llx 24  rlx -20"), "smooth" },
		{ 2.2, easy("ry 160  hy 160  hp 6  lax 10  rax 104  raz 40  re 110"), "smooth" },
		{ 2.5, easy("ry 60  hy 40  drop 0.3  lax 40  rax 40"), "windup" },
		{
			2.72,
			easy(
				"ry -30  hy 0  hp 14  wp 8  drop 0.1  lAimP 62  lAimY 20  le 0  rax 24  raz 24  re 120  llx 22  rlx -24"
			),
			"snap",
		},
		{
			4.2,
			easy(
				"ry -30  hy 0  hp 16  wp 10  drop 0.1  lAimP 66  lAimY 20  le 0  rax 24  raz 24  re 120  llx 22  rlx -24"
			),
			"hold",
		},
	})

	-- Rime: a flake caught, considered, and let go; and frozen, entirely, until the ice gives
	local caught = easy("drop 0.02  hp 24  wp 5  rax 74  raz 16  re 44  lax -20  laz 10  le 60")
	act("EmoteFirstSnow", 4.6, {
		{ 0.8, caught, "smooth" },
		{ 1.7, but(caught, "hp -10  rax 58  re 82  wp -1"), "smooth" },
		{ 2.7, but(caught, "hp -13  rax 58  re 86  wp -2"), "smooth" },
		{ 3.2, but(caught, "hp -2  rax 72  re 62  wp -4"), "smooth" },
		{ 3.9, but(caught, "hp 14  rax 86  raz 44  re 16  hy -14"), "smooth" },
	})
	local statue = easy(
		"drop 0.1  ry -18  wp 4  hp 12  hy 6  lax 128  laz -14  le 34  rax -26  raz 20  re 24  llx 26  rlx -24"
	)
	act("EmoteStillLife", 5.4, {
		{ 0.5, but(statue, "lax 90  drop 0.2"), "smooth" },
		{ 0.9, statue, "snap" },
		{ 3.9, statue, "hold" },
		{ 4.02, but(statue, "drop 0.34  wp -8  hp -6  lax 60  le 80"), "snap" },
		{ 4.6, easy("hp 6  wp 4  arms 30 -40 30"), "smooth" },
	})

	-- Dawn: a sun lifted out of the ground with both hands; and one held overhead until it is noon
	local scooped =
		easy("drop 0.7  rp -6  wp -30  hp -14  arms 40 12 20  llx 40  llz -12  rlx 30  rlz 12")
	local lifted = easy("drop 0.04  wp 8  hp 28  arms 162 6 22")
	act("EmoteRaiseSun", 4.4, {
		{ 0.6, scooped, "smooth" },
		{ 1.1, but(scooped, "drop 0.74  wp -32"), "hold" },
		{ 2.1, but(lifted, "lax 100  rax 100  le 50  re 50  hp 4  wp 0  drop 0.2"), "smooth" },
		{ 2.8, lifted, "smooth" },
		{ 3.5, but(lifted, "laz -40  raz 40  wp 10"), "smooth" },
	})
	local noon = easy(
		"drop 0.3  ry -20  wp 6  hp 26  rax 176  raz 2  re 2  lax 10  laz -40  le 80  llx 34  llz -10  rlx -16  rlz 10"
	)
	act("EmoteHighNoon", 5, {
		{ 0.5, easy("drop 0.4  wp -10  hp -6  arms 40 20 110"), "windup" },
		{ 0.75, noon, "snap" },
		{ 2.4, but(noon, "hp 32  wp 9"), "hold" },
		{ 3.2, but(noon, "rax 90  raz 60  re 6  hp 6"), "smooth" },
		{ 4.2, easy("hp 6  wp 4  rax 54  raz -24  re 104"), "smooth" },
	})
end

local function victories(act: (name: string, seconds: number, beats: { Beat }) -> ())
	act("VictoryCourteous", 3, {
		{ 0.4, easy("arms 60 24 96  hp 2"), "smooth" },
		{ 0.9, easy("arms 66 24 96  wp -30  hp -24  rp -6"), "smooth" },
		{ 1.5, easy("arms 66 24 96  wp -32  hp -26  rp -6"), "hold" },
		{ 2.3, easy("hp 8  wp 3"), "smooth" },
	})
	local thrown = easy("wp 10  hp 18  arms 130 -46 16  wide 12")
	act("VictoryCrowd", 3.2, {
		{ 0.3, G("drop 0.6  wp -20  lax 20  le 110  rax 20  re 110"), "windup" },
		{ 0.5, thrown, "snap" },
		{ 1.1, but(thrown, "ry 40  hy 40"), "smooth" },
		{ 1.8, but(thrown, "ry -40  hy -40"), "smooth" },
		{ 2.4, easy("hp 10  wp 4  lax 110  laz -20  le 124  rax 30  raz 40"), "snap" },
	})
	act("VictoryKnee", 3.2, {
		{ 0.5, but(KNEELING, "wp -18  hp -10  rax 52  raz -8  re 4"), "snap" },
		{ 1.2, but(KNEELING, "wp -10  hp 20  rax 46  raz -4  re 8  lax 44  le 70"), "smooth" },
		{ 2.5, but(KNEELING, "wp -8  hp 24  rax 46  raz -4  re 8  lax 44  le 70"), "smooth" },
	})
	local brushed = easy("hp -10  hy 26  lax 10  rax 76  raz -44  re 104  wp 2")
	act("VictoryDust", 3.2, {
		{ 0.4, brushed, "smooth" },
		{ 0.55, but(brushed, "rax 88  raz -30"), "snap" },
		{ 0.8, brushed, "smooth" },
		{ 0.95, but(brushed, "rax 88  raz -30"), "snap" },
		{
			1.5,
			easy("hp 6  hy -8  lax 54  laz 40  le 104  rax 50  raz -40  re 108  wp 5"),
			"smooth",
		},
		{
			2.6,
			easy("hp 10  hy 6  lax 54  laz 40  le 104  rax 50  raz -40  re 108  wp 7"),
			"smooth",
		},
	})
	local away = easy("ry 168  hy 168  lax 4  rax 4  llx 12  rlx -10  wp 3")
	act("VictoryTurned", 3.3, {
		{ 0.35, easy("ry 80  hy 60  lax 20  rax 20  drop 0.14"), "smooth" },
		{ 0.7, away, "smooth" },
		{ 1.5, but(away, "rax 150  raz 18  re 20"), "snap" },
		{ 2, but(away, "rax 154  raz 22  re 16"), "hold" },
		{ 2.4, but(away, "hy 100  hp 4"), "smooth" },
		{ 2.8, but(away, "ry 100  hy 60"), "smooth" },
	})
	local risen =
		set("oy 1.3  wp 10  hp 20  arms 46 -66 12  llx 6  lk 14  lan -34  rlx 22  rk 48  ran -34")
	act("VictoryAscend", 3.4, {
		{ 0.35, easy("drop 0.5  wp -14  hp -10  arms 30 10 60"), "windup" },
		{ 1.1, risen, "settle" },
		{ 1.9, but(risen, "oy 1.5  wp 14"), "smooth" },
		{ 2.5, but(risen, "oy 1.3"), "smooth" },
		{ 2.9, easy("drop 0.3  hp 6"), "smooth" },
	})
	-- he has not so much as raised a hand
	local unmoved =
		easy("drop 0  wp 6  hp 6  lax 50  laz 42  le 106  rax 46  raz -42  re 110  wide 9")
	act("VictoryEternal", 3.4, {
		{ 0.7, unmoved, "smooth" },
		{ 1.5, but(unmoved, "hp -8  hy 20"), "smooth" },
		{ 2.4, but(unmoved, "hp 14  wp 8  hy 0"), "smooth" },
	})
end

local function entrances(act: (name: string, seconds: number, beats: { Beat }) -> ())
	local laced = easy("arms 62 26 80  hp -8")
	act("EnterKnuckles", 2.4, {
		{ 0.4, laced, "smooth" },
		{ 0.7, but(laced, "lax 86  le 30  rax 86  re 30  hp 2"), "snap" },
		{ 1.2, but(laced, "wr 8  hy 12"), "smooth" },
		{ 1.55, but(laced, "wr -8  hy -12"), "smooth" },
	})
	local lifted = G("drop 0.1  wp 4  hp 6  rlx 78  lax 30  le 90  rax 30  re 90")
	local down = G("drop 0.56  wp -16  hp 4  llx 26  llz -18  rlx 26  rlz 18  arms 10 -40 60")
	act("EnterStomp", 2.2, {
		{ 0.42, lifted, "windup" },
		{ 0.54, down, "snap" },
		{ 1.3, but(down, "hp 12  wp -10"), "hold" },
	})
	local turning = easy("drop 0.08  wp 3  arms 40 -50 20  rlx 20")
	act("EnterTwirl", 2.2, {
		{ 0.25, easy("ry -36  hy 0  drop 0.3  lax 40  laz 20"), "windup" },
		{ 0.42, facing(turning, 100), "smooth" },
		{ 0.58, facing(turning, -140), "smooth" },
		{ 0.74, facing(turning, -20), "smooth" },
		{ 0.9, G("drop 0.4  ry -30  hp 8  lAimP 6  le 6  rax 20  raz 20  re 110"), "snap" },
		{ 1.6, G("drop 0.4  ry -30  hp 10  lAimP 8  le 4  rax 20  raz 20  re 110"), "hold" },
	})
	local kneeling = but(KNEELING, "wp -22  hp -26  rax 48  raz -6  re 6  lax 40  le 70")
	act("EnterRise", 2.7, {
		{ 0.25, kneeling, "snap" },
		{ 1, but(kneeling, "hp 10  wp -14"), "smooth" },
		{ 1.8, easy("hp 10  wp 6  arms 14 -26 40"), "smooth" },
	})
	local held = easy("ry -20  hp -6  rax 62  raz 6  re 88  lax -10  laz -8  le 20")
	act("EnterKindle", 2.7, {
		{ 0.45, held, "smooth" },
		{ 1.2, but(held, "hp -10  re 94"), "hold" },
		{ 1.5, but(held, "rax 70  raz 40  re 60  hp 4  wy -14"), "windup" },
		{ 1.64, but(held, "rax 74  raz -50  re 40  hp 8  wy 20  drop 0.3"), "snap" },
	})
	local aloft =
		set("oy 5.2  wp 6  hp -10  arms 30 -56 14  llx 4  lk 10  lan -30  rlx 26  rk 56  ran -30")
	act("EnterDescend", 2.8, {
		{ 0.05, aloft, "snap" },
		{ 1.5, but(aloft, "oy 0.35  laz -40  raz 40"), "settle" },
		{ 1.72, easy("drop 0.36  hp -4  wp -8  laz -30  raz 30"), "smooth" },
		{ 2.2, easy("hp 8  wp 4"), "smooth" },
	})
	local driven = G(
		"drop 0.9  rp -12  wp -34  hp 6  rax 30  raz -4  re 6  lax -30  laz -40  le 40  llx 60  llz -18  rlx -30  rlz 16"
	)
	act("EnterSovereign", 2.8, {
		{
			0.4,
			G("drop 0.1  wp 14  hp 14  rax 170  raz 6  re 40  lax 30  laz -40  le 60"),
			"windup",
		},
		{ 0.52, driven, "snap" },
		{ 1.1, but(driven, "hp 16"), "hold" },
		{ 1.9, easy("hp 8  wp 7  arms 16 -34 20"), "smooth" },
	})
end

function ExpressionClips.registerAll(register: Register)
	local function of(family: string): (name: string, seconds: number, beats: { Beat }) -> ()
		return function(name, seconds, beats)
			register(name, seq(seconds, flat(beats)), { family = family })
		end
	end
	emotes(of("Emote"))
	victories(of("Victory"))
	entrances(of("Entrance"))
	-- head first, one arm out ahead: a fall (Config/Cosmetics FALLS)
	local spear: Spec = {
		air = true,
		rp = -86,
		wp = 0,
		hp = 70,
		lax = -8,
		laz = -6,
		le = 4,
		rax = 172,
		raz = 0,
		re = 2,
		llx = -86,
		lk = 4,
		rlx = -82,
		rk = 10,
	}
	register("FallSpear", {
		duration = 1.4,
		looped = true,
		loopStart = 0.2,
		keyframes = {
			{ time = 0, pose = ClipLibrary.FALL },
			ClipLibrary.frame(0.2, spear, "snap"),
			ClipLibrary.frame(0.8, PoseBuilder.withSpec(spear, { rr = 8, wr = 4 }), "smooth"),
			ClipLibrary.frame(1.4, spear, "smooth"),
		},
	}, { family = "Spawn" })
end

return ExpressionClips
