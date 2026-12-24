--!strict
--[[
	What a fighter makes of where they are: three small gestures to a class, for a moment of peace.

	  Arrive   somewhere new: they stop, take it in, and are themselves about it
	  AtHome   a land that suits what they carry: at their ease
	  AtOdds   a land that does not

	  Inferno  rolls the shoulders and claps fist to palm; hands behind the head in the heat; hunched and rubbing the arms in
	           the cold, then breathes into the hands
	  Volt     looks round fast, points, thumbs the nose; juggles a spark; shakes a wet sleeve
	  Rime     one hand raised, palm up, and the head inclined; hands folded behind the back; a sleeve before the face
	  Dawn     fist to the heart and the face up to the sky; both arms open to the light; a hand held out as if to a wall

	They begin and end in the stance like every single gesture, so anything may take over at any time
	(World/Arrivals, World/Affinities).
]]

local ClassClips = require("./ClassClips")
local ClipLibrary = require("./ClipLibrary")
local PoseBuilder = require("./PoseBuilder")

type Spec = PoseBuilder.Spec

local PlaceClips = {}

PlaceClips.NAMES = table.freeze({ "Arrive", "AtHome", "AtOdds" })

local withSpec = PoseBuilder.withSpec
local seq = ClassClips.seq

local function G(over: Spec): Spec
	return withSpec(ClipLibrary.GUARD_SPEC, over)
end

-- upright, arms down, at nobody's throat: what the gestures of peace grow out of
local function easy(over: Spec): Spec
	return withSpec(
		G({
			drop = 0.06,
			ry = 0,
			wp = 2,
			wy = 0,
			hp = 2,
			hy = 0,
			lax = 6,
			laz = -10,
			le = 14,
			rax = 6,
			raz = 10,
			re = 14,
			llx = 4,
			llz = -5,
			rlx = -4,
			rlz = 5,
		}),
		over
	)
end

PlaceClips.easy = easy

type Register = (name: string, clip: any, info: { family: string, class: string? }) -> ()

