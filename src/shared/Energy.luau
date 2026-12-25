--!strict
--[[
	Elemental Energy of one fighter, pure. The server holds one per life (a new life starts at the spawn value)
	and is the only one that changes it; clients read the published value. Time is `now` from any monotonic
	clock, as in Shared/Fighter: every function first brings the value up to `now`, so a read is never stale,
	and an earlier `now` is treated as the latest already seen. Requests cannot speed it up: regeneration
	depends only on time, never on how often anything is asked.

	Regeneration: passive whenever the fighter is not charging; while charging, nothing during the startup, then
	the charging rate. The two never add up. The value stays within 0 and max.

	A charge may change pace on the way (`setFactor`: a fighter at home in a land gathers faster there). What it gave is
	counted in seconds at the plain rate (`secondsOf`), each stretch at its own pace, so that a change moves nothing that
	was already gathered and a stop can still be placed at any moment, before a change or after it.

	Whether the fighter may charge (its combat state) is Shared/Fighter's; this module only says what charging
	does to the energy and when it is full.
]]

local EnergyConfig = require("./Config/Energy")

-- From `at` on a charge gathers `factor` times as fast.
export type Mark = { at: number, factor: number }

-- What the server published of a fighter's energy (Shared/Presentation); unchecked, as it was read.
export type Reading = {
	value: unknown, -- the energy at server time `at`
	at: unknown,
	gainAt: unknown, -- while charging: the server time it starts to give
	factor: unknown, -- while charging: how fast it gathers from `at` on
	gathered: unknown, -- while charging: the seconds of plain charge it had given by `at`
}

export type Energy = {
	value: number,
	-- When charging began, and the value then; nil when not charging. While charging nothing else changes the
	-- value (no action is allowed), so it is a function of time alone and a stop can be placed exactly.
	chargingSince: number?,
	chargeFrom: number?,
	marks: { Mark }, -- the paces of the charge in progress, the first from its beginning
	-- The charge that ended last, until anything else changes the value: a blow processed after another one of
	-- the same late frame, but earlier in time, still moves the stop back to its own moment.
	lastCharge: { since: number, from: number, stoppedAt: number, marks: { Mark } }?,
	-- The latest `now` seen.
	at: number,
}

local Energy = {}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Energy.new(config: EnergyConfig.EnergyConfig, now: number): Energy
	assert(isFinite(now), "now must be a finite number")
	return {
		value = math.clamp(config.spawn, 0, config.max),
		chargingSince = nil,
		chargeFrom = nil,
		marks = {},
		lastCharge = nil,
		at = now,
	}
end

-- What a charge that began at `since` gives between two moments, in seconds at the plain rate. Nothing in its startup.
local function secondsOf(
	config: EnergyConfig.EnergyConfig,
	since: number,
	marks: { Mark },
	from: number,
	to: number
): number
	local start = math.max(from, since + config.chargeStartupSeconds)
	local total = 0
	for i, mark in marks do
		local after = marks[i + 1]
		local ends = if after then math.min(after.at, to) else to
		total += math.max(0, ends - math.max(mark.at, start)) * mark.factor
	end
	return total
end

-- Bring the value up to `now`.
function Energy.update(energy: Energy, config: EnergyConfig.EnergyConfig, now: number)
	assert(isFinite(now), "now must be a finite number")
	if now <= energy.at then
		return
	end
	local since = energy.chargingSince
	local gained: number
	if since == nil then
		gained = (now - energy.at) * config.passivePerSecond
	else
		gained = secondsOf(config, since, energy.marks, energy.at, now) * config.chargePerSecond
	end
	energy.value = math.min(config.max, energy.value + gained)
	energy.at = now
end

function Energy.get(energy: Energy, config: EnergyConfig.EnergyConfig, now: number): number
	Energy.update(energy, config, now)
	return energy.value
end

function Energy.isCharging(energy: Energy): boolean
	return energy.chargingSince ~= nil
end

-- Begin charging. False (and nothing changes) if already charging, or already full unless `evenFull`: a full bar may still
-- have an Awakening meter to feed.
function Energy.startCharging(
	energy: Energy,
	config: EnergyConfig.EnergyConfig,
	now: number,
	evenFull: boolean?
): boolean
	Energy.update(energy, config, now)
	if energy.chargingSince ~= nil or (energy.value >= config.max and not evenFull) then
		return false
	end
	energy.chargingSince = energy.at
	energy.chargeFrom = energy.value
	energy.marks = { { at = energy.at, factor = 1 } }
	energy.lastCharge = nil
	return true
