--!strict
-- The active graphics budget, one table every client module reads. World/Graphics is its only writer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)

local Quality = {}

Quality.preset = QualityPresets.get(QualityPresets.DEFAULT)
Quality.resonance = 0 -- 0..1, how strongly an Awakening nearby stirs the air (Resonance writes it)

Quality.relief = 0 -- 0..2, how far the frame-rate guard has thinned what is only decoration (Graphics writes it)

Quality.away = false -- the window is in the background: nobody is looking (Graphics writes it)
Quality.AWAY_RATE = 25 -- how often a second what is only there to be looked at moves then

Quality.duel = 0 -- 0..1: this player is fighting a duel (Graphics writes it, and lets it rise and fall slowly)
Quality.DUEL_SHARE = 0.55 -- of how far the valley is dressed, while a duel lasts
Quality.DUEL_LEAST = 95 -- studs: the ring, its stands and its lamps are never part of that

-- How far away something that only dresses the valley is still shown, for a preset's `studs`: less while the player fights
-- a duel high above it. Never asked for what a fighter sees of the fight.
function Quality.reach(studs: number): number
	return math.min(
		studs,
		math.max(Quality.DUEL_LEAST, studs * (1 - (1 - Quality.DUEL_SHARE) * Quality.duel))
	)
end

local EXTRA = { [0] = 1, [1] = 0.6, [2] = 0.3 }

-- The share of decoration to draw: crowds, prints, ghosts, ribbons, far weather. Never asked by anything a fighter has
-- to see: hits, guards, wind-ups, ring edges and the HUD do not thin.
function Quality.extra(): number
	return EXTRA[Quality.relief] or 1
end

-- `step`, for a loop of something that is only to be looked at: every frame while somebody looks, AWAY_RATE times a second
-- while the window is in the background. Nothing is lost on the way: a call is given all the time since the last. Never for
-- what fights, moves a fighter, listens to a key or talks to the server.
function Quality.paced(step: (dt: number) -> ()): (dt: number) -> ()
	local owed, credit = 0, 0
	return function(dt: number)
		owed += dt
		if Quality.away then
			credit += dt * Quality.AWAY_RATE
			if credit < 1 then
				return
			end
			credit = math.min(credit - 1, 1)
		end
		local whole = owed
		owed = 0
		step(whole)
	end
end

-- How many particles to emit for a wanted number; never less than one, so an effect is thinner, not missing.
function Quality.count(wanted: number): number
	return math.max(1, math.floor(wanted * Quality.preset.emitterRate + 0.5))
end

return Quality
