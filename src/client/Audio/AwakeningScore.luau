--!strict
--[[
	What each class's Awakening sounds like, as data. Two moments, each a cue of Audio/SfxConfig: the onset, on the key
	press itself, and the release, when the power lets go (Shared/UltRules). A score is three or four of the reported
	recordings, each always the same take of its family:

	  Inferno  low and heavy: a roar that sinks, the ground dropping under it, molten breath climbing to the release
	  Volt     dry and bright: three cracks over a buzz that trembles, over in a moment
	  Rime     a chime in a small cold room, a swell under it, one more chime; at the release the ice breaks
	  Dawn     one warm hum that rises, air around it, a bell; at the release it opens over a soft blow

	What keeps them full (tests/SfxPools.spec holds them to it). One recording is in a score once: against a shifted or
	delayed copy of itself it cancels parts of itself, and that is the hollow sound of a pipe. Blows fall together or at
	least 120 ms apart, for between those the ear hears one blow and its echo. One layer strikes in the first frame and
	leads; the others stay under it, and what is meant to last comes in as the strike goes. The pitch stays within an
	octave or so of the recording and the colour within a few decibels, so nothing is only boom or only hiss. Only the ice
	has a room, a small one, well under the sound itself. And the onset is over before the release begins.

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
		low = 3,
		mid = 0,
		high = -4,
		layers = {
			{ from = "Landing", take = 1, pitch = 0.7, to = 0.62, volume = 0.9, decayMs = 900 },
			{
				from = "Roar",
				take = 1,
				pitch = 0.9,
				to = 0.8,
				volume = 0.8,
				holdMs = 900,
				decayMs = 900,
			},
			{
				from = "Breath",
				take = 1,
				waitMs = 900,
				pitch = 0.7,
				to = 0.95,
				volume = 0.45,
				swellMs = 600,
				holdMs = 1100,
				decayMs = 500,
				loop = true,
			},
		},
	},
	UltRumble = {
		low = 4,
		mid = 0,
		high = -4,
		layers = {
			{ from = "Landing", take = 2, pitch = 0.68, to = 0.6, volume = 1, decayMs = 1100 },
			{
				from = "Roar",
				take = 2,
				pitch = 0.8,
				to = 0.7,
				volume = 0.8,
				holdMs = 1500,
				decayMs = 1300,
			},
			{
				from = "Breath",
				take = 2,
				waitMs = 700,
				pitch = 0.62,
				volume = 0.45,
				swellMs = 500,
				holdMs = 2000,
				decayMs = 1400,
				loop = true,
			},
		},
	},
	-- Volt Herald
	VoltAwaken = {
		low = -6,
		mid = 1,
		high = 4,
		layers = {
			{ from = "Clang", take = 1, pitch = 2, volume = 0.9, decayMs = 220 },
			{
				from = "Hum",
				take = 1,
				pitch = 1.9,
				volume = 0.45,
				swellMs = 60,
				holdMs = 700,
				decayMs = 260,
				loop = true,
				buzz = 16,
				grit = 0.35,
			},
			{ from = "Clang", take = 3, waitMs = 260, pitch = 2.3, volume = 0.6, decayMs = 200 },
			{ from = "Clang", take = 2, waitMs = 560, pitch = 2.5, volume = 0.5, decayMs = 240 },
		},
	},
	VoltUlt = {
		low = -5,
		mid = 1,
		high = 5,
		layers = {
			{ from = "Landing", take = 3, pitch = 1.35, to = 1.1, volume = 1, decayMs = 700 },
			{ from = "Clang", take = 1, waitMs = 160, pitch = 1.8, volume = 0.6, decayMs = 260 },
			{
				from = "Hum",
				take = 1,
				pitch = 2.2,
				to = 1.7,
				volume = 0.45,
				swellMs = 80,
				holdMs = 1300,
				decayMs = 500,
				loop = true,
				buzz = 16,
				grit = 0.4,
			},
			{ from = "Clang", take = 3, waitMs = 480, pitch = 2.2, volume = 0.5, decayMs = 280 },
		},
	},
	-- Rime Warden
	RimeAwaken = {
		low = -8,
		mid = 0,
		high = 1,
		room = { seconds = 1.4, wet = -12 },
		layers = {
			{ from = "Clang", take = 4, pitch = 1.5, volume = 0.75, decayMs = 1100 },
			{
				from = "Hum",
				take = 2,
				pitch = 1.3,
				to = 1.45,
				volume = 0.5,
				swellMs = 900,
				holdMs = 1100,
				decayMs = 900,
				loop = true,
			},
			{ from = "Clang", take = 5, waitMs = 1400, pitch = 1.9, volume = 0.35, decayMs = 900 },
		},
	},
	RimeUlt = {
		low = -4,
		mid = 0,
		high = 2,
		room = { seconds = 1.6, wet = -12 },
		layers = {
			{ from = "Brace", take = 2, pitch = 1.4, volume = 0.9, decayMs = 450 },
			{ from = "Clang", take = 6, pitch = 1, volume = 0.75, decayMs = 1300 },
			{ from = "Clang", take = 5, waitMs = 320, pitch = 1.8, volume = 0.4, decayMs = 700 },
			{
				from = "Hum",
				take = 2,
				waitMs = 600,
				pitch = 1.3,
				volume = 0.5,
				swellMs = 500,
				holdMs = 1900,
				decayMs = 1400,
				loop = true,
			},
		},
	},
	-- Dawn Templar
	DawnAwaken = {
		low = -1,
		mid = 1,
		high = 1,
		layers = {
			{
				from = "Hum",
				take = 3,
				pitch = 0.9,
				to = 1,
				volume = 0.85,
				holdMs = 1900,
				decayMs = 1100,
				loop = true,
			},
			{
				from = "Wind",
				take = 1,
				waitMs = 500,
				pitch = 0.9,
				volume = 0.35,
				swellMs = 600,
				holdMs = 400,
				decayMs = 900,
			},
			{ from = "Clang", take = 2, waitMs = 1700, pitch = 1.1, volume = 0.3, decayMs = 1100 },
		},
	},
	DawnUlt = {
		low = 0,
		mid = 1,
		high = 1,
		layers = {
			{ from = "Landing", take = 5, pitch = 0.95, volume = 0.75, decayMs = 800 },
			{
				from = "Hum",
				take = 3,
				pitch = 1,
				volume = 0.85,
				holdMs = 2600,
				decayMs = 1800,
				loop = true,
			},
			{ from = "Clang", take = 2, waitMs = 240, pitch = 1.25, volume = 0.35, decayMs = 1300 },
			{
				from = "Wind",
				take = 1,
				waitMs = 900,
				pitch = 0.85,
				volume = 0.35,
				swellMs = 400,
				holdMs = 500,
				decayMs = 1200,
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
