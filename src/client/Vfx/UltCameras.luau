--!strict
--[[
	Where the camera is during an Awakening's cutscene, one choreography per class. All of them run on the ult's clock
	(Shared/UltRules): the power lets go at `release`, and at `holdUntil` the camera begins its way back to the player.

	  Inferno  a high three-quarter sweep round the hero, closing in; at the release a crane, up and away from the column
	  Rime     from high above the freezing ground, straight down; then the longest lens in the game, dead still, and after
	           the freeze a slow slide past the ice. It never shakes and never hurries
	  Volt     five cuts at the shoulder, each from somewhere else and tilted; at the bolt a whip once and a half round him
	  Dawn     from far behind, a small figure against the light; the camera climbs over his shoulder to a crest and, when
	           the sun is up, stands before him, level with his eyes, and draws straight back

	None of them is ever lower than the fighter's eyes, and none looks up at him: a camera at the knees is in the stairs, the
	slope or the wall as often as it is in the air. What stands in the way all the same is Guard's business: it lifts the
	shot over it, and draws it in as far as it must.

	Pure of the game: positions in, a CFrame and a field of view out. Vfx/AwakeningCutscene plays them.
]]

-- `at` is what the shot looks at and `roll` its tilt in degrees, for whoever has to move it and aim it again.
export type Shot = (
	ground: Vector3,
	forward: Vector3,
	t: number
) -> (CFrame, number, Vector3, number)
export type Clock = { release: number, holdUntil: number }
type Make = (clock: Clock) -> Shot
-- How many studs along `way` are free, at most its length.
export type Reach = (from: Vector3, way: Vector3) -> number

local UltCameras = {}

UltCameras.EYES = 4.4 -- studs over the ground: what every shot has to be able to see
UltCameras.LEAST = 4.8 -- and what none of them is lower than

local function smooth(x: number): number
	local c = math.clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function aim(from: Vector3, at: Vector3, roll: number): CFrame
	local frame = CFrame.lookAt(from, at)
	return if roll ~= 0 then frame * CFrame.Angles(0, 0, math.rad(roll)) else frame
end
UltCameras.aim = aim

-- A camera on a circle round the fighter: 0 degrees is in front of the face, 180 behind the back.
local function orbit(
	ground: Vector3,
	forward: Vector3,
	degrees: number,
	radius: number,
	height: number,
	lookY: number,
	roll: number?
): (CFrame, Vector3, number)
	local way = CFrame.Angles(0, math.rad(degrees), 0) * forward
	local at = ground + Vector3.new(0, lookY, 0)
	local tilt = roll or 0
	return aim(ground + way * radius + Vector3.new(0, height, 0), at, tilt), at, tilt
end

local function inferno(clock: Clock): Shot
	local release, holdUntil = clock.release, clock.holdUntil
	return function(ground, forward, t)
		if t < release then
			-- round him from behind the shoulder to the front, coming down and in as the power gathers
			local u = smooth(t / release)
			local frame, at, roll = orbit(
				ground,
				forward,
				lerp(150, 28, u),
				lerp(15, 7, u),
				lerp(12.5, 5.4, u),
				lerp(2.6, 3.8, u)
			)
			return frame, lerp(64, 48, u), at, roll
		end
		-- up and away: the column stands in the middle of the picture and he at its foot
		local v = smooth((t - release) / (holdUntil - release))
		local kick = smooth(math.min((t - release) / 0.35, 1))
		local frame, at, roll = orbit(
			ground,
			forward,
			lerp(28, -34, v),
			lerp(7, 21, v),
			lerp(5.4, 14.5, v),
			lerp(3.8, 6.5, v)
		)
		return frame, lerp(48, 86, kick) + (72 - 86) * smooth((t - release - 0.3) / 1.4), at, roll
	end
end

local RIME_DOWN, RIME_STILL = 2, 0.9

local function rime(clock: Clock): Shot
	local release, holdUntil = clock.release, clock.holdUntil
	return function(ground, forward, t)
		if t < RIME_DOWN then
			-- a crane straight down onto a body that does not look up
			local u = smooth(t / RIME_DOWN)
			local frame, at, roll =
				orbit(ground, forward, 28, lerp(2.5, 9, u), lerp(24, 8.5, u), lerp(0, 2.6, u))
			return frame, lerp(62, 50, u), at, roll
		elseif t < release + RIME_STILL then
			-- a long lens, a little over the eyes; it creeps, and at the freeze it stops
			local u = smooth(math.min(1, (t - RIME_DOWN) / (release - RIME_DOWN)))
			local frame, at, roll =
				orbit(ground, forward, lerp(28, 8, u), lerp(16, 13, u), lerp(6.4, 5.6, u), 3.6)
			return frame, lerp(38, 30, u), at, roll
		end
		-- past the ice, sideways, on rails that climb
		local v = smooth((t - release - RIME_STILL) / (holdUntil - release - RIME_STILL))
		local side = CFrame.Angles(0, math.rad(90), 0) * forward
		local from = ground
			+ forward * lerp(13, 17, v)
			+ side * lerp(2, -13, v)
			+ Vector3.new(0, lerp(5.6, 9.5, v), 0)
		local at = ground + Vector3.new(0, lerp(3.6, 5, v), 0)
		return aim(from, at, 0), lerp(30, 58, smooth(v * 2)), at, 0
	end
end

-- until, degrees, radius, height, look height, roll, field of view
local VOLT_CUTS = {
	{ 0.62, 62, 6.4, 5.4, 3.9, 12, 56 },
	{ 1.24, 208, 7, 8.6, 3.2, -14, 60 },
	{ 1.95, -74, 5.4, 5.2, 4.3, 9, 48 },
	{ 2.7, 118, 9.5, 6.6, 3.4, -16, 58 },
	{ math.huge, -12, 5.6, 5.2, 4.4, 7, 52 },
}

