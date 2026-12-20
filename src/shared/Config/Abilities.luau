--!strict
--[[
	The abilities, as data: the Inferno Brawler's three (loadout) and the Fire and Water pair (duoLoadout). EVERY NUMBER IS PROVISIONAL (docs/T1_0_DECISION_SHEET.md, Developer
	2's revision 2 on dev2/steam-design): nobody has played them and playtests set the real ones.
	Adding an ability changes this file and nothing else; Shared/Abilities.check rejects a bad edit.

	An ability is cast (castSeconds, the windup in which the Fighter is Attacking), then its effect is
	resolved on the server at the moment it reaches its target, then the Fighter recovers
	(recoverySeconds). The cooldown runs from the start of the cast.
	shape "Projectile": a ball of widthStuds across that stops at the first fighter or wall.
	shape "Wave": a lane widthStuds wide that hits everyone it passes.
	Both travel rangeStuds at speedStudsPerSecond, and are resolved in `slices` equal parts: each part is
	checked once, at the moment the far end of it arrives, so nothing is stepped per frame.

	loadout is the abilities in slot order, the same for every player until a fighter can be chosen (Q-03):
	the Inferno Brawler's three (decision D-022). duoLoadout is the earlier Fire and Water pair, kept only so
	the Studio self-test can still reach Steam, which needs a Water ability (the harness switches to it).
]]

local Elements = require("./Elements")

export type AbilityDef = {
	id: string,
	element: Elements.ElementId,
	shape: "Projectile" | "Wave",
	castSeconds: number,
	recoverySeconds: number,
	cooldownSeconds: number,
	rangeStuds: number,
	speedStudsPerSecond: number,
	widthStuds: number,
	slices: number, -- whole number >= 1
	damage: number,
	stunSeconds: number,
	status: string?, -- a key of Config/Statuses, applied unless the hit makes a reaction
	-- The caster is driven this far ahead, along the aim, during the cast (stopping at walls and fighters like
	-- a dash); the effect then leaves from where it ended. nil for none.
	lungeStuds: number?,
	-- A fighter the ability hits (and does not kill, and does not block) is pushed this far away from where
	-- the ability left, over AbilitiesConfig.knockbackSeconds. nil for none.
	knockbackStuds: number?,
	-- The cast may start straight out of the recovery of a light attack that connected (Shared/LightCombo,
	-- cancelRecovery), instead of waiting for Idle. Every other ability starts from Idle only. nil for no.
	cancelsRecovery: boolean?,
}

export type AbilitiesConfig = {
	defs: { [string]: AbilityDef },
	loadout: { string },
	duoLoadout: { string },
	-- How long a knockback lasts, for every ability that has one.
	knockbackSeconds: number,
	-- A character is hit when its root is within widthStuds / 2 + bodyRadiusStuds of the path, and within
	-- heightStuds above or below it: the character is a body, not a point.
	bodyRadiusStuds: number,
	heightStuds: number,
}

local defs: { [string]: AbilityDef } = {
	-- The Inferno Brawler: close-range flame martial arts (docs/DECISIONS.md D-022). Nobody has played these.
	-- A short, fast, wide punch, meant to extend a combo: its stun is long enough for a light attack to connect
	-- after it, and it may cut the recovery of a light attack that connected (stages 1 to 3, D-022).
	IgnitionFist = {
		id = "IgnitionFist",
		element = "Fire",
		shape = "Wave",
		castSeconds = 0.15,
		recoverySeconds = 0.2,
		cooldownSeconds = 4,
		rangeStuds = 8,
		speedStudsPerSecond = 70,
		widthStuds = 5,
		slices = 2,
		damage = 9,
		stunSeconds = 0.3,
		status = "Burning",
		cancelsRecovery = true,
	},
	-- A gap-closer: the caster is carried 12 studs forward, then a short punch leaves from where it lands.
	CrimsonRush = {
		id = "CrimsonRush",
		element = "Fire",
		shape = "Wave",
		castSeconds = 0.22,
		recoverySeconds = 0.25,
		cooldownSeconds = 8,
		rangeStuds = 4,
		speedStudsPerSecond = 60,
		widthStuds = 4,
		slices = 1,
		damage = 8,
		stunSeconds = 0.4,
		status = "Burning",
		lungeStuds = 12,
	},
	-- Mid-range pressure and a finisher: a wide, slow roar with a long reach and a heavy stun.
	InfernalRoar = {
		id = "InfernalRoar",
		element = "Fire",
		shape = "Wave",
		castSeconds = 0.25,
		recoverySeconds = 0.35,
		cooldownSeconds = 11,
		rangeStuds = 24,
		speedStudsPerSecond = 55,
		widthStuds = 9,
		slices = 3,
		damage = 14,
		stunSeconds = 0.5,
		status = "Burning",
		knockbackStuds = 6, -- moderate: enough to separate, short enough to follow up
	},
	EmberBurst = {
		id = "EmberBurst",
		element = "Fire",
		shape = "Projectile",
		castSeconds = 0.25,
		recoverySeconds = 0.2,
		cooldownSeconds = 6,
		rangeStuds = 40,
		speedStudsPerSecond = 80,
		widthStuds = 3, -- 1.5 radius
		slices = 2,
		damage = 12,
		stunSeconds = 0,
		status = "Burning",
	},
	TidalPulse = {
		id = "TidalPulse",
		element = "Water",
		shape = "Wave",
		castSeconds = 0.35,
		recoverySeconds = 0.25,
		cooldownSeconds = 7,
		rangeStuds = 30,
		speedStudsPerSecond = 60,
		widthStuds = 6,
		slices = 2,
		damage = 10,
		stunSeconds = 0.25,
		status = "Soaked",
	},
}

for _, def in defs do
	table.freeze(def)
end

local loadout = table.freeze({ "IgnitionFist", "CrimsonRush", "InfernalRoar" })
local duoLoadout = table.freeze({ "EmberBurst", "TidalPulse" })

return table.freeze({
	defs = table.freeze(defs),
	loadout = loadout,
	duoLoadout = duoLoadout,
	knockbackSeconds = 0.3,
	bodyRadiusStuds = 1.5,
	heightStuds = 5,
} :: AbilitiesConfig)
