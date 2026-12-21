--!strict
--[[
	The fighting styles, as data (docs/DECISIONS.md D-022, docs/FIGHTING_STYLES.md, docs/PHASE3_PLAN.md A1).
	A style is what differs between two fighters in how they fight: the abilities in slots 1 to 3 (the order is the
	slot) and the light combo. Every number it points at lives in its own Config file; this file only chooses.
	Dash, block, health and the elemental rules are the same for every style.

	inferno_brawler is the shipped style (decision D-022). duo is the earlier Fire and Water pair, kept only so the
	Studio self-test can reach Steam with two players; its combo is the Brawler's without the flame finisher, so the
	older combat checks keep their numbers.

	Not here yet, until something reads it: a display name, a power attribute, a form, movement tuning, presentation.
	shortcut: every new fighter gets `default`, until a fighter can be chosen (Q-03, PHASE3_PLAN A6).
]]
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

local function withoutStatus(
	config: LightComboData.LightComboConfig
): LightComboData.LightComboConfig
	local stages: { LightComboData.Stage } = {}
	for _, stage in config.stages do
		local copy = table.clone(stage)
		copy.status = nil
		table.insert(stages, table.freeze(copy))
	end
	local copy = table.clone(config)
	copy.stages = table.freeze(stages)
	return table.freeze(copy)
end

return table.freeze({
	default = "inferno_brawler",
	defs = table.freeze({
		inferno_brawler = table.freeze({
			loadout = table.freeze({ "IgnitionFist", "CrimsonRush", "InfernalRoar" }),
			combo = LightComboData,
		}),
		duo = table.freeze({
			loadout = table.freeze({ "EmberBurst", "TidalPulse" }),
			combo = withoutStatus(LightComboData),
		}),
	}),
} :: StylesConfig)
