--!strict
--[[
	What each class's Awakening sounds like, as data. Two moments, each a cue of Audio/SfxConfig: the onset, on the key
	press itself, and the release, when the power lets go (Shared/UltRules). A score is a few of the reported recordings at
	once and one after another, each always the same take of its family, bent in pitch, swelled, cut and coloured until the
	four have nothing in common:

	  Inferno  low and heavy: a roar that sinks, the ground dropping under it, molten breath climbing to the release
	  Volt     no bottom at all: a stutter of short cracks over a buzz that trembles, over in a moment
	  Rime     hushed: single chimes far apart in a large cold room, a swell under them; at the release the ice breaks
	  Dawn     a major chord that opens note by note over a warm hum, and at the release all of it at once

	Pure. Audio/SfxController plays them wherever the cue is asked for. A cue that gets a sound of its own (its slot in
	Config/AssetManifest) plays that and needs no score.
]]

export type Layer = {
	from: string, -- a family of SfxConfig.RECORDINGS
	take: number, -- which of it: never another, so that it can be loaded ahead and is the same every time
	waitMs: number?, -- after the cue
	pitch: number,
	to: number?, -- where the pitch has gone by the end
	volume: number, -- of the cue's own
	swellMs: number?, -- how long it takes to come in; none: it strikes
	holdMs: number?,
	decayMs: number, -- how long it takes to go
	loop: boolean?, -- goes round for as long as it is held
	buzz: number?, -- trembles so many times a second
	grit: number?, -- 0..1
}
export type Score = {
	low: number, -- decibels, on the whole of it
	mid: number,
	high: number,
	room: { seconds: number, wet: number }?, -- the echo it stands in
	layers: { Layer },
}

local AwakeningScore = {}