function PlaceClips.registerAll(register: Register)
	local function own(class: string, name: string, seconds: number, beats: { { any } })
		register(class .. "." .. name, seq(seconds, beats), { family = "Place", class = class })
	end

	-- Inferno Brawler
	local rolled = easy({
		wp = 8,
		hp = 10,
		lax = -22,
		laz = -30,
		le = 46,
		rax = -22,
		raz = 30,
		re = 46,
		llz = -9,
		rlz = 9,
	})
	local palm = easy({
		drop = 0.2,
		wp = -5,
		hp = 6,
		hy = -14,
		lax = 58,
		laz = 24,
		le = 84,
		rax = 58,
		raz = -24,
		re = 84,
		llz = -9,
		rlz = 9,
	})
	own("InfernoBrawler", "Arrive", 2.7, {
		{ 0.45, rolled, "smooth" },
		{ 0.85, withSpec(rolled, { wp = 11, hp = 16, hy = 22 }), "smooth" },
		{ 1.05, palm, "snap" },
		{ 1.5, withSpec(palm, { hy = 12, wp = -3 }), "smooth" },
		{ 2.2, withSpec(palm, { hy = 0, hp = 10 }), "smooth" },
	})
	local lounging = easy({
		wp = 9,
		hp = 10,
		ry = 10,
		lax = 148,
		laz = -34,
		le = 128,
		rax = 148,
		raz = 34,
		re = 128,
		llx = 12,
		rlx = -8,
	})
	own("InfernoBrawler", "AtHome", 3.2, {
		{ 0.6, lounging, "smooth" },
		{ 1.5, withSpec(lounging, { wp = 13, hp = 15, hy = 16 }), "smooth" },
		{ 2.5, withSpec(lounging, { hy = -12 }), "smooth" },
	})
	local hunched = easy({
		drop = 0.24,
		wp = -14,
		hp = -10,
		lax = 46,
		laz = 34,
		le = 104,
		rax = 46,
		raz = -34,
		re = 104,
		llx = 10,
		llz = -2,
		rlx = 8,
		rlz = 2,
	})
	local breathed = easy({
		drop = 0.2,
		wp = -10,
		hp = -12,
		lax = 74,
		laz = 20,
		le = 118,
		rax = 74,
		raz = -20,
		re = 118,
		llz = -3,
		rlz = 3,
	})
	own("InfernoBrawler", "AtOdds", 3.2, {
		{ 0.4, hunched, "smooth" },
		{ 0.62, withSpec(hunched, { wy = 7, lax = 54, rax = 38 }), "smooth" },
		{ 0.84, withSpec(hunched, { wy = -7, lax = 38, rax = 54 }), "smooth" },
		{ 1.06, withSpec(hunched, { wy = 6, lax = 53, rax = 39 }), "smooth" },
		{ 1.28, withSpec(hunched, { wy = -5, lax = 40, rax = 52 }), "smooth" },
		{ 1.75, breathed, "smooth" },
		{ 2.6, withSpec(breathed, { hp = -5, wp = -7 }), "smooth" },
	})

	-- Volt Herald
	local quick = easy({
		ry = -24,
		hy = -34,
		lax = 24,
		laz = -34,
		le = 96,
		rax = 10,
		raz = 12,
		re = 20,
		llx = 12,
		rlx = -12,
	})
	own("VoltHerald", "Arrive", 2.5, {
		{ 0.24, quick, "snap" },
		{ 0.62, withSpec(quick, { hy = 40, wy = 8 }), "snap" },
		{
			1.0,
			withSpec(quick, { ry = 0, hy = 6, rAimP = 14, rAimY = 14, re = 4, wp = 5 }),
			"snap",
		},
		{
			1.55,
			withSpec(quick, { ry = 0, hy = 6, rAimP = 17, rAimY = 14, re = 4, wp = 7 }),
			"smooth",
		},
		{
			1.8,
			withSpec(quick, { ry = -10, hy = 8, hp = 8, rax = 84, raz = -16, re = 128 }),
			"snap",
		},
		{ 2.05, withSpec(quick, { ry = -10, hy = 2, hp = 12, rax = 70, re = 116 }), "smooth" },
	})
	local tossing = easy({ ry = -16, hp = -6, lax = 14, laz = -30, le = 100, rax = 46, re = 74 })
	own("VoltHerald", "AtHome", 2.8, {
		{ 0.4, tossing, "smooth" },
		{ 0.62, withSpec(tossing, { rax = 62, re = 60, hp = 10 }), "snap" },
		{ 1.05, withSpec(tossing, { rax = 42, re = 80, hp = 0 }), "smooth" },
		{ 1.27, withSpec(tossing, { rax = 66, re = 56, hp = 16 }), "snap" },
		{ 1.8, withSpec(tossing, { rax = 42, re = 80, hp = -4 }), "smooth" },
		{ 2.2, tossing, "smooth" },
	})
	local dripping = easy({ wp = -4, hp = -8, hy = 18, ry = 8, rax = 40, raz = 20, re = 40 })
	own("VoltHerald", "AtOdds", 2.4, {
		{ 0.4, dripping, "smooth" },
		{ 0.56, withSpec(dripping, { rax = 58, re = 12 }), "snap" },
		{ 0.76, withSpec(dripping, { rax = 34, re = 50 }), "smooth" },
		{ 0.92, withSpec(dripping, { rax = 60, re = 10 }), "snap" },
		{ 1.5, withSpec(dripping, { hy = -14, hp = -2 }), "smooth" },
	})

	-- Rime Warden
	local offered = easy({
		drop = 0.02,
		wp = 1,
		hp = -6,
		lax = 0,
		laz = 18,
		le = 58,
		rax = 48,
		raz = 8,
		re = 62,
	})
	own("RimeWarden", "Arrive", 3, {
		{ 0.8, offered, "smooth" },
		{ 1.5, withSpec(offered, { hp = -12, rax = 54 }), "smooth" },
		{ 2.3, withSpec(offered, { hp = 6, hy = 16, rax = 40 }), "smooth" },
	})
	local folded = easy({
		drop = 0,
		wp = 4,
		hp = 4,
		lax = -26,
		laz = 12,
		le = 66,
		rax = -26,
		raz = -12,
		re = 66,
		llz = -2,
		rlz = 2,
	})
	own("RimeWarden", "AtHome", 3.4, {
		{ 0.8, folded, "smooth" },
		{ 1.7, withSpec(folded, { hy = 18, hp = 8 }), "smooth" },
		{ 2.7, withSpec(folded, { hy = -8 }), "smooth" },
	})
	local shaded = easy({ hp = -8, hy = 14, ry = -12, rax = 96, raz = -30, re = 86, wp = 3 })
	own("RimeWarden", "AtOdds", 2.9, {
		{ 0.6, shaded, "smooth" },
		{ 1.7, withSpec(shaded, { hy = 22, wp = 6 }), "smooth" },
		{ 2.2, withSpec(shaded, { rax = 60, re = 60, hp = 2 }), "smooth" },
	})

	-- Dawn Templar
	local sworn = easy({
		drop = 0.1,
		wp = -4,
		hp = -14,
		rax = 54,
		raz = -26,
		re = 104,
		llz = -8,
		rlz = 8,
	})
	own("DawnTemplar", "Arrive", 2.9, {
		{ 0.5, sworn, "smooth" },
		{ 1.0, withSpec(sworn, { hp = -16 }), "smooth" },
		{ 1.7, withSpec(sworn, { wp = 7, hp = 24 }), "smooth" },
		{ 2.3, withSpec(sworn, { wp = 5, hp = 16, rax = 40, re = 80 }), "smooth" },
	})
	local open = easy({
		wp = 9,
		hp = 20,
		lax = 34,
		laz = -56,
		le = 22,
		rax = 34,
		raz = 56,
		re = 22,
		llz = -8,
		rlz = 8,
	})
	own("DawnTemplar", "AtHome", 3.4, {
		{ 0.9, open, "smooth" },
		{ 1.9, withSpec(open, { wp = 12, hp = 25, lax = 42, rax = 42 }), "smooth" },
		{ 2.7, withSpec(open, { hp = 12, laz = -34, raz = 34 }), "smooth" },
	})
	local feeling = easy({ hp = 4, hy = 10, rax = 58, raz = 10, re = 76, wp = -3, lax = 10 })
	own("DawnTemplar", "AtOdds", 3, {
		{ 0.6, feeling, "smooth" },
		{ 1.4, withSpec(feeling, { hy = -16, raz = 24, ry = -10 }), "smooth" },
		{ 2.2, withSpec(feeling, { hy = 14, raz = -6, ry = 6 }), "smooth" },
	})
end

return PlaceClips
