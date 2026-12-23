--!strict
--[[
	How the music answers the game, pure. Three layers that are always in step (explore, combat, sudden) and a drum that the
	game itself beats, slower or faster and fuller with the fight. `intensity` climbs in about a second and falls over
	several, so one blow is not a battle and a pause in one is not peace.

	Every biome tunes the layers a little, in semitones, so the same music sounds of its place.
]]

export type Facts = {
	heat: number, -- of the exchange, 0..1 (Audio/MixerModel)
	inCombat: boolean,
	inDuel: boolean,
	sudden: boolean,
	hype: number, -- of the crowd, 0..1
	lowHealth: boolean,
}
export type Layers = { explore: number, combat: number, sudden: number }

local MusicModel = {}

local RISE, FALL = 1.1, 6 -- seconds from nothing to all of it, and back

local SEMITONES: { [string]: number } = {
	Shrine = 0,
	Valley = 0,
	Vista = 2,
	Caldera = -3,
	Cascades = 3,
	Skybreak = 5,
	Colosseum = -2,
	Frost = 7,
	Cavern = -5,
	Moor = 4,
	Mere = 1,
	Vale = 2,
	Flats = -4,
}

-- The pitch the layers are played at in a biome.
function MusicModel.tuning(biome: string): number
	return 2 ^ ((SEMITONES[biome] or 0) / 12)
end

-- How much of a battle this is, 0 to 1.
function MusicModel.wanted(facts: Facts): number
	if facts.sudden then
		return 1
	end
	local base = if facts.inDuel then 0.4 elseif facts.inCombat then 0.3 else 0
	if base == 0 then
		return 0
	end
	local more = 0.45 * facts.heat + 0.15 * facts.hype + (if facts.lowHealth then 0.15 else 0)
	return math.min(0.95, base + more)
end

function MusicModel.step(intensity: number, wanted: number, dt: number): number
	return if wanted > intensity
		then math.min(wanted, intensity + dt / RISE)
		else math.max(wanted, intensity - dt / FALL)
end

function MusicModel.layers(intensity: number, sudden: boolean): Layers
	return {
		explore = math.clamp(1 - intensity * 1.6, 0, 1),
		combat = if sudden then 0.35 else math.clamp(intensity * 1.5 - 0.15, 0, 1),
		sudden = if sudden then 1 else 0,
	}
end

-- Seconds between two beats, and how loud they are; nil for no drum at all.
function MusicModel.beat(intensity: number, sudden: boolean): (number?, number)
	if intensity < 0.25 then
		return nil, 0
	end
	local perMinute = if sudden then 148 else 84 + 44 * intensity
	return 60 / perMinute, 0.35 + 0.65 * intensity
end

-- Which of the sixteen beats of a bar are struck: a heartbeat at first, everything at the end.
function MusicModel.struck(beat: number, intensity: number, sudden: boolean): string?
	local at = beat % 8
	if at == 0 or at == 1 then
		return "MusicDrum"
	elseif at == 4 and intensity > 0.45 then
		return "MusicDrum"
	elseif sudden or (intensity > 0.7 and at % 2 == 0) then
		return "MusicTick"
	end
	return nil
end

return table.freeze(MusicModel)
