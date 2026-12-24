--!strict
--[[
	The rules of the slide, pure: how fast it is at each moment, how far that takes it, how it bends, and when it may
	start. Server/Movement moves the body by them and Server/Combat decides whether a slide may begin at all.

	Authoritative on the server, like the dash: a client says which way it is pointing and nothing else.
]]

local Config = require("./Config/Slide")
local Fighter = require("./Fighter")

export type Config = Config.SlideConfig

local SlideRules = {}

local COOLDOWN_KEY = "Slide"
local LEAST_WISH = 0.1 -- a stick held less than this holds no direction

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- The Fighter action of a slide. No recovery: it ends in the fighter's own stride, and can be left at any moment.
function SlideRules.spec(config: Config): Fighter.ActionSpec
	return {
		state = "Sliding",
		activeSeconds = config.durationSeconds,
		recoverySeconds = 0,
		cooldownKey = COOLDOWN_KEY,
		cooldownSeconds = config.cooldownSeconds,
	}
end

-- Studs per second `t` seconds into it: up to the peak within the ramp, then worn down by the floor; 0 once it is over.
function SlideRules.speed(config: Config, t: number): number
	if t ~= t or t < 0 or t >= config.durationSeconds then
		return 0
	end
	if t < config.rampSeconds then
		return config.startSpeed + (config.peakSpeed - config.startSpeed) * t / config.rampSeconds
	end
	local left = 1 - (t - config.rampSeconds) / (config.durationSeconds - config.rampSeconds)
	return config.endSpeed + (config.peakSpeed - config.endSpeed) * left ^ config.friction
end

-- How far a slide that nothing stops goes: the area under `speed`.
function SlideRules.distance(config: Config): number
	local glide = config.durationSeconds - config.rampSeconds
	return (config.startSpeed + config.peakSpeed) / 2 * config.rampSeconds
		+ config.endSpeed * glide
		+ (config.peakSpeed - config.endSpeed) * glide / (config.friction + 1)
end

-- The unit heading `seconds` later: from (x, z) toward the direction held, never by more than the turn rate allows.
function SlideRules.turn(
	config: Config,
	x: number,
	z: number,
	wishX: number,
	wishZ: number,
	seconds: number
): (number, number)
	local length = math.sqrt(wishX * wishX + wishZ * wishZ)
	if not isFinite(length) or length < LEAST_WISH or not (seconds > 0) then
		return x, z
	end
	local cosine = (x * wishX + z * wishZ) / length
	local sine = (x * wishZ - z * wishX) / length
	local most = math.rad(config.turnDegreesPerSecond) * seconds
	local angle = math.clamp(math.atan2(sine, cosine), -most, most)
	local c, s = math.cos(angle), math.sin(angle)
	return x * c - z * s, x * s + z * c
end

-- Whether the body went farther than it was sent: `gone` is how far it stands from where it began, `sent` the path the
-- server drove it along.
function SlideRules.isOver(config: Config, gone: number, sent: number): boolean
	return not isFinite(gone) or gone > sent + config.overshootToleranceStuds
end

-- Errors on a configuration that could not work, or that would be another dash. Call it at startup and in tests.
-- `walk` and `sprint` are the paces of Config/Movement, `dashSpeed` the dash's own.
function SlideRules.check(config: Config, walk: number, sprint: number, dashSpeed: number)
	for name, value in config :: { [string]: any } do
		assert(isFinite(value) and value > 0, "Config/Slide " .. name .. " must be > 0")
	end
	assert(config.rampSeconds < config.durationSeconds, "the ramp is part of the slide")
	assert(
		config.startSpeed < config.peakSpeed and config.endSpeed < config.peakSpeed,
		"it has a peak"
	)
	assert(config.endSpeed <= walk, "it must end no faster than a walk")
	assert(
		config.peakSpeed > sprint and config.peakSpeed < dashSpeed,
		"a slide is faster than a sprint at its best and slower than a dash"
	)
	assert(config.friction >= 1, "the floor takes the most at first")
	assert(config.cooldownSeconds > config.durationSeconds, "one slide at a time")
	assert(config.hopSpeedMost < config.peakSpeed, "a hop keeps some of the slide, not all")
end

return table.freeze(SlideRules)
