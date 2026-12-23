--!strict
--[[
	Inferno Awakening as data: the meter, what fills it, how long the state lasts and what it changes.
	EVERY NUMBER IS PROVISIONAL (docs/AWAKENING_AND_INTERACTIONS.md Part 1, Proposed): nobody has played it.
	The three awakened abilities are in Config/Abilities (`awakened`), so they sit next to the ones they replace.
]]

local AbilitiesConfig = require("./Abilities")

export type AwakeningConfig = {
	meterMax: number,
	-- Meter per health removed, for the one who dealt the hit and for the one who took it (after a block).
	gainPerHealth: number,
	-- Meter for the fighter whose block cut a hit.
	gainPerBlock: number,
	-- At most `windowCap` meter may be gained in any `windowSeconds`.
	windowSeconds: number,
	windowCap: number,
	-- Being defeated keeps the meter, but no higher than this.
	defeatCap: number,
	durationSeconds: number,
	-- What an Awakened fighter's hits do: damage times this, and Burning lasts this much longer.
	damageMultiplier: number,
	burnMultiplier: number,
	-- The meter is published in steps of this much: what a charge adds in between, clients work out (Shared/Energy).
	publicStep: number,
	-- A Hook Roar pulls a fighter toward where the Roar left, unless it is already this close.
	hookStopStuds: number,
	-- Activating is a cast, like an ability's: it can be stunned, and it spends nothing until it ends.
	cast: AbilitiesConfig.AbilityDef,
}

return table.freeze({
	meterMax = 100,
	gainPerHealth = 0.5,
	gainPerBlock = 3,
	windowSeconds = 10,
	windowCap = 35,
	defeatCap = 50,
	durationSeconds = 20,
	damageMultiplier = 1.1,
	burnMultiplier = 1.5,
	publicStep = 1,
	hookStopStuds = 2,
	cast = table.freeze({
		id = "Awaken",
		displayName = "Inferno Awakening",
		element = "Fire",
		shape = "Wave",
		castSeconds = 0.5,
		recoverySeconds = 0.2,
		cooldownSeconds = 0.7, -- only what the cast and recovery take: the meter is the real limit
		rangeStuds = 1,
		speedStudsPerSecond = 1,
		widthStuds = 1,
		slices = 1,
		damage = 0,
		stunSeconds = 0,
		awakens = true,
	} :: AbilitiesConfig.AbilityDef),
} :: AwakeningConfig)
