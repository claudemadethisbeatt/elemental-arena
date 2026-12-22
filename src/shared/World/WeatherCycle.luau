--!strict
--[[
	The weather over the whole valley, pure: which kinds there are, how each one bends a biome's own mood
	(Shared/World/Biomes), and which comes next. The server chooses (Server/World/WeatherService) so everybody stands in the
	same rain; every client blends it into its light over Timings.weatherBlendMs.

	A weather names only what it pulls on: a target and how far toward it (1 is all the way). The lighting guide's bounds
	(Biomes.LIMITS) hold for every biome under every weather, and `FLOOR` keeps a fighter readable in the darkest of them
	(tests/Weather.spec). Nothing of it reaches a cave, and what would be rain falls as snow where it is cold.

	The sun's clock is left alone, so shadows never sweep: a moonlit rain is moonlit by its colour.
]]

local Biomes = require("./Biomes")

export type Kind = "Golden" | "Ember" | "Drizzle" | "Fog" | "Squall" | "Storm"
type Pull = { to: any, share: number }

local WeatherCycle = {}

WeatherCycle.DEFAULT = "Golden" :: Kind
-- What the cycle walks through. A Storm is not weather: it comes with a tornado and goes with it.
WeatherCycle.ORDER = table.freeze({ "Golden", "Ember", "Drizzle", "Fog", "Squall" } :: { Kind })

WeatherCycle.TITLES = table.freeze({
	Golden = "Golden hour",
	Ember = "Drifting embers",
	Drizzle = "Moonlit rain",
	Fog = "Heavy fog",
	Squall = "Windy squall",
	Storm = "Storm",
}) :: { [string]: string }

WeatherCycle.FLOOR = table.freeze({ brightness = 1.45, outdoor = 92, ambient = 66 })

local function pull(to: any, share: number): Pull
	return { to = to, share = share }
end

local PULLS: { [string]: { [string]: Pull } } = {
	Golden = {
		shiftTop = pull({ 255, 226, 176 }, 0.5),
		tint = pull({ 255, 251, 243 }, 0.6),
		cloudCover = pull(0.42, 0.5),
		rays = pull(0.07, 0.7),
	},
	Ember = {
		shiftTop = pull({ 255, 196, 140 }, 0.6),
		air = pull({ 222, 178, 150 }, 0.5),
		decay = pull({ 134, 92, 82 }, 0.5),
		haze = pull(1.5, 0.6),
		density = pull(0.25, 0.5),
		tint = pull({ 255, 247, 238 }, 0.7),
		cloudColor = pull({ 214, 184, 166 }, 0.6),
		ash = pull(0.55, 0.8),
		embers = pull(0.8, 1),
		motes = pull(0, 1),
		wind = pull(0.5, 0.5),
	},
	Drizzle = {
		brightness = pull(1.55, 0.8),
		outdoor = pull({ 98, 114, 150 }, 0.75),
		ambient = pull({ 74, 86, 116 }, 0.7),
		shiftTop = pull({ 176, 200, 255 }, 0.8),
		air = pull({ 150, 170, 204 }, 0.6),
		decay = pull({ 80, 96, 132 }, 0.6),
		tint = pull({ 238, 244, 255 }, 0.8),
		density = pull(0.27, 0.6),
		haze = pull(1.3, 0.6),
		rays = pull(0, 1),
		specular = pull(1, 1), -- wet stone
		cloudCover = pull(0.86, 0.9),
		cloudDensity = pull(0.85, 0.8),
		cloudColor = pull({ 140, 154, 184 }, 0.8),
		drizzle = pull(1, 1),
		motes = pull(0, 1),
		windSound = pull(0.5, 0.4),
	},
	Fog = {
		brightness = pull(1.8, 0.7),
		density = pull(0.36, 1),
		offset = pull(0, 0.8),
		haze = pull(2.6, 0.9),
		glare = pull(0, 1),
		air = pull({ 198, 206, 214 }, 0.8),
		decay = pull({ 142, 152, 164 }, 0.7),
		rays = pull(0, 1),
		saturation = pull(0, 0.6),
		cloudCover = pull(0.8, 0.8),
		wind = pull(0.15, 0.8),
		windSound = pull(0.15, 0.7),
	},
	Squall = {
		brightness = pull(1.95, 0.6),
		air = pull({ 196, 204, 206 }, 0.5),
		haze = pull(1.1, 0.5),
		cloudCover = pull(0.78, 0.8),
		cloudDensity = pull(0.75, 0.7),
		wind = pull(1.4, 1),
		windSound = pull(1, 0.9),
		leaves = pull(0.9, 1),
		motes = pull(0, 1),
	},
	Storm = {
		brightness = pull(1.5, 0.9),
		outdoor = pull({ 104, 108, 112 }, 0.8),
		ambient = pull({ 78, 80, 86 }, 0.8),
		shiftTop = pull({ 206, 214, 198 }, 0.8),
		air = pull({ 150, 156, 150 }, 0.8),
		decay = pull({ 84, 90, 88 }, 0.8),
		density = pull(0.31, 0.8),
		haze = pull(2, 0.8),
		rays = pull(0, 1),
		saturation = pull(-0.12, 0.8),
		contrast = pull(0.1, 0.6),
		cloudCover = pull(0.95, 1),
		cloudDensity = pull(0.95, 1),
		cloudColor = pull({ 96, 102, 104 }, 0.9),
		wind = pull(2, 1),
		windSound = pull(1, 1),
		leaves = pull(1, 1),
		motes = pull(0, 1),
	},
}

function WeatherCycle.isKind(value: unknown): boolean
	return type(value) == "string" and PULLS[value] ~= nil
end

local function toward(from: any, to: any, t: number): any
	if type(from) == "number" then
		return from + (to - from) * t
	end
	local out = table.create(#from)
	for i, value in from do
		out[i] = value + (to[i] - value) * t
	end
	return out
end

-- The mood of a biome under a weather.
function WeatherCycle.apply(mood: Biomes.Mood, kind: string): Biomes.Mood
	local open = 1 - math.clamp(mood.cavernSound * 2, 0, 1) -- no weather under a mountain
	local pulls = PULLS[kind]
	if pulls == nil or open <= 0 then
		return mood
	end
	local out: any = table.clone(mood)
	for name, item in pulls do
		out[name] = toward(out[name], item.to, item.share * open)
	end
	if mood.snow > 0.2 then
		out.snow = math.min(1, mood.snow + out.drizzle * 0.4)
		out.drizzle = 0
	end
	local limits, floor = Biomes.LIMITS, WeatherCycle.FLOOR
	out.density = math.min(out.density, limits.densityMost)
	out.exposure = math.min(out.exposure, limits.exposureMost)
	out.brightness = math.max(out.brightness, math.min(mood.brightness, floor.brightness))
	return out
end

-- What follows `kind`, for a roll from 0 up to 1: never the same twice, and the clear light half of the time after
-- anything that hides the view.
function WeatherCycle.after(kind: string, roll: number): Kind
	local unit = if roll == roll then math.clamp(roll, 0, 0.999999) else 0
	if kind ~= "Golden" and unit < 0.5 then
		return "Golden"
	end
	local rest = if kind ~= "Golden" then (unit - 0.5) * 2 else unit
	local choices: { Kind } = {}
	for _, name in WeatherCycle.ORDER do
		if name ~= kind and name ~= "Golden" then
			table.insert(choices, name)
		end
	end
	return choices[math.floor(rest * #choices) + 1]
end

return table.freeze(WeatherCycle)