local function volt(clock: Clock): Shot
	local release, holdUntil = clock.release, clock.holdUntil
	return function(ground, forward, t)
		if t < release then
			local began = 0
			for _, cut in VOLT_CUTS do
				if t < cut[1] then
					-- each cut pans a little, so none of them is a photograph
					local since = t - began
					local frame, at, roll = orbit(
						ground,
						forward,
						cut[2] + since * 16,
						cut[3] - since * 0.5,
						cut[4],
						cut[5],
						cut[6]
					)
					return frame, cut[7], at, roll
				end
				began = cut[1]
			end
		end
		-- level with the shoulder, once and a half round, unwinding as it goes out and up
		local v = math.clamp((t - release) / (holdUntil - release), 0, 1)
		local out = 1 - (1 - v) ^ 3
		local frame, at, roll = orbit(
			ground,
			forward,
			lerp(-12, 528, out),
			lerp(5.4, 17, smooth(v)),
			lerp(5.2, 10.5, smooth(v)),
			lerp(4.4, 5.5, v),
			lerp(16, 0, smooth(v * 1.6))
		)
		return frame, lerp(84, 68, smooth(v)), at, roll
	end
end

local function dawn(clock: Clock): Shot
	local release, holdUntil = clock.release, clock.holdUntil
	local cross = release - 0.5
	return function(ground, forward, t)
		if t < cross then
			-- from far behind, rising all the way: he stays small until the camera is over his shoulder
			local u = smooth(t / cross)
			local frame, at, roll = orbit(
				ground,
				forward,
				lerp(196, 168, u),
				lerp(25, 8.5, u),
				lerp(6, 12.5, u),
				lerp(4, 2.4, u)
			)
			return frame, lerp(40, 58, u), at, roll
		end
		-- before him, level with his eyes, the sun coming up behind his head; and straight back from there
		local v = smooth((t - cross) / (holdUntil - cross))
		local frame, at, roll =
			orbit(ground, forward, 0, lerp(6.5, 25, v), lerp(5, 7.5, v), lerp(4.6, 7.2, v))
		return frame, lerp(50, 66, v), at, roll
	end
end

local MAKE: { [string]: Make } = {
	InfernoBrawler = inferno,
	RimeWarden = rime,
	VoltHerald = volt,
	DawnTemplar = dawn,
}
UltCameras.CLASSES = table.freeze({ "InfernoBrawler", "VoltHerald", "RimeWarden", "DawnTemplar" })

-- The shot of a class; the Brawler's for one without its own (the Studio previews).
function UltCameras.shot(classId: string?, clock: Clock): Shot
	return (MAKE[classId or ""] or inferno)(clock)
end

--------------------------------------------------------------------------------
-- What stands in the way
--------------------------------------------------------------------------------

local LIFTS = { 0, 12, 24, 36, 48, 60, 72 } -- degrees higher, tried in this order
local STEEPEST = 84
local ENOUGH = 0.94 -- of the shot's distance: as good as free
local LIFT_SPEED = 70 -- degrees a second
local OUT_SPEED = 16 -- studs a second; in it goes at once
local CLOSE = 3.5 -- no picture is worth being nearer than this for, if there is room anywhere else
local CUT = 3 -- a shot that jumps this far was cut, and so is its guard

-- Keeps a shot out of walls, slopes, stairs and roofs. Asked once a frame with where the shot wants to be; answers with the
-- place it may have: over what is in the way if there is room, else nearer. What it answers can always see `eyes`.
function UltCameras.guard(reach: Reach): (eyes: Vector3, from: Vector3, t: number) -> Vector3
	local lift, far = 0, 0
	local lastFrom: Vector3?, lastT = nil, 0
	return function(eyes, from, t)
		local away = from - eyes
		local wanted = math.max(away.Magnitude, 1e-3)
		local flat = away * Vector3.new(1, 0, 1)
		local heading = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
		local pitch = math.deg(math.atan2(away.Y, flat.Magnitude))
		local function way(more: number): Vector3
			local angle = math.rad(math.min(pitch + more, math.max(STEEPEST, pitch)))
			return heading * math.cos(angle) + Vector3.yAxis * math.sin(angle)
		end
		-- the lowest that is free; failing that, the one with the most room
		local best, room = 0, -1
		for _, more in LIFTS do
			local free = reach(eyes, way(more) * wanted)
			if free > room + 0.5 then
				best, room = more, free
			end
			if free >= wanted * ENOUGH then
				break
			end
		end
		local dt = t - lastT
		local cut = lastFrom == nil or (from - lastFrom).Magnitude > CUT or dt < 0
		lastFrom, lastT = from, t
		if cut then
			lift, far = best, wanted
		else
			lift += math.clamp(best - lift, -LIFT_SPEED * dt, LIFT_SPEED * dt)
			far = math.min(wanted, far + OUT_SPEED * dt)
		end
		-- on the way up or down it may still meet something: then nearer, now, or straight to where there is room
		local toward = way(lift)
		local free = reach(eyes, toward * wanted)
		if free < CLOSE and room > free then
			lift = best
			toward, free = way(lift), room
		end
		far = math.min(far, free)
		return eyes + toward * far
	end
end

-- How hard the view may shake at the release: ice does not, thunder does.
UltCameras.SHAKE = table.freeze({
	InfernoBrawler = 0.35,
	RimeWarden = 0,
	VoltHerald = 0.5,
	DawnTemplar = 0.12,
}) :: { [string]: number }

return table.freeze(UltCameras)
