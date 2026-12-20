--!strict
--[[
	The first two abilities, as data. EVERY NUMBER IS PROVISIONAL (docs/T1_0_DECISION_SHEET.md, Developer
	2's revision 2 on dev2/steam-design): nobody has played them and playtests set the real ones.
	Adding an ability changes this file and nothing else; Shared/Abilities.check rejects a bad edit.

	An ability is cast (castSeconds, the windup in which the Fighter is Attacking), then its effect is
	resolved on the server at the moment it reaches its target, then the Fighter recovers
	(recoverySeconds). The cooldown runs from the start of the cast.
	shape "Projectile": a ball of widthStuds across that stops at the first fighter or wall.
	shape "Wave": a lane widthStuds wide that hits everyone it passes.
	Both travel rangeStuds at speedStudsPerSecond, and are resolved in `slices` equal parts: each part is
	checked once, at the moment the far end of it arrives, so nothing is stepped per frame.

	loadout is the abilities in slot order: slot 1 is Fire's, slot 2 Water's, and every player has both
	(a development harness, not the permanent rule: decision sheet row 3).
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
}

export type AbilitiesConfig = {
	defs: { [string]: AbilityDef },
	loadout: { string },
	-- A character is hit when its root is within widthStuds / 2 + bodyRadiusStuds of the path, and within
	-- heightStuds above or below it: the character is a body, not a point.
	bodyRadiusStuds: number,
	heightStuds: number,
}

local defs: { [string]: AbilityDef } = {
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

local loadout = table.freeze({ "EmberBurst", "TidalPulse" })

return table.freeze({
	defs = table.freeze(defs),
	loadout = loadout,
	bodyRadiusStuds = 1.5,
	heightStuds = 5,
} :: AbilitiesConfig)
