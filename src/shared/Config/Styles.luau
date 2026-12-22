--!strict
--[[
	The fighting styles, as data (docs/DECISIONS.md D-022, docs/FIGHTING_STYLES.md, docs/PHASE3_PLAN.md A1).
	A style is what differs between two fighters in how they fight: the abilities in slots 1 to 3 (the order is the
	slot) and the light combo. Every number it points at lives in its own Config file; this file only chooses.
	Dash, block, health and the elemental rules are the same for every style.

	inferno_brawler is the shipped style (decision D-022). tidal_vanguard is the second (PHASE3_PLAN A2, Proposed): a
	Water lancer with a shorter combo of longer reach, three abilities of its own, and a Soaking finisher. duo is the
	earlier Fire and Water pair, kept only so the Studio self-test can reach Steam with two players; its combo is the
	Brawler's without the flame finisher, so the older combat checks keep their numbers.

	Not here yet, until something reads it: a display name, a power attribute, a form, movement tuning, presentation.
	shortcut: every new fighter gets `default`, until a fighter can be chosen (Q-03, PHASE3_PLAN A6).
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

local function stage(values: LightComboData.Stage): LightComboData.Stage
	return table.freeze(values)
end

-- Three thrusts, longer and narrower than the Brawler's four punches and worth about half the damage in all (15
-- against 29). The last one stuns and Soaks, where the Brawler's burns. Every number is Provisional.
local vanguardCombo: LightComboData.LightComboConfig = table.freeze({
	stages = table.freeze({
		stage({
			damage = 4,
			startupSeconds = 0.12,
			activeSeconds = 0.15,
			recoverySeconds = 0.30,
			stunSeconds = 0,
			range = 8.5,
			halfAngleDegrees = 40,
			heightStuds = 5,
		}),
		stage({
			damage = 4,
			startupSeconds = 0.12,
			activeSeconds = 0.15,
			recoverySeconds = 0.30,
			stunSeconds = 0,
			range = 8.5,
			halfAngleDegrees = 40,
			heightStuds = 5,
		}),
		stage({
			damage = 7,
			startupSeconds = 0.18,
			activeSeconds = 0.22,
			recoverySeconds = 0.55,
			stunSeconds = 0.4,
			range = 9.5,
			halfAngleDegrees = 45,
			heightStuds = 5,
			status = "Soaked",
		}),
	}),
	continueWindowSeconds = 0.5,
	bufferSeconds = 0.2,
	maxTargets = 2,
	finalCooldownSeconds = 0.5,
})

local function withoutStatus(
	config: LightComboData.LightComboConfig
): LightComboData.LightComboConfig
	local stages: { LightComboData.Stage } = {}
	for _, original in config.stages do
		local copy = table.clone(original)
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
		tidal_vanguard = table.freeze({
			loadout = table.freeze({ "TidalLance", "CurrentShift", "CrushingWave" }),
			combo = vanguardCombo,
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
		duo = table.freeze({
			loadout = table.freeze({ "EmberBurst", "TidalPulse" }),
			combo = withoutStatus(LightComboData),
		}),
	}),
} :: StylesConfig)
