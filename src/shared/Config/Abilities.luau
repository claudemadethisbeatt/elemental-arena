--!strict
--[[
	The abilities, as data. Which of them a fighter has, in which slot, is Config/Styles. EVERY NUMBER IS PROVISIONAL (docs/T1_0_DECISION_SHEET.md, Developer
	2's revision 2 on dev2/steam-design): nobody has played them and playtests set the real ones.
	Adding an ability changes this file and nothing else; Shared/Abilities.check rejects a bad edit.

	An ability is cast (castSeconds, the windup in which the Fighter is Attacking), then its effect is
	resolved on the server at the moment it reaches its target, then the Fighter recovers
	(recoverySeconds). The cooldown runs from the start of the cast.
	shape "Projectile": a ball of widthStuds across that stops at the first fighter or wall.
	shape "Wave": a lane widthStuds wide that hits everyone it passes.
	Both travel rangeStuds at speedStudsPerSecond, and are resolved in `slices` equal parts: each part is
	checked once, at the moment the far end of it arrives, so nothing is stepped per frame.
	shape "Strike": a blow, not something sent: everyone within rangeStuds ahead and widthStuds across is hit at
	once, the moment the cast ends (Phase 2.6: the flames erupt on contact). It has no speed and no slices.

]]

local ClassKits = require("./ClassKits")
local Elements = require("./Elements")

export type AbilityDef = {
	id: string,
	-- What the HUD and players read: an Awakened form has its own (the id, and so the cooldown and the cost, stay
	-- the base's). Provisional names; Developer 2 owns how they are shown.
	displayName: string,
	element: Elements.ElementId,
	shape: "Projectile" | "Wave" | "Strike",
	castSeconds: number,
	recoverySeconds: number,
	cooldownSeconds: number,
	rangeStuds: number,
	speedStudsPerSecond: number?, -- Projectile and Wave only
	widthStuds: number,
	slices: number?, -- Projectile and Wave only: a whole number >= 1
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
	-- A hit of this ability that a block cut still stuns for the full time (Breaker Fist). nil for no.
	ignoresBlockStun: boolean?,
	-- The knockback pulls toward where the ability left, instead of pushing away (Hook Roar). nil for no.
	knockbackToward: boolean?,
	-- The cast is Inferno Awakening's own: when it ends the state starts, and nothing is launched.
	awakens: boolean?,
}

export type AbilitiesConfig = {
	defs: { [string]: AbilityDef },
	-- What a slot's ability becomes while the fighter is Awakened (Config/Awakening), by the id it replaces. Each
	-- has that same id, so it shares the cooldown: activating costs no free casts.
	awakened: { [string]: AbilityDef },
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
		displayName = "Ignition Fist",
		element = "Fire",
		-- Phase 2.6: a full-body blow, not a projectile. The longer wind-up is the anticipation the animation
		-- needs (the flames gather on the arm); the hit lands on contact, then the follow-through recovers.
		shape = "Strike",
		castSeconds = 0.25,
		recoverySeconds = 0.2,
		cooldownSeconds = 4,
		rangeStuds = 6,
		widthStuds = 5,
		damage = 9,
		stunSeconds = 0.3,
		status = "Burning",
		cancelsRecovery = true,
	},
	-- A gap-closer: the caster is carried 12 studs forward, shoulder first, and the impact erupts where it lands.
	CrimsonRush = {
		id = "CrimsonRush",
		displayName = "Crimson Rush",
		element = "Fire",
		shape = "Strike",
		castSeconds = 0.22,
		recoverySeconds = 0.25,
		cooldownSeconds = 8,
		rangeStuds = 4.5, -- the shoulder's impact: a body length ahead of where the rush stops
		widthStuds = 5,
		damage = 8,
		stunSeconds = 0.4,
		status = "Burning",
		lungeStuds = 12,
	},
	-- Mid-range pressure and a finisher: a wide, slow roar with a long reach and a heavy stun.
	InfernalRoar = {
		id = "InfernalRoar",
		displayName = "Infernal Roar",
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
	-- The Tidal Vanguard (docs/FIGHTING_STYLES.md section 4, PHASE3_PLAN A2, Proposed): a disciplined lancer who wins
	-- the exchange from range. Working names; nobody has played these either.
	-- A narrow, fast, long poke that Soaks: little damage, a short cooldown, and easy to sidestep once read.
	TidalLance = {
		id = "TidalLance",
		displayName = "Tidal Lance",
		element = "Water",
		shape = "Projectile",
		castSeconds = 0.2,
		recoverySeconds = 0.2,
		cooldownSeconds = 4.5,
		rangeStuds = 36,
		speedStudsPerSecond = 100,
		widthStuds = 2, -- 1 radius: narrow
		slices = 2,
		damage = 6,
		stunSeconds = 0,
		status = "Soaked",
	},
	-- A short lunge that ends in a small hit: a reposition and an escape, not a second dash. The recovery is long
	-- on purpose (the Brawler's punish), and a fighter in the lunge's path stops it.
	CurrentShift = {
		id = "CurrentShift",
		displayName = "Current Shift",
		element = "Water",
		shape = "Wave",
		castSeconds = 0.2,
		recoverySeconds = 0.4,
		cooldownSeconds = 9,
		rangeStuds = 3,
		speedStudsPerSecond = 50,
		widthStuds = 4,
		slices = 1,
		damage = 4,
		stunSeconds = 0.2,
		status = "Soaked",
		lungeStuds = 8,
	},
	-- A wide wave with a long, readable cast, little damage and a big shove: a reset on the Vanguard's terms. The
	-- shove needs a stun above zero. It must not feel like Infernal Roar in blue (a quick follow-up with a heavy
	-- stun): if play says it does, redesign this one.
	CrushingWave = {
		id = "CrushingWave",
		displayName = "Crushing Wave",
		element = "Water",
		shape = "Wave",
		castSeconds = 0.5,
		recoverySeconds = 0.4,
		cooldownSeconds = 12,
		rangeStuds = 14,
		speedStudsPerSecond = 45,
		widthStuds = 10,
		slices = 2,
		damage = 4,
		stunSeconds = 0.4,
		status = "Soaked",
		knockbackStuds = 8,
	},
	EmberBurst = {
		id = "EmberBurst",
		displayName = "Ember Burst",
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
		displayName = "Tidal Pulse",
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
-- the Volt Herald's, the Rime Warden's and the Dawn Templar's
for id, def in ClassKits.abilities :: { [string]: AbilityDef } do
	defs[id] = def
end

-- The base ability with `changes`, frozen. Same id on purpose (see `awakened` above).
local function variant(base: AbilityDef, changes: { [string]: any }): AbilityDef
	local made: any = table.clone(base)
	for key, value in changes do
		made[key] = value
	end
	return table.freeze(made)
end

-- Inferno Awakening's three (docs/AWAKENING_AND_INTERACTIONS.md 1.3, Proposed). Each costs a longer cast or a
-- slower punch and changes a decision: Breaker Fist is not stopped by a block, Hook Roar pulls instead of
-- pushing, and Rebound Rush is the cheap data-only form of the design (a longer, wider punch, no second lunge).
-- Phase 2.6 (docs/PHASE2_6_INFERNO_REDESIGN.md): the transformation exaggerates each one, never replaces it. The
-- Fist's eruption and the Rush's impact are larger, and the Roar's torrent is wider and longer.
local awakened: { [string]: AbilityDef } = {
	IgnitionFist = variant(defs.IgnitionFist, {
		displayName = "Breaker Fist",
		castSeconds = 0.32,
		rangeStuds = 7.5,
		widthStuds = 8,
		ignoresBlockStun = true,
	}),
	CrimsonRush = variant(
		defs.CrimsonRush,
		{ displayName = "Rebound Rush", rangeStuds = 6, widthStuds = 7 }
	),
	InfernalRoar = variant(defs.InfernalRoar, {
		displayName = "Hook Roar",
		castSeconds = 0.35,
		rangeStuds = 28,
		widthStuds = 13,
		knockbackToward = true,
	}),
}
for id, def in ClassKits.awakened :: { [string]: AbilityDef } do
	awakened[id] = def
end

return table.freeze({
	defs = table.freeze(defs),
	awakened = table.freeze(awakened),
	knockbackSeconds = 0.3,
	bodyRadiusStuds = 1.5,
	heightStuds = 5,
} :: AbilitiesConfig)
