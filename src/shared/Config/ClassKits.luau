--!strict
--[[
	The kits of the Volt Herald, the Rime Warden and the Dawn Templar, as data: their light combos, their three
	abilities, and what those become while Awakened. Config/Abilities and Config/Styles take them in beside the Inferno
	Brawler's, which stays exactly as it was; the same checks run on all of them (Shared/Abilities, Shared/Styles).

	How they differ, and what keeps them even (tests/ClassBalance.spec holds each within a tenth of the Brawler):
	  Volt    the shortest swings and the longest lunge, the smallest hits
	  Rime    the longest reach and stuns, the lowest damage over time
	  Dawn    the hardest and widest single blows, the slowest swings
	Every number is Provisional: nobody has played them. No level changes any of it.
]]

type Stage = {
	damage: number,
	startupSeconds: number,
	activeSeconds: number,
	recoverySeconds: number,
	stunSeconds: number,
	range: number,
	halfAngleDegrees: number,
	heightStuds: number,
	status: string?,
}

local function stage(
	damage: number,
	startup: number,
	active: number,
	recovery: number,
	range: number,
	halfAngle: number,
	stun: number?,
	status: string?
): Stage
	return table.freeze({
		damage = damage,
		startupSeconds = startup,
		activeSeconds = active,
		recoverySeconds = recovery,
		stunSeconds = stun or 0,
		range = range,
		halfAngleDegrees = halfAngle,
		heightStuds = 5,
		status = status,
	})
end

local function combo(stages: { Stage }, maxTargets: number, finalCooldown: number)
	return table.freeze({
		stages = table.freeze(stages),
		continueWindowSeconds = 0.5,
		bufferSeconds = 0.2,
		maxTargets = maxTargets,
		finalCooldownSeconds = finalCooldown,
	})
end

local ClassKits = {}

ClassKits.combos = table.freeze({
	-- four snaps, over before a slower fighter's third
	volt_herald = combo({
		stage(5, 0.08, 0.12, 0.26, 6.2, 50),
		stage(5, 0.08, 0.12, 0.26, 6.2, 50),
		stage(5, 0.09, 0.14, 0.3, 6.6, 50),
		stage(9, 0.14, 0.2, 0.5, 7, 55, 0.4, "Shocked"),
	}, 2, 0.35),
	-- measured palm strikes from just outside a fist's reach
	rime_warden = combo({
		stage(6, 0.12, 0.16, 0.32, 7.4, 45),
		stage(6, 0.12, 0.16, 0.32, 7.4, 45),
		stage(8, 0.14, 0.2, 0.38, 7.8, 50),
		stage(11, 0.18, 0.26, 0.55, 8.4, 50, 0.6, "Chilled"),
	}, 2, 0.4),
	-- blade arcs: few, wide and heavy
	dawn_templar = combo({
		stage(8, 0.15, 0.2, 0.36, 7.4, 75),
		stage(8, 0.15, 0.2, 0.36, 7.4, 75),
		stage(9, 0.17, 0.22, 0.42, 7.8, 65),
		stage(12, 0.22, 0.3, 0.7, 8.2, 80, 0.5, "Dazzled"),
	}, 3, 0.4),
})

ClassKits.loadouts = table.freeze({
	volt_herald = table.freeze({ "ArcLash", "SkyboltStep", "ThunderBell" }),
	rime_warden = table.freeze({ "FrostFang", "GlacialLance", "ShatterNova" }),
	dawn_templar = table.freeze({ "DawnCleave", "SunCharge", "DaybreakPillar" }),
})

