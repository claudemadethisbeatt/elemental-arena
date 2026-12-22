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

-- Every style's loadout and combo must work on their own, the default must exist, and awakened forms come as a whole
-- kit: a style has one for every ability or for none, and none belongs to no style.
function Styles.check(config: StylesConfig.StylesConfig, abilities: Abilities.Config)
	assert(
		config.defs[config.default] ~= nil,
		"default style: unknown style " .. tostring(config.default)
	)
	for id, style in config.defs do
		local where = "style " .. id
		Abilities.checkLoadout(abilities, where .. " loadout", style.loadout)
		LightCombo.check(style.combo)
		for index, stage in style.combo.stages do
			assert(
				stage.status == nil or abilities.statuses[stage.status] ~= nil,
				where .. " combo stage " .. index .. ": unknown status"
			)
		end
	end
	local owned: { [string]: boolean } = {}
	for id, style in config.defs do
		local forms = 0
		for _, ability in style.loadout do
			if abilities.awakened[ability] ~= nil then
				forms += 1
				owned[ability] = true
			end
		end
		assert(
			forms == 0 or forms == #style.loadout,
			"style " .. id .. ": some abilities have an awakened form and some do not"
		)
	end
	for key in abilities.awakened do
		assert(owned[key], key .. ": awakened, but in no loadout")
	end
end

return Styles
