--!strict
--[[
	When a landing is hard enough to strike the ground with, and whom that reaches. Pure. The server watches every body
	with these rules and decides; each client watches its own body with the same ones, to know what a press will do.

	A fall is watched from the moment the feet leave the ground: how high it got, how fast it came down. A fall may be
	`barred` (over the edge of a duel, a sky-drop dive, a teleport): then nothing of it counts, however far it goes, until
	the feet have stood on something once more without being barred.
]]

local Config = require("./Config/Landing")
local Fighter = require("./Fighter")

export type Config = Config.LandingConfig

export type Watch = {
	missing: number, -- of the speed, that whoever watches may not have seen
	peak: number?, -- the highest point of this fall, while in the air
	speed: number, -- its fastest
	barred: boolean,
	landedAt: number?, -- of the last hard landing nobody has used
}
export type Look = { y: number, vy: number, grounded: boolean, barred: boolean }
export type Vec = { x: number, y: number, z: number }

local LandingRules = {}

local COOLDOWN_KEY = "LandingStrike"

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- `missing`: Config.staleSpeed for a watch over the network, nothing for one's own body.
function LandingRules.new(missing: number?): Watch
	return { missing = missing or 0, peak = nil, speed = 0, barred = false, landedAt = nil }
end

function LandingRules.isHard(config: Config, speed: number, drop: number): boolean
	return speed >= config.minFallSpeed and drop >= config.minDropStuds
end

-- A new look at the body, at `now`. Returns true when it has just come down hard.
function LandingRules.observe(watch: Watch, config: Config, look: Look, now: number): boolean
	if look.barred then
		watch.barred = true
		watch.landedAt = nil
	end
	if not (isFinite(look.y) and isFinite(look.vy)) then
		return false
	end
	if not look.grounded then
		watch.peak = math.max(watch.peak or look.y, look.y)
		watch.speed = math.max(watch.speed, -look.vy)
		return false
	end
	local peak = watch.peak
	if peak == nil then
		watch.barred = look.barred
		return false
	end
	if look.vy > config.minFallSpeed / 4 then
		return false -- on its way up, the ground still within reach of the feet
	end
	local hard = not watch.barred
		and LandingRules.isHard(config, watch.speed + watch.missing, peak - look.y)
	watch.peak, watch.speed, watch.barred = nil, 0, look.barred
	if hard then
		watch.landedAt = now
	end
	return hard
end

-- Is this body coming down hard already, though it has not landed yet?
function LandingRules.isFalling(watch: Watch): boolean
	return watch.peak ~= nil and not watch.barred
end

-- May a press at `now` be the landing's? `extraMs`: what the server allows on top.
function LandingRules.isOpen(watch: Watch, config: Config, now: number, extraMs: number?): boolean
	local at = watch.landedAt
	return at ~= nil and now >= at and now - at <= (config.windowMs + (extraMs or 0)) / 1000
end

-- One landing, one strike.
function LandingRules.use(watch: Watch)
	watch.landedAt = nil
end

function LandingRules.spec(config: Config): Fighter.ActionSpec
	return {
		state = "Attacking",
		activeSeconds = config.activeMs / 1000,
		recoverySeconds = config.recoveryMs / 1000,
		cooldownKey = COOLDOWN_KEY,
		cooldownSeconds = config.cooldownMs / 1000,
	}
end

-- How far (x, z) `at` is from the blow, or nil when it does not reach there.
function LandingRules.reach(config: Config, from: Vec, at: Vec): number?
	local dx, dy, dz = at.x - from.x, at.y - from.y, at.z - from.z
	local flat = math.sqrt(dx * dx + dz * dz)
	if not (isFinite(flat) and isFinite(dy)) then
		return nil
	end
	return if flat <= config.radius and math.abs(dy) <= config.heightStuds then flat else nil
end

-- Errors on a configuration that could not work. `gravity` and `jumpStuds` are an ordinary body's: one jump on the flat
-- must never be a hard landing.
function LandingRules.check(config: Config, gravity: number, jumpStuds: number)
	for name, value in config :: { [string]: any } do
		assert(isFinite(value) and value > 0, "Config/Landing " .. name .. " must be > 0")
	end
	assert(
		config.minFallSpeed > math.sqrt(2 * gravity * jumpStuds) * 1.1
			and config.minDropStuds > jumpStuds * 1.25,
		"an ordinary jump must never count as a hard landing"
	)
	assert(
		config.staleSpeed < config.minFallSpeed / 3,
		"the server may allow for lateness, not for a gentle landing"
	)
	assert(config.windowMs <= 400, "a window that long is no timing")
	assert(
		config.cooldownMs > config.windowMs + config.latencyMs,
		"one landing must never give two strikes"
	)
	assert(config.maxTargets % 1 == 0, "maxTargets must be whole")
end

return table.freeze(LandingRules)
