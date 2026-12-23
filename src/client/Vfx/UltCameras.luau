--!strict
--[[
	Where the camera is during an Awakening's cutscene, one choreography per class. All of them run on the ult's clock
	(Shared/UltRules): the power lets go at `release`, and at `holdUntil` the camera begins its way back to the player.

	  Inferno  a low swoop onto the slam, an orbit into the face, and a long pull-back up the burning column
	  Rime     from high above the freezing ground, straight down; then the longest lens in the game, dead still, and after
	           the freeze a slow slide past the ice. It never shakes and never hurries
	  Volt     five cuts, each from somewhere else and tilted; at the bolt a whip round the body from underneath
	  Dawn     from far behind, a small figure against the light; the camera climbs over his shoulder and, when the sun is
	           up, stands before him and walks straight back

	Pure of the game: positions in, a CFrame and a field of view out. Vfx/AwakeningCutscene plays them.
]]

export type Shot = (ground: Vector3, forward: Vector3, t: number) -> (CFrame, number)
export type Clock = { release: number, holdUntil: number }
type Make = (clock: Clock) -> Shot

local UltCameras = {}

local function smooth(x: number): number
	local c = math.clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- A camera on a circle round the fighter: 0 degrees is in front of the face, 180 behind the back.
local function orbit(
	ground: Vector3,
	forward: Vector3,
	degrees: number,
	radius: number,
	height: number,
	lookY: number,
	roll: number?
): CFrame
	local way = CFrame.Angles(0, math.rad(degrees), 0) * forward
	local from = ground + way * radius + Vector3.new(0, height, 0)
	local frame = CFrame.lookAt(from, ground + Vector3.new(0, lookY, 0))
	return if roll then frame * CFrame.Angles(0, 0, math.rad(roll)) else frame
end

local SWOOP_END = 1.4

local function inferno(clock: Clock): Shot
	local release, holdUntil = clock.release, clock.holdUntil
	return function(ground, forward, t)
		if t < SWOOP_END then
			-- low, from behind the fighter's shoulder, swooping in
			local u = smooth(t / SWOOP_END)
			return orbit(
				ground,
				forward,
				lerp(170, 140, u),
				lerp(9, 5.2, u),
				lerp(0.6, 1.1, u),
				1.1
			),
				lerp(70, 56, u)
		elseif t < release then
			-- a slow orbit as the energy condenses: round to the front, rising and tightening
			local u = smooth((t - SWOOP_END) / (release - SWOOP_END))
			return orbit(
				ground,
				forward,
				lerp(140, 0, u),
				lerp(5.2, 4.3, u),
				lerp(1.1, 1.9, u),
				lerp(1.1, 1.7, u)
			),
				lerp(56, 48, u)
		end
		-- the hero pull-back: away, up, tilting to follow the beam, drifting a little round
		local v = smooth((t - release) / (holdUntil - release))
		-- a spike as the head snaps up, settling wider than the build-up
		local spike = smooth(math.min((t - release) / 0.35, 1))
		return orbit(
			ground,
			forward,
			lerp(0, -28, v),
			lerp(4.3, 17, v),
			lerp(1.9, 8.5, v),
			lerp(1.7, 14, v)
		),
			lerp(48, 90, spike) + (76 - 90) * smooth((t - release - 0.3) / 1.4)
	end
end

local RIME_DOWN, RIME_STILL = 2, 0.9

local function rime(clock: Clock): Shot
	local release, holdUntil = clock.release, clock.holdUntil
	return function(ground, forward, t)
		if t < RIME_DOWN then
			-- a crane straight down onto a body that does not look up
			local u = smooth(t / RIME_DOWN)
			return orbit(ground, forward, 28, lerp(2.5, 8, u), lerp(24, 7, u), lerp(0, 2.2, u)),
				lerp(62, 50, u)
		elseif t < release + RIME_STILL then
			-- a long lens, level with the eyes; it creeps, and at the freeze it stops
			local u = smooth(math.min(1, (t - RIME_DOWN) / (release - RIME_DOWN)))
			return orbit(ground, forward, lerp(28, 8, u), lerp(16, 13, u), 3.2, 3.6),
				lerp(38, 30, u)
		end
		-- past the ice, sideways, on rails
		local v = smooth((t - release - RIME_STILL) / (holdUntil - release - RIME_STILL))
		local side = CFrame.Angles(0, math.rad(90), 0) * forward
		local from = ground
			+ forward * lerp(13, 17, v)
			+ side * lerp(2, -13, v)
			+ Vector3.new(0, lerp(3.2, 4.6, v), 0)
		return CFrame.lookAt(from, ground + Vector3.new(0, lerp(3.6, 6.5, v), 0)),
			lerp(30, 58, smooth(v * 2))
	end
end

-- until, degrees, radius, height, look height, roll, field of view
local VOLT_CUTS = {
	{ 0.62, 62, 4.6, 0.7, 2.2, 14, 58 },
	{ 1.24, 208, 5.4, 5.6, 2.4, -16, 62 },
	{ 1.95, -74, 3.9, 2.6, 2.8, 10, 48 },
	{ 2.7, 118, 7.5, 0.9, 3.4, -20, 66 },
	{ math.huge, -12, 3.4, 1.2, 4.2, 8, 54 },
}

local function volt(clock: Clock): Shot
	local release, holdUntil = clock.release, clock.holdUntil
	return function(ground, forward, t)
		if t < release then
			local began = 0
			for _, cut in VOLT_CUTS do
				if t < cut[1] then
					-- each cut drifts a little, so none of them is a photograph
					local creep = (t - began) * 7
					return orbit(
						ground,
						forward,
						cut[2] + creep,
						cut[3] - (t - began) * 0.5,
						cut[4],
						cut[5],
						cut[6]
					),
						cut[7]
				end
				began = cut[1]
			end
		end
		-- from underneath, once and a half round, unwinding as it goes out
		local v = math.clamp((t - release) / (holdUntil - release), 0, 1)
		local out = 1 - (1 - v) ^ 3
		return orbit(
			ground,
			forward,
			lerp(-12, 528, out),
			lerp(3.8, 15, smooth(v)),
			lerp(0.5, 6.5, smooth(v)),
			lerp(6.5, 5, v),
			lerp(18, 0, smooth(v * 1.6))
		),
			lerp(88, 70, smooth(v))
	end
end

local function dawn(clock: Clock): Shot
	local release, holdUntil = clock.release, clock.holdUntil
	local cross = release - 0.5
	return function(ground, forward, t)
		if t < cross then
			local u = smooth(t / cross)
			return orbit(ground, forward, 180, lerp(24, 7.5, u), lerp(1.4, 9, u), lerp(3.2, 2, u)),
				lerp(40, 58, u)
		end
		-- before him, low, looking up into the light, and straight back from there
		local v = smooth((t - cross) / (holdUntil - cross))
		return orbit(ground, forward, 0, lerp(5.5, 24, v), lerp(0.8, 2.4, v), lerp(4.4, 9.5, v)),
			lerp(52, 66, v)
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

-- How hard the view may shake at the release: ice does not, thunder does.
UltCameras.SHAKE = table.freeze({
	InfernoBrawler = 0.35,
	RimeWarden = 0,
	VoltHerald = 0.5,
	DawnTemplar = 0.12,
}) :: { [string]: number }

return table.freeze(UltCameras)
