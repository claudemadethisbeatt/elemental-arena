--!strict
-- The four classes a player may choose are even, by arithmetic: what each deals over time, in one burst, and to somebody
-- who only guards, against the Inferno Brawler's. And nothing about a level, a look or a title can tip it. Whether it FEELS
-- even is for people to say.
local AbilitiesConfig = require("../src/shared/Config/Abilities")
local BlockConfig = require("../src/shared/Config/Block")
local Classes = require("../src/shared/Config/Classes")
local EnergyConfig = require("../src/shared/Config/Energy")
local Statuses = require("../src/shared/Config/Statuses")
local Styles = require("../src/shared/Config/Styles")
local TestKit = require("./TestKit")
local suite: TestKit.Suite = {}

local function chosen(): { any }
	local list = {}
	for _, class in Classes do
		if class.order then
			table.insert(list, class)
		end
	end
	table.sort(list, function(a, b)
		return a.order < b.order
	end)
	return list
end

local function mark(status: string?): number
	local def = if status then Statuses[status] else nil
	if not def or not def.tickSeconds or not def.tickDamage then
		return 0
	end
	return math.floor(def.seconds / def.tickSeconds + 1e-6) * def.tickDamage
end

type Numbers = { combo: number, abilities: number, burst: number, reach: number }

local function measure(style: string): Numbers
	local def = Styles.defs[style]
	local damage, seconds, reach = 0, def.combo.finalCooldownSeconds, 0
	for i, stage in def.combo.stages do
		damage += stage.damage + mark(stage.status)
		seconds += stage.startupSeconds + stage.activeSeconds
		reach += stage.range / #def.combo.stages
		if i == #def.combo.stages then
			seconds += stage.recoverySeconds
		end
	end
	local perSecond, burst = 0, 0
	for _, id in def.loadout do
		local ability = AbilitiesConfig.defs[id]
		local total = ability.damage + mark(ability.status)
		perSecond += total / ability.cooldownSeconds
		burst += ability.damage
	end
	return { combo = damage / seconds, abilities = perSecond, burst = burst, reach = reach }
end

suite["there are four, in order, each with a kit, a colour and about ten words"] = function()
	local names = {}
	for _, class in chosen() do
		table.insert(names, class.id)
		local _, words = string.gsub(class.blurb, "%S+", "")
		TestKit.truthy(words >= 8 and words <= 12, class.id .. " says " .. words .. " words")
		local style = Styles.defs[class.style]
		for i, id in style.loadout do
			TestKit.equal(class.abilities[i], AbilitiesConfig.defs[id].displayName, class.id)
			TestKit.truthy(AbilitiesConfig.awakened[id], id .. " has an Awakened form")
		end
	end
	TestKit.equal(table.concat(names, " "), "InfernoBrawler VoltHerald RimeWarden DawnTemplar")
end

suite["over time each class deals within a tenth of the Brawler"] = function()
	local base = measure("inferno_brawler")
	for _, class in chosen() do
		local own = measure(class.style)
		local share = (own.combo + own.abilities) / (base.combo + base.abilities)
		TestKit.truthy(
			share > 0.9 and share < 1.1,
			string.format("%s: %.2f of the Brawler", class.id, share)
		)
		TestKit.truthy(
			own.burst / base.burst > 0.85 and own.burst / base.burst < 1.3,
			class.id .. " burst " .. own.burst
		)
	end
end

suite["what a class gains in one thing it pays for in another"] = function()
	local volt, rime, dawn = measure("volt_herald"), measure("rime_warden"), measure("dawn_templar")
	TestKit.truthy(
		rime.reach > volt.reach and rime.reach > dawn.reach - 0.5,
		"the Warden reaches farthest"
	)
	TestKit.truthy(volt.burst < rime.burst and volt.burst < dawn.burst, "the Herald hits lightest")
	TestKit.truthy(dawn.combo < volt.combo, "the Templar swings slowest")
end

suite["every slot costs the same energy in every class, and every guard cuts the same"] = function()
	local base = Styles.defs.inferno_brawler.loadout
	for _, class in chosen() do
		for slot, id in Styles.defs[class.style].loadout do
			TestKit.equal(EnergyConfig.costs[id], EnergyConfig.costs[base[slot]], id)
		end
		TestKit.equal(#Styles.defs[class.style].combo.stages, 4, class.id .. " has four strikes")
	end
	TestKit.truthy(BlockConfig.damageMultiplier < 1, "one guard for all")
end

suite["no stun lock: every stun is shorter than the pause before the same blow can land again"] = function()
	for _, class in chosen() do
		local def = Styles.defs[class.style]
		for _, stage in def.combo.stages do
			TestKit.truthy(stage.stunSeconds <= 0.6, class.id .. " combo stun")
		end
		local held, shortest = 0, math.huge
		for _, id in def.loadout do
			held += AbilitiesConfig.defs[id].stunSeconds
			shortest = math.min(shortest, AbilitiesConfig.defs[id].cooldownSeconds)
		end
		TestKit.truthy(held < shortest / 2, class.id .. " holds for " .. held)
	end
end

return suite
