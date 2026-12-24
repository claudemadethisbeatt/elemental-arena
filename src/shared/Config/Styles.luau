--!strict
--[[
	The fighting styles, as data (docs/DECISIONS.md D-022, docs/FIGHTING_STYLES.md, docs/PHASE3_PLAN.md A1).
	A style is what differs between two fighters in how they fight: the abilities in slots 1 to 3 (the order is the
	slot) and the light combo. Every number it points at lives in its own Config file; this file only chooses.
	Dash, block, health and the elemental rules are the same for every style.

	inferno_brawler is the shipped style (decision D-022); the other three are those of the classes a player may choose
	(Config/Classes, Config/ClassKits).
]]
local ClassKits = require("./ClassKits")
local LightComboData = require("./LightCombo")

export type StyleDef = {
	-- Ability ids in slot order (keys of Config/Abilities `defs`).
	loadout: { string },
	combo: LightComboData.LightComboConfig,
}
export type StylesConfig = {
	-- The style a new fighter has: a key of `defs`.
	default: string,
	defs: { [string]: StyleDef },
}

return table.freeze({
	default = "inferno_brawler",
	defs = table.freeze({
		inferno_brawler = table.freeze({
			loadout = table.freeze({ "IgnitionFist", "CrimsonRush", "InfernalRoar" }),
			combo = LightComboData,
		}),
		volt_herald = table.freeze({
			loadout = ClassKits.loadouts.volt_herald,
			combo = ClassKits.combos.volt_herald :: LightComboData.LightComboConfig,
		}),
		rime_warden = table.freeze({
			loadout = ClassKits.loadouts.rime_warden,
			combo = ClassKits.combos.rime_warden :: LightComboData.LightComboConfig,
		}),
		dawn_templar = table.freeze({
			loadout = ClassKits.loadouts.dawn_templar,
			combo = ClassKits.combos.dawn_templar :: LightComboData.LightComboConfig,
		}),
	}),
} :: StylesConfig)
