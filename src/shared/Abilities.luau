--!strict
--[[
	Rules for ability data: nothing here has a number of its own. check errors on a configuration that
	could not work (a programmer error), at startup and in tests, like Dash.check.
]]

local AbilitiesConfig = require("./Config/Abilities")
local Elements = require("./Config/Elements")
local Fighter = require("./Fighter")
local Statuses = require("./Config/Statuses")

type Def = AbilitiesConfig.AbilityDef

export type Config = {
	defs: { [string]: Def },
	loadout: { string },
	statuses: { [string]: Statuses.StatusDef },
	maxSlot: number,
	bodyRadiusStuds: number,
	heightStuds: number,
}

local Abilities = {}

local function finite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function checkDef(key: string, def: Def, config: Config)
	local where = key .. ": "
	assert(def.id == key, where .. "id must match its key")
	assert(Elements[def.element] ~= nil, where .. "unknown element")
	assert(def.shape == "Projectile" or def.shape == "Wave", where .. "unknown shape")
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
	assert(
		finite(def.speedStudsPerSecond) and def.speedStudsPerSecond > 0,
		where .. "speedStudsPerSecond must be > 0"
	)
	assert(finite(def.widthStuds) and def.widthStuds > 0, where .. "widthStuds must be > 0")
	assert(
		finite(def.slices) and def.slices >= 1 and def.slices % 1 == 0,
		where .. "slices must be a whole number >= 1"
	)
	assert(finite(def.damage) and def.damage >= 0, where .. "damage must be >= 0")
	assert(finite(def.stunSeconds) and def.stunSeconds >= 0, where .. "stunSeconds must be >= 0")
	if def.status ~= nil then
		local status = config.statuses[def.status]
		assert(status ~= nil, where .. "unknown status " .. def.status)
		assert(
			status.element == def.element,
			where .. "a status must come from the ability's own element"
		)
	end
end

function Abilities.check(config: Config)
	for key, def in config.defs do
		checkDef(key, def, config)
	end
	assert(
		finite(config.bodyRadiusStuds) and config.bodyRadiusStuds >= 0,
		"bodyRadiusStuds must be >= 0"
	)
	assert(finite(config.heightStuds) and config.heightStuds > 0, "heightStuds must be > 0")
	assert(#config.loadout >= 1, "the loadout needs at least one ability")
	assert(#config.loadout <= config.maxSlot, "the loadout is longer than the number of slots")
	local entries = 0
	for _ in config.loadout do
		entries += 1
	end
	assert(entries == #config.loadout, "the loadout must be a list with no gaps, slot 1 first")
	local seen: { [string]: boolean } = {}
	for slot, id in config.loadout do
		assert(config.defs[id] ~= nil, "slot " .. slot .. ": unknown ability " .. tostring(id))
		assert(not seen[id], "slot " .. slot .. ": " .. id .. " is in the loadout twice")
		seen[id] = true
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

-- The ability in a slot of the shipped loadout, or nil.
function Abilities.inSlot(slot: number): Def?
	local id = AbilitiesConfig.loadout[slot]
	return if id then AbilitiesConfig.defs[id] else nil
end

return Abilities
