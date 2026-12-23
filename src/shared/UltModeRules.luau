--!strict
--[[
	The rules of the Awakened ways of moving (Config/UltModes), pure: where a flying body goes, what a special reaches for,
	which beat it is. The server asks and drives the body (Server/UltModes); the clients ask only for the beat, from the same
	server clock, so a pulse is seen and heard when it happens and no message has to say so.
]]

local UltModes = require("./Config/UltModes")

export type Vec = { x: number, y: number, z: number }
export type Candidate = { id: any, x: number, y: number, z: number }
export type Controls = { x: number, z: number, rise: boolean, sink: boolean, boost: boolean }

local UltModeRules = {}

-- Character attributes, all written by the server: the mode's id, the server time it began, and when the special is ready.
UltModeRules.MODE = "UltMode"
UltModeRules.SINCE = "UltModeAt"
UltModeRules.READY = "UltSpecialReadyAt"
UltModeRules.ALOFT = "UltAloft"
UltModeRules.SLOWED = "ChilledUntil"

-- The clip a special's move is seen as, by the move (Presentation's UltMove); a move without one shows in effects alone.
UltModeRules.CLIPS = table.freeze({
	Mark = "UltSpecial",
	Slam = "SuperheroLanding",
	Boost = "UltBoost",
	Zip = "UltSpecial",
	Vesper = "UltSpecial",
}) :: { [string]: string }

-- The stance a body rides now: its mode, but a flier who is down on his feet walks.
function UltModeRules.stanceOf(character: Instance): string?
	local id = character:GetAttribute(UltModeRules.MODE)
	if
		type(id) ~= "string"
		or (id == "Flight" and character:GetAttribute(UltModeRules.ALOFT) ~= true)
	then
		return nil
	end
	return id
end

function UltModeRules.modeOf(classId: unknown): UltModes.Mode
	return (if type(classId) == "string" then UltModes.modes[classId] else nil)
		or UltModes.modes.InfernoBrawler
end

-- How many beats have gone by at `now`, the first at the very start. nil for a mode without one.
function UltModeRules.beats(mode: UltModes.Mode, since: number, now: number): number?
	local beat = mode.beat
	return if beat and now >= since then math.floor((now - since) / beat) + 1 else nil
end

local function toward(from: number, to: number, most: number): number
	return from + math.clamp(to - from, -most, most)
end

--[[
	The velocity of a flying body after `dt`. `height` is how far its feet are off the ground (nil: none in reach),
	`side` is where the sticks push, at most 1 long. It rises to a cruising height by itself, so taking off is one press.
]]
function UltModeRules.fly(velocity: Vec, controls: Controls, height: number?, dt: number): Vec
	local C = UltModes.flight
	local x, z = controls.x, controls.z
	local long = math.sqrt(x * x + z * z)
	if not (long < math.huge) then
		x, z, long = 0, 0, 0
	elseif long > 1 then
		x, z = x / long, z / long
	end
	local speed = if controls.boost then C.boostSpeed else C.speed
	local up = 0
	if controls.rise and not controls.sink then
		up = C.rise
	elseif controls.sink and not controls.rise then
		up = -C.sink
	elseif height and height < C.cruise then
		up = math.min(C.rise, (C.cruise - height) * 4)
	end
	if height and height > C.ceiling - 4 then
		-- the last studs under the ceiling take the climb away, and past it the body is brought down
		up = math.min(up, (C.ceiling - height) * C.rise / 4)
		up = math.max(up, -C.sink)
	elseif height == nil then
		up = math.min(up, 0) -- over nothing there is nothing to climb from
	end
	local most = C.accel * dt * (if controls.boost then 4 else 1)
	return {
		x = toward(velocity.x, x * speed, most),
		y = toward(velocity.y, up, most * 1.4),
		z = toward(velocity.z, z * speed, most),
	}
end

-- The candidate to go for: nearest to `from` among those within `reach` and within the cone (`cone`, a cosine) round the
-- flat unit direction (dx, dz). nil when there is none.
function UltModeRules.pick(
	from: Vec,
	dx: number,
	dz: number,
	reach: number,
	cone: number,
	candidates: { Candidate }
): Candidate?
	local best: Candidate?, nearest = nil, reach
	for _, one in candidates do
		local x, z = one.x - from.x, one.z - from.z
		local flat = math.sqrt(x * x + z * z)
		local far = math.sqrt(flat * flat + (one.y - from.y) ^ 2)
		if far < nearest and (flat < 0.5 or (x * dx + z * dz) / flat >= cone) then
			best, nearest = one, far
		end
	end
	return best
end

-- How far along the aim a dive goes with nobody to go for: steeper from low down, never out of reach.
function UltModeRules.diveStuds(height: number): number
	local C = UltModes.dive
	return math.clamp(height * 1.15, C.least, C.reach * 0.75)
end

-- What of a dive's blow is left `far` studs from its middle: all of it there, half at the rim, nothing past it.
function UltModeRules.diveShare(far: number): number
	local radius = UltModes.dive.radius
	return if far > radius then 0 else 1 - 0.5 * far / radius
end

return table.freeze(UltModeRules)
