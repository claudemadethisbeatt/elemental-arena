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

suite["the self-test pair is Fire and Water, with the Brawler's combo and no flame finisher"] = function()
	local duo = Styles.defs.duo
	TestKit.equal(table.concat(duo.loadout, ","), "EmberBurst,TidalPulse", "loadout")
	TestKit.equal(#duo.combo.stages, #LightComboData.stages, "same number of stages")
	for index, stage in LightComboData.stages do
		local copy = duo.combo.stages[index]
		TestKit.equal(copy.status, nil, "stage " .. index .. " has no status")
		for key, value in stage do
			if key ~= "status" then
				TestKit.equal((copy :: any)[key], value, "stage " .. index .. " " .. key)
			end
		end
	end
	TestKit.equal(duo.combo.maxTargets, LightComboData.maxTargets, "maxTargets")
	TestKit.equal(
		duo.combo.continueWindowSeconds,
		LightComboData.continueWindowSeconds,
		"continueWindow"
	)
	TestKit.equal(duo.combo.bufferSeconds, LightComboData.bufferSeconds, "buffer")
	TestKit.equal(
		duo.combo.finalCooldownSeconds,
		LightComboData.finalCooldownSeconds,
		"finalCooldown"
	)
	TestKit.equal(
		LightComboData.stages[4].status,
		"Burning",
		"the Brawler's own combo is not touched"
	)
end

suite["the Tidal Vanguard has its own three Water abilities, a shorter combo of longer reach, and a Soaking finisher"] = function()
	local vanguard = Styles.defs.tidal_vanguard
	TestKit.equal(
		table.concat(vanguard.loadout, ","),
		"TidalLance,CurrentShift,CrushingWave",
		"loadout"
	)
	for _, id in vanguard.loadout do
		TestKit.equal(AbilitiesConfig.defs[id].element, "Water", id .. " is Water")
	end
	local stages, brawler = vanguard.combo.stages, LightComboData.stages
	TestKit.truthy(#stages < #brawler, "fewer strokes than the Brawler's")
	local total, brawlerTotal = 0, 0
	for index, stage in stages do
		total += stage.damage
		TestKit.truthy(stage.range > brawler[index].range, "stage " .. index .. " reaches farther")
		TestKit.equal(
			stage.status,
			if index == #stages then "Soaked" else nil,
			"status of stage " .. index
		)
	end
	for _, stage in brawler do
		brawlerTotal += stage.damage
	end
	TestKit.truthy(total < brawlerTotal, "less damage in all than the Brawler's combo")
	TestKit.truthy(vanguard.combo.stages[#stages].stunSeconds > 0, "the finisher stuns")
	TestKit.equal(brawler[4].status, "Burning", "the Brawler's own combo is not touched")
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
	TestKit.falsy(accepts(with("duo", function(_, config)
		config.default = "nobody"
	end)))
end

suite["a style's loadout must name known, distinct abilities that fit the slots"] = function()
	local function loadout(list: { string }): boolean
		return accepts(with("duo", function(style)
			style.loadout = list
		end))
	end
	TestKit.falsy(loadout({}), "empty")
	TestKit.falsy(loadout({ "EmberBurst", "Nope" }), "unknown")
	TestKit.falsy(loadout({ "EmberBurst", "EmberBurst" }), "twice")
	TestKit.falsy(loadout({ [1] = "EmberBurst", [3] = "TidalPulse" }), "a gap")
	TestKit.falsy(
		loadout({ "EmberBurst", "TidalPulse", "IgnitionFist", "CrimsonRush" }),
		"past the slots"
	)
	TestKit.truthy(
		loadout({ "TidalPulse", "EmberBurst" }),
		"the order is the slot, any order is valid"
	)
end

suite["a style needs a name to show"] = function()
	TestKit.equal(StyleRules.displayNameOf("inferno_brawler"), "Inferno Brawler")
	TestKit.equal(StyleRules.displayNameOf("tidal_vanguard"), "Tidal Vanguard")
	TestKit.equal(
		StyleRules.displayNameOf(nil),
		"Inferno Brawler",
		"none yet is the default style's"
	)
	TestKit.equal(StyleRules.displayNameOf("nope"), "Inferno Brawler", "an unknown style too")
	for _, bad in { "", 5 } do
		TestKit.falsy(
			accepts(with("duo", function(style)
				style.displayName = bad
			end)),
			"name " .. tostring(bad)
		)
	end
end

suite["every style is checked, not only the default"] = function()
	TestKit.falsy(accepts(with("duo", function(style)
		style.loadout = { "Nope" }
	end)))
	TestKit.falsy(accepts(with("inferno_brawler", function(style)
		style.loadout = { "Nope" }
	end)))
end

suite["a style's combo must be a valid combo whose statuses exist"] = function()
	TestKit.falsy(
		accepts(with("duo", function(style)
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
		accepts(with("duo", function(style)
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
		accepts(with("duo", function(style)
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

suite["an awakened ability must replace one in the default style's loadout"] = function()
	local config = abilities()
	config.awakened = table.clone(config.awakened)
	config.awakened.EmberBurst = AbilitiesConfig.awakened.IgnitionFist
	TestKit.falsy(
		(pcall(StyleRules.check, Styles, config)),
		"EmberBurst is only in the duo's loadout"
	)
	config.awakened.EmberBurst = nil
	config.awakened.Nobody = AbilitiesConfig.awakened.IgnitionFist
	TestKit.falsy((pcall(StyleRules.check, Styles, config)), "no style has it")
end

suite["a client draws a style's own combo and element, and an unknown style as the default"] = function()
	TestKit.equal(
		#StyleRules.comboOf("tidal_vanguard").stages,
		#Styles.defs.tidal_vanguard.combo.stages,
		"the Vanguard's three strokes"
	)
	TestKit.equal(#StyleRules.comboOf("inferno_brawler").stages, 4, "the Brawler's four")
	TestKit.equal(StyleRules.comboOf(nil), Styles.defs[Styles.default].combo, "none yet")
	TestKit.equal(StyleRules.comboOf("no_such_style"), Styles.defs[Styles.default].combo, "unknown")
	TestKit.equal(StyleRules.comboOf(42), Styles.defs[Styles.default].combo, "not a string")
	TestKit.equal(StyleRules.meleeElement("tidal_vanguard"), "Water", "Soaked is Water")
	TestKit.equal(StyleRules.meleeElement("inferno_brawler"), "Fire", "Burning is Fire")
	for id in Styles.defs do
		TestKit.equal(type(StyleRules.element(id)), "string", id .. " has an element at rest")
	end
end

return suite
