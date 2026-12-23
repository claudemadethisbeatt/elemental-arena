--!strict
-- The active graphics budget, one table every client module reads. QualityPresetController is its only writer.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QualityPresets = require(ReplicatedStorage.Shared.World.QualityPresets)

local Quality = {}

Quality.preset = QualityPresets.get(QualityPresets.DEFAULT)
Quality.resonance = 0 -- 0..1, how strongly an Awakening nearby stirs the air (Resonance writes it)

Quality.relief = 0 -- 0..2, how far the frame-rate guard has thinned what is only decoration (Graphics writes it)

local EXTRA = { [0] = 1, [1] = 0.6, [2] = 0.3 }

-- The share of decoration to draw: crowds, prints, ghosts, ribbons, far weather. Never asked by anything a fighter has
-- to see: hits, guards, wind-ups, ring edges and the HUD do not thin.
function Quality.extra(): number
	return EXTRA[Quality.relief] or 1
end

-- How many particles to emit for a wanted number; never less than one, so an effect is thinner, not missing.
function Quality.count(wanted: number): number
	return math.max(1, math.floor(wanted * Quality.preset.emitterRate + 0.5))
end

return Quality
