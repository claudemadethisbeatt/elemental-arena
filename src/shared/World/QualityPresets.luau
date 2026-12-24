--!strict
--[[
	The graphics presets and the frame-rate guard. Pure: numbers and decisions only.
	Budgets are ceilings that pools and culling loops read each time, so changing preset takes effect at once.

	The last one, SHOWCASE, is another thing than the rest: it is for looking at, asks for a strong desktop graphics card,
	and is only ever chosen by a player who went through Shared/QualityGate. Nothing picks it for anybody, and the guard
	does not take it away: when it is too much the game offers the way back (`stallStep`, `frozen`).
]]

export type Preset = {
	name: string,
	-- lighting
	globalShadows: boolean,
	shadowSoftness: number,
	depthOfField: number, -- 0 off, 1 as the mood defines it
	sunRays: number,
	bloom: number,
	atmosphere: number, -- multiplier on haze and glare
	cloudCover: number,
	-- budgets
	detailDistance: number, -- small trim further away than this is not drawn
	swayDistance: number,
	lightDistance: number,
	emitterDistance: number,
	maxScars: number,
	maxDebris: number,
	emitterRate: number,
	ambientParticles: boolean,
	trails: boolean, -- double jump streaks
	rim: number, -- fighters lit from behind; 0 also stills the runes
	water: number, -- how much of the sky lies on it, 0..1
	deepWeather: boolean, -- a second, further layer of what drifts
	cinema: number, -- 0..1, how far the light goes from a biome's plain mood to its rich one (Shared/World/Biomes)
	-- what is laid over the baked valley round the camera, in parts
	coverParts: number, -- clover, ferns, flowers, leaves and pebbles on the ground
	coverDistance: number,
	leafParts: number, -- single leaves on the crowns near by
	shoreRings: number, -- ripples and foam on still water
	-- effects
	layers: number, -- 0..3, how many stages an ability's effect has beside its own shapes (Vfx/Layers)
	effectParts: number, -- parts for every short shape (Vfx/FxParts)
	effectBeams: number, -- ribbons, halos of lightning
	combatLights: number, -- light thrown on stone and trees by what fighters do
	lightShadows: boolean, -- and shadows from the strongest of it
	cracks: number, -- sets of glowing fissures
	scarTime: number, -- how much longer than Timings.scarMs a mark stays
}

export type Guard = { low: number, high: number, level: number, relief: number }

local QualityPresets = {}

QualityPresets.SHOWCASE = "100% computer"
QualityPresets.ORDER = table.freeze({ "Low", "Medium", "High", "Ultra", QualityPresets.SHOWCASE })
QualityPresets.DEFAULT = "High"

local PRESETS: { [string]: Preset } = {
	Low = {
		name = "Low",
		globalShadows = false,
		shadowSoftness = 0.5,
		depthOfField = 0,
		sunRays = 0,
		bloom = 0.35,
		atmosphere = 0.55,
		cloudCover = 0.25,
		detailDistance = 120,
		swayDistance = 60,
		lightDistance = 70,
		emitterDistance = 80,
		maxScars = 6,
		maxDebris = 12,
		emitterRate = 0.25,
		ambientParticles = false,
		trails = false,
		rim = 0,
		water = 0.15,
		deepWeather = false,
		cinema = 0,
		coverParts = 0,
		coverDistance = 0,
		leafParts = 0,
		shoreRings = 0,
		layers = 0,
		effectParts = 77,
		effectBeams = 0,
		combatLights = 0,
		lightShadows = false,
		cracks = 8,
		scarTime = 1,
	},
	Medium = {
		name = "Medium",
		globalShadows = true,
		shadowSoftness = 0.35,
		depthOfField = 0,
		sunRays = 0.5,
		bloom = 0.7,
		atmosphere = 0.8,
		cloudCover = 0.45,
		detailDistance = 220,
		swayDistance = 120,
		lightDistance = 130,
		emitterDistance = 150,
		maxScars = 14,
		maxDebris = 28,
		emitterRate = 0.6,
		ambientParticles = true,
		trails = true,
		rim = 1,
		water = 0.4,
		deepWeather = false,
		cinema = 0,
		coverParts = 280,
		coverDistance = 50,
		leafParts = 0,
		shoreRings = 0,
		layers = 1,
		effectParts = 132,
		effectBeams = 0,
		combatLights = 2,
		lightShadows = false,
		cracks = 8,
		scarTime = 1,
	},
	High = {
		name = "High",
		globalShadows = true,
		shadowSoftness = 0.2,
		depthOfField = 0.6,
		sunRays = 1,
		bloom = 1,
		atmosphere = 1,
		cloudCover = 0.6,
		detailDistance = 420,
		swayDistance = 200,
		lightDistance = 220,
		emitterDistance = 260,
		maxScars = 24,
		maxDebris = 48,
		emitterRate = 1,
		ambientParticles = true,
		trails = true,
		rim = 2,
		water = 0.7,
		deepWeather = true,
		cinema = 0,
		coverParts = 760,
		coverDistance = 72,
		leafParts = 420,
		shoreRings = 10,
		layers = 1,
		effectParts = 220,
		effectBeams = 16,
		combatLights = 4,
		lightShadows = false,
		cracks = 8,
		scarTime = 1,
	},
	Ultra = {
		name = "Ultra",
		globalShadows = true,
		shadowSoftness = 0.15,
		depthOfField = 1,
		sunRays = 1.2,
		bloom = 1.1,
		atmosphere = 1.2,
		cloudCover = 0.65,
		detailDistance = 900,
		swayDistance = 320,
		lightDistance = 340,
		emitterDistance = 420,
		maxScars = 40,
		maxDebris = 80,
		emitterRate = 1.45,
		ambientParticles = true,
		trails = true,
		rim = 3,
		water = 1,
		deepWeather = true,
		cinema = 0.35,
		coverParts = 1900,
		coverDistance = 104,
		leafParts = 1700,
		shoreRings = 20,
		layers = 2,
		effectParts = 260,
		effectBeams = 32,
		combatLights = 6,
		lightShadows = false,
		cracks = 10,
		scarTime = 1.2,
	},
	[QualityPresets.SHOWCASE] = {
		name = QualityPresets.SHOWCASE,
		globalShadows = true,
		shadowSoftness = 0.12,
		depthOfField = 2,
		sunRays = 1.6,
		bloom = 1.15,
		atmosphere = 1.3,
		cloudCover = 0.8,
		detailDistance = 2400, -- the whole valley
		swayDistance = 460,
		lightDistance = 640,
		emitterDistance = 760,
		maxScars = 90,
		maxDebris = 200,
		emitterRate = 2.1,
		ambientParticles = true,
		trails = true,
		rim = 6,
		water = 1.1,
		deepWeather = true,
		cinema = 1,
		coverParts = 6500,
		coverDistance = 152,
		leafParts = 4800,
		shoreRings = 46,
		layers = 3,
		effectParts = 560,
		effectBeams = 90,
		combatLights = 14,
		lightShadows = true,
		cracks = 20,
		scarTime = 1.9,
	},
}
for _, preset in PRESETS do
	table.freeze(preset)
