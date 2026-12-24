--!strict
--[[
	The light, air, weather and sound of each biome, as plain numbers, and the arithmetic that walks between them. The
	client blends from one to the next over Timings.biomeBlendMs, so crossing a border never snaps.

	The base is the game's own readability preset (docs/CONFLUENCE_LIGHTING.md): clock 15, brightness 2.25, density 0.18,
	haze 0.75, bloom 0.30 above threshold 1.35, contrast and saturation 0.06. A biome says only how it differs. The
	bounds in LIMITS hold for every biome (tests/WorldRules.spec): bloom never rises above the preset's and its threshold
	never falls under 1.25, so light combat effects stay sharp and nothing spikes at a border; the sun's clock stays
	within half an hour, so shadows do not sweep across the ground as somebody walks.

	Every biome has a second, `rich` mood for the graphics presets with `cinema` (QualityPresets): the same place an hour
	later in the day. The sun stands lower, so shadows are long; shade is deeper and cooler, light warmer; the air has more
	depth far away; and each biome leans further into its own weather and colour. A preset takes a share of it. Its own
	bounds are LIMITS.rich, and the bounds on bloom, density, exposure and the readable floor hold for it as well.
]]

export type Rgb = { number } -- 0..255

export type Mood = {
	clock: number,
	brightness: number,
	exposure: number,
	ambient: Rgb,
	outdoor: Rgb,
	shiftTop: Rgb,
	diffuse: number,
	specular: number,
	density: number,
	offset: number,
	haze: number,
	glare: number,
	air: Rgb,
	decay: Rgb,
	bloom: number,
	bloomSize: number,
	bloomThreshold: number,
	rays: number,
	contrast: number,
	saturation: number,
	tint: Rgb,
	cloudCover: number,
	cloudDensity: number,
	cloudColor: Rgb,
	wind: number, -- how hard it blows: weather slant, leaves and the wind's loudness
	-- how much of each weather falls here, 0..1
	snow: number,
	ash: number,
	sand: number,
	drizzle: number,
	motes: number,
	embers: number,
	leaves: number,
	spores: number,
	water: Rgb, -- the colour of its depth
	-- beds of sound, 0..1
	windSound: number,
	cavernSound: number,
}

local Biomes = {}

Biomes.LIMITS = table.freeze({
	bloomMost = 0.3,
	bloomThresholdLeast = 1.25,
	clockLeast = 14.5,
	clockMost = 15.5,
	exposureMost = 0.18,
	densityMost = 0.36,
	rich = table.freeze({
		clockLeast = 15.9,
		clockMost = 16.4,
		brightnessMost = 2.8,
		raysMost = 0.12,
		contrastMost = 0.16,
		saturationMost = 0.14, -- depth, not neon
	}),
})

-- How far each land leans from the common light, on every preset: a little more depth where there is much to see, colder
-- where it is cold. Kept inside LIMITS by tests/WorldRules.
local BASE: Mood = {
	clock = 15,
	brightness = 2.25,
	exposure = 0.05,
	ambient = { 88, 99, 117 },
	outdoor = { 122, 134, 153 },
	shiftTop = { 255, 246, 226 },
	diffuse = 0.85,
	specular = 0.9,
	density = 0.18,
	offset = 0.05,
	haze = 0.75,
	glare = 0.05,
	air = { 199, 214, 230 },
	decay = { 112, 128, 152 },
	bloom = 0.3,
	bloomSize = 22,
	bloomThreshold = 1.35,
	rays = 0.04,
	contrast = 0.06,
	saturation = 0.06,
	tint = { 255, 255, 255 },
	cloudCover = 0.5,
	cloudDensity = 0.5,
	cloudColor = { 255, 255, 255 },
	wind = 0.35,
	snow = 0,
	ash = 0,
	sand = 0,
	drizzle = 0,
	motes = 0.15,
	embers = 0,
	leaves = 0,
	spores = 0,
	water = { 12, 84, 92 }, -- the engine's own
	windSound = 0.35,
	cavernSound = 0,
}
Biomes.BASE = table.freeze(BASE)

type Entry = { title: string, mood: Mood, rich: Mood }

