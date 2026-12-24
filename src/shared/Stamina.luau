--!strict
--[[
	One fighter's stamina, pure. The server holds one per life; clients draw it from four published numbers with
	`predict`, so a bar moves every frame without a message. Time is `now` in seconds from any monotonic clock, as in
	Shared/Fighter: each function first brings the value up to `now`, and an earlier `now` counts as the latest seen.

	At any moment the value drains (sprinting, or a raised guard), or it regenerates once `regenAt` has passed. Nothing
	depends on how often it is asked.
]]

local Config = require("./Config/Stamina")

export type Config = Config.StaminaConfig

export type Stamina = {
	value: number,
	at: number,
	regenAt: number, -- regeneration begins here
	sprinting: boolean,
	guarding: boolean,
	burst: number, -- dashes in the current burst
	dashedAt: number,
	version: number, -- bumped by every change a client could not predict
}

local Stamina = {}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Stamina.new(config: Config, now: number): Stamina
	assert(isFinite(now), "now must be a finite number")
	return {
		value = config.max,
		at = now,
		regenAt = now,
		sprinting = false,
		guarding = false,
		burst = 0,
		dashedAt = -math.huge,
		version = 1,
	}
end

-- What it loses per second right now; 0 when it is not draining.
local function drain(stamina: Stamina, config: Config): number
	local rate = 0
	if stamina.sprinting then
		rate += config.sprintPerSecond
	end
	if stamina.guarding then
		rate += config.guardHoldPerSecond
	end
	return rate
end

local function pause(stamina: Stamina, config: Config, now: number)
	local ms = if stamina.value <= 0 then config.exhaustedMs else config.regenDelayMs
	stamina.regenAt = math.max(stamina.regenAt, now + ms / 1000)
end

function Stamina.update(stamina: Stamina, config: Config, now: number)
	assert(isFinite(now), "now must be a finite number")
	if now <= stamina.at then
		return
	end
	local rate = drain(stamina, config)
	if rate > 0 then
		local left = stamina.value - rate * (now - stamina.at)
		if left <= 0 and stamina.value > 0 then
			-- it ran out at a moment of its own: the pause counts from there
			local emptyAt = stamina.at + stamina.value / rate
			stamina.value = 0
			pause(stamina, config, emptyAt)
			stamina.sprinting = false
			stamina.version += 1
		else
			stamina.value = math.max(0, left)
		end
	elseif now > stamina.regenAt then
		local from = math.max(stamina.at, stamina.regenAt)
		stamina.value = math.min(config.max, stamina.value + (now - from) * config.regenPerSecond)
	end
	stamina.at = now
end

function Stamina.get(stamina: Stamina, config: Config, now: number): number
	Stamina.update(stamina, config, now)
	return stamina.value
end

local function spend(stamina: Stamina, config: Config, amount: number, now: number)
	stamina.value = math.max(0, stamina.value - amount)
	pause(stamina, config, now)
	stamina.version += 1
end

-- What the next dash costs at `now`: more for each one of the same burst.
function Stamina.dashCost(stamina: Stamina, config: Config, now: number): number
	local tired = if now - stamina.dashedAt <= config.fatigueMs / 1000 then stamina.burst else 0
	return config.dashCost + config.dashFatigue * tired
end

function Stamina.canDash(stamina: Stamina, config: Config, now: number): boolean
	return Stamina.get(stamina, config, now) >= Stamina.dashCost(stamina, config, now)
end

-- Pay for a dash that started. The caller has just checked canDash at the same `now`.
function Stamina.dash(stamina: Stamina, config: Config, now: number)
	Stamina.update(stamina, config, now)
	local cost = Stamina.dashCost(stamina, config, now)
	stamina.burst = if now - stamina.dashedAt <= config.fatigueMs / 1000
		then stamina.burst + 1
		else 1
	stamina.dashedAt = now
	spend(stamina, config, cost, now)
end

function Stamina.canSlide(stamina: Stamina, config: Config, now: number): boolean
	return Stamina.get(stamina, config, now) >= config.slideCost
end

-- Pay for a slide that started. The caller has just checked canSlide at the same `now`.
function Stamina.slide(stamina: Stamina, config: Config, now: number)
	Stamina.update(stamina, config, now)
	spend(stamina, config, config.slideCost, now)
end

-- Begin or end a sprint. Returns whether the fighter is sprinting afterwards.
function Stamina.setSprinting(stamina: Stamina, config: Config, on: boolean, now: number): boolean
	Stamina.update(stamina, config, now)
	if on == stamina.sprinting then
		return on
	end
	if on and stamina.value < config.sprintLeast then
		return false
	end
	stamina.sprinting = on
	if not on then
		pause(stamina, config, now)
	end
	stamina.version += 1
	return on
end

-- A guard went up or came down.
function Stamina.setGuarding(stamina: Stamina, config: Config, on: boolean, now: number)
	Stamina.update(stamina, config, now)
	if on ~= stamina.guarding then
		stamina.guarding = on
		if not on then
			pause(stamina, config, now)
		end
		stamina.version += 1
	end
end

function Stamina.canGuard(stamina: Stamina, config: Config, now: number): boolean
	return Stamina.get(stamina, config, now) >= config.guardLeast
end

-- A guard took a blow that would have done `damage`. Returns whether the guard held.
function Stamina.absorb(stamina: Stamina, config: Config, damage: number, now: number): boolean
	Stamina.update(stamina, config, now)
	spend(stamina, config, config.absorbFlat + math.max(0, damage) * config.absorbPerDamage, now)
	return stamina.value > 0
end

-- A parry gives some back, at once.
function Stamina.parried(stamina: Stamina, config: Config, now: number)
	Stamina.update(stamina, config, now)
	stamina.value = math.min(config.max, stamina.value + config.parryRefund)
	stamina.version += 1
end

-- The next moment something happens by itself: it runs out. nil when nothing will.
function Stamina.nextEventAt(stamina: Stamina, config: Config): number?
	local rate = drain(stamina, config)
	return if rate > 0 and stamina.value > 0 then stamina.at + stamina.value / rate else nil
end

-- What a client is told: the value and the rate it moves at from now (negative while draining).
function Stamina.rate(stamina: Stamina, config: Config): number
	local rate = drain(stamina, config)
	return if rate > 0 then -rate else config.regenPerSecond
end

-- The value a client shows at `now`, from the published numbers, all on the same (server) clock.
function Stamina.predict(
	config: Config,
	value: number,
	at: number,
	rate: number,
	regenAt: number,
	now: number
): number
	local moved = if rate < 0
		then rate * math.max(0, now - at)
		else rate * math.max(0, now - math.max(at, regenAt))
	return math.clamp(value + moved, 0, config.max)
end

-- Errors on a configuration that could not work. Call it at startup and in tests.
function Stamina.check(config: Config)
	for name, value in config :: { [string]: any } do
		assert(isFinite(value) and value >= 0, "Config/Stamina " .. name .. " must be >= 0")
	end
	assert(config.max > 0 and config.regenPerSecond > 0, "stamina must exist and come back")
	assert(
		config.dashCost <= config.max and config.slideCost <= config.max,
		"a dash and a slide must be affordable"
	)
	assert(config.sprintLeast <= config.max and config.guardLeast <= config.max, "so must the rest")
end

return table.freeze(Stamina)
