--!strict
local Abilities = require("../src/shared/Abilities")
local AbilitiesConfig = require("../src/shared/Config/Abilities")
local Contract = require("../src/shared/Net/Contract")
local LightComboData = require("../src/shared/Config/LightCombo")
local Statuses = require("../src/shared/Config/Statuses")
local StyleRules = require("../src/shared/Styles")
local Styles = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local function abilities(): Abilities.Config
	return {
		defs = table.clone(AbilitiesConfig.defs),
		awakened = table.clone(AbilitiesConfig.awakened),
		knockbackSeconds = AbilitiesConfig.knockbackSeconds,
		statuses = table.clone(Statuses),
		maxSlot = Contract.MAX_SLOT,
		bodyRadiusStuds = AbilitiesConfig.bodyRadiusStuds,
		heightStuds = AbilitiesConfig.heightStuds,
	}
end

-- The shipped styles, edited: `edit` gets a mutable copy of the table and one style's mutable copy.
local function with(id: string, edit: (style: any, config: any) -> ()): Styles.StylesConfig
	local config: any = table.clone(Styles)
	config.defs = table.clone(Styles.defs)
	local style: any = table.clone(config.defs[id])
	config.defs[id] = style
	edit(style, config)
	return config
end

local function accepts(config: Styles.StylesConfig): boolean
	return (pcall(StyleRules.check, config, abilities()))
end

suite["the shipped styles pass check"] = function()
	StyleRules.check(Styles, abilities())
end

suite["the default is the Inferno Brawler, with its three abilities in order and the shipped combo"] = function()
	TestKit.equal(Styles.default, "inferno_brawler", "default")
	local brawler = Styles.defs.inferno_brawler
	TestKit.equal(
		table.concat(brawler.loadout, ","),
		"IgnitionFist,CrimsonRush,InfernalRoar",
		"loadout"
	)
	TestKit.equal(
		brawler.combo,
		LightComboData,
		"the Brawler's combo is Config/LightCombo, unchanged"
	)
	TestKit.equal(brawler.combo.stages[4].status, "Burning", "the flame finisher")
	TestKit.truthy(#brawler.loadout <= Contract.MAX_SLOT, "fits the slots")
end

suite["the shipped data is frozen, so one style cannot change another's"] = function()
	TestKit.truthy(table.isfrozen(Styles) and table.isfrozen(Styles.defs), "styles")
	for id, style in Styles.defs do
		TestKit.truthy(table.isfrozen(style) and table.isfrozen(style.loadout), id .. " loadout")
		TestKit.truthy(
			table.isfrozen(style.combo) and table.isfrozen(style.combo.stages),
			id .. " combo"
		)
	end
end

suite["a default that names no style is an error"] = function()
	TestKit.falsy(accepts(with("rime_warden", function(_, config)
		config.default = "nobody"
	end)))
end

suite["a style's loadout must name known, distinct abilities that fit the slots"] = function()
	local function loadout(list: { string }): boolean
		return accepts(with("rime_warden", function(style)
			style.loadout = list
		end))
	end
	TestKit.falsy(loadout({}), "empty")
	TestKit.falsy(loadout({ "FrostFang", "Nope" }), "unknown")
	TestKit.falsy(loadout({ "FrostFang", "FrostFang" }), "twice")
	TestKit.falsy(loadout({ [1] = "FrostFang", [3] = "ShatterNova" }), "a gap")
	TestKit.falsy(
		loadout({ "FrostFang", "GlacialLance", "ShatterNova", "CrimsonRush" }),
		"past the slots"
	)
	TestKit.truthy(
		loadout({ "ShatterNova", "FrostFang", "GlacialLance" }),
		"the order is the slot, any order is valid"
	)
end

suite["every style is checked, not only the default"] = function()
	TestKit.falsy(accepts(with("rime_warden", function(style)
		style.loadout = { "Nope" }
	end)))
	TestKit.falsy(accepts(with("inferno_brawler", function(style)
		style.loadout = { "Nope" }
	end)))
end

suite["a style's combo must be a valid combo whose statuses exist"] = function()
	TestKit.falsy(
		accepts(with("rime_warden", function(style)
			style.combo = table.freeze({
				stages = table.freeze({}),
				continueWindowSeconds = 0.5,
				bufferSeconds = 0.2,
				maxTargets = 3,
				finalCooldownSeconds = 0.4,
			})
		end)),
		"no stages"
	)
	TestKit.falsy(
		accepts(with("rime_warden", function(style)
			local stage: any = table.clone(LightComboData.stages[1])
			stage.status = "Nonexistent"
			style.combo = {
				stages = { stage },
				continueWindowSeconds = 0.5,
				bufferSeconds = 0.2,
				maxTargets = 3,
				finalCooldownSeconds = 0.4,
			}
		end)),
		"unknown status"
	)
	TestKit.truthy(
		accepts(with("rime_warden", function(style)
			local stage: any = table.clone(LightComboData.stages[1])
			stage.status = "Burning"
			style.combo = {
				stages = { stage },
				continueWindowSeconds = 0.5,
				bufferSeconds = 0.2,
				maxTargets = 3,
				finalCooldownSeconds = 0.4,
			}
		end)),
		"a known status"
	)
end

suite["every ability of a style has an awakened form, and every form an ability in a style"] = function()
	local config = abilities()
	config.awakened.FrostFang = nil
	TestKit.falsy((pcall(StyleRules.check, Styles, config)), "a kit with a move that stays behind")
	config = abilities()
	config.awakened.Nobody = AbilitiesConfig.awakened.IgnitionFist
	TestKit.falsy((pcall(StyleRules.check, Styles, config)), "no style has it")
end

suite["a client draws a style's own combo and element, and an unknown style as the default"] = function()
	TestKit.equal(
		StyleRules.comboOf("volt_herald"),
		Styles.defs.volt_herald.combo,
		"the Herald's own strokes"
	)
	TestKit.equal(#StyleRules.comboOf("inferno_brawler").stages, 4, "the Brawler's four")
	TestKit.equal(StyleRules.comboOf(nil), Styles.defs[Styles.default].combo, "none yet")
	TestKit.equal(StyleRules.comboOf("no_such_style"), Styles.defs[Styles.default].combo, "unknown")
	TestKit.equal(StyleRules.comboOf(42), Styles.defs[Styles.default].combo, "not a string")
	TestKit.equal(StyleRules.meleeElement("rime_warden"), "Ice", "Chilled is Ice")
	TestKit.equal(StyleRules.meleeElement("inferno_brawler"), "Fire", "Burning is Fire")
	for id in Styles.defs do
		TestKit.equal(type(StyleRules.element(id)), "string", id .. " has an element at rest")
	end
end

return suite