-- What the later hour does everywhere; RICH says what it does here.
local function later(mood: Mood): any
	local out: any = table.clone(mood)
	out.clock = 16.15 + (mood.clock - 15) * 0.4
	out.brightness = math.min(Biomes.LIMITS.rich.brightnessMost, mood.brightness * 1.12)
	for i, share in { 0.8, 0.86, 0.94 } do -- shade is lit by the sky: darker, and bluer
		out.ambient = if i == 1 then {} else out.ambient
		out.outdoor = if i == 1 then {} else out.outdoor
		out.ambient[i] = mood.ambient[i] * share
		out.outdoor[i] = mood.outdoor[i] * (share + 0.06)
	end
	out.diffuse = math.min(1, mood.diffuse + 0.1)
	out.specular = 1
	out.density = math.min(Biomes.LIMITS.densityMost, mood.density + 0.03)
	out.haze = mood.haze * 1.25
	out.glare = mood.glare + 0.1
	out.bloomSize = 16 -- tight: a core glows, not what stands round it
	out.rays = if mood.rays > 0 then 0.09 else 0
	out.contrast = mood.contrast + 0.05
	out.saturation = mood.saturation + 0.02
	return out
end

local RICH: { [string]: { [string]: any } } = {
	-- gold and amber: a late afternoon in the autumn woods
	Shrine = {
		shiftTop = { 255, 220, 166 },
		air = { 232, 212, 184 },
		decay = { 146, 116, 96 },
		tint = { 255, 251, 243 },
		motes = 0.45,
		leaves = 0.25,
	},
	Valley = {
		shiftTop = { 255, 216, 156 },
		air = { 234, 210, 176 },
		decay = { 146, 112, 88 },
		tint = { 255, 250, 241 },
		motes = 0.6,
		leaves = 0.4,
	},
	Vale = {
		shiftTop = { 255, 208, 142 },
		air = { 240, 210, 166 },
		decay = { 156, 116, 84 },
		tint = { 255, 249, 238 },
		motes = 0.7,
		leaves = 0.8,
	},
	-- slate and turquoise
	Mere = {
		shiftTop = { 222, 236, 236 },
		density = 0.27,
		haze = 1.9,
		air = { 180, 210, 214 },
		decay = { 78, 114, 126 },
		tint = { 246, 253, 255 },
		motes = 0.6,
		water = { 14, 66, 78 },
	},
	Cascades = {
		air = { 188, 220, 222 },
		decay = { 82, 122, 130 },
		motes = 0.7,
		water = { 16, 80, 84 },
	},
	-- nothing between the eye and the horizon
	Moor = {
		shiftTop = { 244, 244, 250 },
		density = 0.15,
		offset = 0.16,
		haze = 0.6,
		contrast = 0.12,
		leaves = 0.45,
	},
	Skybreak = { density = 0.12, offset = 0.18, haze = 0.45, contrast = 0.12 },
	Vista = { density = 0.17, offset = 0.16 },
	-- the glow of what still burns, under a dark sky
	Caldera = {
		brightness = 1.85,
		shiftTop = { 255, 182, 122 },
		density = 0.3,
		haze = 2.1,
		air = { 206, 138, 106 },
		decay = { 98, 54, 46 },
		contrast = 0.15,
		tint = { 255, 246, 236 },
		cloudColor = { 172, 134, 120 },
		embers = 0.6,
	},
	Flats = {
		brightness = 1.95,
		shiftTop = { 255, 194, 146 },
		haze = 1.9,
		air = { 198, 152, 138 },
		decay = { 98, 68, 74 },
		contrast = 0.15,
		embers = 0.55,
	},
	Colosseum = {
		shiftTop = { 255, 206, 150 },
		air = { 216, 190, 164 },
		decay = { 122, 92, 82 },
		contrast = 0.14,
	},
	Frost = { shiftTop = { 206, 224, 255 }, contrast = 0.13, water = { 24, 78, 104 } },
	Fen = { haze = 2.6, spores = 0.6, water = { 26, 52, 42 } },
	Dunes = { shiftTop = { 255, 206, 140 }, air = { 236, 200, 150 }, decay = { 160, 116, 82 } },
	-- a roof of leaves: dark under it, and the light that does come in stands in shafts
	Hollow = {
		ambient = { 58, 72, 78 },
		outdoor = { 88, 104, 106 },
		density = 0.3,
		rays = 0.12,
		contrast = 0.14,
		spores = 1,
	},
	Cavern = {
		clock = 16.15,
		ambient = { 46, 42, 70 },
		outdoor = { 46, 42, 70 },
		glare = 0,
		contrast = 0.15,
		spores = 0.4,
	},
}

local function biome(title: string, changes: { [string]: any }): Entry
	local mood: any = table.clone(BASE)
	for name, value in changes do
		assert(mood[name] ~= nil, "no such mood number: " .. name)
		mood[name] = value
	end
	return { title = title, mood = table.freeze(mood) } :: any