end
QualityPresets.PRESETS = table.freeze(PRESETS)

function QualityPresets.indexOf(name: string): number
	return table.find(QualityPresets.ORDER, name) or 3
end

function QualityPresets.get(name: string): Preset
	return PRESETS[name] or PRESETS[QualityPresets.DEFAULT]
end

-- The guard looks at one averaged frame rate per second. Slow seconds in a row first thin what is only decoration
-- (`relief`: after two, and again after four), and only at six step the preset down. Thirty comfortable ones give one step
-- back, the preset before the decoration, never above what the player chose. Slow to rise on purpose, so it cannot flicker.
QualityPresets.GUARD_LOW_FPS = 42
QualityPresets.GUARD_HIGH_FPS = 57
QualityPresets.GUARD_LOW_SECONDS = 6
QualityPresets.RELIEF_SECONDS = 2
QualityPresets.RELIEF_MOST = 2
QualityPresets.GUARD_HIGH_SECONDS = 30

function QualityPresets.newGuard(chosen: string): Guard
	return { low = 0, high = 0, level = QualityPresets.indexOf(chosen), relief = 0 }
end

-- Feed one second of measured fps; returns the preset the guard wants now. Mutates `guard`.
function QualityPresets.guardStep(guard: Guard, fps: number, chosen: string): string
	if chosen == QualityPresets.SHOWCASE then
		return chosen -- asked for three times over: it is the player's to leave
	end
	local ceiling = QualityPresets.indexOf(chosen)
	guard.level = math.min(guard.level, ceiling)
	if fps < QualityPresets.GUARD_LOW_FPS then
		guard.low += 1
		guard.high = 0
	elseif fps >= QualityPresets.GUARD_HIGH_FPS then
		guard.high += 1
		guard.low = 0
	else
		guard.low = 0
		guard.high = 0
	end
	if guard.low > 0 and guard.low % QualityPresets.RELIEF_SECONDS == 0 then
		guard.relief = math.min(QualityPresets.RELIEF_MOST, guard.relief + 1)
	end
	if guard.low >= QualityPresets.GUARD_LOW_SECONDS and guard.level > 1 then
		guard.level -= 1
		guard.low = 0
	elseif guard.high >= QualityPresets.GUARD_HIGH_SECONDS and guard.level < ceiling then
		guard.level += 1
		guard.high = 0
	elseif guard.high >= QualityPresets.GUARD_HIGH_SECONDS and guard.relief > 0 then
		guard.relief -= 1
		guard.high = 0
	end
	return QualityPresets.ORDER[guard.level]
end

-- The showcase is never taken away because it is slow, but nobody should have to look for the way out at five frames a
-- second. `stallStep` is fed one second of fps and says when to offer it: after STALL_SECONDS bad ones in a row, and not
-- again for STALL_QUIET.
QualityPresets.STALL_FPS = 24
QualityPresets.STALL_SECONDS = 6
QualityPresets.STALL_QUIET = 120

export type Stall = { bad: number, quiet: number }

function QualityPresets.newStall(): Stall
	return { bad = 0, quiet = 0 }
end

function QualityPresets.stallStep(stall: Stall, fps: number): boolean
	stall.quiet = math.max(0, stall.quiet - 1)
	stall.bad = if fps < QualityPresets.STALL_FPS then stall.bad + 1 else 0
	if stall.bad < QualityPresets.STALL_SECONDS or stall.quiet > 0 then
		return false
	end
	stall.bad, stall.quiet = 0, QualityPresets.STALL_QUIET
	return true
end

-- Its first TRIAL_SECONDS: a client that drew next to nothing in all of them cannot press a button either, and goes back.
QualityPresets.TRIAL_SECONDS = 15
QualityPresets.FROZEN_FPS = 6

function QualityPresets.frozen(frames: number, seconds: number): boolean
	return seconds >= QualityPresets.TRIAL_SECONDS and frames / seconds < QualityPresets.FROZEN_FPS
end

return table.freeze(QualityPresets)
