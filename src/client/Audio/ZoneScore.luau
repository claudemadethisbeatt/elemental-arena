--!strict
--[[
	The two seconds one hears on walking into another land: a swell of its wind, a note of its water, its ground. Scores
	like the Awakenings' (Audio/AwakeningScore), made of the same reported recordings and far quieter.
]]

local AwakeningScore = require("./AwakeningScore")

local ZoneScore = {}

local SCORES: { [string]: AwakeningScore.Score } = {
	-- warm wind over grass and stone
	ZoneWarm = {
		low = 2,
		mid = 0,
		high = -8,
		layers = {
			{
				from = "Wind",
				take = 1,
				pitch = 0.78,
				to = 0.9,
				volume = 0.8,
				swellMs = 700,
				holdMs = 200,
				decayMs = 1100,
			},
			{
				from = "Hum",
				take = 4,
				pitch = 0.75,
				volume = 0.35,
				swellMs = 600,
				holdMs = 300,
				decayMs = 1000,
			},
		},
	},
	-- one drop, and its echo over water
	ZoneWater = {
		low = -14,
		mid = 0,
		high = 0,
		room = { seconds = 3, wet = -3 },
		layers = {
			{ from = "Clang", take = 2, pitch = 1.32, volume = 0.5, decayMs = 1200 },
			{ from = "Clang", take = 2, waitMs = 420, pitch = 1.76, volume = 0.3, decayMs = 1100 },
			{
				from = "Breath",
				take = 1,
				pitch = 1.7,
				volume = 0.25,
				swellMs = 500,
				holdMs = 200,
				decayMs = 1000,
			},
		},
	},
	-- basalt, a long way down
	ZoneEmber = {
		low = 6,
		mid = -2,
		high = -16,
		layers = {
			{ from = "Landing", take = 4, pitch = 0.42, to = 0.36, volume = 0.8, decayMs = 1900 },
			{
				from = "Breath",
				take = 2,
				pitch = 0.5,
				volume = 0.5,
				swellMs = 500,
				holdMs = 400,
				decayMs = 1000,
			},
		},
	},
	-- frost catching the light
	ZoneFrost = {
		low = -20,
		mid = -3,
		high = 2,
		room = { seconds = 3.5, wet = -2 },
		layers = {
			{ from = "Clang", take = 4, pitch = 2.2, volume = 0.35, decayMs = 700 },
			{ from = "Clang", take = 5, waitMs = 160, pitch = 2.6, volume = 0.28, decayMs = 700 },
			{ from = "Clang", take = 4, waitMs = 380, pitch = 2.95, volume = 0.22, decayMs = 800 },
			{
				from = "Wind",
				take = 2,
				pitch = 1.5,
				volume = 0.3,
				swellMs = 500,
				holdMs = 200,
				decayMs = 900,
			},
		},
	},
	-- roots, water in the dark
	ZoneDeep = {
		low = 4,
		mid = 0,
		high = -14,
		room = { seconds = 4, wet = -4 },
		layers = {
			{
				from = "Hum",
				take = 6,
				pitch = 0.5,
				volume = 0.8,
				swellMs = 450,
				holdMs = 400,
				decayMs = 1200,
			},
			{ from = "Clang", take = 6, waitMs = 520, pitch = 0.72, volume = 0.25, decayMs = 1300 },
		},
	},
	-- height
	ZoneHigh = {
		low = -8,
		mid = 0,
		high = -3,
		layers = {
			{
				from = "Wind",
				take = 2,
				pitch = 1.05,
				to = 1.3,
				volume = 0.9,
				swellMs = 450,
				holdMs = 250,
				decayMs = 1200,
			},
			{
				from = "Wind",
				take = 1,
				waitMs = 300,
				pitch = 1.6,
				volume = 0.3,
				swellMs = 300,
				decayMs = 1100,
			},
		},
	},
	-- glass, singing
	ZoneGlass = {
		low = -16,
		mid = 0,
		high = -2,
		room = { seconds = 3, wet = -4 },
		layers = {
			{
				from = "Hum",
				take = 7,
				pitch = 1.5,
				to = 1.62,
				volume = 0.6,
				swellMs = 600,
				holdMs = 300,
				decayMs = 1000,
			},
			{ from = "Clang", take = 3, waitMs = 250, pitch = 1.9, volume = 0.2, decayMs = 1200 },
		},
	},
}
ZoneScore.OF = table.freeze(SCORES)

return table.freeze(ZoneScore)