end

local LIST: { [string]: Entry } = {
	Shrine = biome("The Sunken Confluence", {
		shiftTop = { 255, 240, 210 },
		air = { 208, 214, 222 },
		contrast = 0.08,
		rays = 0.05,
	}),
	Valley = biome("Confluence Valley", {
		motes = 0.25,
		saturation = 0.09,
		shiftTop = { 255, 238, 204 },
		outdoor = { 118, 130, 152 }, -- shade a little bluer than the light, so the two are told apart
		contrast = 0.08,
		rays = 0.05,
	}),
	Vista = biome("The Far Ridges", { wind = 0.7, windSound = 0.7 }),
	Caldera = biome("Cinder Caldera", {
		brightness = 1.95,
		exposure = 0.08,
		ambient = { 104, 88, 92 },
		outdoor = { 136, 116, 116 },
		shiftTop = { 255, 206, 158 },
		density = 0.26,
		haze = 1.5,
		glare = 0.14,
		air = { 216, 172, 146 },
		decay = { 128, 84, 76 },
		bloom = 0.26,
		contrast = 0.1, -- black rock against what glows in it
		tint = { 255, 248, 240 },
		cloudCover = 0.62,
		cloudDensity = 0.7,
		cloudColor = { 206, 176, 162 },
		ash = 0.7,
		motes = 0,
	}),
	Cascades = biome("Spirit Cascades", {
		ambient = { 86, 106, 118 },
		outdoor = { 122, 144, 154 },
		density = 0.22,
		haze = 1,
		air = { 192, 222, 226 },
		decay = { 104, 142, 152 },
		saturation = 0.1,
		motes = 0.5,
		wind = 0.25,
	}),
	Skybreak = biome("Skybreak Cliffs", {
		brightness = 2.4,
		density = 0.14,
		offset = 0.12,
		haze = 0.5,
		air = { 202, 218, 242 },
		cloudCover = 0.6,
		wind = 0.9,
		windSound = 0.9,
	}),
	Colosseum = biome("Ashen Colosseum", {
		clock = 15.3,
		brightness = 2.1,
		ambient = { 98, 94, 102 },
		outdoor = { 134, 126, 130 },
		shiftTop = { 255, 226, 188 },
		density = 0.24,
		haze = 1.2,
		air = { 214, 200, 188 },
		decay = { 128, 112, 110 },
		contrast = 0.08,
		saturation = 0,
		ash = 0.3,
		motes = 0,
		wind = 0.4,
	}),
	Frost = biome("Frostveil Hollow", {
		clock = 14.6,
		brightness = 2.05,
		ambient = { 96, 112, 138 },
		outdoor = { 134, 152, 180 },
		shiftTop = { 214, 230, 255 },
		density = 0.3,
		haze = 1.7,
		glare = 0,
		air = { 214, 226, 242 },
		decay = { 142, 160, 188 },
		bloom = 0.22, -- snow is bright enough by itself
		bloomThreshold = 1.5,
		contrast = 0.08,
		saturation = -0.04,
		tint = { 244, 249, 255 },
		cloudCover = 0.72,
		cloudDensity = 0.7,
		snow = 1,
		motes = 0,
		wind = 0.55,
		windSound = 0.75,
	}),
	Fen = biome("Whispering Fen", {
		clock = 15.4,
		brightness = 1.7,
		exposure = 0.12,
		ambient = { 84, 98, 96 },
		outdoor = { 112, 128, 122 },
		density = 0.34,
		haze = 2.2,
		glare = 0,
		air = { 176, 192, 178 },
		decay = { 92, 112, 102 },
		saturation = 0,
		tint = { 248, 255, 246 },
		cloudCover = 0.78,
		cloudDensity = 0.8,
		cloudColor = { 208, 216, 210 },
		drizzle = 0.55,
		motes = 0.4,
		wind = 0.12,
		windSound = 0.18,
	}),
	Dunes = biome("The Amber Dunes", {
		brightness = 2.45,
		ambient = { 106, 98, 96 },
		outdoor = { 150, 138, 124 },
		shiftTop = { 255, 224, 168 },
		density = 0.24,
		haze = 1.4,
		glare = 0.1,
		air = { 232, 206, 168 },
		decay = { 158, 126, 98 },
		bloom = 0.24,
		bloomThreshold = 1.45,
		contrast = 0.08,
		tint = { 255, 250, 240 },
		cloudCover = 0.22,
		sand = 0.8,
		motes = 0,
		wind = 0.7,
		windSound = 0.7,
	}),
	Hollow = biome("Hollowroot Deep", {
		brightness = 1.85,
		exposure = 0.1,
		ambient = { 82, 94, 104 },
		outdoor = { 104, 120, 120 },
		density = 0.27,
		haze = 1.4,
		glare = 0,
		air = { 170, 194, 186 },
		decay = { 78, 104, 104 },
		saturation = 0.08,
		contrast = 0.09,
		rays = 0.06, -- what light there is comes down in shafts
		motes = 0.9,
		wind = 0.15,
		windSound = 0.2,
	}),
	Moor = biome("Galewatch Moor", {
		clock = 14.8,
		brightness = 2.2,
		ambient = { 92, 100, 120 },
		outdoor = { 128, 138, 158 },
		density = 0.2,
		offset = 0.1,
		haze = 0.9,
		air = { 206, 216, 236 },
		decay = { 118, 130, 160 },
		saturation = 0.05,
		contrast = 0.08,
		cloudCover = 0.7,
		cloudDensity = 0.6,
		motes = 0.1,
		leaves = 0.3,
		wind = 1,
		windSound = 1,
	}),
	Mere = biome("Mirrormere", {
		clock = 15.3,
		ambient = { 90, 106, 118 },
		outdoor = { 126, 146, 156 },
		shiftTop = { 255, 236, 214 },
		density = 0.2,
		haze = 1.1,
		air = { 204, 224, 228 },
		decay = { 122, 146, 158 },
		saturation = 0.1,
		cloudCover = 0.4,
		motes = 0.45,
		wind = 0.12,
		windSound = 0.15,
	}),
	Vale = biome("Lantern Vale", {
		clock = 15.5,
		brightness = 2.3,
		ambient = { 104, 98, 96 },
		outdoor = { 144, 134, 126 },
		shiftTop = { 255, 220, 166 },
		density = 0.2,
		haze = 1.1,
		glare = 0.08,
		air = { 230, 212, 184 },
		decay = { 150, 130, 112 },
		saturation = 0.1,
		tint = { 255, 252, 244 },
		cloudCover = 0.35,
		motes = 0.35,
		leaves = 0.6,
		wind = 0.25,
		windSound = 0.25,
	}),
	Flats = biome("The Glass Flats", {
		brightness = 2.05,
		exposure = 0.08,
		ambient = { 98, 92, 104 },
		outdoor = { 134, 124, 136 },
		shiftTop = { 255, 214, 180 },
		density = 0.24,
		haze = 1.3,
		glare = 0.08,
		air = { 206, 182, 174 },
		decay = { 120, 96, 102 },
		bloom = 0.24,
		bloomThreshold = 1.4,
		contrast = 0.08,
		saturation = 0,
		cloudCover = 0.6,
		cloudDensity = 0.65,
		cloudColor = { 214, 196, 192 },
		ash = 0.35,
		motes = 0,
		embers = 0.25,
		wind = 0.45,
	}),
	Cavern = biome("Heart of the Hollow", {
		brightness = 0.9,
		exposure = 0.18,
		ambient = { 70, 66, 98 },
		outdoor = { 70, 66, 98 },
		diffuse = 0.4,
		specular = 0.5,
		density = 0.3,
		haze = 0.6,
		glare = 0,
		air = { 118, 108, 158 },
		decay = { 58, 50, 88 },
		rays = 0,
		contrast = 0.1,
		motes = 0,
		wind = 0,
		windSound = 0,
		cavernSound = 1,
	}),
}
for name, entry in LIST do
	local rich = later(entry.mood)
	for key, value in RICH[name] do
		assert(rich[key] ~= nil, "no such mood number: " .. key)
		rich[key] = value
	end
	entry.rich = table.freeze(rich)
	table.freeze(entry)
end
Biomes.LIST = table.freeze(LIST)

function Biomes.get(name: string): Entry
	return LIST[name] or LIST.Valley
end

local function approach(from: any, to: any, t: number): any
	if type(from) == "number" then
		return from + (to - from) * t
	end
	local out = table.create(#from)
	for i, value in from do
		out[i] = value + (to[i] - value) * t
	end
	return out
end

-- `t` of the way from one mood to another, every number alike.
function Biomes.blend(from: Mood, to: Mood, t: number): Mood
	local amount = math.clamp(t, 0, 1)
	local out: any = {}
	for name, value in from :: any do
		out[name] = approach(value, (to :: any)[name], amount)
	end
	return out
end

-- An eased clock for a blend: starts and ends without a corner.
function Biomes.ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

return table.freeze(Biomes)