end

-- From `now` on the charge in progress gathers `factor` times as fast; what it has given stays given. Returns whether that is
-- a change.
function Energy.setFactor(
	energy: Energy,
	config: EnergyConfig.EnergyConfig,
	now: number,
	factor: number
): boolean
	assert(isFinite(factor) and factor > 0, "a charge must go on gathering")
	local marks = energy.marks
	if energy.chargingSince == nil or marks[#marks].factor == factor then
		return false
	end
	Energy.update(energy, config, now)
	table.insert(marks, { at = energy.at, factor = factor })
	return true
end

-- How fast the charge in progress gathers, and the seconds of plain charge it has given so far; nil when not charging.
function Energy.charge(energy: Energy, config: EnergyConfig.EnergyConfig): (number?, number?)
	local since = energy.chargingSince
	if since == nil then
		return nil, nil
	end
	return energy.marks[#energy.marks].factor,
		secondsOf(config, since, energy.marks, since, energy.at)
end

-- End charging (released, interrupted, full, or the life ended) at `now`. `now` may be earlier than a moment the
-- value was already brought up to (a hit processed after a later event in the same late frame): the charge still
-- ends exactly at `now`, and the time after it counts as passive. False if it was not charging.
function Energy.stopCharging(
	energy: Energy,
	config: EnergyConfig.EnergyConfig,
	now: number
): boolean
	assert(isFinite(now), "now must be a finite number")
	local since: number, from: number
	local marks = energy.marks
	local charging = energy.chargingSince
	if charging ~= nil then
		since, from = charging, energy.chargeFrom or energy.value
	else
		local last = energy.lastCharge
		if last == nil or now >= last.stoppedAt then
			Energy.update(energy, config, now)
			return false
		end
		-- An earlier blow than the one that stopped the charge: stop it there instead.
		since, from, marks = last.since, last.from, last.marks
	end
	local stopAt = math.max(now, since)
	local charged = secondsOf(config, since, marks, since, stopAt) * config.chargePerSecond
	local atStop = math.min(config.max, from + charged)
	local latest = math.max(energy.at, stopAt)
	energy.value = math.min(config.max, atStop + (latest - stopAt) * config.passivePerSecond)
	energy.at = latest
	local wasCharging = energy.chargingSince ~= nil
	energy.chargingSince = nil
	energy.chargeFrom = nil
	energy.marks = {}
	energy.lastCharge = { since = since, from = from, stoppedAt = stopAt, marks = marks }
	return wasCharging
end

-- When a charge in progress will have given `seconds` more, should its pace stay as it is. nil when not charging.
local function givesAt(energy: Energy, config: EnergyConfig.EnergyConfig, seconds: number): number?
	local since = energy.chargingSince
	if since == nil then
		return nil
	end
	return math.max(energy.at, since + config.chargeStartupSeconds)
		+ math.max(0, seconds) / energy.marks[#energy.marks].factor
end

-- When a charge in progress fills the bar, for the server's timer. nil when not charging.
function Energy.fullAt(energy: Energy, config: EnergyConfig.EnergyConfig): number?
	return givesAt(energy, config, (config.max - energy.value) / config.chargePerSecond)
end

-- When a charge in progress fills an Awakening meter that stood at `meter` of `most` when it began. nil when not charging.
function Energy.meterFullAt(
	energy: Energy,
	config: EnergyConfig.EnergyConfig,
	meter: number,
	most: number
): number?
	local _, given = Energy.charge(energy, config)
	return if given
		then givesAt(energy, config, (most - meter) / config.chargeMeterPerSecond - given)
		else nil
end

-- The Awakening meter the charge that ended last has earned.
function Energy.meterEarned(energy: Energy, config: EnergyConfig.EnergyConfig): number
	local last = energy.lastCharge
	return if last
		then secondsOf(config, last.since, last.marks, last.since, last.stoppedAt)
			* config.chargeMeterPerSecond
		else 0
end

-- The seconds of plain charge since the server wrote `reading`.
local function since(reading: Reading, now: number): number
	if not (isFinite(reading.gainAt) and isFinite(reading.at)) then
		return 0
	end
	local from = math.max(reading.at :: number, reading.gainAt :: number)
	return math.max(0, now - from)
		* (if isFinite(reading.factor) then math.max(0, reading.factor :: number) else 1)
end

-- And in all, since the charge began. 0 when the reading is of nobody who charges.
function Energy.gathered(reading: Reading, now: number): number
	return (if isFinite(reading.gathered) then reading.gathered :: number else 0)
		+ since(reading, now)
end

-- The Awakening meter to show: `meter` as it stood when the charge began, if there is one, and what that has given since.
function Energy.predictMeter(
	config: EnergyConfig.EnergyConfig,
	meter: unknown,
	most: number,
	reading: Reading,
	now: number
): number
	if not isFinite(meter) then
		return 0
	end
	local gained = Energy.gathered(reading, now) * config.chargeMeterPerSecond
	return math.clamp((meter :: number) + gained, 0, most)
end

-- What ability `abilityId` costs. Unlisted abilities cost nothing.
function Energy.costOf(config: EnergyConfig.EnergyConfig, abilityId: string): number
	return config.costs[abilityId] or 0
end

function Energy.canSpend(
	energy: Energy,
	config: EnergyConfig.EnergyConfig,
	cost: number,
	now: number
): boolean
	assert(isFinite(cost) and cost >= 0, "cost must be a finite number >= 0")
	return Energy.get(energy, config, now) >= cost
end

-- Take `cost`, or nothing at all if there is not enough. Returns whether it was taken.
function Energy.spend(
	energy: Energy,
	config: EnergyConfig.EnergyConfig,
	cost: number,
	now: number
): boolean
	if not Energy.canSpend(energy, config, cost, now) then
		return false
	end
	energy.value -= cost
	energy.lastCharge = nil
	return true
end

-- A light combo hit of `stage` (1 up) landed and did damage. The last stage of a combo, whatever its length, earns
-- the last entry (the finisher's); the others earn the entries before it, the last of them for any stage past the
-- table. A combo of three and one of four both end on the finisher's reward.
function Energy.reward(
	energy: Energy,
	config: EnergyConfig.EnergyConfig,
	stage: number,
	final: boolean,
	now: number
)
	Energy.update(energy, config, now)
	local rewards = config.meleeRewards
	local index = if final
		then #rewards
		else math.clamp(
			math.floor(if isFinite(stage) then stage else 1),
			1,
			math.max(#rewards - 1, 1)
		)
	energy.value = math.min(config.max, energy.value + rewards[index])
	energy.lastCharge = nil
end

-- What a client shows from the published attributes. The server's own value is the truth; this only adds the regeneration it
-- does not publish. Bad inputs show 0.
function Energy.predict(config: EnergyConfig.EnergyConfig, reading: Reading, now: number): number
	if not (isFinite(reading.value) and isFinite(reading.at)) then
		return 0
	end
	local gained = if isFinite(reading.gainAt)
		then since(reading, now) * config.chargePerSecond
		else math.max(0, now - (reading.at :: number)) * config.passivePerSecond
	return math.clamp((reading.value :: number) + gained, 0, config.max)
end

-- Check a configuration: programmer errors only.
function Energy.check(config: EnergyConfig.EnergyConfig)
	assert(isFinite(config.max) and config.max > 0, "max must be > 0")
	assert(
		isFinite(config.spawn) and config.spawn >= 0 and config.spawn <= config.max,
		"spawn in 0..max"
	)
	assert(isFinite(config.passivePerSecond) and config.passivePerSecond >= 0, "passive >= 0")
	assert(isFinite(config.chargePerSecond) and config.chargePerSecond > 0, "charging rate > 0")
	assert(
		isFinite(config.chargeMeterPerSecond) and config.chargeMeterPerSecond > 0,
		"meter rate > 0"
	)
	assert(
		isFinite(config.homeChargeFactor) and config.homeChargeFactor >= 1,
		"nobody charges slower at home"
	)
	assert(
		isFinite(config.chargeStartupSeconds) and config.chargeStartupSeconds >= 0,
		"startup >= 0"
	)
	assert(
		isFinite(config.chargeRecoverySeconds) and config.chargeRecoverySeconds >= 0,
		"recovery >= 0"
	)
	assert(
		isFinite(config.chargeMaxSeconds)
			and config.chargeMaxSeconds
				> config.chargeStartupSeconds + config.max / config.chargePerSecond,
		"a charge must be able to fill the bar from empty before it ends by itself"
	)
	assert(#config.meleeRewards >= 1, "melee rewards need at least one stage")
	for _, reward in config.meleeRewards do
		assert(isFinite(reward) and reward >= 0, "melee rewards >= 0")
	end
	for id, cost in config.costs do
		assert(isFinite(cost) and cost >= 0 and cost <= config.max, id .. ": cost in 0..max")
	end
end

return table.freeze(Energy)
