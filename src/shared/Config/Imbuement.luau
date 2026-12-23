--!strict
--[[
	Elemental imbuement, as data: which limbs carry the style's element, how strongly and for how long, for each
	thing a fighter does. Shared/Imbuement picks the cue; the client's Feedback/Imbue draws it on the rig points
	of Feedback/Rig. Every number is a Temporary agent default (docs/DEVELOPER2_PHASE2_HANDOFF.md): nobody has
	seen it, and Developer 2's art decides the final look.

	Levels: Smolder (the hands at rest: a fighter of this style is recognizable before it does anything), Ember
	(a low, steady glow), Flare (a short strong burst), Blaze (the strongest: finishers, charged
	abilities, Awakening). An Awakened fighter's cues are one level stronger, never past Blaze.
]]

local EnergyConfig = require("./Energy")

export type Limb = "RightHand" | "LeftHand" | "RightForearm" | "LeftForearm" | "Chest" | "Root"
export type Level = "Smolder" | "Ember" | "Flare" | "Blaze"

export type Cue = {
	limbs: { Limb },
	level: Level,
	seconds: number,
}

local function cue(limbs: { Limb }, level: Level, seconds: number): Cue
	return table.freeze({ limbs = table.freeze(limbs), level = level, seconds = seconds })
end

export type ImbuementConfig = {
	-- Light combo stages, 1 up. The last is the finisher and the strongest.
	swings: { Cue },
	-- An ability's wind-up: the limbs glow for the whole cast (its castSeconds), whatever `seconds` says.
	casts: { [string]: Cue },
	-- The moment the ability leaves.
	releases: { [string]: Cue },
	-- What a living fighter carries when nothing else is lit: the hands smoulder.
	resting: Cue,
	-- Energy charging (R): gathered at the chest and hands for as long as the charge lasts, and the burst
	-- when the bar fills.
	charging: Cue,
	chargeFull: Cue,
	-- What an Awakened fighter carries for as long as Awakening lasts.
	sustained: Cue,
	-- A cast that was cancelled: the glow gutters out.
	fizzle: Cue,
	-- Awakening ending by time: a last flare before the hands go out.
	expire: Cue,
}

local BOTH_HANDS: { Limb } = { "RightHand", "LeftHand" }

return table.freeze({
	swings = table.freeze({
		cue({ "RightHand" }, "Flare", 0.25),
		cue({ "LeftHand" }, "Flare", 0.25),
		cue({ "RightHand", "RightForearm" }, "Flare", 0.3),
		cue({ "RightHand", "LeftHand", "RightForearm", "LeftForearm" }, "Blaze", 0.45),
	}),
	casts = table.freeze({
		-- Concentrated around the striking arm.
		IgnitionFist = cue({ "RightHand", "RightForearm" }, "Blaze", 0),
		-- Flame-driven movement: the body and both fists.
		CrimsonRush = cue({ "RightHand", "LeftHand", "Root" }, "Flare", 0),
		-- Energy gathered in the chest before it is released.
		InfernalRoar = cue({ "Chest", "RightHand", "LeftHand" }, "Blaze", 0),
		Awaken = cue(
			{ "Chest", "RightHand", "LeftHand", "RightForearm", "LeftForearm" },
			"Blaze",
			0
		),
		-- The Tidal Vanguard (Config/Styles): a thrown lance, a surge of the body, a wave gathered at the chest.
		TidalLance = cue({ "RightHand", "RightForearm" }, "Blaze", 0),
		CurrentShift = cue({ "RightHand", "LeftHand", "Root" }, "Flare", 0),
		CrushingWave = cue({ "Chest", "RightHand", "LeftHand" }, "Blaze", 0),
		ArcLash = cue({ "RightHand", "RightForearm" }, "Blaze", 0),
		SkyboltStep = cue({ "RightHand", "LeftHand", "Root" }, "Flare", 0),
		ThunderBell = cue({ "Chest", "RightHand", "LeftHand" }, "Blaze", 0),
		FrostFang = cue({ "LeftHand", "LeftForearm" }, "Blaze", 0),
		GlacialLance = cue({ "RightHand", "RightForearm" }, "Blaze", 0),
		ShatterNova = cue({ "Chest", "RightHand", "LeftHand" }, "Blaze", 0),
		DawnCleave = cue({ "RightHand", "LeftHand" }, "Blaze", 0),
		SunCharge = cue({ "RightHand", "LeftHand", "Root" }, "Flare", 0),
		DaybreakPillar = cue({ "Chest", "RightHand", "LeftHand" }, "Blaze", 0),
	}),
	releases = table.freeze({
		IgnitionFist = cue({ "RightHand" }, "Blaze", 0.3),
		CrimsonRush = cue({ "RightHand" }, "Blaze", 0.3),
		InfernalRoar = cue({ "Chest" }, "Blaze", 0.35),
		TidalLance = cue({ "RightHand" }, "Blaze", 0.3),
		CurrentShift = cue({ "RightHand" }, "Blaze", 0.3),
		CrushingWave = cue({ "Chest" }, "Blaze", 0.35),
		ArcLash = cue({ "RightHand" }, "Blaze", 0.25),
		SkyboltStep = cue({ "RightHand" }, "Blaze", 0.25),
		ThunderBell = cue({ "Chest" }, "Blaze", 0.35),
		FrostFang = cue({ "LeftHand" }, "Blaze", 0.3),
		GlacialLance = cue({ "RightHand" }, "Blaze", 0.3),
		ShatterNova = cue({ "Chest" }, "Blaze", 0.35),
		DawnCleave = cue({ "RightHand" }, "Blaze", 0.3),
		SunCharge = cue({ "RightHand" }, "Blaze", 0.3),
		DaybreakPillar = cue({ "Chest" }, "Blaze", 0.4),
	}),
	resting = cue(BOTH_HANDS, "Smolder", 0),
	-- The seconds of `charging` are the longest a charge lasts (Config/Energy); the end of the charge cuts it.
	charging = cue({ "Chest", "RightHand", "LeftHand" }, "Flare", EnergyConfig.chargeMaxSeconds),
	chargeFull = cue(
		{ "Chest", "RightHand", "LeftHand", "RightForearm", "LeftForearm" },
		"Blaze",
		0.4
	),
	-- Awakened: the forearms burn too, so it reads apart from the resting hands at a glance.
	sustained = cue({ "RightHand", "LeftHand", "RightForearm", "LeftForearm" }, "Ember", 0),
	fizzle = cue({ "RightHand", "LeftHand", "Chest" }, "Ember", 0.2),
	expire = cue({ "RightHand", "LeftHand", "Chest" }, "Flare", 0.4),
} :: ImbuementConfig)