local abilities: { [string]: any } = {
	-- A whip of lightning down a short lane: everyone it crosses, at once almost.
	ArcLash = {
		id = "ArcLash",
		displayName = "Arc Lash",
		element = "Lightning",
		shape = "Wave",
		castSeconds = 0.2,
		recoverySeconds = 0.2,
		cooldownSeconds = 4,
		rangeStuds = 14,
		speedStudsPerSecond = 140,
		widthStuds = 4,
		slices = 2,
		damage = 8,
		stunSeconds = 0.2,
		status = "Shocked",
		cancelsRecovery = true,
	},
	-- The longest gap-closer in the game, and the lightest.
	SkyboltStep = {
		id = "SkyboltStep",
		displayName = "Skybolt Step",
		element = "Lightning",
		shape = "Strike",
		castSeconds = 0.2,
		recoverySeconds = 0.28,
		cooldownSeconds = 7,
		rangeStuds = 4.5,
		widthStuds = 5,
		damage = 7,
		stunSeconds = 0.3,
		status = "Shocked",
		lungeStuds = 15,
	},
	-- One toll of thunder around the front of the Herald.
	ThunderBell = {
		id = "ThunderBell",
		displayName = "Thunder Bell",
		element = "Lightning",
		shape = "Strike",
		castSeconds = 0.35,
		recoverySeconds = 0.35,
		cooldownSeconds = 11,
		rangeStuds = 9,
		widthStuds = 14,
		damage = 14,
		stunSeconds = 0.5,
		status = "Shocked",
		knockbackStuds = 5,
	},
	-- Three teeth of ice out of the ground, just past arm's reach.
	FrostFang = {
		id = "FrostFang",
		displayName = "Frost Fang",
		element = "Ice",
		shape = "Strike",
		castSeconds = 0.26,
		recoverySeconds = 0.22,
		cooldownSeconds = 4.5,
		rangeStuds = 7.5,
		widthStuds = 5,
		damage = 10,
		stunSeconds = 0.35,
		status = "Chilled",
		cancelsRecovery = true,
	},
	-- A thrown lance: the only long poke of the four kits, narrow and easy to sidestep once read.
	GlacialLance = {
		id = "GlacialLance",
		displayName = "Glacial Lance",
		element = "Ice",
		shape = "Projectile",
		castSeconds = 0.3,
		recoverySeconds = 0.3,
		cooldownSeconds = 7.5,
		rangeStuds = 34,
		speedStudsPerSecond = 95,
		widthStuds = 2.5,
		slices = 2,
		damage = 13,
		stunSeconds = 0.25,
		status = "Chilled",
	},
	-- The ice around the Warden breaks: wide, short, and it holds whoever it catches.
	ShatterNova = {
		id = "ShatterNova",
		displayName = "Shatter Nova",
		element = "Ice",
		shape = "Strike",
		castSeconds = 0.4,
		recoverySeconds = 0.4,
		cooldownSeconds = 11.5,
		rangeStuds = 8,
		widthStuds = 16,
		damage = 15,
		stunSeconds = 0.65,
		status = "Chilled",
	},
	-- A blade arc that leaves the blade.
	DawnCleave = {
		id = "DawnCleave",
		displayName = "Dawn Cleave",
		element = "Light",
		shape = "Wave",
		castSeconds = 0.3,
		recoverySeconds = 0.25,
		cooldownSeconds = 5,
		rangeStuds = 12,
		speedStudsPerSecond = 70,
		widthStuds = 9,
		slices = 2,
		damage = 11,
		stunSeconds = 0.3,
		status = "Dazzled",
		cancelsRecovery = true,
	},
	-- The Templar behind the light: slower than the other rushes, and it hits like a door.
	SunCharge = {
		id = "SunCharge",
		displayName = "Sun Charge",
		element = "Light",
		shape = "Strike",
		castSeconds = 0.26,
		recoverySeconds = 0.3,
		cooldownSeconds = 8.5,
		rangeStuds = 5,
		widthStuds = 6,
		damage = 10,
		stunSeconds = 0.45,
		status = "Dazzled",
		lungeStuds = 11,
	},
	-- A pillar of light ahead: the longest wind-up, the hardest single hit.
	DaybreakPillar = {
		id = "DaybreakPillar",
		displayName = "Daybreak Pillar",
		element = "Light",
		shape = "Strike",
		castSeconds = 0.45,
		recoverySeconds = 0.4,
		cooldownSeconds = 12,
		rangeStuds = 14,
		widthStuds = 7,
		damage = 18,
		stunSeconds = 0.55,
		status = "Dazzled",
		knockbackStuds = 4,
	},
}
for _, def in abilities do
	table.freeze(def)
end
ClassKits.abilities = table.freeze(abilities)

local function form(id: string, changes: { [string]: any }): any
	local made = table.clone(abilities[id])
	for key, value in changes do
		made[key] = value
	end
	return table.freeze(made)
end

-- What Awakening makes of each kit. The Brawler's breaks a guard with the first ability, widens the second and pulls with
-- the third (Config/Abilities); none of these makes the same trade in the same place:
--   Volt    farther and faster: the whip reaches across a street, the step goes through a guard, the bell throws away
--   Rime    nobody leaves: the jaw reaches, the spear is a harpoon and drags in, the nova holds behind a guard as well
--   Dawn    nothing stops it: the cleave is a horizon and cuts through a guard, the charge and the pillar move people
ClassKits.awakened = table.freeze({
	ArcLash = form("ArcLash", {
		displayName = "Storm Lash",
		rangeStuds = 22,
		widthStuds = 4.5,
		speedStudsPerSecond = 190,
		slices = 3,
	}),
	SkyboltStep = form("SkyboltStep", {
		displayName = "Thunderbolt Step",
		castSeconds = 0.24,
		rangeStuds = 5,
		widthStuds = 6,
		lungeStuds = 18,
		ignoresBlockStun = true,
	}),
	ThunderBell = form("ThunderBell", {
		displayName = "Cloudsplitter",
		castSeconds = 0.42,
		rangeStuds = 11,
		widthStuds = 18,
		knockbackStuds = 7.5,
	}),
	FrostFang = form("FrostFang", {
		displayName = "Winter's Jaw",
		castSeconds = 0.33,
		rangeStuds = 11,
		widthStuds = 7,
	}),
	GlacialLance = form("GlacialLance", {
		displayName = "Glacier Spear",
		rangeStuds = 38,
		widthStuds = 3.5,
		speedStudsPerSecond = 120,
		knockbackStuds = 6,
		knockbackToward = true,
	}),
	ShatterNova = form("ShatterNova", {
		displayName = "Long Winter",
		castSeconds = 0.5,
		rangeStuds = 10,
		widthStuds = 20,
		ignoresBlockStun = true,
	}),
	DawnCleave = form("DawnCleave", {
		displayName = "Horizon Cleave",
		castSeconds = 0.42,
		rangeStuds = 18,
		widthStuds = 15,
		slices = 3,
		ignoresBlockStun = true,
	}),
	SunCharge = form("SunCharge", {
		displayName = "Noon Charge",
		castSeconds = 0.3,
		rangeStuds = 7,
		widthStuds = 9,
		knockbackStuds = 8,
	}),
	DaybreakPillar = form("DaybreakPillar", {
		displayName = "First Light",
		castSeconds = 0.55,
		rangeStuds = 18,
		widthStuds = 12,
		knockbackStuds = 6,
	}),
})

return table.freeze(ClassKits)
