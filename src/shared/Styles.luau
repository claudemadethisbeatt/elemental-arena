--!strict
--[[
	Rules for style data (Config/Styles): nothing here has a number of its own. check errors on a configuration
	that could not work (a programmer error), at startup and in tests, like Abilities.check.
]]
local Abilities = require("./Abilities")
local LightCombo = require("./LightCombo")
local StylesConfig = require("./Config/Styles")

local Styles = {}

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
