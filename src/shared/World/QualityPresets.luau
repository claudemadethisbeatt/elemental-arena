--!strict
--[[
	The four graphics presets and the frame-rate guard. Pure: numbers and decisions only.
	Budgets are ceilings that pools and culling loops read each time, so changing preset takes effect at once.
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
}

export type Guard = { low: number, high: number, level: number, relief: number }

local QualityPresets = {}

QualityPresets.ORDER = table.freeze({ "Low", "Medium", "High", "Ultra" })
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

function QualityPresets.after(name: string): string
	local index = QualityPresets.indexOf(name)
	return QualityPresets.ORDER[index % #QualityPresets.ORDER + 1]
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

return table.freeze(QualityPresets)
