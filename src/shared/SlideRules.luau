--!strict
--[[
	The rules of the slide, pure: what speed a body brings into it, how fast it is at each moment, how far that takes it, how
	it bends, and when it may start. Server/Movement moves the body by them and Server/Combat decides whether a slide may
	begin at all.

	One description of the motion (`Motion`, `advance`) both drives the body and judges it afterwards, so that no slide the
	server ordered can look like a cheat to it.

	Authoritative on the server, like the dash: a client says which way it is pointing and nothing else. Its body is
	simulated by itself, so the speed seen on it counts only as far as the server's own doing explains it (`incoming`).
]]

local Config = require("./Config/Slide")
local Fighter = require("./Fighter")

export type Config = Config.SlideConfig

local SlideRules = {}

local COOLDOWN_KEY = "Slide"
local LEAST_WISH = 0.1 -- a stick held less than this holds no direction

-- A slide under way.
export type Motion = {
	entry: number, -- how fast the body was going when it began
	peak: number, -- how fast the push makes it
	at: number, -- seconds into it
	slope: number, -- what the ground's fall has added so far; less than 0 uphill
}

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

-- How much of a body's velocity (vx, vz) goes along the unit direction (x, z) and is believed: `trusted` is the fastest the
-- server itself lets this body go just now.
function SlideRules.incoming(
	config: Config,
	x: number,
	z: number,
	vx: number,
	vz: number,
	trusted: number
): number
	local along = x * vx + z * vz
	if not isFinite(along) or not (trusted > 0) then
		return 0
	end
	return math.clamp(along, 0, math.min(trusted, config.mostSpeed))
end

-- A slide entered at `entry` studs per second. `carried` is the speed it lives on: the same, but for a dash that is already
-- being braked.
function SlideRules.new(config: Config, entry: number, carried: number): Motion
	local brought = math.clamp(math.max(entry, carried), 0, config.mostSpeed)
	return {
		entry = math.clamp(entry, config.startSpeed, config.mostSpeed),
		-- who comes in faster than the push would make them loses nothing to it
		peak = math.clamp(
			config.pushSpeed + config.carryShare * brought,
			brought,
			config.mostSpeed
		),
		at = 0,
		slope = 0,
	}
end

-- Studs per second at this moment of it: from the entry to the peak within the ramp, then worn down by the floor, and what
-- the slope makes of that; 0 once it is over.
function SlideRules.speed(config: Config, motion: Motion): number
	local t = motion.at
	if t ~= t or t < 0 or t >= config.durationSeconds then
		return 0
	end
	local level: number
	if t < config.rampSeconds then
		level = motion.entry + (motion.peak - motion.entry) * t / config.rampSeconds
	else
		local left = 1 - (t - config.rampSeconds) / (config.durationSeconds - config.rampSeconds)
		level = config.endSpeed + (motion.peak - config.endSpeed) * left ^ config.friction
	end
	return math.clamp(level + motion.slope, config.leastSpeed, config.mostSpeed)
end

-- `seconds` later, on ground that rises `grade` studs for each stud along the way (less than 0: downhill). The slope's part
-- is solved, not summed up, so that the frame rate does not matter.
function SlideRules.advance(config: Config, motion: Motion, grade: number, seconds: number)
	if not (seconds > 0) then
		return
	end
	local toward = if isFinite(grade) then -grade * config.slopePull / config.slopeFade else 0
	motion.slope = toward + (motion.slope - toward) * math.exp(-config.slopeFade * seconds)
	motion.at += seconds
end

-- How far a slide goes that nothing stops, on level ground: the area under `speed`.
function SlideRules.distance(config: Config, motion: Motion): number
	local glide = config.durationSeconds - config.rampSeconds
	return (motion.entry + motion.peak) / 2 * config.rampSeconds
		+ config.endSpeed * glide
		+ (motion.peak - config.endSpeed) * glide / (config.friction + 1)
end

-- Whether a body that rises at `rise` studs per second has jumped, where the ground itself takes it up at `climb`.
function SlideRules.hasJumped(config: Config, rise: number, climb: number): boolean
	return rise > math.min(math.max(0, climb) + config.hopRiseSpeed, config.hopRiseMost)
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
-- server drove it along, each speed for as long as it stood.
function SlideRules.isOver(config: Config, gone: number, sent: number): boolean
	return not isFinite(gone) or gone > sent + config.overshootToleranceStuds
end

-- Errors on a configuration that could not work, or that would be another dash. Call it at startup and in tests.
-- `walk` and `sprint` are the paces of Config/Movement, `flight` what its watch lets a body do that the server moves, and
-- `dashSpeed` the dash's own.
function SlideRules.check(
	config: Config,
	walk: number,
	sprint: number,
	flight: number,
	dashSpeed: number
)
	for name, value in config :: { [string]: any } do
		assert(isFinite(value) and value > 0, "Config/Slide " .. name .. " must be > 0")
	end
	assert(config.rampSeconds < config.durationSeconds, "the ramp is part of the slide")
	assert(
		config.startSpeed < config.pushSpeed and config.endSpeed < config.pushSpeed,
		"it has a peak"
	)
	assert(config.leastSpeed < config.endSpeed, "uphill it is slower")
	assert(config.endSpeed <= walk, "it must end no faster than a walk")
	assert(
		config.pushSpeed > sprint and config.mostSpeed < dashSpeed,
		"a slide is faster than a sprint at its best and slower than a dash"
	)
	assert(config.pushSpeed < config.mostSpeed and config.carryShare < 1, "momentum has a limit")
	assert(config.mostSpeed < flight, "the watch on moving bodies must let every slide pass")
	assert(config.friction >= 1, "the floor takes the most at first")
	assert(config.cooldownSeconds > config.durationSeconds, "one slide at a time")
	assert(config.hopSpeedMost < config.pushSpeed, "a hop keeps some of the slide, not all")
	assert(config.hopRiseSpeed < config.hopRiseMost, "a jump is a jump on any slope")
end

return table.freeze(SlideRules)
