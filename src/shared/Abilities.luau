--!strict
--[[
	Rules for ability data: nothing here has a number of its own. check errors on a configuration that
	could not work (a programmer error), at startup and in tests, like Dash.check.
]]

local AbilitiesConfig = require("./Config/Abilities")
local Dash = require("./Dash")
local DashData = require("./Config/Dash")
local Elements = require("./Config/Elements")
local Fighter = require("./Fighter")
local Statuses = require("./Config/Statuses")

type Def = AbilitiesConfig.AbilityDef

export type Config = {
	defs: { [string]: Def },
	loadout: { string },
	duoLoadout: { string },
	awakened: { [string]: Def },
	knockbackSeconds: number,
	statuses: { [string]: Statuses.StatusDef },
	maxSlot: number,
	bodyRadiusStuds: number,
	heightStuds: number,
}

local Abilities = {}

local function finite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

-- The dash that carries the caster of `def` during its cast: the player's own dash, but as far as the ability
-- says and as long as the cast lasts.
function Abilities.lunge(def: Def, dash: Dash.Config): Dash.Config
	local studs = def.lungeStuds or 0
	local lunge = table.clone(dash)
	lunge.distanceStuds = studs
	lunge.durationSeconds = def.castSeconds
	lunge.exitSeconds = math.min(dash.exitSeconds, def.castSeconds)
	lunge.minDistanceStuds = math.min(dash.minDistanceStuds, studs)
	return lunge
end

-- The dash that works out how far a knockback of `def` goes and whether a wall allows it: the player's dash,
-- but as far as the ability says (or `distance`, when a pull stops short) and over `seconds`.
function Abilities.knockback(
	def: Def,
	dash: Dash.Config,
	seconds: number,
	distance: number?
): Dash.Config
	local studs = distance or def.knockbackStuds or 0
	local push = table.clone(dash)
	push.distanceStuds = studs
	push.durationSeconds = seconds
	push.exitSeconds = math.min(dash.exitSeconds, seconds)
	push.minDistanceStuds = math.min(dash.minDistanceStuds, studs)
	return push
end

local function checkDef(key: string, def: Def, config: Config)
	local where = key .. ": "
	assert(def.id == key, where .. "id must match its key")
	assert(Elements[def.element] ~= nil, where .. "unknown element")
	assert(
		def.shape == "Projectile" or def.shape == "Wave" or def.shape == "Strike",
		where .. "unknown shape"
	)
	assert(finite(def.castSeconds) and def.castSeconds > 0, where .. "castSeconds must be > 0")
	assert(
		finite(def.recoverySeconds) and def.recoverySeconds >= 0,
		where .. "recoverySeconds must be >= 0"
	)
	-- The cooldown runs from the start of the cast, so it cannot end before the cast and recovery do.
	assert(
		finite(def.cooldownSeconds) and def.cooldownSeconds >= def.castSeconds + def.recoverySeconds,
		where .. "cooldownSeconds must cover the cast and the recovery"
	)
	assert(finite(def.rangeStuds) and def.rangeStuds > 0, where .. "rangeStuds must be > 0")
	if def.shape == "Strike" then
		-- A blow lands at once: a speed or slices would say it travels.
		assert(
			def.speedStudsPerSecond == nil and def.slices == nil,
			where .. "a Strike has no speed and no slices"
		)
	else
		local speed, slices = def.speedStudsPerSecond, def.slices
		assert(
			speed ~= nil and finite(speed) and speed > 0,
			where .. "speedStudsPerSecond must be > 0"
		)
		assert(
			slices ~= nil and finite(slices) and slices >= 1 and slices % 1 == 0,
			where .. "slices must be a whole number >= 1"
		)
	end
	assert(finite(def.widthStuds) and def.widthStuds > 0, where .. "widthStuds must be > 0")
	assert(finite(def.damage) and def.damage >= 0, where .. "damage must be >= 0")
	assert(finite(def.stunSeconds) and def.stunSeconds >= 0, where .. "stunSeconds must be >= 0")
	if def.lungeStuds ~= nil then
		assert(finite(def.lungeStuds) and def.lungeStuds > 0, where .. "lungeStuds must be > 0")
		Dash.check(Abilities.lunge(def, DashData))
	end
	if def.knockbackStuds ~= nil then
		assert(
			finite(def.knockbackStuds) and def.knockbackStuds > 0,
			where .. "knockbackStuds must be > 0"
		)
		Dash.check(Abilities.knockback(def, DashData, config.knockbackSeconds))
	end
	if def.status ~= nil then
		local status = config.statuses[def.status]
		assert(status ~= nil, where .. "unknown status " .. def.status)
		assert(
			status.element == def.element,
			where .. "a status must come from the ability's own element"
		)
	end
end

local function checkLoadout(config: Config, name: string, list: { string })
	assert(#list >= 1, name .. " needs at least one ability")
	assert(#list <= config.maxSlot, name .. " is longer than the number of slots")
	local entries = 0
	for _ in list do
		entries += 1
	end
	assert(entries == #list, name .. " must be a list with no gaps, slot 1 first")
	local seen: { [string]: boolean } = {}
	for slot, id in list do
		assert(
			config.defs[id] ~= nil,
			name .. " slot " .. slot .. ": unknown ability " .. tostring(id)
		)
		assert(not seen[id], name .. " slot " .. slot .. ": " .. id .. " is in it twice")
		seen[id] = true
	end
end

function Abilities.check(config: Config)
	assert(
		finite(config.knockbackSeconds) and config.knockbackSeconds > 0,
		"knockbackSeconds must be > 0"
	)
	for key, def in config.defs do
		checkDef(key, def, config)
	end
	assert(
		finite(config.bodyRadiusStuds) and config.bodyRadiusStuds >= 0,
		"bodyRadiusStuds must be >= 0"
	)
	assert(finite(config.heightStuds) and config.heightStuds > 0, "heightStuds must be > 0")
	checkLoadout(config, "loadout", config.loadout)
	checkLoadout(config, "duoLoadout", config.duoLoadout)
	for key, def in config.awakened do
		checkDef(key, def, config)
		assert(table.find(config.loadout, key) ~= nil, key .. ": awakened, but not in the loadout")
	end
	for key, status in config.statuses do
		assert(Elements[status.element] ~= nil, key .. ": unknown element")
		assert(finite(status.seconds) and status.seconds > 0, key .. ": seconds must be > 0")
		assert(
			(status.tickSeconds == nil) == (status.tickDamage == nil),
			key .. ": tickSeconds and tickDamage go together"
		)
		if status.tickSeconds ~= nil and status.tickDamage ~= nil then
			assert(
				finite(status.tickSeconds) and status.tickSeconds > 0,
				key .. ": tickSeconds must be > 0"
			)
			assert(
				finite(status.tickDamage) and status.tickDamage > 0,
				key .. ": tickDamage must be > 0"
			)
		end
	end
end

-- What casting `def` costs the Fighter: it is Casting for the cast, Recovering after, and the cooldown runs
-- from the start. The cooldown is per ability.
function Abilities.spec(def: Def): Fighter.ActionSpec
	return {
		state = "Casting",
		activeSeconds = def.castSeconds,
		recoverySeconds = def.recoverySeconds,
		cooldownKey = def.id,
		cooldownSeconds = def.cooldownSeconds,
	}
end

-- The ability in a slot of `loadout` (the shipped one if none is given), or nil.
function Abilities.inSlot(slot: number, loadout: { string }?): Def?
	local id = (loadout or AbilitiesConfig.loadout)[slot]
	return if id then AbilitiesConfig.defs[id] else nil
end

return Abilities