local SCORES: { [string]: Score } = {
	-- Inferno Brawler
	AwakeningActivate = {
		low = 6,
		mid = 0,
		high = -12,
		layers = {
			{ from = "Landing", take = 1, pitch = 0.52, to = 0.42, volume = 1, decayMs = 1500 },
			{
				from = "Roar",
				take = 1,
				pitch = 0.76,
				to = 0.6,
				volume = 0.9,
				holdMs = 1400,
				decayMs = 1000,
			},
			{
				from = "Breath",
				take = 1,
				waitMs = 500,
				pitch = 0.45,
				to = 0.8,
				volume = 0.6,
				swellMs = 900,
				holdMs = 1500,
				decayMs = 700,
				loop = true,
			},
		},
	},
	UltRumble = {
		low = 7,
		mid = -1,
		high = -10,
		layers = {
			{ from = "Landing", take = 2, pitch = 0.44, to = 0.36, volume = 1, decayMs = 2200 },
			{
				from = "Roar",
				take = 2,
				pitch = 0.62,
				to = 0.5,
				volume = 0.95,
				holdMs = 2200,
				decayMs = 1700,
			},
			{
				from = "Breath",
				take = 2,
				pitch = 0.4,
				volume = 0.7,
				swellMs = 240,
				holdMs = 3800,
				decayMs = 1900,
				loop = true,
			},
		},
	},
	-- Volt Herald
	VoltAwaken = {
		low = -22,
		mid = 2,
		high = 6,
		layers = {
			{ from = "Clang", take = 1, pitch = 2.6, volume = 0.9, decayMs = 90 },
			{
				from = "Hum",
				take = 1,
				pitch = 2.9,
				volume = 0.55,
				holdMs = 800,
				decayMs = 220,
				loop = true,
				buzz = 19,
				grit = 0.6,
			},
			{ from = "Clang", take = 2, waitMs = 70, pitch = 3.2, volume = 0.6, decayMs = 60 },
			{ from = "Clang", take = 1, waitMs = 150, pitch = 2.2, volume = 0.8, decayMs = 80 },
			{ from = "Clang", take = 3, waitMs = 360, pitch = 2.9, volume = 0.6, decayMs = 60 },
			{ from = "Clang", take = 2, waitMs = 430, pitch = 2.4, volume = 0.7, decayMs = 110 },
			{ from = "Clang", take = 3, waitMs = 900, pitch = 3.4, volume = 0.7, decayMs = 160 },
		},
	},
	VoltUlt = {
		low = -10,
		mid = 3,
		high = 6,
		layers = {
			{ from = "Landing", take = 3, pitch = 2.1, to = 1.5, volume = 1, decayMs = 420 },
			{ from = "Clang", take = 1, pitch = 1.9, volume = 0.9, decayMs = 160 },
			{
				from = "Hum",
				take = 1,
				pitch = 3.3,
				to = 2.4,
				volume = 0.55,
				holdMs = 1700,
				decayMs = 500,
				loop = true,
				buzz = 20,
				grit = 0.7,
			},
			{ from = "Clang", take = 2, waitMs = 110, pitch = 3, volume = 0.7, decayMs = 70 },
			{ from = "Clang", take = 3, waitMs = 280, pitch = 2.3, volume = 0.8, decayMs = 90 },
			{ from = "Clang", take = 2, waitMs = 620, pitch = 2.7, volume = 0.6, decayMs = 80 },
			{ from = "Clang", take = 1, waitMs = 1080, pitch = 3.1, volume = 0.6, decayMs = 120 },
		},
	},
	-- Rime Warden
	RimeAwaken = {
		low = -20,
		mid = -4,
		high = 1,
		room = { seconds = 4, wet = -3 },
		layers = {
			{ from = "Clang", take = 4, pitch = 1.68, volume = 0.45, decayMs = 1500 },
			{
				from = "Hum",
				take = 2,
				pitch = 1.8,
				to = 2,
				volume = 0.5,
				swellMs = 1500,
				holdMs = 1100,
				decayMs = 900,
				loop = true,
			},
			{ from = "Clang", take = 5, waitMs = 640, pitch = 2.1, volume = 0.3, decayMs = 1300 },
			{ from = "Clang", take = 4, waitMs = 1500, pitch = 1.4, volume = 0.3, decayMs = 1500 },
			{ from = "Clang", take = 5, waitMs = 2500, pitch = 2.5, volume = 0.24, decayMs = 900 },
		},
	},
	RimeUlt = {
		low = -12,
		mid = -1,
		high = 3,
		room = { seconds = 5, wet = -2 },
		layers = {
			{ from = "Clang", take = 6, pitch = 0.85, volume = 0.9, decayMs = 1900 },
			{ from = "Brace", take = 2, pitch = 1.8, volume = 0.8, decayMs = 380 },
			{ from = "Clang", take = 4, waitMs = 90, pitch = 2.1, volume = 0.5, decayMs = 700 },
			{ from = "Clang", take = 5, waitMs = 190, pitch = 2.6, volume = 0.45, decayMs = 600 },
			{ from = "Clang", take = 4, waitMs = 330, pitch = 1.6, volume = 0.4, decayMs = 900 },
			{
				from = "Hum",
				take = 2,
				waitMs = 200,
				pitch = 1.5,
				volume = 0.55,
				swellMs = 700,
				holdMs = 2800,
				decayMs = 1900,
				loop = true,
			},
		},
	},
	-- Dawn Templar: 4, 5, 6 and 8 to one another, a major chord
	DawnAwaken = {
		low = 2,
		mid = 3,
		high = -5,
		room = { seconds = 3, wet = -6 },
		layers = {
			{
				from = "Hum",
				take = 3,
				pitch = 0.6,
				volume = 0.8,
				holdMs = 2500,
				decayMs = 1000,
				loop = true,
			},
			{
				from = "Hum",
				take = 3,
				waitMs = 350,
				pitch = 0.75,
				volume = 0.65,
				swellMs = 500,
				holdMs = 1700,
				decayMs = 1000,
				loop = true,
			},
			{
				from = "Hum",
				take = 3,
				waitMs = 900,
				pitch = 0.9,
				volume = 0.6,
				swellMs = 500,
				holdMs = 1300,
				decayMs = 1000,
				loop = true,
			},
		},
	},
	DawnUlt = {
		low = 3,
		mid = 3,
		high = -3,
		room = { seconds = 4, wet = -5 },
		layers = {
			{
				from = "Hum",
				take = 3,
				pitch = 0.6,
				volume = 0.9,
				holdMs = 3600,
				decayMs = 2400,
				loop = true,
			},
			{
				from = "Hum",
				take = 3,
				pitch = 0.75,
				volume = 0.75,
				swellMs = 120,
				holdMs = 3400,
				decayMs = 2400,
				loop = true,
			},
			{
				from = "Hum",
				take = 3,
				pitch = 0.9,
				volume = 0.75,
				swellMs = 240,
				holdMs = 3200,
				decayMs = 2400,
				loop = true,
			},
			{
				from = "Hum",
				take = 3,
				pitch = 1.2,
				volume = 0.55,
				swellMs = 480,
				holdMs = 2800,
				decayMs = 2400,
				loop = true,
			},
			{
				from = "Wind",
				take = 1,
				pitch = 0.8,
				volume = 0.4,
				swellMs = 300,
				holdMs = 500,
				decayMs = 1500,
			},
		},
	},
}
AwakeningScore.OF = table.freeze(SCORES)

-- When a layer is over, in ms after the cue; and the whole of it.
function AwakeningScore.ends(layer: Layer): number
	return (layer.waitMs or 0) + (layer.swellMs or 0) + (layer.holdMs or 0) + layer.decayMs
end

function AwakeningScore.length(score: Score): number
	local last = 0
	for _, layer in score.layers do
		last = math.max(last, AwakeningScore.ends(layer))
	end
	return last
end

return table.freeze(AwakeningScore)
