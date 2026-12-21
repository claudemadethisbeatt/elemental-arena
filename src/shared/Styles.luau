--!strict
--[[
	Rules for style data (Config/Styles): nothing here has a number of its own. check errors on a configuration
	that could not work (a programmer error), at startup and in tests, like Abilities.check.
]]
local Abilities = require("./Abilities")
local Elements = require("./Config/Elements")
local LightCombo = require("./LightCombo")
local LightComboConfig = require("./Config/LightCombo")
local Statuses = require("./Config/Statuses")
local Style = require("./Config/Style")
local StylesConfig = require("./Config/Styles")

local Styles = {}

-- What a client needs to draw a style. The server decides what a style does; these only say what to show. An id
-- that is not a style, or none yet (the attribute has not replicated), is the default style.
local function defOf(id: unknown): StylesConfig.StyleDef
	local def = if type(id) == "string" then StylesConfig.defs[id] else nil
	return def or StylesConfig.defs[StylesConfig.default]
end

function Styles.comboOf(id: unknown): LightComboConfig.LightComboConfig
	return defOf(id).combo
end

-- The element of the first combo stage that sets a status: the style's melee glows in it. nil: plain melee.
-- What the HUD calls a style; the default style's name for an unknown one.
function Styles.displayNameOf(id: unknown): string
	return defOf(id).displayName
end

function Styles.meleeElement(id: unknown): Elements.ElementId?
	for _, stage in defOf(id).combo.stages do
		local status = if stage.status then Statuses[stage.status] else nil
		if status then
			return status.element
		end
	end
	return nil
end

-- What a fighter of the style carries at rest and while it gathers energy: its melee's element, else the
-- presentation profile's.
function Styles.element(id: unknown): Elements.ElementId
	return Styles.meleeElement(id) or Style.profile.element
end

-- Every style's loadout and combo must work on their own, the default must exist, and every awakened ability
-- must replace an ability of the default style (Inferno Awakening is the Brawler's; docs/PHASE3_PLAN.md A5 makes
-- forms per style).
function Styles.check(config: StylesConfig.StylesConfig, abilities: Abilities.Config)
	assert(
		config.defs[config.default] ~= nil,
		"default style: unknown style " .. tostring(config.default)
	)
	for id, style in config.defs do
		local where = "style " .. id
		assert(
			type(style.displayName) == "string" and style.displayName ~= "",
			where .. ": needs a displayName"
		)
		Abilities.checkLoadout(abilities, where .. " loadout", style.loadout)
		LightCombo.check(style.combo)
		for index, stage in style.combo.stages do
			assert(
				stage.status == nil or abilities.statuses[stage.status] ~= nil,
				where .. " combo stage " .. index .. ": unknown status"
			)
		end
	end
	local default = config.defs[config.default].loadout
	for key in abilities.awakened do
		assert(table.find(default, key) ~= nil, key .. ": awakened, but not in the default loadout")
	end
end

return Styles
